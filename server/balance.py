"""關卡與經濟公式（伺服器端）。

數值來源是 data/balance.json 與 data/layouts.json，和遊戲端 scripts/data/balance.gd 用同一份資料、同一套公式。
tests/test_balance_parity.py 會比對兩邊算出來的 200 關 × 3 種難度數值、獎勵、商店是否一致。
路線長度（防作弊用的最短過關時間）讀 data/layouts_baked.json，由 tools/bake_layouts.gd 產生。
"""
from __future__ import annotations

import json
import math
from functools import lru_cache
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"
BALANCE_PATH = DATA / "balance.json"
LAYOUTS_PATH = DATA / "layouts.json"
BAKED_PATH = DATA / "layouts_baked.json"


@lru_cache(maxsize=1)
def config() -> dict:
    with BALANCE_PATH.open(encoding="utf-8") as f:
        return json.load(f)


@lru_cache(maxsize=1)
def layouts() -> dict:
    with LAYOUTS_PATH.open(encoding="utf-8") as f:
        return json.load(f)


@lru_cache(maxsize=1)
def baked() -> dict:
    if not BAKED_PATH.exists():
        return {}
    with BAKED_PATH.open(encoding="utf-8") as f:
        return json.load(f)


def max_stage() -> int:
    return int(config()["stage"]["max_stage"])


def is_checkpoint(stage: int) -> bool:
    every = int(config()["stage"]["checkpoint_every"])
    return every > 0 and stage % every == 0


def has_boss(stage: int) -> bool:
    return is_checkpoint(stage) and stage >= int(config()["stage"].get("boss_from", 10))


def special_ratio(stage: int) -> float:
    c = config()["stage"]
    if stage < int(c["armored_from"]):
        return 0.0
    ratio = float(c["special_ratio_start"]) + float(c["special_ratio_per_stage"]) * (stage - int(c["armored_from"]))
    return min(float(c["special_ratio_max"]), ratio)


def rows_for(stage: int) -> int:
    return 6 if stage >= int(config()["stage"]["rows_6_from"]) else 5


# --- 路線與機制 -----------------------------------------------------------------

def _pick_from_schedule(schedule: list, stage: int) -> str:
    pool: list = []
    for entry in schedule:
        if stage >= int(entry["from"]):
            pool = entry["pool"]
    if not pool:
        return "snake_l"
    return str(pool[(stage * 7 + 3) % len(pool)])


def layout_id(stage: int) -> str:
    lay = config()["layouts"]
    if has_boss(stage):
        return _pick_from_schedule(lay["boss_schedule"], stage)
    return _pick_from_schedule(lay["schedule"], stage)


def layout(stage: int) -> dict:
    return layouts().get(layout_id(stage), layouts()["snake_l"])


def difficulties() -> list:
    return list(config()["difficulties"]["order"])


def difficulty_info(difficulty: str) -> dict:
    d = config()["difficulties"]
    return d.get(difficulty, d["normal"])


def mechanic(mid: str) -> dict:
    return config()["mechanics"].get(mid, {})


