"""地球保衛戰 遊戲伺服器（帳號與存檔）。

只用 Python 標準函式庫，不需要安裝套件：

    python3 server/app.py --port 8787

API（JSON）：
    GET  /api/v1/health                  伺服器狀態
    POST /api/v1/auth/guest              訪客登入 {device_id, nickname} → {token, profile}
    GET  /api/v1/profile                 取得存檔（需 Authorization: Bearer <token>）
    PUT  /api/v1/profile                 合併離線進度 {profile} → {profile}
    POST /api/v1/battles/result          回報戰鬥 {stage, cleared, duration_sec} → {reward, first_clear, profile}
    POST /api/v1/turret/upgrade          用金幣升級砲台 → {profile}
    POST /api/v1/weapon/select           選主武器 {weapon} → {profile}
    GET  /packs/manifest.json            語言包清單（檔名、大小、SHA-256）
    GET  /packs/<名稱>.pck               下載語言包（中日韓字型等，切換語言時才下載）

語言包檔案由 tools/fonts/build_fonts.py 產生在 dist/packs/。正式上線時建議改放 CDN，
遊戲端只需要把 manifest 與檔案網址指過去。

金幣、通關進度由伺服器用 server/balance.py（與遊戲端同一份 data/balance.json）計算，
客戶端送來的只是「打了哪一關、有沒有過」。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import secrets
import sqlite3
import threading
import time
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import balance

API_VERSION = "1"
DEFAULT_DB = Path(__file__).resolve().parent / "data" / "earth_defense.db"
DEFAULT_PACKS = Path(__file__).resolve().parent.parent / "dist" / "packs"
MAX_BODY = 64 * 1024
# 過關至少要花這麼多秒才算合理（怪物鏈進場就要十幾秒）。
MIN_CLEAR_SECONDS = 10.0
NICKNAME_MAX = 12


def default_profile(player_id: str, nickname: str) -> dict:
    return {
        "version": 1,
        "player_id": player_id,
        "nickname": nickname,
        "gold": 0,
        "turret_level": 1,
        "highest_cleared": 0,
        "selected_weapon": "cannon",
        "stats": {"battles": 0, "clears": 0},
        "revision": 0,
    }


def clean_nickname(name) -> str:
    """空字串代表沒取名字，遊戲端會顯示該語系的預設稱呼。"""
    return str(name or "").strip()[:NICKNAME_MAX]


class Store:
    """SQLite 存檔。每個玩家一列，存檔整份以 JSON 存放。"""

    def __init__(self, path: str | Path):
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._db = sqlite3.connect(self.path, check_same_thread=False)
        self._db.execute("PRAGMA journal_mode=WAL") if self.path != ":memory:" else None
        self._db.executescript(
            """
            CREATE TABLE IF NOT EXISTS players (
                id TEXT PRIMARY KEY,
                device_id TEXT UNIQUE NOT NULL,
                profile TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS tokens (
                token_hash TEXT PRIMARY KEY,
                player_id TEXT NOT NULL,
                created_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS battles (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                player_id TEXT NOT NULL,
                stage INTEGER NOT NULL,
                cleared INTEGER NOT NULL,
                duration_sec REAL NOT NULL,
                reward INTEGER NOT NULL,
                created_at REAL NOT NULL
            );
            """
        )
        self._db.commit()

    @staticmethod
    def _hash(token: str) -> str:
        return hashlib.sha256(token.encode()).hexdigest()

    def login_guest(self, device_id: str, nickname: str) -> tuple[str, dict]:
        with self._lock:
            row = self._db.execute("SELECT id, profile FROM players WHERE device_id = ?", (device_id,)).fetchone()
            now = time.time()
            if row:
                player_id, profile = row[0], json.loads(row[1])
            else:
                player_id = "p-" + secrets.token_hex(8)
                profile = default_profile(player_id, clean_nickname(nickname))
                self._db.execute(
                    "INSERT INTO players (id, device_id, profile, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                    (player_id, device_id, json.dumps(profile, ensure_ascii=False), now, now),
                )
            token = secrets.token_urlsafe(32)
            self._db.execute(
                "INSERT INTO tokens (token_hash, player_id, created_at) VALUES (?, ?, ?)",
                (self._hash(token), player_id, now),
            )
            self._db.commit()
            return token, profile

    def player_for_token(self, token: str) -> str | None:
        with self._lock:
            row = self._db.execute("SELECT player_id FROM tokens WHERE token_hash = ?", (self._hash(token),)).fetchone()
            return row[0] if row else None

    def get_profile(self, player_id: str) -> dict:
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?", (player_id,)).fetchone()
            return json.loads(row[0])

    def update_profile(self, player_id: str, change) -> dict:
        """change(profile) 直接修改 profile；整段在同一把鎖內完成，避免同時兩個請求互相覆蓋。"""
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?", (player_id,)).fetchone()
            profile = json.loads(row[0])
            result = change(profile)
            profile["revision"] = int(profile.get("revision", 0)) + 1
            self._db.execute(
                "UPDATE players SET profile = ?, updated_at = ? WHERE id = ?",
                (json.dumps(profile, ensure_ascii=False), time.time(), player_id),
            )
            self._db.commit()
            return profile if result is None else result

    def log_battle(self, player_id: str, stage: int, cleared: bool, duration: float, reward: int) -> None:
        with self._lock:
            self._db.execute(
                "INSERT INTO battles (player_id, stage, cleared, duration_sec, reward, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                (player_id, stage, int(cleared), duration, reward, time.time()),
            )
            self._db.commit()


class ApiError(Exception):
    def __init__(self, status: HTTPStatus, code: str, message: str):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message


# --- 遊戲規則（全部在伺服器端計算） -------------------------------------------

def apply_battle(profile: dict, stage: int, cleared: bool, duration: float) -> dict:
    highest = int(profile.get("highest_cleared", 0))
    if stage < 1 or stage > balance.max_stage():
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_stage", "關卡編號不正確")
    if stage > highest + 1:
        raise ApiError(HTTPStatus.CONFLICT, "stage_locked", "這一關還沒解鎖")
    if cleared and duration < MIN_CLEAR_SECONDS:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "too_fast", "過關時間不合理")
    first_clear = cleared and stage > highest
    reward = balance.battle_reward(stage, cleared, first_clear)
    profile["gold"] = int(profile.get("gold", 0)) + reward
    if first_clear:
        profile["highest_cleared"] = stage
    stats = profile.setdefault("stats", {"battles": 0, "clears": 0})
    stats["battles"] = int(stats.get("battles", 0)) + 1
    if cleared:
        stats["clears"] = int(stats.get("clears", 0)) + 1
    return {"reward": reward, "first_clear": first_clear}


def apply_upgrade(profile: dict) -> None:
    level = int(profile.get("turret_level", 1))
    if level >= balance.turret_level_max():
        raise ApiError(HTTPStatus.CONFLICT, "max_level", "砲台已滿級")
    cost = balance.upgrade_cost(level)
    if int(profile.get("gold", 0)) < cost:
        raise ApiError(HTTPStatus.CONFLICT, "not_enough_gold", "金幣不足")
    profile["gold"] = int(profile["gold"]) - cost
    profile["turret_level"] = level + 1


def apply_weapon(profile: dict, weapon: str) -> None:
    if weapon not in balance.config()["weapons"]:
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_weapon", "沒有這把武器")
    if not balance.weapon_unlocked(weapon, int(profile.get("highest_cleared", 0))):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "武器還沒解鎖")
    profile["selected_weapon"] = weapon


def max_gold_through(stage: int) -> int:
    """一路首通到 stage 能拿到的金幣上限（用來檢查離線進度合不合理）。"""
    return sum(balance.first_clear_gold(s) for s in range(1, stage + 1))


def spent_gold_for_level(level: int) -> int:
    return sum(balance.upgrade_cost(lv) for lv in range(1, level))


def merge_offline(profile: dict, incoming: dict) -> None:
    """合併離線時的進度：進度取較高者，但要在合理範圍內。

    原型階段的簡化規則（評估文件裡列為已知缺口）：離線獎勵無法逐場驗證，
    只檢查「金幣 + 已花在升級的金幣」不超過該進度理論上能拿到的量，
    重複挑戰的金幣另外給 3 倍寬限。
    """
    try:
        highest = max(int(profile.get("highest_cleared", 0)), int(incoming.get("highest_cleared", 0)))
        level = max(int(profile.get("turret_level", 1)), int(incoming.get("turret_level", 1)))
        gold = max(int(profile.get("gold", 0)), int(incoming.get("gold", 0)))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_profile", "存檔格式不正確")
    highest = min(max(highest, 0), balance.max_stage())
    level = min(max(level, 1), balance.turret_level_max())
    budget = max_gold_through(highest) * 4
    if spent_gold_for_level(level) + gold > budget:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "implausible", "離線進度不合理，未合併")
    profile["highest_cleared"] = highest
    profile["turret_level"] = level
    profile["gold"] = gold
    nickname = incoming.get("nickname")
    if nickname:
        profile["nickname"] = clean_nickname(nickname)
    weapon = incoming.get("selected_weapon")
    if weapon in balance.config()["weapons"] and balance.weapon_unlocked(weapon, highest):
        profile["selected_weapon"] = weapon


# --- HTTP --------------------------------------------------------------------

class Handler(BaseHTTPRequestHandler):
    server_version = "EarthDefense/" + API_VERSION
    store: Store  # 由 make_server 設定

    def log_message(self, fmt, *args):  # 安靜一點，只在 --verbose 時印
        if getattr(self.server, "verbose", False):
            super().log_message(fmt, *args)

    def do_GET(self):
        self._dispatch("GET")

    def do_POST(self):
        self._dispatch("POST")

    def do_PUT(self):
        self._dispatch("PUT")

    def _dispatch(self, method: str):
        try:
            path = self.path.split("?")[0]
            if method == "GET" and path.startswith("/packs/"):
                self._send_pack(path[len("/packs/"):])
                return
            route = ROUTES.get((method, path))
            if route is None:
                raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個 API")
            body = self._read_body() if method in ("POST", "PUT") else {}
            status, payload = route(self, body)
            self._send(status, payload)
        except ApiError as e:
            self._send(e.status, {"error": e.code, "message": e.message})
        except Exception as e:  # noqa: BLE001 - 不讓伺服器因單一請求掛掉
            self._send(HTTPStatus.INTERNAL_SERVER_ERROR, {"error": "internal", "message": str(e)})

    def _send_pack(self, name: str):
        # 只允許 manifest.json 和 <英數字>.pck，避免讀到資料夾外的檔案
        if not (name == "manifest.json" or (name.endswith(".pck") and name[:-4].replace("_", "").isalnum())):
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        path = Path(self.server.packs_dir) / name
        if not path.is_file():
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        data = path.read_bytes()
        self.send_response(HTTPStatus.OK)
        ctype = "application/json; charset=utf-8" if name.endswith(".json") else "application/octet-stream"
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        # 語言包內容由 SHA-256 決定，同名檔案更新時清單的檢查碼會變；清單本身不要快取太久
        self.send_header("Cache-Control", "max-age=300" if name.endswith(".json") else "max-age=86400")
        self.end_headers()
        self.wfile.write(data)

    def _read_body(self) -> dict:
        length = int(self.headers.get("Content-Length") or 0)
        if length > MAX_BODY:
            raise ApiError(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, "too_large", "請求太大")
        raw = self.rfile.read(length) if length else b""
        if not raw:
            return {}
        try:
            data = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise ApiError(HTTPStatus.BAD_REQUEST, "bad_json", "JSON 格式錯誤")
        if not isinstance(data, dict):
            raise ApiError(HTTPStatus.BAD_REQUEST, "bad_json", "需要 JSON 物件")
        return data

    def _send(self, status, payload: dict):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def player_id(self) -> str:
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "需要登入")
        pid = self.store.player_for_token(auth[len("Bearer "):].strip())
        if pid is None:
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "登入已失效")
        return pid


def r_health(h: Handler, _body):
    return HTTPStatus.OK, {"ok": True, "api_version": API_VERSION, "max_stage": balance.max_stage()}


def r_guest(h: Handler, body):
    device_id = str(body.get("device_id", "")).strip()
    if not (8 <= len(device_id) <= 128):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_device", "裝置 ID 不正確")
    token, profile = h.store.login_guest(device_id, body.get("nickname", ""))
    return HTTPStatus.OK, {"token": token, "profile": profile}


def r_get_profile(h: Handler, _body):
    return HTTPStatus.OK, {"profile": h.store.get_profile(h.player_id())}


def r_put_profile(h: Handler, body):
    incoming = body.get("profile")
    if not isinstance(incoming, dict):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_profile", "需要 profile")
    profile = h.store.update_profile(h.player_id(), lambda p: merge_offline(p, incoming))
    return HTTPStatus.OK, {"profile": profile}


def r_battle(h: Handler, body):
    try:
        stage = int(body.get("stage"))
        cleared = bool(body.get("cleared"))
        duration = float(body.get("duration_sec", 0))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    pid = h.player_id()
    holder = {}

    def change(p):
        holder.update(apply_battle(p, stage, cleared, duration))

    profile = h.store.update_profile(pid, change)
    h.store.log_battle(pid, stage, cleared, duration, holder["reward"])
    return HTTPStatus.OK, {"reward": holder["reward"], "first_clear": holder["first_clear"], "profile": profile}


def r_upgrade(h: Handler, _body):
    profile = h.store.update_profile(h.player_id(), apply_upgrade)
    return HTTPStatus.OK, {"profile": profile}


def r_weapon(h: Handler, body):
    weapon = str(body.get("weapon", ""))
    profile = h.store.update_profile(h.player_id(), lambda p: apply_weapon(p, weapon))
    return HTTPStatus.OK, {"profile": profile}


ROUTES = {
    ("GET", "/api/v1/health"): r_health,
    ("POST", "/api/v1/auth/guest"): r_guest,
    ("GET", "/api/v1/profile"): r_get_profile,
    ("PUT", "/api/v1/profile"): r_put_profile,
    ("POST", "/api/v1/battles/result"): r_battle,
    ("POST", "/api/v1/turret/upgrade"): r_upgrade,
    ("POST", "/api/v1/weapon/select"): r_weapon,
}


def make_server(host: str, port: int, db_path: str | Path, verbose: bool = False,
                packs_dir: str | Path = DEFAULT_PACKS) -> ThreadingHTTPServer:
    store = Store(db_path)
    handler = type("BoundHandler", (Handler,), {"store": store})
    httpd = ThreadingHTTPServer((host, port), handler)
    httpd.verbose = verbose
    httpd.packs_dir = str(packs_dir)
    return httpd


def main():
    parser = argparse.ArgumentParser(description="地球保衛戰 遊戲伺服器")
    parser.add_argument("--host", default=os.environ.get("EARTH_DEFENSE_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("EARTH_DEFENSE_PORT", "8787")))
    parser.add_argument("--db", default=os.environ.get("EARTH_DEFENSE_DB", str(DEFAULT_DB)))
    parser.add_argument("--packs", default=os.environ.get("EARTH_DEFENSE_PACKS", str(DEFAULT_PACKS)))
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()
    httpd = make_server(args.host, args.port, args.db, args.verbose, args.packs)
    print(f"地球保衛戰伺服器啟動：http://{args.host}:{args.port}  資料庫：{args.db}", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
