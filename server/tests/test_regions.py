"""多區域的底層準備：區域設定、每日重置時間、帶區域的玩家 ID、下載我的資料、資料庫轉接層。"""
import json
import os
import subprocess
import sys
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import db as dbmod  # noqa: E402
import regions  # noqa: E402


class RegionRulesTest(unittest.TestCase):
    def tearDown(self):
        regions.configure("dev")

    def test_catalog_is_valid(self):
        cat = regions.catalog()
        self.assertIn(cat["default"], cat["regions"])
        seen = set()
        for rid, r in cat["regions"].items():
            self.assertRegex(rid, regions.REGION_ID)
            self.assertIn(r["status"], ("live", "planned", "dev"))
            self.assertTrue(-12 <= r["day_offset_hours"] <= 14)
            for c in r["countries"]:
                self.assertRegex(c, r"^[A-Z]{2}$")
                self.assertNotIn(c, seen, f"{c} 出現在兩個區域")
                seen.add(c)

    def test_default_is_dev_with_utc_reset(self):
        regions.configure("dev")
        self.assertEqual(regions.current(), "dev")
        self.assertEqual(regions.day_of(1797724800), "20261220")  # 2026-12-20 00:00 UTC

    def test_day_offset_moves_daily_reset(self):
        regions.configure("asia")  # 每日重置在台北午夜 = UTC 16:00
        self.assertEqual(regions.day_offset_hours(), 8)
        self.assertEqual(regions.day_of(1797724800 - 8 * 3600 - 1), "20261219")  # 台北 12/19 23:59:59
        self.assertEqual(regions.day_of(1797724800 - 8 * 3600), "20261220")      # 台北 12/20 00:00
        self.assertEqual(app.day_of(1797724800 - 8 * 3600), "20261220")
        regions.configure("americas")
        self.assertEqual(regions.day_of(1797724800 + 4 * 3600), "20261219")       # 紐約 12/19 23:00

    def test_unknown_region_refuses_to_start(self):
        with self.assertRaises(SystemExit):
            regions.configure("mars")

    def test_player_id_carries_region(self):
        regions.configure("europe")
        pid = regions.new_player_id()
        self.assertTrue(pid.startswith("p-europe-"))
        self.assertEqual(regions.region_of_player(pid), "europe")
        # 區域上線前建立的舊 ID 算預設區
        self.assertEqual(regions.region_of_player("p-0123456789abcdef"), regions.catalog()["default"])

    def test_new_players_only_go_to_live_regions(self):
        # 目前沒有區域上線，全部分到預設區
        self.assertEqual(regions.home_region_for_country("US"), regions.catalog()["default"])
        self.assertEqual(regions.home_region_for_country(""), regions.catalog()["default"])


@unittest.skipUnless(os.environ.get("GODOT"), "需要 GODOT 環境變數")
class ClientDayParityTest(unittest.TestCase):
    """遊戲端的「今天」和倒數，和伺服器在同一區的每日重置時間下要一樣。"""

    def test_same_day_and_countdown(self):
        root = Path(__file__).resolve().parents[2]
        out = subprocess.run([os.environ["GODOT"], "--headless", "--path", str(root), "--script", "res://tests/region_day_dump.gd"],
                             capture_output=True, text=True, timeout=120).stdout
        line = next(x for x in out.splitlines() if x.startswith("REGION_DAYS "))
        rows = json.loads(line[len("REGION_DAYS "):])
        self.assertEqual(len(rows), 30)
        try:
            for r in rows:
                regions.configure("dev", r["off"])
                t = int(r["t"])
                self.assertEqual(r["day"], regions.day_of(t), r)
                shift = int(r["off"] * 3600)
                self.assertEqual(int(r["daily"]), 86400 - (t + shift) % 86400, r)
                self.assertEqual(int(r["weekly"]), 604800 - (t + shift - 1767571200) % 604800, r)
                # 每週重置的那一刻，伺服器的週數剛好換
                import meta
                self.assertNotEqual(meta.week_of(regions.day_of(t + int(r["weekly"]) - 1)), meta.week_of(regions.day_of(t + int(r["weekly"]))))
        finally:
            regions.configure("dev")


