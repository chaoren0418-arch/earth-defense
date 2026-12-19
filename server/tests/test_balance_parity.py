"""比對遊戲端（GDScript）和伺服器端（Python）算出的數值是否完全一致：
200 關 × 3 種難度的怪物、路線、機制、獎勵、最短過關時間、建議戰力，以及武器養成、商店、雜湊。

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

import balance  # noqa: E402


@unittest.skipUnless(os.environ.get("GODOT"), "沒有設定 GODOT 環境變數")
class BalanceParityTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "dump.json"
            subprocess.run(
                [os.environ["GODOT"], "--headless", "--path", str(ROOT), "--script", "res://tests/dump_balance.gd", "--", str(out)],
                check=True, capture_output=True, timeout=600,
            )
            cls.dump = json.loads(out.read_text(encoding="utf-8"))

    def test_stages_match(self):
        self.assertEqual(len(self.dump["stages"]), balance.max_stage() * len(balance.difficulties()))
        for g in self.dump["stages"]:
            s, d = g["stage"], g["difficulty"]
            p = balance.stage_params(s, d)
            with self.subTest(stage=s, difficulty=d):
                for key in ("cells", "rows", "chests", "kinds", "hps", "layout", "mechanics"):
                    self.assertEqual(g[key], p[key], key)
                self.assertAlmostEqual(g["speed"], p["speed"], places=6)
                self.assertEqual(g["first"], balance.stage_rewards(s, d, True, True, "cannon"))
                self.assertEqual(g["replay"], balance.stage_rewards(s, d, True, False, "cannon"))
                self.assertEqual(g["fail"], balance.stage_rewards(s, d, False, False, "cannon"))
                self.assertAlmostEqual(g["min_seconds"], balance.min_clear_seconds(s, d), places=6)
                self.assertAlmostEqual(g["power"], balance.recommended_power(s, d), places=6)

    def test_levels_match(self):
        for g in self.dump["levels"]:
            with self.subTest(level=g["level"]):
                self.assertEqual(g["cost"], balance.upgrade_cost(g["level"]))
                self.assertAlmostEqual(g["mult"], balance.turret_multiplier(g["level"]), delta=1e-9 * g["mult"])

    def test_progression_match(self):
        for g in self.dump["progress"]:
            with self.subTest(stage=g["stage"]):
                self.assertEqual(g["weapons"], balance.expected_weapons(g["stage"]))
                self.assertEqual(g["turret"], balance.expected_turret_level(g["stage"]))
        for wid, g in self.dump["weapon_costs"].items():
            self.assertEqual(g["unlock"], balance.weapon_unlock_shards(wid))
            self.assertEqual(g["levels"], [balance.weapon_upgrade_shards(wid, lv) for lv in range(1, balance.weapon_level_max() + 1)])

    def test_shop_and_hash_match(self):
        self.assertEqual(self.dump["fnv"], balance.fnv1a32("地球|earth|42"))
        for g in self.dump["shops"]:
            with self.subTest(args=g["args"]):
                self.assertEqual(g["offers"], balance.shop_offers(*g["args"]))

    def test_challenges_match(self):
        for g in self.dump["challenges"]:
            with self.subTest(day=g["day"], highest=g["highest"]):
                info = balance.challenge_info(g["day"], g["highest"])
                self.assertEqual(g["info"], info)
                if info:
                    p = balance.challenge_params(info)
                    self.assertEqual(g["hps"], p["hps"])
                    self.assertEqual(g["kinds"], p["kinds"])
                    self.assertAlmostEqual(g["min_seconds"], balance.challenge_min_seconds(info), places=6)

    def test_raids_match(self):
        for g in self.dump["raids"]:
            with self.subTest(seed=g["seed"], level=g["level"], phase=g["phase"]):
                info = balance.raid_info(g["seed"], g["level"], g["phase"])
                self.assertEqual(g["info"], info)
                p = balance.raid_params(info)
                self.assertEqual(g["hps"], p["hps"])
                self.assertEqual(g["kinds"], p["kinds"])
                self.assertEqual(g["chests"], p["chests"])
                self.assertAlmostEqual(g["expected"], balance.raid_expected_damage(g["level"]), places=3)
                self.assertEqual(g["hp"], balance.raid_hp(g["level"], 3))
                self.assertEqual(g["kill"], balance.raid_rewards(g["level"], "kill", True))
                self.assertEqual(g["expire"], balance.raid_rewards(g["level"], "expire", False, 0.37))


if __name__ == "__main__":
    unittest.main()
