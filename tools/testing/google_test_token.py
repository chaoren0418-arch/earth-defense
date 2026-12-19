"""只給自動測試用：產生一把測試用 RSA 金鑰（JWKS 檔）和一個用它簽的「假 Google」ID token。

    python3 tools/testing/google_test_token.py <jwks 輸出路徑> <client_id> <sub>
印出 token。伺服器用 --google-test-jwks <jwks 路徑> 和環境變數 EARTH_DEFENSE_GOOGLE_CLIENT_IDS=<client_id> 啟動，
遊戲用環境變數 EARTH_DEFENSE_GOOGLE_TEST_TOKEN=<token>。正式環境的 token 由 Google 簽，不會用到這個檔案。
"""
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "server" / "tests"))
from test_social import JWKS, D, N, sign_jwt  # noqa: E402

out, client_id, sub = sys.argv[1], sys.argv[2], sys.argv[3]
Path(out).write_text(json.dumps(JWKS), encoding="utf-8")
now = time.time()
print(sign_jwt({"iss": "https://accounts.google.com", "aud": client_id, "sub": sub, "iat": now, "exp": now + 3600}, N, D, "test-key"))
