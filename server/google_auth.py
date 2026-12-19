"""Google 登入：驗證遊戲端從 Google 拿到的 ID token（JWT，RS256 簽章）。

只用 Python 標準函式庫：RSA 簽章驗證用整數運算自己做（PKCS#1 v1.5 + SHA-256），
Google 的公開金鑰（JWKS）從 https://www.googleapis.com/oauth2/v3/certs 下載並依快取時間保存。

伺服器要設定允許的 OAuth 用戶端 ID（環境變數 EARTH_DEFENSE_GOOGLE_CLIENT_IDS，逗號分隔），
沒設定時 Google 登入一律回「尚未設定」。用戶端 ID 要在 REN 的 Google Cloud 專案建立。
"""
from __future__ import annotations

import base64
import hashlib
import json
import re
import threading
import time
import urllib.request

GOOGLE_CERTS_URL = "https://www.googleapis.com/oauth2/v3/certs"
ISSUERS = ("accounts.google.com", "https://accounts.google.com")
CLOCK_SKEW = 300  # 秒：容許手機和伺服器時間差
# SHA-256 的 DigestInfo 前綴（RFC 8017 9.2）
SHA256_PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")


class GoogleAuthError(Exception):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code, self.message = code, message


def b64url_decode(text: str) -> bytes:
    text = str(text)
    if not re.fullmatch(r"[A-Za-z0-9_\-]*", text):
        raise GoogleAuthError("bad_token", "token 格式不正確")
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def rsa_verify_sha256(n: int, e: int, message: bytes, signature: bytes) -> bool:
    """RSASSA-PKCS1-v1_5 + SHA-256 驗證。"""
    k = (n.bit_length() + 7) // 8
    if len(signature) != k or k < 128:
        return False
    s = int.from_bytes(signature, "big")
    if s >= n:
        return False
    em = pow(s, e, n).to_bytes(k, "big")
    digest = SHA256_PREFIX + hashlib.sha256(message).digest()
    expected = b"\x00\x01" + b"\xff" * (k - len(digest) - 3) + b"\x00" + digest
    return secrets_compare(em, expected)


def secrets_compare(a: bytes, b: bytes) -> bool:
    import hmac
    return hmac.compare_digest(a, b)


class JwksCache:
    """下載並快取 Google 的公開金鑰。fetch 可替換（測試用）。"""

    def __init__(self, fetch=None):
        self._fetch = fetch or self._download
        self._keys: dict = {}
        self._expires = 0.0
        self._lock = threading.Lock()

    @staticmethod
    def _download() -> tuple[dict, float]:
        with urllib.request.urlopen(GOOGLE_CERTS_URL, timeout=10) as r:
            data = json.loads(r.read().decode("utf-8"))
            m = re.search(r"max-age=(\d+)", r.headers.get("Cache-Control", ""))
            return data, float(m.group(1)) if m else 3600.0

    def key(self, kid: str, now: float) -> dict | None:
        with self._lock:
            if now >= self._expires or kid not in self._keys:
                data, max_age = self._fetch()
                self._keys = {k["kid"]: k for k in data.get("keys", []) if k.get("kty") == "RSA"}
                self._expires = now + max_age
            return self._keys.get(kid)


def verify_id_token(token: str, client_ids: list, jwks: JwksCache, now: float | None = None) -> dict:
    """驗證通過回傳 claims（含 sub：Google 帳號的固定 ID）；失敗丟 GoogleAuthError。"""
    now = time.time() if now is None else now
    parts = str(token or "").split(".")
    if len(parts) != 3:
        raise GoogleAuthError("bad_token", "token 格式不正確")
    try:
        header = json.loads(b64url_decode(parts[0]))
        claims = json.loads(b64url_decode(parts[1]))
    except (ValueError, UnicodeDecodeError):
        raise GoogleAuthError("bad_token", "token 格式不正確")
    if header.get("alg") != "RS256" or not header.get("kid"):
        raise GoogleAuthError("bad_token", "不支援的簽章方式")
    jwk = jwks.key(str(header["kid"]), now)
    if not jwk:
        raise GoogleAuthError("bad_token", "找不到簽章金鑰")
    n = int.from_bytes(b64url_decode(jwk["n"]), "big")
    e = int.from_bytes(b64url_decode(jwk["e"]), "big")
    if not rsa_verify_sha256(n, e, (parts[0] + "." + parts[1]).encode("ascii"), b64url_decode(parts[2])):
        raise GoogleAuthError("bad_token", "簽章不正確")
    if claims.get("iss") not in ISSUERS:
        raise GoogleAuthError("bad_token", "發行者不是 Google")
    aud = claims.get("aud")
    auds = aud if isinstance(aud, list) else [aud]
    if not any(a in client_ids for a in auds):
        raise GoogleAuthError("bad_token", "不是給這個遊戲的 token")
    if float(claims.get("exp", 0)) < now - CLOCK_SKEW:
        raise GoogleAuthError("token_expired", "token 已過期")
    if float(claims.get("iat", 0)) > now + CLOCK_SKEW:
        raise GoogleAuthError("bad_token", "token 時間不正確")
    if not claims.get("sub"):
        raise GoogleAuthError("bad_token", "缺少帳號 ID")
    return claims


def sub_key(sub: str) -> str:
    """存進資料庫的只有雜湊，不存 Google 帳號 ID 本身，也不存 email。"""
    return hashlib.sha256(("google:" + str(sub)).encode()).hexdigest()