class DatabaseAdapterTest(unittest.TestCase):
    def test_postgres_ddl(self):
        out = dbmod.ddl("CREATE TABLE t (id INTEGER PRIMARY KEY AUTOINCREMENT, n INTEGER NOT NULL, at REAL);", "postgres")
        self.assertIn("BIGSERIAL PRIMARY KEY", out)
        self.assertIn("n BIGINT NOT NULL", out)
        self.assertIn("at DOUBLE PRECISION", out)
        self.assertEqual(dbmod.ddl("x INTEGER", "sqlite"), "x INTEGER")

    def test_placeholders(self):
        self.assertEqual(dbmod._pg_sql("SELECT ? WHERE a LIKE '5%'"), "SELECT %s WHERE a LIKE '5%%'")

    def test_password_is_not_printed(self):
        self.assertEqual(dbmod.redact("postgresql://game:s3cret@db.internal:5432/ed"), "postgresql://game:***@db.internal:5432/ed")
        self.assertEqual(dbmod.redact("/data/earth_defense.db"), "/data/earth_defense.db")

    def test_upsert_and_returning(self):
        d = dbmod.connect(":memory:")
        d.executescript("CREATE TABLE k (key TEXT PRIMARY KEY, value TEXT NOT NULL);"
                        "CREATE TABLE s (id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT NOT NULL);")
        for v in ("a", "b"):
            d.execute("INSERT INTO k (key, value) VALUES ('x', ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value", (v,))
        d.execute("INSERT INTO k (key, value) VALUES ('x', 'c') ON CONFLICT DO NOTHING")
        self.assertEqual(d.execute("SELECT value FROM k WHERE key = 'x'").fetchone()[0], "b")
        first = d.execute("INSERT INTO s (v) VALUES (?) RETURNING id", ("p",)).fetchone()[0]
        second = d.execute("INSERT INTO s (v) VALUES (?) RETURNING id", ("q",)).fetchone()[0]
        self.assertEqual(second, first + 1)
        d.commit()
        d.close()


class RegionApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = app.make_server("127.0.0.1", 0, ":memory:")
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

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

    def test_health_and_catalog(self):
        _, h = self.call("GET", "/api/v1/health")
        self.assertEqual(h["region"], {"id": "dev", "day_offset_hours": 0.0})
        _, c = self.call("GET", "/api/v1/regions")
        self.assertEqual(c["current"], "dev")
        ids = [r["id"] for r in c["regions"]]
        self.assertIn(c["default"], ids)
        self.assertNotIn("dev", ids)

    def test_login_tells_region_and_new_id_has_region(self):
        _, d = self.call("POST", "/api/v1/auth/guest", {"device_id": "region-dev-0001", "nickname": "區域"})
        self.assertEqual(d["region"]["id"], "dev")
        self.assertTrue(d["profile"]["player_id"].startswith("p-dev-"))

    def test_export_my_data(self):
        _, a = self.call("POST", "/api/v1/auth/guest", {"device_id": "export-a-0001", "nickname": "甲"})
        _, b = self.call("POST", "/api/v1/auth/guest", {"device_id": "export-b-0001", "nickname": "乙"})
        _, sb = self.call("GET", "/api/v1/social", token=b["token"])
        self.call("POST", "/api/v1/friends/add", {"code": sb["me"]["code"]}, a["token"])
        status, out = self.call("GET", "/api/v1/account/export", token=a["token"])
        self.assertEqual(status, 200)
        ex = out["export"]
        self.assertEqual(ex["player_id"], a["profile"]["player_id"])
        self.assertEqual(ex["profile"]["nickname"], "甲")
        self.assertEqual([f["player_id"] for f in ex["friends"]], [b["profile"]["player_id"]])
        self.assertTrue(any(m["kind"] == "welcome" for m in ex["mail"]) or ex["mail"] == [])
        self.assertNotIn("token", json.dumps(ex))
        self.assertEqual(self.call("GET", "/api/v1/account/export")[0], 401)


if __name__ == "__main__":
    unittest.main()
