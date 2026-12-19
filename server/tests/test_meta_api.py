"""第七階段養成 API：體力、/api/v1/meta、副本與挑戰大廳的開戰與結算。"""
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
import meta  # noqa: E402


class MetaApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = app.make_server("127.0.0.1", 0, ":memory:")
        cls.httpd.test_hooks = True
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()

    def setUp(self):
        self.clock = [1_766_131_200.0]
        self.httpd.clock = lambda: self.clock[0]

    def call(self, path, body=None, token=None, method="POST"):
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

    def login(self, device):
        status, data = self.call("/api/v1/auth/guest", {"device_id": device, "nickname": "養成"})
        self.assertEqual(status, 200)
        return data["token"]

    def progress(self, token, stage):
        status, data = self.call("/api/v1/test/progress", {"normal": stage}, token)
        self.assertEqual(status, 200, data)
        return data

    def test_energy_spent_on_start_and_refund_on_fail(self):
        token = self.login("dev-meta-energy")
        self.progress(token, 20)
        status, data = self.call("/api/v1/battles/start", {"stage": 21, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual(status, 200, data)
        self.assertEqual(meta.energy_now(data["profile"], int(self.clock[0])), 55)
        self.clock[0] += 30
        status, data = self.call("/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": False, "duration_sec": 30, "kills": 10}, token)
        self.assertEqual(status, 200, data)
        self.assertEqual(data["result"]["energy_refund"], 4)
        self.assertEqual(data["profile"]["stage_best"]["21"], data["result"]["percent"])
        # 免費關不花體力
        status, data = self.call("/api/v1/battles/start", {"stage": 1, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual(meta.energy_now(data["profile"], int(self.clock[0])), 59)

    def test_energy_runs_out(self):
        token = self.login("dev-meta-empty")
        self.progress(token, 30)
        for _ in range(12):
            status, data = self.call("/api/v1/battles/start", {"stage": 25, "difficulty": "normal", "weapon": "cannon"}, token)
            self.assertEqual(status, 200)
        status, data = self.call("/api/v1/battles/start", {"stage": 25, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual(status, 409)
        self.assertEqual(data["error"], "not_enough_energy")
        self.clock[0] += 300 * 5
        status, data = self.call("/api/v1/battles/start", {"stage": 25, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual(status, 200)

    def test_meta_actions(self):
        token = self.login("dev-meta-actions")
        self.progress(token, 40)
        status, data = self.call("/api/v1/meta", {"action": "upgrade_stat", "args": {"stat": "crit"}}, token)
        self.assertEqual(status, 409)  # 沒有金幣
        self.assertEqual(data["error"], "not_enough_gold")
        status, data = self.call("/api/v1/meta", {"action": "nope"}, token)
        self.assertEqual(status, 400)
        status, data = self.call("/api/v1/meta", {"action": "stage_chest", "args": {"stage": 10, "milestone": 100}}, token)
        self.assertEqual(status, 409)  # test/progress 不會記錄進度寶箱
        status, data = self.call("/api/v1/meta", {"action": "hatch", "args": {"item": "egg_common"}}, token)
        self.assertEqual(data["error"], "no_item")

    def test_dungeon_flow(self):
        token = self.login("dev-meta-dungeon")
        self.progress(token, 25)
        for k in range(2):
            status, data = self.call("/api/v1/battles/start", {"mode": "dungeon", "dungeon": "gold", "weapon": "cannon"}, token)
            self.assertEqual(status, 200, data)
            self.clock[0] += 120
            status, data = self.call("/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": True, "duration_sec": 120, "kills": 60}, token)
            self.assertEqual(status, 200, data)
            self.assertEqual(data["result"]["percent"], 100)
            self.assertGreater(data["result"]["gold"], 0)
        status, data = self.call("/api/v1/battles/start", {"mode": "dungeon", "dungeon": "gold", "weapon": "cannon"}, token)
        self.assertEqual(data["error"], "no_attempts")
        # 太快回報：進度打折
        status, data = self.call("/api/v1/battles/start", {"mode": "dungeon", "dungeon": "gear", "weapon": "cannon"}, token)
        self.assertEqual(status, 200, data)
        self.clock[0] += 1
        status, data = self.call("/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": True, "duration_sec": 1, "kills": 60}, token)
        self.assertLess(data["result"]["percent"], 50)
        self.assertEqual(data["result"]["gear"], [])

    def test_hall_flow(self):
        token = self.login("dev-meta-hall")
        self.progress(token, 30)
        status, data = self.call("/api/v1/battles/start", {"mode": "hall", "tier": "t2", "weapon": "cannon"}, token)
        self.assertEqual(status, 200, data)
        self.clock[0] += 200
        status, data = self.call("/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": False, "duration_sec": 200, "kills": 45}, token)
        self.assertEqual(data["result"]["best"], 50)
        status, data = self.call("/api/v1/meta", {"action": "hall_claim", "args": {"tier": "t2", "milestone": 40}}, token)
        self.assertEqual(status, 200, data)
        self.assertEqual(data["profile"]["tickets"], meta.hall_reward("t2", 40)["tickets"])
        status, data = self.call("/api/v1/meta", {"action": "hall_claim", "args": {"tier": "t2", "milestone": 60}}, token)
        self.assertEqual(data["error"], "not_done")


if __name__ == "__main__":
    unittest.main()
