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

    # --- 戰鬥：開戰憑證、獎勵、防作弊 -------------------------------------------

    def play(self, token, stage, cleared=True, difficulty="normal", weapon="cannon", seconds=None):
        """開戰 → 把伺服器時鐘往前撥 → 回報。seconds 沒給就用合理的時間。"""
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": stage, "difficulty": difficulty, "weapon": weapon}, token)
        if status != 200:
            return status, data
        secs = seconds if seconds is not None else balance.min_clear_seconds(stage, difficulty) + 30
        self.clock[0] += secs
        return self.call("POST", "/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": cleared, "duration_sec": secs}, token)

    def setUp(self):
        self.clock = [1_000_000.0]
        self.httpd.clock = lambda: self.clock[0]

    def test_battle_rewards_and_progress(self):
        token, _ = self.login("device-battle-01")
        # 還沒過第 1 關，不能開打第 2 關
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": 2, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual((status, data["error"]), (409, "stage_locked"))
        # 困難要先過普通
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": 1, "difficulty": "hard", "weapon": "cannon"}, token)
        self.assertEqual(status, 409)
        # 沒有的武器不能帶
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": 1, "difficulty": "normal", "weapon": "railgun"}, token)
        self.assertEqual((status, data["error"]), (409, "weapon_locked"))
        # 太快過關不算（伺服器自己計時）
        status, data = self.play(token, 1, seconds=2)
        self.assertEqual((status, data["error"]), (422, "too_fast"))
        # 首通：金幣 + 指定武器碎片
        status, data = self.play(token, 1)
        self.assertEqual(status, 200)
        r = data["result"]
        expect = balance.stage_rewards(1, "normal", True, True, "cannon")
        self.assertTrue(r["first_clear"])
        self.assertEqual(r["gold"], expect["gold"])
        self.assertEqual(r["shards"], expect["shards"])
        self.assertEqual(data["profile"]["progress"]["normal"], 1)
        # 重打：部分金幣 + 這場用的武器 1 個碎片
        status, data = self.play(token, 1)
        self.assertEqual(data["result"], dict(balance.stage_rewards(1, "normal", True, False, "cannon"), reward=data["result"]["reward"],
                                              first_clear=False, new_weapons=[], pet_gold=0, energy_refund=0, percent=100))
        # 失敗拿安慰獎，不影響進度
        status, data = self.play(token, 2, cleared=False)
        self.assertEqual(data["result"]["gold"], balance.stage_rewards(2, "normal", False, False, "cannon")["gold"])
        self.assertEqual(data["profile"]["progress"]["normal"], 1)
        self.assertEqual(data["profile"]["stats"]["battles"], 3)
        # 困難第 1 關現在可以打，獎勵是困難的倍率
        status, data = self.play(token, 1, difficulty="hard")
        self.assertEqual(status, 200)
        self.assertEqual(data["result"]["gold"], balance.stage_rewards(1, "hard", True, True, "cannon")["gold"])
        self.assertEqual(data["profile"]["progress"]["hard"], 1)

    def test_battle_token_single_use(self):
        token, _ = self.login("device-token-01")
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": 1, "difficulty": "normal", "weapon": "cannon"}, token)
        bid = data["battle_id"]
        self.clock[0] += 300
        body = {"battle_id": bid, "cleared": True, "duration_sec": 280}
        self.assertEqual(self.call("POST", "/api/v1/battles/result", body, token)[0], 200)
        status, data = self.call("POST", "/api/v1/battles/result", body, token)
        self.assertEqual((status, data["error"]), (409, "bad_battle"))
        # 別人的憑證不能用
        other, _ = self.login("device-token-02")
        status, data = self.call("POST", "/api/v1/battles/start", {"stage": 1, "difficulty": "normal", "weapon": "cannon"}, token)
        status, data = self.call("POST", "/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": True, "duration_sec": 300}, other)
        self.assertEqual(status, 409)

    def test_power_check(self):
        # 用資料庫直接把進度改到第 120 關、砲台卻只有 1 級：過第 121 關不被承認
        token, profile = self.login("device-power-01")
        pid = profile["player_id"]
        self.httpd.RequestHandlerClass.store.update_profile(pid, lambda p: p["progress"].update(normal=120))
        status, data = self.play(token, 121)
        self.assertEqual((status, data["error"]), (422, "implausible"))
        # 失敗回報不受影響
        status, data = self.play(token, 121, cleared=False)
        self.assertEqual(status, 200)

    def test_weapon_shards_unlock_and_upgrade(self):
        token, profile = self.login("device-weapon-02")
        store = self.httpd.RequestHandlerClass.store
        # 雙槍還沒集滿碎片（新手只有三把綠色初始武器）
        status, data = self.call("POST", "/api/v1/weapon/select", {"weapon": "twin"}, token)
        self.assertEqual(status, 409)
        status, data = self.call("POST", "/api/v1/weapon/select", {"weapon": "laser9000"}, token)
        self.assertEqual(status, 400)
        # 一路過到第 10 關：第 1～4 關送雙槍碎片，集滿就得到
        got = []
        for s in range(1, 11):
            status, data = self.play(token, s)
            self.assertEqual(status, 200, data)
            got += data["result"]["new_weapons"]
        self.assertIn("twin", got)
        self.assertGreaterEqual(data["profile"]["weapons"]["twin"]["level"], 1)
        self.assertEqual(self.call("POST", "/api/v1/weapon/select", {"weapon": "twin"}, token)[0], 200)
        # 升級機砲：碎片夠就扣碎片
        p = store.get_profile(profile["player_id"])
        need = balance.weapon_upgrade_shards("cannon", p["weapons"]["cannon"]["level"])
        store.update_profile(profile["player_id"], lambda q: q["weapons"]["cannon"].update(shards=need))
        status, data = self.call("POST", "/api/v1/weapons/upgrade", {"weapon": "cannon"}, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["profile"]["weapons"]["cannon"]["shards"], 0)
        # 碎片不夠：不用金幣就失敗；用金幣補就成功並扣金幣
        status, data = self.call("POST", "/api/v1/weapons/upgrade", {"weapon": "cannon"}, token)
        self.assertEqual((status, data["error"]), (409, "not_enough_shards"))
        before = store.get_profile(profile["player_id"])
        lv = before["weapons"]["cannon"]["level"]
        cost = balance.weapon_upgrade_shards("cannon", lv) * balance.gold_per_missing_shard(before["progress"]["normal"])
        store.update_profile(profile["player_id"], lambda q: q.update(gold=cost))
        status, data = self.call("POST", "/api/v1/weapons/upgrade", {"weapon": "cannon", "use_gold": True}, token)
        self.assertEqual(status, 200, data)
        self.assertEqual(data["profile"]["weapons"]["cannon"]["level"], lv + 1)
        self.assertEqual(data["profile"]["gold"], 0)

    def test_daily_challenge(self):
        token, profile = self.login("device-challenge-01")
        pid = profile["player_id"]
        store = self.httpd.RequestHandlerClass.store
        start = {"mode": "challenge", "weapon": "cannon"}
        status, data = self.call("POST", "/api/v1/battles/start", start, token)
        self.assertEqual((status, data["error"]), (409, "challenge_locked"))
        store.update_profile(pid, lambda q: (q["progress"].update(normal=37), q.update(turret_level=balance.expected_turret_level(37))))
        day = app.day_of(self.clock[0])
        info = balance.challenge_info(day, 37)
        status, data = self.call("POST", "/api/v1/battles/start", start, token)
        self.assertEqual(status, 200, data)
        # 關卡、路線、機制都由伺服器決定，不看遊戲端傳什麼
        self.assertEqual(data["challenge"], info)
        # 太快不算
        self.clock[0] += 0.5
        status, bad = self.call("POST", "/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": True, "duration_sec": 0.5}, token)
        self.assertEqual((status, bad["error"]), (422, "too_fast"))
        # 正常過關：拿寶石、金幣、碎片，關卡進度不變
        before = store.get_profile(pid)
        status, data = self.call("POST", "/api/v1/battles/start", start, token)
        secs = balance.challenge_min_seconds(info) + 30
        self.clock[0] += secs
        status, data = self.call("POST", "/api/v1/battles/result", {"battle_id": data["battle_id"], "cleared": True, "duration_sec": secs}, token)
        self.assertEqual(status, 200, data)
        r = data["result"]
        self.assertTrue(r["challenge"] and r["first_clear"])
        self.assertEqual(data["profile"]["gems"] - before["gems"], info["rewards"]["gems"])
        self.assertEqual(data["profile"]["gold"] - before["gold"], info["rewards"]["gold"])
        self.assertEqual(data["profile"]["progress"]["normal"], 37)
        self.assertEqual(data["profile"]["challenge"], {"day": day, "cleared": True})
        # 同一天不能再打
        status, data = self.call("POST", "/api/v1/battles/start", start, token)
        self.assertEqual((status, data["error"]), (409, "challenge_done"))
        # 隔天（UTC）換新挑戰，又可以打
        self.clock[0] += 86400
        status, data = self.call("POST", "/api/v1/battles/start", start, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["challenge"]["day"], app.day_of(self.clock[0]))

    def test_upgrade_needs_gold(self):
        token, _ = self.login("device-upgrade-01")
        status, data = self.call("POST", "/api/v1/turret/upgrade", {}, token)
        self.assertEqual((status, data["error"]), (409, "not_enough_gold"))
        self.play(token, 1)
        status, data = self.call("POST", "/api/v1/turret/upgrade", {}, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["profile"]["turret_level"], 2)
        self.assertEqual(data["profile"]["gold"], balance.first_clear_gold(1) - balance.upgrade_cost(1))

    def test_shop_and_chests(self):
        token, profile = self.login("device-shop-01")
        store = self.httpd.RequestHandlerClass.store
        status, data = self.call("GET", "/api/v1/shop", token=token)
        self.assertEqual(status, 200)
        offers = {o["slot"]: o for o in data["offers"]}
        expect = balance.shop_offers(profile["player_id"], app.today(), 0, ["cannon", "scatter", "knives"])
        self.assertEqual([{k: v for k, v in o.items() if k != "bought"} for o in data["offers"]], expect)
        # 沒錢買不了
        status, d = self.call("POST", "/api/v1/shop/buy", {"slot": "s1"}, token)
        self.assertEqual(status, 409)
        store.update_profile(profile["player_id"], lambda q: q.update(gold=10**6, gems=1000))
        # 金幣買碎片；買到上限就賣完
        for _ in range(offers["s1"]["limit"]):
            self.assertEqual(self.call("POST", "/api/v1/shop/buy", {"slot": "s1"}, token)[0], 200)
        status, d = self.call("POST", "/api/v1/shop/buy", {"slot": "s1"}, token)
        self.assertEqual((status, d["error"]), (409, "sold_out"))
        # 寶石買史詩寶箱，開出碎片（必含下一把新武器）
        status, d = self.call("POST", "/api/v1/shop/buy", {"slot": "c3"}, token)
        self.assertEqual(status, 200)
        self.assertEqual(d["profile"]["gems"], 1000 - offers["c3"]["price"])
        self.assertEqual(d["profile"]["items"], {"chest_epic": 1})
        status, d = self.call("POST", "/api/v1/items/open", {"item": "chest_epic"}, token)
        self.assertEqual(status, 200)
        self.assertIn(balance.upcoming_weapon(["cannon", "scatter", "knives"]), d["opened"]["shards"])
        self.assertEqual(d["profile"]["items"], {})
        status, d = self.call("POST", "/api/v1/items/open", {"item": "chest_epic"}, token)
        self.assertEqual((status, d["error"]), (409, "no_item"))
        # 寶石換金幣
        status, d = self.call("POST", "/api/v1/shop/buy", {"slot": "gp"}, token)
        self.assertEqual(d["bought"]["gold"], offers["gp"]["gold"])

    def test_profile_edit_has_no_progress_merge(self):
        token, profile = self.login("device-merge-01")
        cheat = dict(profile, progress={"normal": 150, "hard": 0, "hell": 0}, gold=10**9, turret_level=300, nickname="新名字")
        status, data = self.call("PUT", "/api/v1/profile", {"profile": cheat}, token)
        self.assertEqual(status, 200)
        self.assertEqual(data["profile"]["progress"]["normal"], 0)
        self.assertEqual(data["profile"]["gold"], 0)
        self.assertEqual(data["profile"]["turret_level"], 1)
        self.assertEqual(data["profile"]["nickname"], "新名字")

    def test_v1_profile_upgrade(self):
        v1 = {"version": 1, "player_id": "p-old", "nickname": "老玩家", "gold": 50, "turret_level": 7,
              "highest_cleared": 25, "selected_weapon": "grenade", "stats": {"battles": 30, "clears": 25}, "revision": 9}
        p = app.upgrade_profile(v1)
        self.assertEqual(p["progress"]["normal"], 25)
        self.assertEqual(p["turret_level"], 7)
        self.assertGreaterEqual(p["weapons"]["scatter"]["level"], 1)
        self.assertGreaterEqual(p["weapons"]["grenade"]["level"], 1)
        self.assertEqual(p["weapons"]["beam"]["level"], 0)
        self.assertEqual(p["selected_weapon"], "grenade")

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
