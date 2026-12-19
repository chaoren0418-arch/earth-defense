"""比對遊戲端（GDScript）和伺服器端（Python）算出的 200 關數值是否完全一致。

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
                check=True, capture_output=True, timeout=300,
            )
            cls.dump = json.loads(out.read_text(encoding="utf-8"))

    def test_stages_match(self):
        for g in self.dump["stages"]:
            p = balance.stage_params(g["stage"])
            with self.subTest(stage=g["stage"]):
                self.assertEqual(g["cells"], p["cells"])
                self.assertEqual(g["rows"], p["rows"])
                self.assertAlmostEqual(g["speed"], p["speed"], places=6)
                self.assertEqual(g["chests"], p["chests"])
                self.assertEqual(g["kinds"], p["kinds"])
                self.assertEqual(g["hps"], p["hps"])
                self.assertEqual(g["first_clear_gold"], balance.first_clear_gold(g["stage"]))
                self.assertEqual(g["replay_gold"], balance.battle_reward(g["stage"], True, False))
                self.assertEqual(g["fail_gold"], balance.battle_reward(g["stage"], False, False))

    def test_levels_match(self):
        for g in self.dump["levels"]:
            with self.subTest(level=g["level"]):
                self.assertEqual(g["cost"], balance.upgrade_cost(g["level"]))
                self.assertAlmostEqual(g["mult"], balance.turret_multiplier(g["level"]), delta=1e-9 * g["mult"])


if __name__ == "__main__":
    unittest.main()
