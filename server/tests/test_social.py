"""好友、公會、隊伍、團隊討伐、Google 登入的伺服器測試。"""
import base64
import hashlib
import json
import random
import sys
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402
import google_auth  # noqa: E402


# --- 測試用的 RSA 金鑰與 JWT（只在測試裡簽，正式環境由 Google 簽）---------------------

def _is_prime(n: int, rng: random.Random) -> bool:
    if n < 2:
        return False
    for p in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29):
        if n % p == 0:
            return n == p
    d, r = n - 1, 0
    while d % 2 == 0:
        d //= 2
        r += 1
    for _ in range(24):
        x = pow(rng.randrange(2, n - 1), d, n)
        if x in (1, n - 1):
            continue
        for _ in range(r - 1):
            x = pow(x, 2, n)
            if x == n - 1:
                break
        else:
            return False
    return True


def make_rsa(seed: int, bits: int = 1024):
    rng = random.Random(seed)
    e = 65537
    while True:
        p = rng.getrandbits(bits // 2) | (1 << (bits // 2 - 1)) | 1
        q = rng.getrandbits(bits // 2) | (1 << (bits // 2 - 1)) | 1
        if _is_prime(p, rng) and _is_prime(q, rng) and p != q:
            phi = (p - 1) * (q - 1)
            if phi % e:
                return p * q, e, pow(e, -1, phi)


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def sign_jwt(claims: dict, n: int, d: int, kid: str) -> str:
    head = b64(json.dumps({"alg": "RS256", "kid": kid, "typ": "JWT"}).encode())
    body = b64(json.dumps(claims).encode())
    k = (n.bit_length() + 7) // 8
    digest = google_auth.SHA256_PREFIX + hashlib.sha256((head + "." + body).encode()).digest()
    em = b"\x00\x01" + b"\xff" * (k - len(digest) - 3) + b"\x00" + digest
    sig = pow(int.from_bytes(em, "big"), d, n).to_bytes(k, "big")
    return head + "." + body + "." + b64(sig)


N, E, D = make_rsa(42)
JWKS = {"keys": [{"kty": "RSA", "kid": "test-key", "n": b64(N.to_bytes((N.bit_length() + 7) // 8, "big")), "e": b64(E.to_bytes(3, "big"))}]}
CLIENT_ID = "test-client.apps.googleusercontent.com"


class SocialApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd = app.make_server("127.0.0.1", 0, ":memory:")
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        cls.httpd.google_client_ids = [CLIENT_ID]
        cls.httpd.google_jwks = google_auth.JwksCache(fetch=lambda: (JWKS, 3600.0))
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()

    def setUp(self):
        self.clock = [2_000_000.0]
        self.httpd.clock = lambda: self.clock[0]
        self.store = self.httpd.RequestHandlerClass.store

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

    def player(self, name, progress=40):
        status, data = self.call("POST", "/api/v1/auth/guest", {"device_id": "dev-" + name + "-000000", "nickname": name})
        self.assertEqual(status, 200)
        pid = data["profile"]["player_id"]
        self.store.update_profile(pid, lambda p: (p["progress"].update(normal=progress),
                                                  p.update(turret_level=balance.expected_turret_level(progress))))
        return data["token"], pid

    def social(self, token):
        status, data = self.call("GET", "/api/v1/social", token=token)
        self.assertEqual(status, 200, data)
        return data

    # --- 好友 -----------------------------------------------------------------

    def test_friends(self):
        ta, a = self.player("阿明")
        tb, b = self.player("小華")
        code_b = self.social(tb)["me"]["code"]
        self.assertEqual(len(code_b), 8)
        self.assertEqual(self.call("POST", "/api/v1/friends/add", {"code": "NOPE1234"}, ta)[1]["error"], "no_player")
        self.assertEqual(self.call("POST", "/api/v1/friends/add", {"code": self.social(ta)["me"]["code"]}, ta)[1]["error"], "self_friend")
        self.assertEqual(self.call("POST", "/api/v1/friends/add", {"code": code_b}, ta)[0], 200)
        self.assertEqual([x["player_id"] for x in self.social(tb)["requests_in"]], [a])
        self.assertEqual(self.social(ta)["friends"], [])
        self.assertEqual(self.call("POST", "/api/v1/friends/accept", {"player_id": a}, tb)[0], 200)
        self.assertEqual([x["nickname"] for x in self.social(ta)["friends"]], ["小華"])
        self.assertEqual([x["nickname"] for x in self.social(tb)["friends"]], ["阿明"])
        self.call("POST", "/api/v1/friends/remove", {"player_id": b}, ta)
        self.assertEqual(self.social(tb)["friends"], [])

    # --- 公會與隊伍 -------------------------------------------------------------

    def test_guild_and_party(self):
        ta, a = self.player("會長")
        tb, b = self.player("成員")
        tc, c = self.player("路人")
        self.assertEqual(self.call("POST", "/api/v1/guilds/create", {"name": "x"}, ta)[1]["error"], "bad_guild_name")
        self.assertEqual(self.call("POST", "/api/v1/guilds/create", {"name": "地球守備隊"}, ta)[0], 200)
        g = self.social(ta)["guild"]
        self.assertEqual((g["name"], g["leader"]), ("地球守備隊", a))
        self.assertEqual(self.call("POST", "/api/v1/guilds/join", {"code": g["code"]}, tb)[0], 200)
        self.assertEqual(len(self.social(tb)["guild"]["members"]), 2)
        # 會長離開，會長交給下一個人
        self.call("POST", "/api/v1/guilds/leave", {}, ta)
        self.assertEqual(self.social(tb)["guild"]["leader"], b)
        self.assertIsNone(self.social(ta)["guild"])
        # 隊伍：只能邀請好友或公會成員
        self.assertEqual(self.call("POST", "/api/v1/parties/create", {}, tb)[0], 200)
        self.assertEqual(self.call("POST", "/api/v1/parties/invite", {"player_id": c}, tb)[1]["error"], "not_friend")
        self.call("POST", "/api/v1/guilds/join", {"code": g["code"]}, tc)
        self.assertEqual(self.call("POST", "/api/v1/parties/invite", {"player_id": c}, tb)[0], 200)
        inv = self.social(tc)["party_invites"]
        self.assertEqual(len(inv), 1)
        self.assertEqual(self.call("POST", "/api/v1/parties/accept", {"party_id": inv[0]["party_id"]}, tc)[0], 200)
        party = self.social(tb)["party"]
        self.assertEqual(len(party["members"]), 2)
        # 用隊伍碼加入；滿 4 人後不能再加
        for i in range(2):
            t, _ = self.player("隊員%d" % i)
            self.assertEqual(self.call("POST", "/api/v1/parties/join", {"code": party["code"]}, t)[0], 200)
        t, _ = self.player("第五人")
        self.assertEqual(self.call("POST", "/api/v1/parties/join", {"code": party["code"]}, t)[1]["error"], "party_full")

    # --- 團隊討伐 ---------------------------------------------------------------

    def _party(self, names, progress=40):
        players = [self.player(n, progress) for n in names]
        self.call("POST", "/api/v1/parties/create", {}, players[0][0])
        code = self.social(players[0][0])["party"]["code"]
        for t, _ in players[1:]:
            self.call("POST", "/api/v1/parties/join", {"code": code}, t)
        return players

    def attempt(self, token, rid, damage, seconds=90.0, use_gems=False):
        status, data = self.call("POST", "/api/v1/raids/battle", {"raid_id": rid, "weapon": "cannon", "use_gems": use_gems}, token)
        if status != 200:
            return status, data
        self.clock[0] += seconds
        return self.call("POST", "/api/v1/raids/result", {"battle_id": data["battle_id"], "damage": damage, "duration_sec": seconds}, token)

    def test_raid_flow(self):
        (ta, a), (tb, b) = self._party(["隊長", "隊友"])
        solo_t, _ = self.player("獨行")
        self.call("POST", "/api/v1/parties/create", {}, solo_t)
        self.assertEqual(self.call("POST", "/api/v1/raids/start", {"group": "party"}, solo_t)[1]["error"], "need_members")
        self.assertEqual(self.call("POST", "/api/v1/raids/start", {"group": "party"}, ta)[0], 200)
        self.assertEqual(self.call("POST", "/api/v1/raids/start", {"group": "party"}, tb)[1]["error"], "raid_active")
        raid = self.social(ta)["raids"][0]
        rid = raid["raid_id"]
        self.assertEqual(raid["hp_max"], balance.raid_hp(40, 2))
        self.assertEqual(raid["state"], "active")
        # 開戰給的內容 = 伺服器用同一套公式算的
        status, start = self.call("POST", "/api/v1/raids/battle", {"raid_id": rid, "weapon": "cannon"}, ta)
        self.assertEqual(start["raid"], balance.raid_info(rid, 40, 1))
        # 灌水的傷害只承認上限
        self.clock[0] += 90
        status, res = self.call("POST", "/api/v1/raids/result", {"battle_id": start["battle_id"], "damage": 10 ** 12, "duration_sec": 90}, ta)
        self.assertEqual(status, 200, res)
        power = balance.power_level(balance.expected_turret_level(40), 1)
        cap = balance.raid_damage_cap(40, power, 90)
        self.assertEqual(res["accepted"], cap)
        # 同一張憑證不能回報兩次
        self.assertEqual(self.call("POST", "/api/v1/raids/result", {"battle_id": start["battle_id"], "damage": 1, "duration_sec": 90}, ta)[1]["error"], "bad_battle")
        # 正常傷害照算
        status, res = self.attempt(tb, rid, 12345)
        self.assertEqual(res["accepted"], 12345)
        self.assertEqual(res["raid"]["hp_left"], raid["hp_max"] - cap - 12345)
        # 每天免費 3 次，之後要寶石
        self.attempt(ta, rid, 1)
        self.attempt(ta, rid, 1)
        self.assertEqual(self.attempt(ta, rid, 1)[1]["error"], "need_gems_attempt")
        self.assertEqual(self.attempt(ta, rid, 1, use_gems=True)[1]["error"], "not_enough_gems")
        self.store.update_profile(a, lambda p: p.update(gems=100))
        status, res = self.attempt(ta, rid, 1, use_gems=True)
        self.assertEqual(status, 200)
        self.assertEqual(self.store.get_profile(a)["gems"], 100 - balance.raid_config()["extra_attempt_gems"])
        # 打到剩一半以下 → 第二階段多一種機制
        social = self.httpd.RequestHandlerClass.social
        with social.lock:
            social.db.execute("UPDATE raids SET hp_left = ? WHERE id = ?", (int(raid["hp_max"] * 0.4), rid))
            social.db.commit()
        status, start = self.call("POST", "/api/v1/raids/battle", {"raid_id": rid, "weapon": "cannon"}, tb)
        self.assertEqual(start["raid"]["phase"], 2)
        self.assertIn(balance.raid_config()["phase2_mechanic"], start["raid"]["mechanics"])
        self.clock[0] += 90
        # 還沒結束不能領獎
        self.assertEqual(self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, ta)[1]["error"], "raid_running")
        # 打倒
        with social.lock:
            social.db.execute("UPDATE raids SET hp_left = 50 WHERE id = ?", (rid,))
            social.db.commit()
        status, res = self.call("POST", "/api/v1/raids/result", {"battle_id": start["battle_id"], "damage": 500, "duration_sec": 90}, tb)
        self.assertTrue(res["killed"])
        self.assertEqual(res["raid"]["state"], "killed")
        # 領獎：傷害第一名（隊長）多一個稀有寶箱
        gold_before = self.store.get_profile(a)["gold"]
        status, res = self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, ta)
        self.assertEqual(status, 200, res)
        self.assertEqual(res["reward"], dict(balance.raid_rewards(40, "kill", True), outcome="kill"))
        self.assertEqual(res["profile"]["stats"]["raid_kills"], 1)
        self.assertEqual(res["profile"]["gold"] - gold_before, res["reward"]["gold"])
        self.assertEqual(res["profile"]["items"].get("chest_rare"), 1)
        self.assertEqual(self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, ta)[1]["error"], "already_claimed")
        status, res = self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, tb)
        self.assertEqual(res["reward"], dict(balance.raid_rewards(40, "kill", False), outcome="kill"))
        # 結束後可以開新的一場
        self.assertEqual(self.call("POST", "/api/v1/raids/start", {"group": "party"}, ta)[0], 200)

    def test_raid_expires(self):
        (ta, a), (tb, b) = self._party(["甲", "乙"], progress=60)
        self.call("POST", "/api/v1/raids/start", {"group": "party"}, ta)
        rid = self.social(ta)["raids"][0]["raid_id"]
        self.attempt(ta, rid, 1000)
        self.clock[0] += balance.raid_config()["duration_hours"] * 3600 + 1
        view = self.social(ta)["raids"][0]
        self.assertEqual(view["state"], "expired")
        self.assertTrue(view["claimable"])
        status, res = self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, ta)
        self.assertEqual(res["reward"], dict(balance.raid_rewards(60, "expire", True, 1000 / view["hp_max"]), outcome="expire"))
        # 沒出手的人不能領
        self.assertEqual(self.call("POST", "/api/v1/raids/claim", {"raid_id": rid}, tb)[1]["error"], "not_participant")

    def test_raid_locked_before_stage(self):
        (ta, a), _b = self._party(["新手", "新手2"], progress=3)
        self.assertEqual(self.call("POST", "/api/v1/raids/start", {"group": "party"}, ta)[1]["error"], "raid_locked")

    # --- Google 登入 -----------------------------------------------------------

    def token(self, sub="1234567890", aud=CLIENT_ID, exp_in=3600, kid="test-key"):
        now = self.clock[0]
        return sign_jwt({"iss": "https://accounts.google.com", "aud": aud, "sub": sub, "iat": now, "exp": now + exp_in}, N, D, kid)

    def test_google_login_and_link(self):
        # 新的 Google 帳號 → 建新玩家
        status, data = self.call("POST", "/api/v1/auth/google", {"id_token": self.token("g-new"), "nickname": "谷歌"})
        self.assertEqual(status, 200, data)
        self.assertTrue(data["created"])
        self.assertTrue(data["profile"]["linked"]["google"])
        pid = data["profile"]["player_id"]
        # 再登入一次 → 同一個玩家
        status, again = self.call("POST", "/api/v1/auth/google", {"id_token": self.token("g-new")})
        self.assertEqual((again["profile"]["player_id"], again["created"]), (pid, False))
        # 訪客綁定 Google：之後用 Google 登入回到原本的訪客進度
        guest_t, guest = self.player("訪客", 77)
        status, linked = self.call("POST", "/api/v1/auth/google", {"id_token": self.token("g-guest")}, guest_t)
        self.assertEqual(linked["profile"]["player_id"], guest)
        status, back = self.call("POST", "/api/v1/auth/google", {"id_token": self.token("g-guest")})
        self.assertEqual(back["profile"]["progress"]["normal"], 77)
        # 已經綁過的帳號不能再綁另一個 Google
        status, dup = self.call("POST", "/api/v1/auth/google", {"id_token": self.token("g-other")}, guest_t)
        self.assertEqual((status, dup["error"]), (409, "already_linked"))

    def test_google_rejects_bad_tokens(self):
        for tok, code in [
            (self.token(aud="someone-else"), "bad_token"),
            (self.token(exp_in=-3600), "token_expired"),
            (self.token(kid="unknown"), "bad_token"),
            (self.token()[:-6] + "AAAAAA", "bad_token"),
            ("not.a.jwt", "bad_token"),
        ]:
            status, data = self.call("POST", "/api/v1/auth/google", {"id_token": tok})
            self.assertEqual((status, data["error"]), (401, code))
        # 沒設定用戶端 ID 時一律不開放
        ids = self.httpd.google_client_ids
        self.httpd.google_client_ids = []
        try:
            status, data = self.call("POST", "/api/v1/auth/google", {"id_token": self.token()})
            self.assertEqual((status, data["error"]), (503, "google_not_configured"))
        finally:
            self.httpd.google_client_ids = ids


if __name__ == "__main__":
    unittest.main()
