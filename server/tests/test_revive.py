"""復活 API：價格由伺服器算、重送不重扣、次數上限、不能復活的模式、斷線退費、復活過的過關不會被當成異常。"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import balance  # noqa: E402
import meta  # noqa: E402
import test_meta_api  # noqa: E402

START, RESULT, REVIVE = "/api/v1/battles/start", "/api/v1/battles/result", "/api/v1/battles/revive"


class ReviveApiTest(test_meta_api.MetaApiTest):
    """借用同一套測試伺服器和小工具；原本的測試不重跑（見檔尾）。"""

    def player(self, device, stage=40, gold=100000, gems=100):
        token = self.login(device)
        status, data = self.call("/api/v1/test/progress", {"normal": stage, "gold": gold, "gems": gems}, token)
        self.assertEqual(status, 200, data)
        return token

    def start(self, token, **body):
        body.setdefault("weapon", "cannon")
        status, data = self.call(START, body, token)
        self.assertEqual(status, 200, data)
        return data["battle_id"]

    def wallet(self, token):
        p = self.call("/api/v1/profile", None, token, "GET")[1]["profile"]
        return p["gold"], p["gems"]

    def test_pay_twice_then_limit(self):
        t = self.player("dev-revive-pay")
        bid = self.start(t, stage=41, difficulty="normal")
        gold = meta.revive_price(41, "normal", 1)["price"]
        self.assertEqual(gold, 100)
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 2, "price": 10}, t)
        self.assertEqual((status, data["error"]), (409, "revive_limit"), "不能跳過第 1 次直接買第 2 次")
        for _ in range(3):  # 連點或網路重送：只扣一次
            status, data = self.call(REVIVE, {"battle_id": bid, "n": 1, "price": gold}, t)
            self.assertEqual(status, 200, data)
        self.assertEqual(self.wallet(t), (100000 - gold, 100))
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 2, "price": 10}, t)
        self.assertEqual((status, data["revive"]["wallet"], data["revive"]["price"]), (200, "gems", 10))
        self.assertEqual(self.wallet(t), (100000 - gold, 90))
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 3}, t)
        self.assertEqual((status, data["error"]), (409, "revive_limit"))
        # 打完：復活過的過關照樣承認，獎勵和沒復活一樣；結清後紀錄清掉
        self.clock[0] += 600
        status, data = self.call(RESULT, {"battle_id": bid, "cleared": True, "duration_sec": 200, "kills": 50, "revives": 2}, t)
        self.assertEqual(status, 200, data)
        self.assertTrue(data["result"]["first_clear"])
        self.assertEqual(data["result"]["gold"], balance.first_clear_gold(41))
        self.assertEqual(data["profile"]["progress"]["normal"], 41)
        self.assertNotIn("revive", data["profile"])
        self.assertEqual(data["profile"]["stats"]["revives"], 2)
        # 回報過的戰鬥不能再買復活
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 1}, t)
        self.assertEqual((status, data["error"]), (409, "bad_battle"))

    def test_price_mismatch_and_poor(self):
        t = self.player("dev-revive-poor", gold=99, gems=0)
        bid = self.start(t, stage=41, difficulty="normal")
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 1, "price": 5}, t)
        self.assertEqual((status, data["error"]), (409, "price_changed"))
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 1, "price": 100}, t)
        self.assertEqual((status, data["error"]), (409, "not_enough_gold"))
        self.assertEqual(self.wallet(t), (99, 0))
        # 錢不夠還是可以直接結算
        self.clock[0] += 60
        status, data = self.call(RESULT, {"battle_id": bid, "cleared": False, "duration_sec": 60, "kills": 5, "revives": 0}, t)
        self.assertEqual(status, 200, data)

    def test_other_players_battle(self):
        a, b = self.player("dev-revive-owner"), self.player("dev-revive-thief")
        bid = self.start(a, stage=41, difficulty="normal")
        self.assertEqual(self.call(REVIVE, {"battle_id": bid, "n": 1}, b)[0], 409)
        self.assertEqual(self.wallet(b), (100000, 100))

    def test_refund_when_battle_never_finished(self):
        t = self.player("dev-revive-drop")
        bid = self.start(t, stage=41, difficulty="normal")
        self.call(REVIVE, {"battle_id": bid, "n": 1}, t)
        # 重新整理網頁＝重新登入：退還，而且只退一次
        status, data = self.call("/api/v1/auth/guest", {"device_id": "dev-revive-drop", "nickname": ""})
        self.assertEqual(data["revive_refund"], {"gold": 100})
        self.assertEqual(data["profile"]["gold"], 100000)
        status, data = self.call("/api/v1/auth/guest", {"device_id": "dev-revive-drop", "nickname": ""})
        self.assertEqual(data["revive_refund"], {})
        self.assertEqual(data["profile"]["gold"], 100000)
        # 退過費的那一場其實還在別的分頁打、打完了：補扣，不能白復活
        self.clock[0] += 600
        status, data = self.call(RESULT, {"battle_id": bid, "cleared": True, "duration_sec": 200, "kills": 50, "revives": 1}, t)
        self.assertEqual(status, 200, data)
        self.assertEqual(data["profile"]["gold"], 100000 - 100 + data["result"]["gold"] + data["result"]["pet_gold"])

    def test_used_revive_is_not_refunded(self):
        t = self.player("dev-revive-used")
        bid = self.start(t, stage=41, difficulty="normal")
        self.call(REVIVE, {"battle_id": bid, "n": 1}, t)
        self.assertEqual(self.call(REVIVE, {"battle_id": bid, "done": 1}, t)[0], 200)
        self.call(REVIVE, {"battle_id": bid, "n": 2}, t)
        data = self.call("/api/v1/auth/guest", {"device_id": "dev-revive-used", "nickname": ""})[1]
        self.assertEqual(data["revive_refund"], {"gems": 10}, "第 1 次已經用掉，只退第 2 次")

    def test_paid_but_not_revived_is_returned(self):
        t = self.player("dev-revive-lost-reply")
        bid = self.start(t, stage=41, difficulty="normal")
        self.call(REVIVE, {"battle_id": bid, "n": 1}, t)  # 伺服器扣了，但遊戲沒收到回應，玩家放棄
        self.clock[0] += 60
        data = self.call(RESULT, {"battle_id": bid, "cleared": False, "duration_sec": 60, "kills": 5, "revives": 0}, t)[1]
        self.assertEqual(data["profile"]["gold"], 100000 + data["result"]["gold"])
        self.assertNotIn("revives", data["profile"]["stats"])

    def test_modes(self):
        t = self.player("dev-revive-modes")
        bid = self.start(t, mode="hall", tier="t1")
        status, data = self.call(REVIVE, {"battle_id": bid, "n": 1}, t)
        self.assertEqual((status, data["error"]), (409, "revive_limit"), "挑戰大廳不能復活")
        for body in ({"mode": "dungeon", "dungeon": "gold"}, {"mode": "challenge"}):
            bid = self.start(t, **body)
            status, data = self.call(REVIVE, {"battle_id": bid, "n": 1}, t)
            self.assertEqual(status, 200, data)
            self.assertEqual(data["revive"]["wallet"], "gold")
        # 討伐的憑證不在一般戰鬥的表裡，拿去買復活會被擋
        self.assertEqual(self.call(REVIVE, {"battle_id": "r-anything", "n": 1}, t)[0], 409)


for _name in [n for n in dir(test_meta_api.MetaApiTest) if n.startswith("test_")]:
    setattr(ReviveApiTest, _name, None)
del _name


if __name__ == "__main__":
    unittest.main()
