"""比對遊戲端（scripts/core/progression.gd）和伺服器端（server/progression.py）的任務、成就、登入獎勵規則：
同一串事件（打關、每日挑戰、升級、領獎）套用到新存檔，每一步的結果和存檔都要一樣。

需要 Godot 4.8：設定環境變數 GODOT=<godot 執行檔路徑>，沒設就略過。
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "server"))

import app  # noqa: E402
import balance  # noqa: E402
import progression  # noqa: E402

FIELDS = ["gold", "gems", "items", "stats", "daily", "achievements", "login", "progress", "turret_level"]
D1, D2 = "20261219", "20261220"


def scenario() -> list:
    s = [{"op": "view", "day": D1, "online": False}, {"op": "claim_login", "day": D1}, {"op": "claim_login", "day": D1}]
    for st in range(1, 7):
        s.append({"op": "battle", "stage": st, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 40 + st, "day": D1})
    s.append({"op": "battle", "stage": 7, "difficulty": "normal", "cleared": False, "weapon": "cannon", "kills": 9999, "day": D1})
    s += [{"op": "upgrade"}, {"op": "claim_daily", "id": "d_battle", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_battle", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_clear", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_kills", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_upgrade", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_chest", "day": D1, "online": False},
          {"op": "claim_daily", "id": "d_raid", "day": D1, "online": False},
          {"op": "challenge", "day": D1, "cleared": True, "kills": 50, "now_day": D1},
          {"op": "claim_daily", "id": "d_challenge", "day": D1, "online": False},
          {"op": "claim_bonus", "day": D1, "online": False},
          {"op": "view", "day": D1, "online": False},
          {"op": "progress", "difficulty": "normal", "stage": 10},
          {"op": "battle", "stage": 10, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 60, "day": D2},
          {"op": "claim_achievement", "id": "a_stage", "online": False},
          {"op": "claim_achievement", "id": "a_stage", "online": False},
          {"op": "claim_achievement", "id": "a_raid", "online": False},
          {"op": "claim_login", "day": D2},
          {"op": "view", "day": D2, "online": True},
          {"op": "battle", "stage": 1, "difficulty": "hard", "cleared": True, "weapon": "cannon", "kills": 30, "day": D2},
          {"op": "progress", "difficulty": "hell", "stage": 200},
          {"op": "claim_achievement", "id": "a_hell", "online": True}]
    for k in range(3):
        s.append({"op": "claim_achievement", "id": "a_hell", "online": True})
    for k in range(8):
        s.append({"op": "claim_login", "day": "202701%02d" % (k + 1)})
    s.append({"op": "view", "day": "20270108", "online": True})
    return s


def run_python(steps: list) -> list:
    p = app.default_profile("parity", "")
    p["gold"] = 1000000
    out = []
    for st in steps:
        op = st["op"]
        r = None
        if op == "battle":
            r = app.apply_battle(p, st["stage"], st["difficulty"], st["cleared"], st["weapon"], st["kills"], st["day"])
        elif op == "challenge":
            r = app.apply_challenge(p, st["day"], st["cleared"], st["kills"], st["now_day"])
        elif op == "upgrade":
            try:
                app.apply_upgrade(p)
                r = ""
            except app.ApiError as e:
                r = e.code
        elif op == "progress":
            p["progress"][st["difficulty"]] = st["stage"]
        elif op == "claim_daily":
            r = progression.claim_daily(p, st["id"], st["day"], st["online"])
        elif op == "claim_bonus":
            r = progression.claim_bonus(p, st["day"], st["online"])
        elif op == "claim_achievement":
            r = progression.claim_achievement(p, st["id"], st["online"])
        elif op == "claim_login":
            r = progression.claim_login(p, st["day"])
        elif op == "view":
            r = progression.view(p, st["day"], st["online"])
        out.append({"result": json.loads(json.dumps(r)), "profile": json.loads(json.dumps({k: p.get(k) for k in FIELDS}))})
    return out


@unittest.skipUnless(os.environ.get("GODOT"), "沒有設定 GODOT 環境變數")
class ProgressionParityTest(unittest.TestCase):
    def test_same_results(self):
        steps = scenario()
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "steps.json"
            out = Path(tmp) / "out.json"
            src.write_text(json.dumps(steps), encoding="utf-8")
            subprocess.run([os.environ["GODOT"], "--headless", "--path", str(ROOT), "--script", "res://tests/progression_dump.gd", "--", str(src), str(out)],
                           check=True, capture_output=True, timeout=300)
            godot = json.loads(out.read_text(encoding="utf-8"))
        py = run_python(steps)
        self.assertEqual(len(godot), len(py))
        for i, (g, p) in enumerate(zip(godot, py)):
            with self.subTest(step=i, op=steps[i]["op"]):
                self.assertEqual(g["result"], p["result"])
                self.assertEqual(g["profile"], p["profile"])

    def test_rewards_sane(self):
        # 簡單檢查：每日任務全做完一天的寶石、七日登入一輪的寶石
        c = progression.config()
        daily_gems = sum(int(m["reward"].get("gems", 0)) for m in c["daily"]) + int(c["daily_bonus"]["reward"].get("gems", 0))
        login_gems = sum(int(r.get("gems", 0)) for r in c["login"])
        self.assertLess(daily_gems, 40)
        self.assertLess(login_gems, 80)
        self.assertGreater(balance.first_clear_gold(1), 0)


if __name__ == "__main__":
    unittest.main()