def mechanics(stage: int, difficulty: str = "normal") -> list:
    m = config()["mechanics"]
    unlocked = [str(i) for i in m["order"] if stage >= int(m[i]["from"])]
    out: list = []
    if has_boss(stage):
        if stage >= int(m["boss_enrage_from"]):
            out.append("enrage")
        if stage >= int(m["boss_second_from"]):
            others = [x for x in unlocked if x != "enrage"]
            if others:
                out.append(others[(stage // 10) % len(others)])
    elif unlocked:
        k = fnv1a32(f"mech|{stage}") % (len(unlocked) + 2)
        if k < len(unlocked):
            out.append(unlocked[k])
    extra = int(difficulty_info(difficulty)["extra_mechanics"])
    if extra > 0:
        pool = list(unlocked) if unlocked else ["enrage"]
        first = (stage * 3) % len(pool)
        for i in range(len(pool)):
            if extra <= 0:
                break
            mid = pool[(first + i) % len(pool)]
            if mid not in out:
                out.append(mid)
                extra -= 1
    return out


def cell_kind(stage: int, index: int, chest_indices: list, mechs: list | None = None) -> str:
    """回傳 normal / armored / shielded / chest / boss / splitter。用固定公式決定，兩端結果一致。"""
    if index == 0 and has_boss(stage):
        return "boss"
    if index in chest_indices:
        return "chest"
    c = config()["stage"]
    ratio = special_ratio(stage)
    if ratio > 0.0:
        roll = (index * 37 + stage * 61) % 100
        if roll < ratio * 100.0:
            if stage < int(c["shielded_from"]):
                return "armored"
            return "armored" if (index + stage) % 2 == 0 else "shielded"
    if mechs and "splitter" in mechs:
        roll2 = (index * 53 + stage * 29) % 100
        if roll2 < float(mechanic("splitter")["ratio"]) * 100.0:
            return "splitter"
    return "normal"


def stage_hp_x(stage: int, difficulty: str = "normal", variant: dict | None = None) -> float:
    variant = variant or {}
    x = float(layouts().get(str(variant.get("layout", layout_id(stage))), layout(stage)).get("hp_x", 1.0))
    for mid in variant.get("mechanics", mechanics(stage, difficulty)):
        x *= float(mechanic(mid).get("hp_x", 1.0))
    x *= weapon_multiplier(expected_weapon_level(stage))
    x *= float(difficulty_info(difficulty)["hp_x"])
    return x


def meta_hp_x(stage: int) -> float:
    """第七階段起玩家有角色能力、裝備、寵物、造型：照「正常養成」預期多出來的戰力，在血量上補回來。
    stage.meta_hp_x 是 [[關卡, 倍率], ...]，中間線性內插（和 balance.gd 同一個算法）。"""
    # 關主關（每 10 關）用 meta_hp_x_boss：關主是一隻血很厚的怪，靠單體火力，補的比例比一般關少。
    key = "meta_hp_x_boss" if is_checkpoint(stage) and "meta_hp_x_boss" in config()["stage"] else "meta_hp_x"
    pts = config()["stage"].get(key, [])
    if not pts:
        return 1.0
    if stage <= int(pts[0][0]):
        return float(pts[0][1])
    for i in range(1, len(pts)):
        s1 = int(pts[i][0])
        if stage <= s1:
            s0 = int(pts[i - 1][0])
            x0 = float(pts[i - 1][1])
            x1 = float(pts[i][1])
            return x0 + (x1 - x0) * float(stage - s0) / float(s1 - s0)
    return float(pts[-1][1])


def stage_params(stage: int, difficulty: str = "normal", variant: dict | None = None) -> dict:
    """variant 可換掉路線（layout）和機制（mechanics），每日挑戰用；血量倍率跟著換。"""
    variant = variant or {}
    c = config()["stage"]
    s = max(1, int(stage))
    cells = min(int(c["cells_max"]), int(c["cells_base"]) + int(math.floor(float(c["cells_per_stage"]) * (s - 1))))
    # 副本、挑戰大廳：固定隻數、另外的血量倍率、沒有關主
    cells = int(variant.get("cells", cells))
    # 0.12.1：一隻怪 = 3 圈節點、一個血量數字（和 scripts/data/balance.gd 一致）
    merge = float(c.get("cell_merge", 1.0))
    cells = max(1, int(math.floor(cells / merge + 0.5)))
    speed = min(float(c["speed_max"]), float(c["speed_base"]) + float(c["speed_per_stage"]) * (s - 1))
    speed *= float(difficulty_info(difficulty)["speed_x"])
    hp_head = float(c["hp_base"]) * float(c["hp_growth_per_stage"]) ** (s - 1)
    if is_checkpoint(s):
        hp_head *= float(c["checkpoint_hp_x"]) + float(c.get("checkpoint_hp_x_per_stage", 0.0)) * s
        # 多條龍的關主關路線短、同時要顧好幾條，另外再降血；第二種機制加入後再降一點。
        hp_head *= float(c.get("checkpoint_layout_hp_x", {}).get(layout_id(s), 1.0))
        if s >= int(config()["mechanics"]["boss_second_from"]):
            hp_head *= float(c.get("checkpoint_second_hp_x", 1.0))
    early = c.get("early_hp_x", [])
    if s <= len(early):
        hp_head *= float(early[s - 1])
    hp_head *= meta_hp_x(s)
    hp_head *= stage_hp_x(s, difficulty, variant)
    hp_head *= float(variant.get("hp_x", 1.0))
    chests_n = min(int(c["chests_max"]), int(c["chests_base"]) + (s - 1) // int(c["chests_every_stages"]))
    chests = [int(round((k + 0.5) * cells * 0.85 / chests_n)) for k in range(chests_n)]
    mechs = list(variant.get("mechanics", mechanics(s, difficulty)))
    growth = float(c["chain_growth_base"]) + float(c["chain_growth_per_stage"]) * (s - 1)
    hps, kinds = [], []
    for i in range(cells):
        kind = cell_kind(s, i, chests, mechs)
        if kind == "boss" and "cells" in variant:
            kind = "normal"
        hp = hp_head * (1.0 + growth * i / max(1, cells - 1))
        if kind == "chest":
            hp *= float(c["chest_hp_x"])
        elif kind != "boss":
            hp *= float(c.get("cell_merge_hp_x", merge))
        if kind == "boss":
            hp = hp_head * (float(c["boss_hp_x"]) + float(c.get("boss_hp_x_per_stage", 0.0)) * s)
        hps.append(max(1, int(round(hp))))
        kinds.append(kind)
    return {
        "stage": s,
        "difficulty": difficulty,
        "cells": cells,
        "rows": rows_for(s),
        "speed": speed,
        "rush_ratio": float(c["rush_ratio"]),
        "chests": chests,
        "hps": hps,
        "kinds": kinds,
        "checkpoint": is_checkpoint(s),
        "boss": has_boss(s) and "cells" not in variant,
        "layout": str(variant.get("layout", layout_id(s))),
        "mechanics": mechs,
        "spacing": float(config()["layouts"]["spacing"]) * merge,
        "elements": stage_elements(s, str(variant.get("element", ""))),
    }


# --- 0.13 屬性（和 scripts/data/balance.gd 一致）---------------------------

def elements() -> list:
    return config()["elements"]["order"]


def norm_element(e: str) -> str:
    return "water" if e == "ice" else e


def weapon_element(wid: str) -> str:
    return str(config()["weapons"].get(wid, {}).get("element", ""))


def element_beats(a: str, b: str) -> bool:
    return a != "" and b != "" and str(config()["elements"]["beats"].get(norm_element(a), "")) == norm_element(b)


def stage_elements(stage: int, fixed: str = "") -> list:
    order = elements()
    return [fixed if fixed else str(order[fnv1a32("elem|%d|%d" % (stage, i)) % len(order)]) for i in range(3)]


def assign_tracks(cells: int, shares: list) -> list:
    counts = [0] * len(shares)
    out = []
    for _ in range(cells):
        best, best_v = 0, math.inf
        for t, share in enumerate(shares):
            v = (counts[t] + 0.5) / max(0.0001, float(share))
            if v < best_v - 1e-9:
                best_v, best = v, t
        out.append([best, counts[best]])
        counts[best] += 1
    return out


# --- 經濟：關卡獎勵 ---------------------------------------------------------------

def first_clear_gold(stage: int) -> int:
    e = config()["economy"]
    gold = float(e["first_clear_gold_base"]) * float(e["gold_growth"]) ** (stage - 1)
    if is_checkpoint(stage):
        gold *= float(e["checkpoint_gold_x"])
    return int(round(gold))


def first_clear_shards(stage: int) -> int:
    sh = config()["shards"]
    n = int(sh["first_clear_base"]) + (stage - 1) // int(sh["first_clear_every"])
    if is_checkpoint(stage):
        n *= int(sh["boss_x"])
    return n


def reward_weapon(stage: int) -> str:
    window = int(config()["shards"]["window"])
    for wid in weapon_ids():
        m = weapon_unlock_stage(wid)
        if m > 0 and m - window < stage <= m:
            return wid
    owned = [w for w in weapon_ids() if weapon_unlock_stage(w) < stage]
    return owned[(stage * 3) % len(owned)]


def stage_rewards(stage: int, difficulty: str, cleared: bool, first_clear: bool, used_weapon: str) -> dict:
    e = config()["economy"]
    d = difficulty_info(difficulty)
    full = first_clear_gold(stage) * float(d["gold_x"])
    out = {"gold": 0, "shards": {}, "gems": 0, "items": {}}
    if cleared and first_clear:
        out["gold"] = int(round(full))
        out["shards"] = {reward_weapon(stage): first_clear_shards(stage) * int(d["shards_x"])}
        out["gems"] = int(d["gems"]) + (int(d["boss_gems"]) if is_checkpoint(stage) else 0)
        if has_boss(stage):
            out["items"] = {str(config()["boss_chest"][difficulty]): 1}
    elif cleared:
        out["gold"] = int(round(full * float(e["replay_ratio"])))
        if used_weapon:
            out["shards"] = {used_weapon: int(config()["shards"]["replay"]) * int(d["shards_x"])}
    else:
        out["gold"] = int(round(full * float(e["fail_ratio"])))
    return out


def upgrade_cost(level: int) -> int:
    """砲台從 level 升到 level+1 要花的金幣。"""
    e = config()["economy"]
    return int(round(float(e["upgrade_cost_base"]) * float(e["upgrade_cost_growth"]) ** (level - 1)))


def turret_multiplier(level: int) -> float:
    return float(config()["economy"]["turret_damage_per_level"]) ** (level - 1)


def turret_level_max() -> int:
    """攻擊（砲台等級）的滿級：和暴擊、攻速共用 training 的最後一段。"""
    return training_max()


def training_max() -> int:
    """角色頁三項修煉（攻擊、暴擊、攻速）共用的滿級。"""
    return int(config()["training"]["steps"][-1]["level"])


def training_cap(cleared: int) -> int:
    """普通難度打過第 cleared 關時，目前開放到幾級。"""
    cap = 0
    for s in config()["training"]["steps"]:
        if cleared >= int(s["stage"]):
            cap = int(s["level"])
    return cap


# --- 武器 ----------------------------------------------------------------------

def weapon_ids() -> list:
    return list(config()["weapons"].keys())


def weapon_rarity(wid: str) -> str:
    return str(config()["weapons"].get(wid, {}).get("rarity", "green"))


def weapon_unlock_stage(wid: str) -> int:
    return int(config()["weapons"].get(wid, {}).get("unlock_stage", 999999))


def weapon_unlock_shards(wid: str) -> int:
    if weapon_unlock_stage(wid) <= 0:
        return 0
    return int(config()["shards"]["unlock"][weapon_rarity(wid)])


def weapon_level_max() -> int:
    return int(config()["weapon_levels"]["max"])


def weapon_multiplier(level: int) -> float:
    return 1.0 + float(config()["weapon_levels"]["damage_per_level"]) * (max(1, level) - 1)


def weapon_upgrade_shards(wid: str, level: int) -> int:
    wl = config()["weapon_levels"]
    costs = wl["shards"]
    if level < 1 or level > len(costs):
        return 0
    return max(1, int(round(float(costs[level - 1]) * float(wl["rarity_shards_x"][weapon_rarity(wid)]))))


def gold_per_missing_shard(highest_cleared: int) -> int:
    return max(1, int(round(shard_gold_value(highest_cleared) * float(config()["weapon_levels"]["gold_per_missing_shard_x"]))))


def new_weapons_state() -> dict:
    return {w: {"level": 1 if weapon_unlock_shards(w) == 0 else 0, "shards": 0} for w in weapon_ids()}


def add_shards(weapons: dict, wid: str, amount: int) -> list:
    """收到碎片：還沒擁有且碎片集滿 → 得到武器（1 級）。回傳新得到的武器。"""
    got = []
    if wid not in config()["weapons"] or amount <= 0:
        return got
    w = weapons.get(wid, {"level": 0, "shards": 0})
    w["shards"] = int(w.get("shards", 0)) + amount
    need = weapon_unlock_shards(wid)
    if int(w.get("level", 0)) <= 0 and int(w["shards"]) >= need:
        w["shards"] = int(w["shards"]) - need
        w["level"] = 1
        got.append(wid)
    weapons[wid] = w
    return got


def _spend_shards(weapons: dict) -> None:
    while True:
        best = ""
        for wid, w in weapons.items():
            lv = int(w["level"])
            if lv <= 0 or lv >= weapon_level_max():
                continue
            if int(w["shards"]) < weapon_upgrade_shards(wid, lv):
                continue
            if best == "" or lv < int(weapons[best]["level"]):
                best = wid
        if best == "":
            return
        bw = weapons[best]
        bw["shards"] = int(bw["shards"]) - weapon_upgrade_shards(best, int(bw["level"]))
        bw["level"] = int(bw["level"]) + 1


@lru_cache(maxsize=1)
def _progress() -> dict:
    weapons = new_weapons_state()
    cache = {}
    for s in range(1, max_stage() + 2):
        cache[s] = {w: int(v["level"]) for w, v in weapons.items()}
        add_shards(weapons, reward_weapon(s), first_clear_shards(s))
        _spend_shards(weapons)
    return cache


def expected_weapons(stage: int) -> dict:
    return dict(_progress()[min(max(1, stage), max_stage() + 1)])


def expected_weapon_level(stage: int) -> int:
    levels = [lv for lv in expected_weapons(stage).values() if lv > 0]
    return max(1, int(round(sum(levels) / max(1, len(levels)))))


def power_level(turret_level: int, weapon_level: int) -> float:
    per = float(config()["economy"]["turret_damage_per_level"])
    return turret_level + math.log(weapon_multiplier(weapon_level)) / math.log(per)


def recommended_power(stage: int, difficulty: str = "normal") -> float:
    per = float(config()["economy"]["turret_damage_per_level"])
    p = power_level(expected_turret_level(stage), expected_weapon_level(stage))
    # power_extra：怪物變快、多出來的機制，血量倍率算不到的部分（由模擬校準）
    info = difficulty_info(difficulty)
    return p + math.log(float(info["hp_x"])) / math.log(per) + float(info.get("power_extra", 0))


@lru_cache(maxsize=512)
def expected_turret_level(stage: int) -> int:
    level, gold = 1, 0
    for s in range(1, stage):
        gold += first_clear_gold(s)
        while level < turret_level_max() and gold >= upgrade_cost(level):
            gold -= upgrade_cost(level)
            level += 1
    return level


# --- 防作弊 --------------------------------------------------------------------

def track_lengths(layout_name: str, rows: int) -> list:
    entry = baked().get(layout_name, {})
    return entry.get(str(rows), entry.get("*", [7000.0]))


def min_clear_seconds(stage: int, difficulty: str = "normal", variant: dict | None = None) -> float:
    """最後一隻怪物進場的最快時間 × 寬限比例。再強也不可能比這個快。"""
    p = stage_params(stage, difficulty, variant)
    tracks = layouts()[p["layout"]]["tracks"]
    assign = assign_tracks(int(p["cells"]), [float(t["share"]) for t in tracks])
    last_index = [-1] * len(tracks)
    for t, k in assign:
        last_index[t] = max(last_index[t], k)
    lengths = track_lengths(p["layout"], int(p["rows"]))
    ac = config()["anti_cheat"]
    fast = float(p["speed"]) * float(ac["max_speed_x"])
    rush_speed = 900.0
    worst = 0.0
    for t, tdef in enumerate(tracks):
        off = float(p["spacing"]) * max(0, last_index[t]) + float(tdef.get("delay", 0.0))
        rush_len = float(p["rush_ratio"]) * float(lengths[min(t, len(lengths) - 1)])
        secs = min(off, rush_len) / rush_speed + max(0.0, off - rush_len) / fast
        worst = max(worst, secs)
    return worst * float(ac["min_time_ratio"])


# --- 每日商店 ------------------------------------------------------------------

def shard_gold_value(highest_cleared: int) -> float:
    return float(config()["shop"]["shard_price_x"]) * first_clear_gold(max(1, highest_cleared))


def fnv1a32(text: str) -> int:
    h = 2166136261
    for b in text.encode("utf-8"):
        h = ((h ^ b) * 16777619) & 0xFFFFFFFF
    return h


def upcoming_weapon(owned: list) -> str:
    best = ""
    for wid in weapon_ids():
        if wid in owned:
            continue
        if best == "" or weapon_unlock_stage(wid) < weapon_unlock_stage(best):
            best = wid
    return best


def shop_offers(player_id: str, day: str, highest_cleared: int, owned: list) -> list:
    sh = config()["shop"]
    mine = [w for w in weapon_ids() if w in owned] or ["cannon"]
    nxt = upcoming_weapon(owned)
    unit = shard_gold_value(highest_cleared)
    out = []
    for slot in sh["slots"]:
        sid = str(slot["id"])
        if slot.get("upcoming"):
            if not nxt:
                continue
            weapon = nxt
        else:
            weapon = mine[fnv1a32(f"{player_id}|{day}|{sid}") % len(mine)]
        offer = {
            "slot": sid,
            "weapon": weapon,
            "shards": int(slot["shards"]),
            "currency": str(slot["currency"]),
            "limit": int(slot["limit"]),
        }
        if offer["currency"] == "gems":
            offer["price"] = int(slot["gems"])
        else:
            rx = float(config()["rarities"]["shop_price_x"][weapon_rarity(weapon)])
            offer["price"] = max(1, int(round(int(slot["shards"]) * unit * float(slot["price_x"]) * rx)))
        out.append(offer)
    for slot in sh.get("item_slots", []):
        item = str(slot["item"])
        offer = {"slot": str(slot["id"]), "item": item, "weapon": "", "shards": 0,
                 "currency": str(slot["currency"]), "limit": int(slot["limit"])}
        if offer["currency"] == "gems":
            offer["price"] = int(slot["gems"])
        else:
            offer["price"] = max(1, int(round(unit * float(slot["price_x"]))))
        if item == "gold":
            offer["gold"] = int(round(first_clear_gold(max(1, highest_cleared)) * float(slot["gold_x"])))
        out.append(offer)
    return out


def item_info(item_id: str) -> dict:
    return config()["items"].get(item_id, {})


# --- 每日挑戰 -------------------------------------------------------------
# 每天（UTC）一關：用玩家普通難度打到的進度當關卡、換成當天的路線和 2 種機制，
# 一天只領一次獎勵（寶石、金幣、碎片）。沒解鎖回傳空字典。

def challenge_config() -> dict:
    return config()["challenge"]


def challenge_info(day: str, highest: int) -> dict:
    c = challenge_config()
    if highest < int(c["unlock_stage"]):
        return {}
    stage = max(1, min(int(highest), max_stage()))
    if is_checkpoint(stage):
        stage -= 1
    pool = c["layouts"]
    lay = str(pool[fnv1a32("chal-l|" + day) % len(pool)])
    unlocked = [str(m) for m in config()["mechanics"]["order"] if stage >= int(mechanic(m)["from"])]
    if not unlocked:
        unlocked = [str(config()["mechanics"]["order"][0])]
    mechs = []
    h = fnv1a32("chal-m|" + day)
    for k in range(min(int(c["mechanics"]), len(unlocked))):
        left = [x for x in unlocked if x not in mechs]
        mechs.append(left[(h >> (k * 5)) % len(left)])
    weapon = reward_weapon(stage)
    return {
        "day": day,
        "stage": stage,
        "layout": lay,
        "mechanics": mechs,
        "rewards": {
            "gold": int(round(first_clear_gold(stage) * float(c["gold_x"]))),
            "gems": int(c["gems"]),
            "shards": {weapon: int(c["shards"])},
        },
    }


def challenge_params(info: dict) -> dict:
    p = stage_params(int(info["stage"]), "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})
    p["challenge"] = True
    return p


def challenge_min_seconds(info: dict) -> float:
    return min_clear_seconds(int(info["stage"]), "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})


# --- 團隊討伐（非同步：隊員各自打，傷害加到同一條血條）------------------------------
# 討伐的等級、血量、機制、傷害上限、獎勵都由伺服器用這些函式算；遊戲端用同一套（平衡一致性測試會比對）
# 只是為了畫出同樣的怪物鏈。

def raid_config() -> dict:
    return config()["raid"]


def raid_info(seed: str, level: int, phase: int = 1) -> dict:
    """一場討伐的內容：seed 由伺服器建立討伐時產生，level 是隊員的平均普通進度。"""
    c = raid_config()
    level = max(1, min(int(level), max_stage()))
    pool = c["layouts"]
    lay = str(pool[fnv1a32("raid-l|" + seed) % len(pool)])
    unlocked = [str(m) for m in config()["mechanics"]["order"] if level >= int(mechanic(m)["from"])]
    mechs = []
    h = fnv1a32("raid-m|" + seed)
    for k in range(min(int(c["mechanics"]), len(unlocked))):
        left = [x for x in unlocked if x not in mechs]
        mechs.append(left[(h >> (k * 5)) % len(left)])
    boss = raid_boss(seed)
    p2 = str(boss.get("phase2", c["phase2_mechanic"]))
    if int(phase) >= 2 and p2 not in mechs:
        mechs.append(p2)
    return {"seed": seed, "level": level, "layout": lay, "mechanics": mechs, "phase": int(phase), "boss": str(boss.get("id", ""))}


def raid_boss(seed: str) -> dict:
    """0.12.6：這場討伐是哪一隻巨獸（五隻輪替，依 seed 決定，和客戶端一樣）。"""
    bosses = raid_config().get("bosses", [])
    if not bosses:
        return {}
    return bosses[fnv1a32("raid-b|" + seed) % len(bosses)]


def raid_params(info: dict) -> dict:
    """討伐的怪物鏈：同等級關卡的怪物排 cells_x 次，最前面是血很厚的討伐巨獸。"""
    c = raid_config()
    level = int(info["level"])
    p = stage_params(level, "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})
    n = len(p["hps"])
    reps = int(c["cells_x"])
    hps, kinds, chests = [], [], []
    for r in range(reps):
        hps += [int(round(h * (1.0 + 0.15 * r))) for h in p["hps"]]
        kinds += list(p["kinds"])
        chests += [i + r * n for i in p["chests"]]
    kinds = ["normal" if k == "boss" else k for k in kinds]
    kinds[0] = "boss"
    hps[0] = max(1, int(round(sum(p["hps"]) / n * float(c["boss_hp_x"]))))
    p.update({"cells": len(hps), "hps": hps, "kinds": kinds, "chests": [i for i in chests if i != 0],
              "checkpoint": False, "boss": True, "raid": True})
    bid = str(info.get("boss", ""))
    if bid:
        p["raid_boss"] = bid
        p["boss_art"] = "raid_boss_%s%s" % (bid, "_p2" if int(info.get("phase", 1)) >= 2 else "")
        p["bg_art"] = "raid_bg_" + bid
        p["boss_radius"] = float(c.get("boss_radius", 0.0))
        for b in c.get("bosses", []):
            if str(b["id"]) == bid:
                p["elements"] = stage_elements(level, str(b.get("element", "")))
    return p


def raid_expected_damage(level: int) -> float:
    """照正常進度的玩家，一場討伐（attempt_seconds 秒）大約打出多少傷害（用模擬校準 expected_damage_x）。"""
    p = stage_params(max(1, int(level)), "normal")
    return float(raid_config()["expected_damage_x"]) * float(sum(p["hps"]))


def raid_hp(level: int, members: int) -> int:
    c = raid_config()
    m = max(int(c["min_members"]), int(members))
    return int(round(raid_expected_damage(level) * int(c["attempts_per_day"]) * int(c["days"]) * m * float(c["fill"])))


def raid_damage_cap(level: int, power: float, seconds: float) -> int:
    """一場討伐最多承認多少傷害：依玩家戰力和實際經過時間算，超過的部分不算。"""
    c = raid_config()
    per = float(config()["economy"]["turret_damage_per_level"])
    rate = raid_expected_damage(level) / float(c["attempt_seconds"])
    rate *= per ** (float(power) - recommended_power(level, "normal"))
    secs = max(0.0, min(float(seconds), float(c["attempt_seconds"]) + 5.0))
    return int(rate * secs * float(c["damage_cap_x"]))


def raid_rewards(level: int, outcome: str, top: bool, progress: float = 1.0) -> dict:
    """outcome：kill（打倒）或 expire（期限到沒打倒，金幣依血條進度 progress 給，至少 20%）。top：傷害第一名多一個稀有寶箱。"""
    r = raid_config()["rewards"]
    base = r["kill" if outcome == "kill" else "expire"]
    items = dict(base.get("items", {}))
    if top and outcome == "kill":
        for k, v in r["top"]["items"].items():
            items[k] = items.get(k, 0) + int(v)
    ratio = 1.0 if outcome == "kill" else max(0.2, min(1.0, float(progress)))
    return {"gold": int(round(first_clear_gold(level) * float(base["gold_x"]) * ratio)), "gems": int(base.get("gems", 0)), "items": items}
