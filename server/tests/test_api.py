"""伺服器 API 測試：python3 -m unittest discover -s server/tests"""
import json
import sys
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402


class ApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = app.make_server("127.0.0.1", 0, ":memory:")
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()

    def call(self, method, path, body=None, token=None):
        data = None if body is None else json.dumps(body).encode()
        req = urllib.request.Request(self.base + path, data=data, method=method)
        req.add_header("Content-Type", "application/json")
        if token:
            req.add_header("Authorization", "Bearer " + token)
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read())
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read())

    def login(self, device="device-test-0001", nickname="測試"):
        status, data = self.call("POST", "/api/v1/auth/guest", {"device_id": device, "nickname": nickname})
        self.assertEqual(status, 200)
        return data["token"], data["profile"]

    def test_health(self):
        status, data = self.call("GET", "/api/v1/health")
        self.assertEqual(status, 200)
        self.assertTrue(data["ok"])

    def test_guest_login_is_stable_per_device(self):
        _, p1 = self.login("device-stable-01")
        _, p2 = self.login("device-stable-01")
        self.assertEqual(p1["player_id"], p2["player_id"])
        _, p3 = self.login("device-stable-02")
        self.assertNotEqual(p1["player_id"], p3["player_id"])

    def test_requires_token(self):
        status, data = self.call("GET", "/api/v1/profile")
        self.assertEqual(status, 401)
        status, _ = self.call("GET", "/api/v1/profile", token="nope")
        self.assertEqual(status, 401)

    def test_battle_rewards_and_progress(self):
        token, _ = self.login("device-battle-01")
        # 還沒過第 1 關，不能打第 2 關
        status, data = self.call("POST", "/api/v1/battles/result", {"stage": 2, "cleared": True, "duration_sec": 60}, token)
        self.assertEqual(status, 409)
        # 太快過關不算
        status, data = self.call("POST", "/api/v1/battles/result", {"stage": 1, "cleared": True, "duration_sec": 2}, token)
        self.assertEqual(status, 422)
        # 首通
        status, data = self.call("POST", "/api/v1/battles/result", {"stage": 1, "cleared": True, "duration_sec": 40}, token)
        self.assertEqual(status, 200)
        self.assertTrue(data["first_clear"])
        self.assertEqual(data["reward"], balance.first_clear_gold(1))
        self.assertEqual(data["profile"]["highest_cleared"], 1)
        # 重複通關只拿 40%
        status, data = self.call("POST", "/api/v1/battles/result", {"stage": 1, "cleared": True, "duration_sec": 40}, token)
        self.assertFalse(data["first_clear"])
        self.assertEqual(data["reward"], balance.battle_reward(1, True, False))
        # 失敗拿安慰獎，不影響進度
        status, data = self.call("POST", "/api/v1/battles/result", {"stage": 2, "cleared": False, "duration_sec": 30}, token)
        self.assertEqual(data["reward"], balance.battle_reward(2, False, False))
        self.assertEqual(data["profile"]["highest_cleared"], 1)
        self.assertEqual(data["profile"]["stats"]["battles"], 3)

    def test_upgrade_needs_gold(self):
        token, _ = self.login("device-upgrade-01")
        status, data = self.call("POST", "/api/v1/turret/upgrade", {}, token)
        self.assertEqual(status, 409)
        self.assertEqual(data["error"], "not_enough_gold")
        self.call("POST", "/api/v1/battles/result", {"stage": 1, "cleared": True, "duration_sec": 40}, token)
        status, data = self.call("POST", "/api/v1/turret/upgrade", {}, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["profile"]["turret_level"], 2)
        self.assertEqual(data["profile"]["gold"], balance.first_clear_gold(1) - balance.upgrade_cost(1))

    def test_weapon_unlock(self):
        token, _ = self.login("device-weapon-01")
        status, data = self.call("POST", "/api/v1/weapon/select", {"weapon": "scatter"}, token)
        self.assertEqual(status, 409)
        status, data = self.call("POST", "/api/v1/weapon/select", {"weapon": "laser9000"}, token)
        self.assertEqual(status, 400)
        status, data = self.call("POST", "/api/v1/weapon/select", {"weapon": "cannon"}, token)
        self.assertEqual(status, 200)

    def test_offline_merge(self):
        token, profile = self.login("device-merge-01")
        offline = dict(profile, highest_cleared=3, gold=10, turret_level=2, selected_weapon="cannon")
        status, data = self.call("PUT", "/api/v1/profile", {"profile": offline}, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["profile"]["highest_cleared"], 3)
        self.assertEqual(data["profile"]["turret_level"], 2)
        # 不合理的進度不會被接受
        cheat = dict(profile, highest_cleared=1, gold=10**12, turret_level=300)
        status, data = self.call("PUT", "/api/v1/profile", {"profile": cheat}, token)
        self.assertEqual(status, 422)

    def test_language_packs(self):
        status, manifest = self.call("GET", "/packs/manifest.json")
        if status == 404:
            self.skipTest("還沒產生語言包（tools/fonts/build_fonts.py）")
        self.assertEqual(status, 200)
        import hashlib
        for pack, entry in manifest["packs"].items():
            with urllib.request.urlopen(self.base + "/packs/" + entry["file"]) as r:
                data = r.read()
            self.assertEqual(len(data), entry["size"])
            self.assertEqual(hashlib.sha256(data).hexdigest(), entry["sha256"])
        for bad in ["../app.py", "..%2Fapp.py", "x.txt", "a/b.pck"]:
            req = urllib.request.Request(self.base + "/packs/" + bad)
            with self.assertRaises(urllib.error.HTTPError) as ctx:
                urllib.request.urlopen(req)
            self.assertEqual(ctx.exception.code, 404)

    def test_bad_json(self):
        req = urllib.request.Request(self.base + "/api/v1/auth/guest", data=b"{nope", method="POST")
        try:
            urllib.request.urlopen(req)
            self.fail("應該失敗")
        except urllib.error.HTTPError as e:
            self.assertEqual(e.code, 400)


if __name__ == "__main__":
    unittest.main()
