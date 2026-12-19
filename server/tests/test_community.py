"""每日任務 API、信箱、排行榜、刪除帳號的伺服器測試。"""
import json
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402
import community  # noqa: E402
import progression  # noqa: E402


class CommunityApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = app.make_server("127.0.0.1", 0, ":memory:")
        cls.httpd.trust_client_time = True
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()
        cls.n = 0

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()

    def setUp(self):
        self.store = self.httpd.RequestHandlerClass.store
        self.comm = self.httpd.RequestHandlerClass.community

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

    def player(self, name, progress=0):
        CommunityApiTest.n += 1
        status, data = self.call("POST", "/api/v1/auth/guest", {"device_id": f"dev-{name}-{self.n:08d}", "nickname": name})
        self.assertEqual(status, 200)
        pid = data["profile"]["player_id"]
        if progress:
            self.store.update_profile(pid, lambda p: (p["progress"].update(normal=progress),
                                                      p.update(turret_level=balance.expected_turret_level(progress))))
        return data["token"], pid

    def battle(self, token, stage, cleared=True, kills=0):
        s, d = self.call("POST", "/api/v1/battles/start", {"stage": stage, "difficulty": "normal", "weapon": "cannon"}, token)
        self.assertEqual(s, 200, d)
        secs = balance.min_clear_seconds(stage, "normal") + 1
        s, d = self.call("POST", "/api/v1/battles/result", {"battle_id": d["battle_id"], "cleared": cleared, "duration_sec": secs, "kills": kills}, token)
        self.assertEqual(s, 200, d)
        return d

    # --- 每日任務 ---------------------------------------------------------------

    def test_missions_flow(self):
        t, _ = self.player("任務")
        s, d = self.call("GET", "/api/v1/missions", token=t)
        self.assertEqual(s, 200)
        self.assertFalse(d["missions"]["login"]["claimed_today"])
        s, d = self.call("POST", "/api/v1/missions/claim", {"kind": "login"}, t)
        self.assertEqual(s, 200, d)
        self.assertEqual(d["claimed"]["reward"]["gold"], progression.resolve_reward(d["profile"], progression.config()["login"][0])["gold"])
        self.assertEqual(self.call("POST", "/api/v1/missions/claim", {"kind": "login"}, t)[1]["error"], "already_claimed")
        self.assertEqual(self.call("POST", "/api/v1/missions/claim", {"kind": "daily", "id": "d_battle"}, t)[1]["error"], "not_done")
        for st in (1, 2, 3):
            out = self.battle(t, st, kills=9999)
        cap = progression.kills_cap(1) + progression.kills_cap(2) + progression.kills_cap(3)
        self.assertEqual(out["profile"]["stats"]["kills"], cap)  # 灌水的擊殺數只承認上限
        self.assertEqual(out["profile"]["stats"]["battles"], 3)
        gems = out["profile"]["gems"]
        s, d = self.call("POST", "/api/v1/missions/claim", {"kind": "daily", "id": "d_clear"}, t)
        self.assertEqual(s, 200, d)
        self.assertEqual(d["profile"]["gems"], gems + 2)
        # 線上才有的任務（團隊討伐）出現在伺服器的清單裡，但第 10 關以前還沒開放
        ids = [m["id"] for m in d["missions"]["daily"]]
        self.assertNotIn("d_raid", ids)
        self.assertEqual(self.call("POST", "/api/v1/missions/claim", {"kind": "daily", "id": "d_raid"}, t)[1]["error"], "bad_mission")
        self.assertEqual(self.call("POST", "/api/v1/missions/claim", {"kind": "nope"}, t)[0], 400)
        s, d = self.call("POST", "/api/v1/missions/claim", {"kind": "achievement", "id": "a_stage"}, t)
        self.assertEqual(d["error"], "not_done")

    # --- 信箱 -----------------------------------------------------------------

    def test_mailbox(self):
        t, pid = self.player("收信")
        s, box = self.call("GET", "/api/v1/mail", token=t)
        self.assertEqual(s, 200)
        self.assertEqual([m["kind"] for m in box["mails"]], ["welcome"])  # 新玩家有一封歡迎信
        self.assertEqual(box["unread"], 1)
        self.comm.send("*", "notice", title="維修補償", body="感謝耐心等候", rewards={"gems": 50, "gold": -5, "items": {"bogus": 3, "chest_rare": 1}})
        self.comm.send(pid, "notice", title="只有字", body="沒有獎勵")
        s, box = self.call("GET", "/api/v1/mail", token=t)
        self.assertEqual(len(box["mails"]), 3)
        comp = next(m for m in box["mails"] if m["title"] == "維修補償")
        self.assertEqual(comp["rewards"], {"gold": 0, "gems": 50, "items": {"chest_rare": 1}})  # 不合法的獎勵被清掉
        text = next(m for m in box["mails"] if m["title"] == "只有字")
        self.assertEqual(self.call("POST", "/api/v1/mail/delete", {"id": comp["id"]}, t)[1]["error"], "claim_first")
        s, d = self.call("POST", "/api/v1/mail/read", {"id": text["id"]}, t)
        self.assertEqual(s, 200)
        s, d = self.call("POST", "/api/v1/mail/claim", {}, t)  # 全部領
        self.assertEqual(s, 200, d)
        self.assertEqual(d["claimed"]["reward"]["gems"], 80)
        self.assertEqual(d["profile"]["gems"], 80)
        self.assertEqual(d["profile"]["items"], {"chest_common": 1, "chest_rare": 1})
        self.assertEqual(d["unread"], 0)
        self.assertEqual(self.call("POST", "/api/v1/mail/claim", {}, t)[1]["error"], "nothing_to_claim")
        self.assertEqual(self.call("POST", "/api/v1/mail/claim", {"ids": [comp["id"]]}, t)[1]["error"], "already_claimed")
        self.assertEqual(self.call("POST", "/api/v1/mail/delete", {"id": comp["id"]}, t)[0], 200)
        s, box = self.call("GET", "/api/v1/mail", token=t)
        self.assertEqual(len(box["mails"]), 2)
        # 別人看得到全服信，但自己的狀態分開記
        t2, _ = self.player("別人")
        s, box2 = self.call("GET", "/api/v1/mail", token=t2)
        self.assertTrue(any(m["title"] == "維修補償" and not m["claimed"] for m in box2["mails"]))
        self.assertFalse(any(m["title"] == "只有字" for m in box2["mails"]))
        self.assertEqual(self.call("POST", "/api/v1/mail/read", {"id": text["id"]}, t2)[1]["error"], "no_mail")
        # 過期的信看不到
        self.comm.send(pid, "notice", title="舊信", now=time.time() - 40 * 86400)
        s, box = self.call("GET", "/api/v1/mail", token=t)
        self.assertFalse(any(m["title"] == "舊信" for m in box["mails"]))

    # --- 排行榜 ---------------------------------------------------------------

    def test_ranking(self):
        ta, a = self.player("排一", 30)
        tb, b = self.player("排二", 30)
        tc, c = self.player("排三", 55)
        s, r = self.call("GET", "/api/v1/ranking?board=normal&scope=global", token=tb)
        self.assertEqual(s, 200, r)
        mine = {x["player_id"]: x["rank"] for x in r["top"]}
        self.assertLess(mine[c], mine[a])
        self.assertLess(mine[a], mine[b])  # 同一關先到的排前面
        self.assertEqual(r["me"]["rank"], mine[b])
        self.assertEqual(r["me"]["value"], 30)
        # 好友榜只有自己和好友
        code_c = self.call("GET", "/api/v1/social", token=tc)[1]["me"]["code"]
        self.call("POST", "/api/v1/friends/add", {"code": code_c}, tb)
        self.call("POST", "/api/v1/friends/accept", {"player_id": b}, tc)
        s, r = self.call("GET", "/api/v1/ranking?board=normal&scope=friends", token=tb)
        self.assertEqual([x["player_id"] for x in r["top"]], [c, b])
        self.assertEqual(r["me"]["rank"], 2)
        # 困難沒有進度時不上榜
        s, r = self.call("GET", "/api/v1/ranking?board=hard", token=tb)
        self.assertIsNone(r["me"])
        # 公會榜：用打倒討伐的次數
        self.call("POST", "/api/v1/guilds/create", {"name": "測試公會"}, ta)
        s, r = self.call("GET", "/api/v1/ranking?board=guild", token=ta)
        self.assertEqual(r["me"]["nickname"], "測試公會")
        self.assertEqual(self.call("GET", "/api/v1/ranking?board=bad", token=ta)[1]["error"], "bad_board")
        self.assertEqual(self.call("GET", "/api/v1/ranking?board=normal&scope=x", token=ta)[1]["error"], "bad_scope")
        # 改暱稱後榜上的名字跟著改
        self.call("PUT", "/api/v1/profile", {"profile": {"nickname": "新名字"}}, tb)
        s, r = self.call("GET", "/api/v1/ranking?board=normal&scope=friends", token=tb)
        self.assertEqual(r["me"]["nickname"], "新名字")

    # --- 刪除帳號 -------------------------------------------------------------

    def test_delete_account(self):
        ta, a = self.player("要刪", 20)
        tb, b = self.player("留下", 20)
        self.call("POST", "/api/v1/guilds/create", {"name": "要刪的公會"}, ta)
        code_a = self.call("GET", "/api/v1/social", token=ta)[1]["me"]["code"]
        self.call("POST", "/api/v1/friends/add", {"code": code_a}, tb)
        self.call("POST", "/api/v1/friends/accept", {"player_id": b}, ta)
        gcode = self.call("GET", "/api/v1/social", token=ta)[1]["guild"]["code"]
        self.call("POST", "/api/v1/guilds/join", {"code": gcode}, tb)
        self.call("GET", "/api/v1/mail", token=ta)
        self.assertEqual(self.call("POST", "/api/v1/account/delete", {}, ta)[1]["error"], "confirm_needed")
        s, d = self.call("POST", "/api/v1/account/delete", {"confirm": "DELETE"}, ta)
        self.assertEqual(s, 200, d)
        self.assertEqual(self.call("GET", "/api/v1/profile", token=ta)[0], 401)  # 登入失效
        soc = self.call("GET", "/api/v1/social", token=tb)[1]
        self.assertEqual(soc["friends"], [])
        self.assertEqual(soc["guild"]["leader"], b)  # 會長交給留下的人
        db = self.store._db
        for table, col in (("players", "id"), ("tokens", "player_id"), ("ranks", "player_id"), ("mail", "player_id"),
                           ("guild_members", "player_id"), ("codes", "player_id")):
            self.assertIsNone(db.execute(f"SELECT 1 FROM {table} WHERE {col} = ?", (a,)).fetchone(), table)
        # 同一支手機可以重新開始
        s, data = self.call("POST", "/api/v1/auth/guest", {"device_id": f"dev-要刪-{self.n - 1:08d}", "nickname": "重來"})
        self.assertEqual(s, 200)
        self.assertNotEqual(data["profile"]["player_id"], a)
        self.assertEqual(data["profile"]["progress"]["normal"], 0)


class CleanRewardsTest(unittest.TestCase):
    def test_limits(self):
        r = community.clean_rewards({"gold": 10**12, "gems": 10**9, "items": {"chest_epic": 999}})
        self.assertEqual(r, {"gold": community.MAX_MAIL_GOLD, "gems": community.MAX_MAIL_GEMS, "items": {}})


if __name__ == "__main__":
    unittest.main()
