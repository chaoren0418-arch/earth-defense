"""0.13：屬性相剋、技能樹、裝備隨機增益、裝備箱、分解、舊存檔相容（伺服器端規則）。"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402
import meta  # noqa: E402


def fresh(stage=50):
    p = app.default_profile("p13", "")
    p["progress"]["normal"] = stage
    p["gems"] = 1000
    p["gold"] = 100000
    meta.ensure(p)
    return p


class Phase13Test(unittest.TestCase):
    def test_counter_cycle(self):
        beats = balance.config()["elements"]["beats"]
        self.assertEqual(sorted(beats), sorted(balance.elements()))
        self.assertEqual(sorted(beats.values()), sorted(balance.elements()))
        self.assertTrue(balance.element_beats("water", "fire"))
        self.assertTrue(balance.element_beats("water", "ice") is False)
        self.assertTrue(balance.element_beats("thunder", "ice"))
        self.assertFalse(balance.element_beats("fire", "water"))

    def test_every_weapon_and_pet_has_element(self):
        els = set(balance.elements())
        counts = {}
        for w, info in balance.config()["weapons"].items():
            self.assertIn(info.get("element"), els, w)
            counts[info["element"]] = counts.get(info["element"], 0) + 1
        self.assertEqual(set(counts.values()), {10})
        for pid, info in balance.config()["pets"]["list"].items():
            self.assertIn(balance.norm_element(info["element"]), els, pid)

    def test_stage_elements(self):
        p = balance.stage_params(42)
        self.assertEqual(len(p["elements"]), 3)
        self.assertEqual(p, balance.stage_params(42))
        d = meta.dungeon_params(fresh(), "gold")
        self.assertEqual(set(d["elements"]), {"earth"})

    def test_skill_tree_rules(self):
        p = fresh(12)  # 2 點
        self.assertEqual(meta.skill_points_total(p), 2)
        self.assertEqual(meta.learn_skill(p, "fire", 1)["error"], "locked")
        self.assertEqual(meta.learn_skill(p, "fire", 0)["error"], "")
        self.assertEqual(meta.learn_skill(p, "fire", 1)["error"], "")
        self.assertEqual(p["skills"]["active"], "fire")
        self.assertEqual(meta.learn_skill(p, "water", 0)["error"], "no_points")
        self.assertEqual(meta.set_active_skill(p, "water")["error"], "locked")
        b = meta.battle_bonus(p)
        self.assertEqual(b["skill"], "fire")
        self.assertAlmostEqual(b["elem_x"]["fire"], 1.06)
        gems = p["gems"]
        self.assertEqual(meta.respec_skills(p)["error"], "")
        self.assertEqual(p["gems"], gems - 50)
        self.assertEqual(p["skills"]["active"], "")
        self.assertEqual(meta.skill_points_free(p), 2)

    def test_points_reach_full_tree(self):
        p = fresh(200)
        p["progress"]["hard"] = 200
        p["progress"]["hell"] = 200
        need = sum(int(n["max"]) for n in balance.config()["skills"]["nodes"]) * len(balance.elements())
        self.assertEqual(meta.skill_points_total(p), need)

    def test_gear_bonus_count_and_determinism(self):
        p = fresh()
        for i, r in enumerate(meta.RARITY_ORDER):
            it = meta.gear_add(p, "armor", r)
            bs = meta.gear_bonuses(it)
            self.assertEqual(len(bs), i + 1)
            self.assertEqual(len({b["stat"] for b in bs}), i + 1)
            self.assertEqual(bs, meta.gear_bonuses(dict(it)))
            for b in bs:
                self.assertGreater(b["value"], 0)

    def test_old_save_migration(self):
        p = fresh()
        p["gear"]["bag"] = [{"uid": 1, "slot": "helmet", "rarity": "red", "level": 3}]
        p["gear"]["equipped"] = {"helmet": 1}
        p.pop("skills")
        meta.ensure(p)
        self.assertIn("seed", p["gear"]["bag"][0])
        self.assertEqual(len(meta.gear_bonuses(p["gear"]["bag"][0])), 3)
        self.assertEqual(p["skills"]["active"], "")
        b = meta.battle_bonus(p)
        self.assertEqual(b["skill"], "")

    def test_caps(self):
        p = fresh()
        for slot in ("helmet", "armor", "gloves", "boots"):
            it = meta.gear_add(p, slot, "gold")
            it["level"] = 30
        b = meta.battle_bonus(p)
        caps = balance.config()["equipment"]["caps"]
        self.assertGreaterEqual(b["cd_x"], 1.0 - caps["cd_x"])

    def test_salvage_and_box(self):
        p = fresh()
        a = meta.gear_add(p, "boots", "green")
        b = meta.gear_add(p, "boots", "blue")
        self.assertEqual(meta.salvage_gear(p, [a["uid"]])["error"], "equipped")
        gold = p["gold"]
        r = meta.salvage_gear(p, [b["uid"]])
        self.assertEqual(r["error"], "")
        self.assertEqual(p["gold"], gold + r["gold"])
        meta.add_items(p, {"gear_box_epic": 1})
        r = meta.open_gear_box(p, "gear_box_epic", meta.DetRng(3))
        self.assertEqual(r["error"], "")
        self.assertIn(r["gear"][0]["rarity"], ("red", "purple", "gold"))
        self.assertEqual(meta.open_gear_box(p, "gear_box_epic", meta.DetRng(3))["error"], "no_item")

    def test_hall_and_achievement_boxes(self):
        r = meta.hall_reward("t4", 100)
        self.assertEqual(r["items"], {"gear_box_epic": 1})
        self.assertEqual(meta.hall_reward("t1", 80)["items"], {})


if __name__ == "__main__":
    unittest.main()
