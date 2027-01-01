"""比對遊戲端（scripts/core/meta.gd）和伺服器端（server/meta.py）的養成規則：
同一串事件（體力、能力升級、造型、孵蛋、寵物升級升星、裝備、副本、挑戰大廳、商店、關卡寶箱）
套用到新存檔，每一步的結果和整份存檔都要一樣。亂數用兩邊相同的 DetRng。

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
import meta  # noqa: E402

D1, D2 = "20261219", "20261221"
T0 = 1_766_131_200  # 2026-12-19 08:00 UTC


def scenario() -> list:
    s = [{"op": "energy", "now": T0}, {"op": "spend", "n": 5, "now": T0}, {"op": "spend", "n": 70, "now": T0 + 10},
         {"op": "energy", "now": T0 + 301}, {"op": "energy", "now": T0 + 3000}]
    for st in range(1, 13):
        s.append({"op": "battle", "stage": st, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 50, "now": T0 + 100 * st})
    s += [{"op": "battle", "stage": 13, "difficulty": "normal", "cleared": False, "weapon": "cannon", "kills": 20, "now": T0 + 2000},
          {"op": "energy", "now": T0 + 2000},
          {"op": "meta", "action": "stage_chest", "args": {"stage": 13, "milestone": 25}},
          {"op": "meta", "action": "stage_chest", "args": {"stage": 13, "milestone": 50}},
          {"op": "meta", "action": "stage_chest", "args": {"stage": 13, "milestone": 75}},
          {"op": "meta", "action": "stage_chest", "args": {"stage": 10, "milestone": 100}},
          {"op": "meta", "action": "stage_chest", "args": {"stage": 10, "milestone": 100}},
          {"op": "meta", "action": "energy_refill", "now": T0 + 2100},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "crit"}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste"}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "nope"}},
          {"op": "meta", "action": "buy_skin", "args": {"skin": "samurai"}},
          {"op": "meta", "action": "buy_skin", "args": {"skin": "centurion"}},
          {"op": "meta", "action": "equip_skin", "args": {"skin": "samurai"}},
          {"op": "items", "items": {"egg_common": 6, "egg_rare": 6}}]
    for k in range(6):
        s.append({"op": "meta", "action": "hatch", "args": {"item": "egg_common"}})
        s.append({"op": "meta", "action": "hatch", "args": {"item": "egg_rare"}})
    s += [{"op": "progress", "stage": 40}]
    for pid in ("mud_pig", "peck_chick", "rush_ox", "scout_dog", "ember_pig", "frost_sheep", "gem_mouse", "flame_dog",
                "spark_mouse", "bolt_cat", "egg_hen"):
        s.append({"op": "meta", "action": "upgrade_pet", "args": {"pet": pid}})
        s.append({"op": "meta", "action": "star_pet", "args": {"pet": pid}})
        s.append({"op": "meta", "action": "pet_slot", "args": {"slot": 1, "pet": pid}})
    # 0.12 副武器格（第 40 關時兩格都開）
    s += [{"op": "meta", "action": "weapon_slot", "args": {"slot": 0, "weapon": "scatter"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 1, "weapon": "scatter"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 0, "weapon": "knives"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 1, "weapon": "cannon"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 2, "weapon": "knives"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 0, "weapon": "railgun"}},
          {"op": "meta", "action": "weapon_slot", "args": {"slot": 1, "weapon": ""}}]
    s += [{"op": "meta", "action": "pet_slot", "args": {"slot": 3, "pet": "mud_pig"}},
          {"op": "bonus"},
          {"op": "battle", "stage": 41, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 60, "now": T0 + 5000},
          {"op": "dungeon", "id": "gold", "percent": 80},
          {"op": "dungeon", "id": "shard", "percent": 100},
          {"op": "dungeon", "id": "egg", "percent": 60},
          {"op": "dungeon", "id": "gear", "percent": 100},
          {"op": "dungeon", "id": "gear", "percent": 100},
          {"op": "meta", "action": "gacha", "args": {"count": 10}},
          {"op": "meta", "action": "gacha", "args": {"count": 1}}]
    for uid in range(1, 12):
        s.append({"op": "meta", "action": "upgrade_gear", "args": {"uid": uid}})
        s.append({"op": "meta", "action": "equip_gear", "args": {"uid": uid}})
    s += [{"op": "meta", "action": "merge_gear", "args": {"uids": [1, 2, 3]}},
          {"op": "meta", "action": "merge_gear", "args": {"uids": [1, 1, 1]}},
          {"op": "bonus"},
          {"op": "hall", "tier": "t1", "percent": 65, "day": D1},
          {"op": "meta", "action": "hall_claim", "args": {"tier": "t1", "milestone": 60}, "day": D1},
          {"op": "meta", "action": "hall_claim", "args": {"tier": "t1", "milestone": 80}, "day": D1},
          {"op": "hall", "tier": "t1", "percent": 10, "day": D2},
          {"op": "offers", "stage": 30},
          {"op": "meta", "action": "shop_refresh"},
          {"op": "offers", "stage": 50},
          {"op": "meta", "action": "buy_extra", "args": {"slot": "e1"}, "now": T0 + 6000},
          {"op": "meta", "action": "buy_extra", "args": {"slot": "e2"}},
          {"op": "meta", "action": "buy_extra", "args": {"slot": "e3"}},
          {"op": "meta", "action": "buy_extra", "args": {"slot": "e3"}},
          {"op": "meta", "action": "buy_limited", "args": {"pack": "l3"}, "now": T0 + 6000},
          {"op": "meta", "action": "buy_limited", "args": {"pack": "l3"}},
          {"op": "meta", "action": "buy_limited", "args": {"pack": "l1"}, "now": T0 + 6000},
          {"op": "tickets", "n": 500},
          {"op": "meta", "action": "exchange", "args": {"offer": "x5"}},
          {"op": "meta", "action": "exchange", "args": {"offer": "x5"}},
          {"op": "meta", "action": "exchange", "args": {"offer": "x3"}, "now": T0 + 7000},
          {"op": "energy", "now": T0 + 7000},
          {"op": "meta", "action": "bogus"}]
    # 0.13：技能樹（第 41 關＝8 點）、裝備箱、分解、隨機增益
    s += [{"op": "meta", "action": "learn_skill", "args": {"element": "fire", "node": 1}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "fire", "node": 0}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "fire", "node": 1}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "fire", "node": 1}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "fire", "node": 2}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "water", "node": 0}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "water", "node": 1}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "mud", "node": 0}},
          {"op": "meta", "action": "active_skill", "args": {"element": "wind"}},
          {"op": "meta", "action": "active_skill", "args": {"element": "water"}},
          {"op": "bonus"},
          {"op": "meta", "action": "respec_skills"},
          {"op": "meta", "action": "respec_skills"},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 0}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 1}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 2}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 3}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 4}},
          {"op": "meta", "action": "learn_skill", "args": {"element": "thunder", "node": 5}},
          {"op": "items", "items": {"gear_box": 3, "gear_box_epic": 2}},
          {"op": "meta", "action": "open_gear", "args": {"item": "gear_box"}},
          {"op": "meta", "action": "open_gear", "args": {"item": "gear_box"}},
          {"op": "meta", "action": "open_gear", "args": {"item": "gear_box_epic"}},
          {"op": "meta", "action": "open_gear", "args": {"item": "chest_rare"}},
          {"op": "meta", "action": "salvage_gear", "args": {"uids": [4, 5]}},
          {"op": "meta", "action": "salvage_gear", "args": {"uids": [8, 9]}},
          {"op": "bonus"},
          {"op": "hall", "tier": "t3", "percent": 100, "day": D2},
          {"op": "meta", "action": "hall_claim", "args": {"tier": "t3", "milestone": 100}, "day": D2},
          {"op": "battle", "stage": 50, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 60, "now": T0 + 9000},
          {"op": "battle", "stage": 50, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 60, "now": T0 + 9100},
          {"op": "battle", "stage": 50, "difficulty": "normal", "cleared": True, "weapon": "cannon", "kills": 60, "now": T0 + 9200}]
    # 復活：價格表、付費、重送不重扣、次數上限、錢不夠、用掉、結清、退費、退費後又打完要補扣
    s += [{"op": "revive_price"},
          {"op": "revive_pay", "battle": "a", "stage": 37, "difficulty": "normal", "n": 2},
          {"op": "revive_pay", "battle": "a", "stage": 37, "difficulty": "normal", "n": 1},
          {"op": "revive_pay", "battle": "a", "stage": 37, "difficulty": "normal", "n": 1},
          {"op": "revive_pay", "battle": "a", "stage": 37, "difficulty": "normal", "n": 2},
          {"op": "revive_pay", "battle": "a", "stage": 37, "difficulty": "normal", "n": 3},
          {"op": "revive_settle", "battle": "a", "used": 1},
          {"op": "revive_settle", "battle": "a", "used": 1},
          {"op": "revive_pay", "battle": "b", "stage": 120, "difficulty": "hell", "n": 1},
          {"op": "revive_done", "battle": "b", "k": 1},
          {"op": "revive_pay", "battle": "b", "stage": 120, "difficulty": "hell", "n": 2},
          {"op": "revive_refund"},
          {"op": "revive_refund"},
          {"op": "revive_pay", "battle": "b", "stage": 120, "difficulty": "hell", "n": 2},
          {"op": "revive_settle", "battle": "b", "used": 2},
          {"op": "revive_pay", "battle": "c", "stage": 60, "difficulty": "hard", "n": 1},
          {"op": "revive_pay", "battle": "d", "stage": 3, "difficulty": "normal", "n": 1},
          {"op": "wallet", "gold": 5, "gems": 9},
          {"op": "revive_pay", "battle": "d", "stage": 3, "difficulty": "normal", "n": 2},
          {"op": "revive_pay", "battle": "e", "stage": 60, "difficulty": "normal", "n": 1},
          {"op": "revive_refund"}]
    # 0.13.8：三項修煉一次升多級、上限依關卡開放、舊等級換算；20 套造型的收藏和穿戴加成
    s += [{"op": "progress", "stage": 49}, {"op": "wallet", "gold": 900, "gems": 0},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "crit", "count": 10}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "crit", "count": 300}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "crit", "count": 300}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "attack"}},
          {"op": "train", "count": 10}, {"op": "wallet", "gold": 9000000, "gems": 0},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 300}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 1}},
          {"op": "progress", "stage": 50},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 0}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 300}},
          {"op": "train", "count": 300}, {"op": "train", "count": 1},
          {"op": "progress", "stage": 100},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 300}},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "haste", "count": 1}}]
    for lv in range(0, 42):
        s += [{"op": "legacy", "crit": lv, "haste": 40 - min(lv, 40)}, {"op": "bonus"}]
    s += [{"op": "legacy", "crit": 13, "haste": 40, "progress": 12},
          {"op": "meta", "action": "upgrade_stat", "args": {"stat": "crit", "count": 1}}, {"op": "bonus"}]
    for k in balance.config()["skins"]:
        s += [{"op": "own", "skin": k}, {"op": "meta", "action": "equip_skin", "args": {"skin": k}}, {"op": "bonus"}]
    return s


def run_python(steps: list) -> list:
    p = app.default_profile("parity", "")
    p["gold"] = 5000000
    p["gems"] = 20000
    rng = meta.DetRng(20261219)
    out = []
    for st in steps:
        op = st["op"]
        now = int(st.get("now", 0))
        day = st.get("day", D1)
        r = None
        if op == "meta":
            r = meta.dispatch(p, st["action"], st.get("args", {}), now, day, rng)
        elif op == "battle":
            r = app.apply_battle(p, st["stage"], st["difficulty"], st["cleared"], st["weapon"], st["kills"], day, now)
        elif op == "progress":
            p["progress"]["normal"] = st["stage"]
        elif op == "items":
            meta.add_items(p, st["items"])
        elif op == "tickets":
            p["tickets"] = st["n"]
        elif op == "spend":
            r = meta.energy_spend(p, now, st["n"])
        elif op == "energy":
            r = {"now": meta.energy_now(p, now), "next": meta.energy_next_seconds(p, now)}
        elif op == "dungeon":
            r = meta.apply_dungeon(p, st["id"], st["percent"], day, rng)
        elif op == "hall":
            r = meta.apply_hall(p, st["tier"], st["percent"], meta.week_of(day))
        elif op == "revive_price":
            r = {"list": [[[meta.revive_price(s, d, k) for k in range(4)] for d in ("normal", "hard", "hell")]
                          for s in (1, 5, 6, 10, 37, 50, 51, 100, 101, 150, 151, 200)]}
        elif op == "revive_pay":
            r = meta.revive_pay(p, st["battle"], st["stage"], st["difficulty"], st["n"])
        elif op == "revive_done":
            meta.revive_done(p, st["battle"], st["k"])
        elif op == "revive_settle":
            r = meta.revive_settle(p, st["battle"], st["used"])
        elif op == "revive_refund":
            r = meta.revive_refund(p)
        elif op == "train":
            try:
                app.apply_upgrade(p, st["count"])
                r = {"error": ""}
            except app.ApiError as e:
                r = {"error": e.code}
            for k in ("daily", "stats"):  # 遊戲端用今天的日期記任務，這裡不比日期
                p.pop(k, None)
        elif op == "legacy":
            p["character"].pop("train_v", None)
            p["character"]["crit"], p["character"]["haste"] = st["crit"], st["haste"]
            p["progress"]["normal"] = st.get("progress", p["progress"]["normal"])
        elif op == "own":
            if st["skin"] not in p["character"]["skins"]:
                p["character"]["skins"].append(st["skin"])
        elif op == "wallet":
            p["gold"], p["gems"] = st["gold"], st["gems"]
        elif op == "bonus":
            r = {"bonus": meta.battle_bonus(p), "pets": meta.battle_pets(p), "subs": meta.battle_subs(p)}
        elif op == "offers":
            stage = st.get("stage", 10)
            r = {"extra": meta.extra_offers(p, day), "key": meta.shop_key(p, day), "week": meta.week_of(day),
                 "preview": meta.dungeon_reward_preview(p, "gold"), "chest": meta.stage_chest_reward(stage, 100),
                 "biome": meta.biome(stage), "hall": meta.hall_params(p, "t2", meta.week_of(day))["hps"][:5],
                 "dparams": meta.dungeon_params(p, "gear")["hps"][:5],
                 "dkinds": meta.dungeon_params(p, "gear")["kinds"][:30], "dshard": meta.dungeon_params(p, "shard")["mechanics"],
                 "dspeed": round(float(meta.dungeon_params(p, "gold")["speed"]), 3)}
        out.append({"result": json.loads(json.dumps(r)), "profile": json.loads(json.dumps(p))})
    return out


def _norm(x):
    """JSON 數字：Godot 把整數寫成 1.0 的情況統一，浮點只比到 1e-9。"""
    if isinstance(x, dict):
        return {k: _norm(v) for k, v in x.items()}
    if isinstance(x, list):
        return [_norm(v) for v in x]
    if isinstance(x, float):
        return round(x, 9)
    return x


@unittest.skipUnless(os.environ.get("GODOT"), "沒有設定 GODOT 環境變數")
class MetaParityTest(unittest.TestCase):
    def test_same_results(self):
        steps = scenario()
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "steps.json"
            out = Path(tmp) / "out.json"
            src.write_text(json.dumps(steps), encoding="utf-8")
            subprocess.run([os.environ["GODOT"], "--headless", "--path", str(ROOT), "--script", "res://tests/meta_dump.gd", "--", str(src), str(out)],
                           check=True, capture_output=True, timeout=300)
            godot = json.loads(out.read_text(encoding="utf-8"))
        py = run_python(steps)
        self.assertEqual(len(godot), len(py))
        for i, (g, p) in enumerate(zip(godot, py)):
            with self.subTest(step=i, op=steps[i]["op"], action=steps[i].get("action", "")):
                self.assertEqual(_norm(g["result"]), _norm(p["result"]))
                gp = dict(g["profile"])
                pp = dict(p["profile"])
                for k in ("version", "player_id", "nickname", "revision"):
                    gp.pop(k, None)
                    pp.pop(k, None)
                self.assertEqual(_norm(gp), _norm(pp))

    def test_python_scenario_sane(self):
        out = run_python(scenario())
        errors = [o["result"].get("error") for o in out if isinstance(o["result"], dict) and "error" in o["result"]]
        self.assertIn("", errors)
        self.assertIn("already_claimed", errors)
        self.assertIn("bad_request", errors)


if __name__ == "__main__":
    unittest.main()
