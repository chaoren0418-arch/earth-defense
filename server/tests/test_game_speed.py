"""0.12 戰鬥加速：真實經過時間 × 最多 3 倍再和最短過關時間比，遊戲內時間照原本比。"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402


class GameSpeedTest(unittest.TestCase):
    def setUp(self):
        self.profile = {"weapons": {"cannon": {"level": 30, "shards": 0}}, "turret_level": 200}
        self.session = {"stage": 20, "difficulty": "normal", "weapon": "cannon", "started_at": 0}
        self.min_secs = balance.min_clear_seconds(20, "normal")
        self.assertGreater(self.min_secs, 1.0)

    def test_three_times_speed_is_accepted(self):
        # 3 倍速：真實時間只有遊戲內時間的 1/3，仍然算合理
        app.check_battle_result(self.profile, self.session, True, self.min_secs + 1, (self.min_secs + 1) / 3.0)

    def test_faster_than_three_times_is_rejected(self):
        with self.assertRaises(app.ApiError):
            app.check_battle_result(self.profile, self.session, True, self.min_secs + 1, self.min_secs / 3.5)

    def test_game_time_still_checked(self):
        with self.assertRaises(app.ApiError):
            app.check_battle_result(self.profile, self.session, True, self.min_secs * 0.5, self.min_secs * 2)


if __name__ == "__main__":
    unittest.main()
