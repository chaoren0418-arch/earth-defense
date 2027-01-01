"""0.13.8：三項修煉同一個滿級、依關卡開放、舊等級換算；20 套造型的穿戴和收藏加成（伺服器端規則）。"""
import copy
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import app  # noqa: E402
import balance  # noqa: E402
import meta  # noqa: E402

# 0.13.7 的造型加成（穿著才有），另外每套付費造型固定攻擊 +1%。舊玩家不能變弱，用這份比
OLD_SKINS = {
    "commander": {}, "commander_f": {}, "cadet": {"rate_x": .03}, "samurai": {"crit": .03}, "pirate": {"chest_x": .15},
    "viking": {"attack_x": .05}, "knight": {"elite_x": .1}, "centurion": {"rate_x": .05}, "archer": {"crit": .02, "rate_x": .03},
    "musketeer": {"attack_x": .04, "crit": .02}, "ninja": {"rate_x": .04, "crit": .01}, "spartan": {"elite_x": .08, "attack_x": .02},
    "persian": {"crit": .03, "rate_x": .02}, "general": {"attack_x": .06}, "pharaoh_guard": {"chest_x": .2}, "aztec": {"crit": .04},
    "highlander": {"elite_x": .12}, "hwarang": {"rate_x": .06}, "cossack": {"attack_x": .03, "crit": .02},
    "valkyrie": {"attack_x": .05, "elite_x": .05},
}


def old_cost(level):
    return max(1, meta.rnd(120.0 * 1.22 ** level))


def fresh(stage=0, gold=0):
    p = app.default_profile("t", "")
    p["progress"]["normal"] = stage
    p["gold"] = gold
    meta.ensure(p)
    return p


