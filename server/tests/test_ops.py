"""營運相關：限流、停權、登入過期、健康檢查、錯誤不外洩、請求記錄、管理工具。"""
import contextlib
import io
import json
import sqlite3
import sys
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import admin  # noqa: E402
import app  # noqa: E402
import ops  # noqa: E402


class FakeClock:
    def __init__(self):
        self.t = 0.0

    def __call__(self):
        return self.t


class RateLimiterTest(unittest.TestCase):
    def test_bucket(self):
        clock = FakeClock()
        rl = ops.RateLimiter(rate=1.0, burst=3, clock=clock)
        self.assertEqual([rl.allow("a")[0] for _ in range(4)], [True, True, True, False])
        ok, wait = rl.allow("a")
        self.assertFalse(ok)
        self.assertAlmostEqual(wait, 1.0, places=3)
        self.assertTrue(rl.allow("b")[0])  # 別人不受影響
        clock.t = 1.5
        self.assertTrue(rl.allow("a")[0])
        self.assertFalse(rl.allow("a")[0])

    def test_prune(self):
        clock = FakeClock()
        rl = ops.RateLimiter(rate=1.0, burst=2, clock=clock, max_keys=10)
        for i in range(11):
            rl.allow(str(i))
        clock.t = 100
        rl.allow("new")
        self.assertLessEqual(len(rl._buckets), 2)


class OpsApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.db = str(Path(cls.tmp.name) / "ops.db")
        cls.httpd = app.make_server("127.0.0.1", 0, cls.db)
        cls.log = io.StringIO()
        cls.httpd.request_log = ops.RequestLog(stream=cls.log)
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        cls.tmp.cleanup()

    def setUp(self):
        self.httpd.limits = app.make_limits()
        self.store = self.httpd.RequestHandlerClass.store

    def call(self, method, path, body=None, token=None, headers=None):
        data = None if body is None else json.dumps(body).encode()
        req = urllib.request.Request(self.base + path, data=data, method=method)
        req.add_header("Content-Type", "application/json")
        for k, v in (headers or {}).items():
            req.add_header(k, v)
        if token:
            req.add_header("Authorization", "Bearer " + token)
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read()), dict(r.headers)
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read()), dict(e.headers)

    def guest(self, name):
        s, d, _ = self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-" + name + "-000000", "nickname": name})
        self.assertEqual(s, 200, d)
        return d["token"], d["profile"]["player_id"]

    def test_ready_and_health(self):
        s, d, h = self.call("GET", "/api/v1/ready")
        self.assertEqual((s, d["ok"]), (200, True))
        s, d, _ = self.call("GET", "/api/v1/health")
        self.assertEqual(d["version"], app.SERVER_VERSION)
        self.assertEqual(h.get("Cache-Control"), "no-store")

    def test_rate_limit(self):
        self.httpd.limits = app.make_limits(auth_per_min=3, api_per_sec=1)
        codes = [self.call("POST", "/api/v1/auth/guest", {"device_id": f"ops-rl-{i}-0000000", "nickname": "x"})[0] for i in range(4)]
        self.assertEqual(codes, [200, 200, 200, 429])
        s, d, h = self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-rl-9-0000000"})
        self.assertEqual(d["error"], "rate_limited")
        self.assertGreaterEqual(int(h["Retry-After"]), 1)
        self.httpd.limits = app.make_limits(api_per_sec=1)
        t, _ = self.guest("限流")
        got = [self.call("GET", "/api/v1/profile", token=t)[0] for _ in range(5)]
        self.assertIn(429, got)
        self.assertEqual(got[:3], [200, 200, 200])  # 一般 API 可以瞬間 3 倍

    def test_ban(self):
        t, pid = self.guest("停權")
        self.store.ban(pid, "測試")
        s, d, _ = self.call("GET", "/api/v1/profile", token=t)
        self.assertEqual(s, 401)  # 停權時登入憑證全部清掉
        s, d, _ = self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-停權-000000"})
        self.assertEqual((s, d["error"]), (403, "banned"))
        self.store.unban(pid)
        s, d, _ = self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-停權-000000"})
        self.assertEqual(s, 200)

    def test_token_expiry(self):
        t, pid = self.guest("過期")
        self.assertEqual(self.call("GET", "/api/v1/profile", token=t)[0], 200)
        self.store._db.execute("UPDATE tokens SET created_at = ? WHERE player_id = ?", (time.time() - (app.TOKEN_DAYS + 1) * 86400, pid))
        self.store._db.commit()
        self.assertEqual(self.call("GET", "/api/v1/profile", token=t)[0], 401)

    def test_internal_error_hidden_and_logged(self):
        def boom(h, body):
            raise RuntimeError("secret detail /etc/passwd")
        app.ROUTES[("GET", "/api/v1/boom")] = boom
        try:
            s, d, _ = self.call("GET", "/api/v1/boom")
        finally:
            del app.ROUTES[("GET", "/api/v1/boom")]
        self.assertEqual(s, 500)
        self.assertNotIn("secret", json.dumps(d))
        self.assertIn("secret detail", self.log.getvalue())

    def test_request_log(self):
        t, pid = self.guest("記錄")
        self.call("GET", "/api/v1/profile", token=t)
        # 伺服器是送出回應之後才寫紀錄（finally 區塊），測試端可能比它先讀到，所以最多等 2 秒
        mine = []
        deadline = time.monotonic() + 2.0
        while not mine and time.monotonic() < deadline:
            lines = [json.loads(x) for x in self.log.getvalue().splitlines() if x.strip()]
            mine = [x for x in lines if x.get("path") == "/api/v1/profile" and x.get("player") == ops.short_hash(pid)]
            if not mine:
                time.sleep(0.02)
        self.assertTrue(mine)
        self.assertEqual(mine[-1]["status"], 200)
        self.assertNotIn(pid, self.log.getvalue())  # 只記雜湊

    def test_trust_proxy(self):
        self.httpd.limits = app.make_limits(auth_per_min=2)
        self.httpd.trust_proxy = True
        try:
            for i in range(2):
                self.assertEqual(self.call("POST", "/api/v1/auth/guest", {"device_id": f"ops-px-a{i}-000000"}, headers={"X-Forwarded-For": "10.0.0.1"})[0], 200)
            self.assertEqual(self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-px-a9-000000"}, headers={"X-Forwarded-For": "10.0.0.1"})[0], 429)
            self.assertEqual(self.call("POST", "/api/v1/auth/guest", {"device_id": "ops-px-b0-000000"}, headers={"X-Forwarded-For": "10.0.0.2"})[0], 200)
        finally:
            self.httpd.trust_proxy = False


class AdminTest(unittest.TestCase):
    def run_admin(self, *argv) -> str:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            admin.main(["--db", self.db, *argv])
        return out.getvalue()

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db = str(Path(self.tmp.name) / "a.db")
        store = app.Store(self.db)
        _t, self.profile = store.login_guest("admin-test-0001", "小明")
        self.pid = self.profile["player_id"]
        store.update_profile(self.pid, lambda p: p["progress"].update(normal=12))
        store._db.close()

    def tearDown(self):
        self.tmp.cleanup()

    def test_commands(self):
        self.assertIn("玩家 1", self.run_admin("stats"))
        self.assertIn("暱稱「小明」", self.run_admin("player", "小明"))
        dry = self.run_admin("mail", "--to", self.pid, "--title", "補償", "--gems", "50", "--item", "chest_rare=1", "--item", "bogus=2")
        self.assertIn("沒有寄出", dry)
        self.assertIn("bogus", dry)
        sent = self.run_admin("mail", "--to", "*", "--title", "全服補償", "--gems", "99999", "--yes")
        self.assertIn("已寄出", sent)
        db = sqlite3.connect(self.db)
        rewards = [json.loads(r[0]) for r in db.execute("SELECT rewards FROM mail WHERE player_id = '*'")]
        self.assertEqual(rewards, [{"gold": 0, "gems": 5000, "items": {}}])  # 超過上限被截斷
        self.assertEqual(db.execute("SELECT COUNT(*) FROM mail WHERE player_id = ?", (self.pid,)).fetchone()[0], 0)  # 試寫沒寄
        self.assertIn("已停權", self.run_admin("ban", self.pid, "--reason", "外掛"))
        self.assertEqual(db.execute("SELECT COUNT(*) FROM bans").fetchone()[0], 1)
        self.assertIn("已解除", self.run_admin("unban", self.pid))
        self.assertIn("清掉", self.run_admin("cleanup"))
        dest = str(Path(self.tmp.name) / "bk" / "copy.db")
        self.assertIn("已備份", self.run_admin("backup", dest))
        copy = sqlite3.connect(dest)
        self.assertEqual(copy.execute("SELECT COUNT(*) FROM players").fetchone()[0], 1)
        self.assertEqual(copy.execute("SELECT value FROM meta WHERE key = 'schema_version'").fetchone()[0], str(ops.SCHEMA_VERSION))
        copy.close()
        db.close()


if __name__ == "__main__":
    unittest.main()