class TrainingTest(unittest.TestCase):
    def test_same_cap_for_all_three(self):
        for stage, cap in ((0, 100), (49, 100), (50, 200), (99, 200), (100, 300), (200, 300)):
            p = fresh(stage, 10 ** 13)
            for stat in ("attack", "crit", "haste"):
                self.assertEqual(meta.train(p, stat, 999)["error"], "")
                self.assertEqual(meta.train_level(p, stat), cap, (stage, stat))
                self.assertEqual(meta.train(p, stat)["error"], "max_level" if cap == 300 else "level_locked")
        self.assertEqual(balance.turret_level_max(), balance.training_max())

    def test_bulk_equals_single(self):
        a, b = fresh(60, 50000), fresh(60, 50000)
        r = meta.train(a, "crit", 37)
        for _ in range(37):
            self.assertEqual(meta.train(b, "crit")["error"], "")
        self.assertEqual((r["n"], a["gold"], a["character"]), (37, b["gold"], b["character"]))
        c = fresh(60, 100)
        self.assertEqual(meta.train(c, "attack", 300)["error"], "")
        self.assertGreaterEqual(c["gold"], 0)
        self.assertLess(c["gold"], balance.upgrade_cost(c["turret_level"]))

    def test_bulk_counts_missions(self):
        p = fresh(60, 100000)
        app.apply_upgrade(p, 10)
        self.assertEqual(p["turret_level"], 11)
        self.assertEqual(p["stats"]["upgrades"], 10)

    def test_full_value_and_cost_like_before(self):
        self.assertAlmostEqual(meta.stat_value("crit", 300), 40 * 0.005)
        self.assertAlmostEqual(meta.stat_value("haste", 300), 40 * 0.01)
        old = sum(old_cost(i) for i in range(40))
        new = sum(meta.stat_cost("crit", i) for i in range(300))
        self.assertLessEqual(new, old)
        self.assertGreater(new, old * 0.95)
        # 中途也一樣：練到同樣能力，花的金幣差不多
        for lv in (10, 20, 30):
            o = sum(old_cost(i) for i in range(lv))
            n = sum(meta.stat_cost("crit", i) for i in range(meta.stat_from_legacy(lv)))
            self.assertLess(abs(n / o - 1), 0.03, lv)

    def test_legacy_levels_never_weaker_and_only_once(self):
        for lv in range(41):
            p = fresh(12)
            p["character"] = {"crit": lv, "haste": lv, "skin": "commander", "skins": ["commander", "commander_f"]}
            meta.ensure(p)
            new = p["character"]["crit"]
            self.assertEqual(new, -(-lv * 15 // 2))
            self.assertGreaterEqual(meta.stat_value("crit", new) + 1e-12, 0.005 * lv)
            self.assertGreaterEqual(meta.stat_value("haste", new) + 1e-12, 0.01 * lv)
            again = copy.deepcopy(p)
            for _ in range(3):
                meta.ensure(again)
            self.assertEqual(again, p)
        # 超過目前上限的保留；開放前不能再升
        self.assertEqual(p["character"]["crit"], 300)
        p["character"]["crit"] = 150
        p["gold"] = 10 ** 9
        self.assertEqual(meta.train(p, "crit")["error"], "level_locked")
        self.assertEqual(p["character"]["crit"], 150)
        p["turret_level"] = 350
        self.assertEqual(meta.train(p, "attack")["error"], "max_level")
        self.assertEqual(p["turret_level"], 350)


class SkinTest(unittest.TestCase):
    def test_every_skin_has_its_own_combination(self):
        skins = balance.config()["skins"]
        self.assertEqual(set(skins), set(OLD_SKINS))
        combos = [tuple(sorted(v["wear"])) for v in skins.values()]
        self.assertEqual(len(set(combos)), 20)
        for k, v in skins.items():
            self.assertTrue(v["wear"] and v["own"], k)
            self.assertLessEqual(len(v["wear"]), 2, k)
            for s, x in list(v["wear"].items()) + list(v["own"].items()):
                self.assertIn(s, meta.SKIN_STATS)
                self.assertGreater(x, 0)
            self.assertTrue(set(v["own"]) <= set(v["wear"]), k)

    def test_own_counts_without_wearing(self):
        p = fresh()
        before = meta.battle_bonus(p)
        p["character"]["skins"].append("viking")
        after = meta.battle_bonus(p)
        self.assertAlmostEqual(after["elem_x"]["thunder"] - before["elem_x"]["thunder"], 0.04)
        self.assertAlmostEqual(after["elem_x"]["fire"], before["elem_x"]["fire"])
        meta.equip_skin(p, "viking")
        worn = meta.battle_bonus(p)
        self.assertAlmostEqual(worn["elem_x"]["thunder"], 1.12)
        self.assertAlmostEqual(worn["attack_x"], 1.0 + 0.01 + 0.05)

    def test_every_stat_reaches_battle(self):
        for k, v in balance.config()["skins"].items():
            p = fresh()
            if k not in p["character"]["skins"]:
                p["character"]["skins"].append(k)
            base = meta.battle_bonus(p)
            p["character"]["skin"] = k
            zero = meta.skin_own_total(p)
            b = meta.battle_bonus(p)
            for s in v["wear"]:
                if s.startswith("elem_"):
                    self.assertAlmostEqual(b["elem_x"][s[5:]], 1 + zero.get(s, 0) + v["wear"][s])
                elif s == "counter_x":
                    self.assertTrue(all(abs(x - v["wear"][s]) < 1e-9 for x in b["counter_x"].values()))
                elif s == "cd_x":
                    self.assertAlmostEqual(b["cd_x"], 1 - zero.get(s, 0) - v["wear"][s])
                else:
                    self.assertAlmostEqual(b[s] - (0 if s == "crit" else 1), zero.get(s, 0) + v["wear"][s])
            self.assertIsNotNone(base)

    def test_worn_bonus_not_lower_than_before(self):
        """同一套穿在身上：一般傷害（攻擊×攻速×暴擊）和打關主、寶箱的傷害都不比舊版低（含舊版每套攻擊 +1%）。"""
        def power(a, r, c, x):
            return (1.3 + a) * (1.4 + r) * (1.2 + c) * (1.3 + x)

        free = ("commander", "commander_f")
        for k, old in OLD_SKINS.items():
            p = fresh()
            if k not in free:
                p["character"]["skins"].append(k)
            p["character"]["skin"] = k
            t = meta.skin_total(p)
            for x in (None, "elite_x", "chest_x"):
                n = power(t.get("attack_x", 0), t.get("rate_x", 0), t.get("crit", 0), t.get(x, 0))
                o = power(old.get("attack_x", 0) + (0 if k in free else 0.01), old.get("rate_x", 0), old.get("crit", 0), old.get(x, 0))
                self.assertGreaterEqual(n, o, (k, x))

    def test_full_collection_not_lower_than_before(self):
        p = fresh()
        p["character"]["skins"] = list(balance.config()["skins"])
        t = meta.skin_own_total(p)
        els = [t["elem_" + e] for e in balance.elements()]
        self.assertEqual(len({round(e, 6) for e in els}), 1)  # 五種屬性一樣多，用哪把武器都不吃虧
        new = (1.3 + t["attack_x"]) / 1.3 * (1.4 + t["rate_x"]) / 1.4 * (1.2 + t["crit"]) / 1.2 * (1.1 + els[0]) / 1.1
        self.assertGreaterEqual(new, (1.3 + 0.18) / 1.3 * 0.999)


if __name__ == "__main__":
    unittest.main()
