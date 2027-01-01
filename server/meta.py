"""第七階段的養成與經濟規則（伺服器端）。

和遊戲端 scripts/core/meta.gd 一一對應（同名函式、同一份 data/balance.json），存檔欄位說明也在那邊。
隨機的部分用傳進來的 rng（只用 randint(a, b)）：正式用 random.Random，一致性測試用 DetRng，
兩端同一串呼叫順序，結果完全一樣（server/tests/test_meta_parity.py）。
"""
from __future__ import annotations

import datetime
import math

import balance
import progression

RARITY_ORDER = ["green", "blue", "red", "purple", "gold"]


def cfg(key: str):
    return balance.config()[key]


def rnd(x: float) -> int:
    return int(round(x))


def add_items(profile: dict, items: dict) -> None:
    bag = profile.setdefault("items", {})
    for k, n in dict(items).items():
        bag[str(k)] = int(bag.get(str(k), 0)) + int(n)


def ensure(profile: dict) -> None:
    if not isinstance(profile.get("energy"), dict):
        profile["energy"] = {"value": int(cfg("energy")["max"]), "at": 0}
    profile.setdefault("tickets", 0)
    if not isinstance(profile.get("character"), dict):
        profile["character"] = {}
    ch = profile["character"]
    for k in ("crit", "haste"):
        ch.setdefault(k, 0)
    # 0.13.8：三項修煉同一個滿級，暴擊、攻速從 40 級改成 300 級。舊等級換算一次（進位，能力只會一樣或多一點點）
    if int(ch.get("train_v", 1)) < 2:
        for k in ("crit", "haste"):
            ch[k] = stat_from_legacy(int(ch[k]))
        ch["train_v"] = 2
    ch.setdefault("skin", "commander")
    if not isinstance(ch.get("skins"), list):
        ch["skins"] = []
    for k, v in cfg("skins").items():
        if v.get("free", False) and k not in ch["skins"]:
            ch["skins"].append(k)
    if not isinstance(profile.get("pets"), dict):
        profile["pets"] = {}
    pets = profile["pets"]
    if not isinstance(pets.get("owned"), dict):
        pets["owned"] = {}
    if not isinstance(pets.get("slots"), list):
        pets["slots"] = ["", ""]
    if not isinstance(profile.get("loadout"), list):
        profile["loadout"] = ["", ""]
    if not isinstance(profile.get("gear"), dict):
        profile["gear"] = {}
    gear = profile["gear"]
    gear.setdefault("next_id", 1)
    if not isinstance(gear.get("bag"), list):
        gear["bag"] = []
    if not isinstance(gear.get("equipped"), dict):
        gear["equipped"] = {}
    for k in ("dungeons", "hall", "stage_best", "stage_claims", "shop2"):
        if not isinstance(profile.get(k), dict):
            profile[k] = {}
    # 0.13：舊裝備補上 seed（決定屬性和隨機增益）
    for it in gear["bag"]:
        if "seed" not in it:
            it["seed"] = gear_seed_for(profile, int(it["uid"]))
    if not isinstance(profile.get("skills"), dict):
        profile["skills"] = {}
    sk = profile["skills"]
    if not isinstance(sk.get("levels"), dict):
        sk["levels"] = {}
    for e in balance.elements():
        if not isinstance(sk["levels"].get(e), list):
            sk["levels"][e] = [0, 0, 0, 0, 0, 0]
    sk.setdefault("active", "")


def pick_weighted(weights: dict, rng) -> str:
    total = sum(int(weights.get(k, 0)) for k in RARITY_ORDER)
    if total <= 0:
        return "green"
    r = rng.randint(1, total)
    for k in RARITY_ORDER:
        r -= int(weights.get(k, 0))
        if r <= 0:
            return k
    return "gold"


def week_of(day: str) -> str:
    """以 2026-01-05（星期一）起算的第幾週（UTC），每週一 0 點換週。"""
    d = datetime.datetime(int(day[0:4]), int(day[4:6]), int(day[6:8]), tzinfo=datetime.timezone.utc)
    return str(int(math.floor((int(d.timestamp()) - 1767571200) / 604800.0)))


# --- 體力 -------------------------------------------------------------------

def energy_now(profile: dict, now: int) -> int:
    ensure(profile)
    e = profile["energy"]
    c = cfg("energy")
    cap = int(c["max"])
    v = int(e.get("value", cap))
    if v >= cap:
        return v
    at = int(e.get("at", now))
    gained = max(0, (now - at) // int(c["regen_seconds"]))
    return min(cap, v + gained)


def energy_next_seconds(profile: dict, now: int) -> int:
    c = cfg("energy")
    if energy_now(profile, now) >= int(c["max"]):
        return 0
    at = int(profile["energy"].get("at", now))
    per = int(c["regen_seconds"])
    return per - (now - at) % per


def _energy_set(profile: dict, now: int, value: int) -> None:
    c = cfg("energy")
    cur = energy_now(profile, now)
    e = profile["energy"]
    at = int(e.get("at", now))
    per = int(c["regen_seconds"])
    new_at = now
    if cur < int(c["max"]):
        new_at = at + ((now - at) // per) * per
    e["value"] = max(0, value)
    e["at"] = new_at


def energy_add(profile: dict, now: int, amount: int) -> None:
    _energy_set(profile, now, energy_now(profile, now) + amount)


def stage_energy_cost(stage: int, difficulty: str) -> int:
    c = cfg("energy")
    if difficulty == "normal" and stage <= int(c["free_until_stage"]):
        return 0
    return int(c["stage_cost"])


def energy_spend(profile: dict, now: int, amount: int) -> str:
    if amount <= 0:
        return ""
    cur = energy_now(profile, now)
    if cur < amount:
        return "not_enough_energy"
    _energy_set(profile, now, cur - amount)
    return ""


def energy_refill(profile: dict, now: int, day: str) -> dict:
    ensure(profile)
    r = cfg("energy")["refill"]
    s = _shop_state(profile, day)
    if int(s.get("refills", 0)) >= int(r["daily_limit"]):
        return {"error": "sold_out"}
    if int(profile.get("gems", 0)) < int(r["gems"]):
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile["gems"]) - int(r["gems"])
    s["refills"] = int(s.get("refills", 0)) + 1
    energy_add(profile, now, int(r["amount"]))
    return {"error": "", "energy": int(r["amount"])}


# --- 指揮官能力、造型 -------------------------------------------------------

def stat_from_legacy(level: int) -> int:
    """舊制（滿級 40）的暴擊、攻速等級換成現在的等級：進位，所以能力不會變低。"""
    old_max = int(cfg("training")["legacy_stat_max"])
    return (max(0, min(level, old_max)) * balance.training_max() + old_max - 1) // old_max


def stat_cost(stat: str, level: int) -> int:
    s = cfg("character")["stats"][stat]
    return max(1, rnd(float(s["cost_base"]) * float(s["cost_growth"]) ** level))


def stat_value(stat: str, level: int) -> float:
    """暴擊、攻速在這個等級給多少加成（滿級＝max_value）。"""
    return float(cfg("character")["stats"][stat]["max_value"]) * level / balance.training_max()


def train_level(profile: dict, stat: str) -> int:
    """三項修煉（attack＝砲台等級、crit、haste）目前的等級。"""
    if stat == "attack":
        return int(profile.get("turret_level", 1))
    return int(profile["character"].get(stat, 0))


def train_cost(stat: str, level: int) -> int:
    return balance.upgrade_cost(level) if stat == "attack" else stat_cost(stat, level)


def train_plan(profile: dict, stat: str, count: int) -> dict:
    """想一次升 count 級，實際能升幾級、總共多少金幣（金幣或上限不夠就升到能升的為止）。
    一級都升不了時 error 是原因（max_level／level_locked／not_enough_gold），cost 是下一級的價格。"""
    ensure(profile)
    if stat != "attack" and stat not in cfg("character")["stats"]:
        return {"error": "bad_stat", "n": 0, "cost": 0}
    lv = train_level(profile, stat)
    if lv >= balance.training_max():
        return {"error": "max_level", "n": 0, "cost": 0}
    cap = balance.training_cap(int(profile.get("progress", {}).get("normal", 0)))
    if lv >= cap:
        return {"error": "level_locked", "n": 0, "cost": 0}
    gold = int(profile.get("gold", 0))
    n = cost = 0
    while n < max(1, count) and lv + n < cap:
        c = train_cost(stat, lv + n)
        if cost + c > gold:
            break
        cost += c
        n += 1
    if n == 0:
        return {"error": "not_enough_gold", "n": 0, "cost": train_cost(stat, lv)}
    return {"error": "", "n": n, "cost": cost}


def train(profile: dict, stat: str, count: int = 1) -> dict:
    plan = train_plan(profile, stat, count)
    if plan["error"]:
        return {"error": plan["error"]}
    lv = train_level(profile, stat) + plan["n"]
    profile["gold"] = int(profile["gold"]) - plan["cost"]
    if stat == "attack":
        profile["turret_level"] = lv
    else:
        profile["character"][stat] = lv
    return {"error": "", "level": lv, "n": plan["n"]}


def upgrade_stat(profile: dict, stat: str, count: int = 1) -> dict:
    if stat == "attack":  # 攻擊走 app.apply_upgrade（要記每日任務）
        return {"error": "bad_stat"}
    return train(profile, stat, count)


SKIN_STATS = ("attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x", "cd_x", "counter_x",
              "elem_fire", "elem_water", "elem_wind", "elem_earth", "elem_thunder")


def _add_stats(into: dict, stats: dict) -> None:
    for k, v in stats.items():
        into[k] = float(into.get(k, 0.0)) + float(v)


def skin_own_total(profile: dict) -> dict:
    """收藏加成：擁有的每一套造型都算，沒穿也算。"""
    ensure(profile)
    out: dict = {}
    for k in profile["character"]["skins"]:
        _add_stats(out, cfg("skins").get(str(k), {}).get("own", {}))
    return out


def skin_total(profile: dict) -> dict:
    """造型的全部加成＝收藏加成＋身上這套的穿戴加成。"""
    out = skin_own_total(profile)
    _add_stats(out, cfg("skins").get(str(profile["character"].get("skin", "commander")), {}).get("wear", {}))
    return out


def buy_skin(profile: dict, skin: str) -> dict:
    ensure(profile)
    skins = cfg("skins")
    if skin not in skins:
        return {"error": "bad_skin"}
    ch = profile["character"]
    if skin in ch["skins"]:
        return {"error": "already_owned"}
    price = skins[skin]["price"]
    if "tickets" in price:
        return {"error": "exchange_only"}
    gems = int(price.get("gems", 0))
    if int(profile.get("gems", 0)) < gems:
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile.get("gems", 0)) - gems
    ch["skins"].append(skin)
    return {"error": "", "skin": skin}


def equip_skin(profile: dict, skin: str) -> dict:
    ensure(profile)
    ch = profile["character"]
    if skin not in ch["skins"]:
        return {"error": "not_owned"}
    ch["skin"] = skin
    return {"error": ""}


# --- 寵物 -------------------------------------------------------------------

def pet_info(pet: str) -> dict:
    return cfg("pets")["list"].get(pet, {})


def pet_ids() -> list:
    return list(cfg("pets")["list"].keys())


def pet_level_cost(level: int) -> int:
    p = cfg("pets")
    return max(1, rnd(float(p["level_cost_base"]) * float(p["level_cost_growth"]) ** (level - 1)))


def pet_power(pet: str, level: int, star: int) -> float:
    p = cfg("pets")
    r = str(pet_info(pet).get("rarity", "green"))
    return float(p["rarity_x"][r]) * (1.0 + float(p["level_x"]) * (level - 1)) * (1.0 + float(p["star_x"]) * (star - 1))


def pet_slots_open(profile: dict) -> int:
    best = int(profile.get("progress", {}).get("normal", 0))
    return sum(1 for s in cfg("pets")["slots"] if best >= int(s))


def hatch(profile: dict, egg: str, rng, day: str) -> dict:
    ensure(profile)
    eggs = cfg("pets")["eggs"]
    if egg not in eggs:
        return {"error": "bad_item"}
    bag = profile.setdefault("items", {})
    if int(bag.get(egg, 0)) <= 0:
        return {"error": "no_item"}
    bag[egg] = int(bag[egg]) - 1
    if int(bag[egg]) <= 0:
        del bag[egg]
    rarity = pick_weighted(eggs[egg], rng)
    pool = [pid for pid in pet_ids() if str(pet_info(pid)["rarity"]) == rarity]
    pet = pool[rng.randint(0, len(pool) - 1)]
    owned = profile["pets"]["owned"]
    is_new = pet not in owned
    if is_new:
        owned[pet] = {"level": 1, "star": 1, "copies": 0}
        _auto_slot(profile, pet)
    else:
        owned[pet]["copies"] = int(owned[pet].get("copies", 0)) + 1
    progression.track(profile, "eggs", 1, day)
    return {"error": "", "pet": pet, "new": is_new, "rarity": rarity}


def _auto_slot(profile: dict, pet: str) -> None:
    slots = profile["pets"]["slots"]
    for i in range(min(len(slots), pet_slots_open(profile))):
        if str(slots[i]) == "":
            slots[i] = pet
            return


def upgrade_pet(profile: dict, pet: str) -> dict:
    ensure(profile)
    owned = profile["pets"]["owned"]
    if pet not in owned:
        return {"error": "not_owned"}
    lv = int(owned[pet]["level"])
    if lv >= int(cfg("pets")["level_max"]):
        return {"error": "max_level"}
    cost = pet_level_cost(lv)
    if int(profile.get("gold", 0)) < cost:
        return {"error": "not_enough_gold"}
    profile["gold"] = int(profile["gold"]) - cost
    owned[pet]["level"] = lv + 1
    return {"error": "", "level": lv + 1}


def star_up_pet(profile: dict, pet: str) -> dict:
    ensure(profile)
    owned = profile["pets"]["owned"]
    if pet not in owned:
        return {"error": "not_owned"}
    star = int(owned[pet]["star"])
    p = cfg("pets")
    if star >= int(p["star_max"]):
        return {"error": "max_level"}
    need = int(p["star_copies"][star - 1])
    if int(owned[pet].get("copies", 0)) < need:
        return {"error": "not_enough_copies"}
    owned[pet]["copies"] = int(owned[pet]["copies"]) - need
    owned[pet]["star"] = star + 1
    return {"error": "", "star": star + 1}


def set_pet_slot(profile: dict, slot: int, pet: str) -> dict:
    ensure(profile)
    if slot < 0 or slot >= pet_slots_open(profile):
        return {"error": "slot_locked"}
    slots = profile["pets"]["slots"]
    if pet != "" and pet not in profile["pets"]["owned"]:
        return {"error": "not_owned"}
    for i in range(len(slots)):
        if pet != "" and str(slots[i]) == pet:
            slots[i] = ""
    slots[slot] = pet
    return {"error": ""}


# --- 副武器（0.12：多武器上陣，和 scripts/core/meta.gd 一致）--------------------

def weapon_slots_open(profile: dict) -> int:
    best = int(profile.get("progress", {}).get("normal", 0))
    return sum(1 for s in cfg("weapon_slots")["stages"] if best >= int(s))


def owns_weapon(profile: dict, weapon: str) -> bool:
    return int(profile.get("weapons", {}).get(weapon, {}).get("level", 0)) > 0


def set_weapon_slot(profile: dict, slot: int, weapon: str) -> dict:
    ensure(profile)
    if slot < 0 or slot >= weapon_slots_open(profile):
        return {"error": "slot_locked"}
    if weapon != "" and not owns_weapon(profile, weapon):
        return {"error": "weapon_locked"}
    if weapon != "" and weapon == str(profile.get("selected_weapon", "")):
        return {"error": "is_main"}
    slots = profile["loadout"]
    while len(slots) < 2:
        slots.append("")
    for i in range(len(slots)):
        if weapon != "" and str(slots[i]) == weapon:
            slots[i] = ""
    slots[slot] = weapon
    return {"error": ""}


def drop_from_loadout(profile: dict, weapon: str) -> None:
    ensure(profile)
    slots = profile["loadout"]
    for i in range(len(slots)):
        if str(slots[i]) == weapon:
            slots[i] = ""


def battle_subs(profile: dict) -> list:
    ensure(profile)
    out = []
    main = str(profile.get("selected_weapon", ""))
    slots = profile["loadout"]
    for i in range(min(len(slots), weapon_slots_open(profile))):
        wid = str(slots[i])
        if wid == "" or wid == main or not owns_weapon(profile, wid):
            continue
        out.append({"id": wid, "level": int(profile["weapons"][wid]["level"])})
    return out


# --- 裝備 -------------------------------------------------------------------

def gear_stat_value(slot: str, rarity: str, level: int) -> float:
    e = cfg("equipment")
    base = float(e["base"][slot][RARITY_ORDER.index(rarity)])
    return base * (1.0 + float(e["level_x"]) * (level - 1))


def gear_level_max(rarity: str) -> int:
    return int(cfg("equipment")["level_max"][RARITY_ORDER.index(rarity)])


def gear_level_cost(rarity: str, level: int) -> int:
    e = cfg("equipment")
    rx = 1.0 + 0.5 * RARITY_ORDER.index(rarity)
    return max(1, rnd(float(e["level_cost_base"]) * rx * float(e["level_cost_growth"]) ** (level - 1)))


def gear_drop_table(level: int) -> dict:
    drop = cfg("equipment")["drop"]
    best = "1"
    for k in drop:
        if int(k) <= level and int(k) >= int(best):
            best = str(k)
    return drop[best]


def gear_add(profile: dict, slot: str, rarity: str) -> dict:
    ensure(profile)
    g = profile["gear"]
    item = {"uid": int(g["next_id"]), "slot": slot, "rarity": rarity, "level": 1}
    item["seed"] = gear_seed_for(profile, int(item["uid"]))
    g["next_id"] = int(g["next_id"]) + 1
    g["bag"].append(item)
    if int(g["equipped"].get(slot, 0)) == 0:
        g["equipped"][slot] = int(item["uid"])
    return item


def gear_roll(profile: dict, level: int, rng) -> dict:
    slots = cfg("equipment")["slots"]
    slot = str(slots[rng.randint(0, len(slots) - 1)])
    rarity = pick_weighted(gear_drop_table(level), rng)
    return gear_add(profile, slot, rarity)


def gear_seed_for(profile: dict, uid: int) -> int:
    return balance.fnv1a32("gear|%s|%d" % (str(profile.get("player_id", "")), uid))


def gear_element(it: dict) -> str:
    order = balance.elements()
    return str(order[int(it.get("seed", 0)) % len(order)])


def _snapped(x: float, step: float) -> float:
    return math.floor(x / step + 0.5) * step


def gear_bonuses(it: dict) -> list:
    """隨機增益：條數＝稀有度（綠 1 … 金 5），同一件不重複；數值隨等級提高（和客戶端一樣）。"""
    e = cfg("equipment")
    pool = e["bonus_pool"]
    keys = list(pool.keys())
    ri = RARITY_ORDER.index(str(it["rarity"]))
    tier = float(e["tier_x"][ri])
    lv_x = 1.0 + float(e["level_x"]) * 0.5 * (int(it.get("level", 1)) - 1)
    seed = int(it.get("seed", 0))
    used, out = [], []
    for k in range(ri + 1):
        h = balance.fnv1a32("gb|%d|%d" % (seed, k))
        idx = h % len(keys)
        while idx in used:
            idx = (idx + 1) % len(keys)
        used.append(idx)
        roll = 0.6 + 0.4 * float((h >> 8) % 1000) / 999.0
        stat = str(keys[idx])
        out.append({"stat": stat, "value": _snapped(float(pool[stat]) * tier * roll * lv_x, 0.0001)})
    return out


def gear_salvage_gold(it: dict) -> int:
    e = cfg("equipment")
    ri = RARITY_ORDER.index(str(it["rarity"]))
    spent = sum(gear_level_cost(str(it["rarity"]), lv) for lv in range(1, int(it["level"])))
    return int(e["salvage_gold"][ri]) + rnd(spent * float(e["salvage_refund"]))


def salvage_gear(profile: dict, uids: list) -> dict:
    ensure(profile)
    if not uids or len(uids) > 20:
        return {"error": "bad_request"}
    g = profile["gear"]
    items = []
    for u in uids:
        it = _gear_find(profile, int(u))
        if not it or any(x is it for x in items):
            return {"error": "not_owned"}
        if int(g["equipped"].get(str(it["slot"]), 0)) == int(it["uid"]):
            return {"error": "equipped"}
        items.append(it)
    gold = 0
    for it in items:
        gold += gear_salvage_gold(it)
        g["bag"] = [x for x in g["bag"] if x is not it]
    profile["gold"] = int(profile.get("gold", 0)) + gold
    return {"error": "", "gold": gold, "count": len(items)}


def open_gear_box(profile: dict, item_id: str, rng) -> dict:
    ensure(profile)
    info = balance.item_info(item_id)
    if str(info.get("kind", "")) != "gear":
        return {"error": "bad_item"}
    bag = profile.get("items", {})
    if int(bag.get(item_id, 0)) <= 0:
        return {"error": "no_item"}
    bag[item_id] = int(bag[item_id]) - 1
    if int(bag[item_id]) <= 0:
        del bag[item_id]
    item = gear_roll(profile, dungeon_level(profile), rng)
    floor_r = RARITY_ORDER.index(str(info.get("min", "green")))
    if RARITY_ORDER.index(str(item["rarity"])) < floor_r:
        item["rarity"] = RARITY_ORDER[floor_r]
    return {"error": "", "gear": [item]}


def _gear_find(profile: dict, uid: int) -> dict:
    for it in profile["gear"]["bag"]:
        if int(it["uid"]) == uid:
            return it
    return {}


def upgrade_gear(profile: dict, uid: int) -> dict:
    ensure(profile)
    it = _gear_find(profile, uid)
    if not it:
        return {"error": "not_owned"}
    lv = int(it["level"])
    if lv >= gear_level_max(str(it["rarity"])):
        return {"error": "max_level"}
    cost = gear_level_cost(str(it["rarity"]), lv)
    if int(profile.get("gold", 0)) < cost:
        return {"error": "not_enough_gold"}
    profile["gold"] = int(profile["gold"]) - cost
    it["level"] = lv + 1
    return {"error": "", "level": lv + 1}


def equip_gear(profile: dict, uid: int) -> dict:
    ensure(profile)
    it = _gear_find(profile, uid)
    if not it:
        return {"error": "not_owned"}
    profile["gear"]["equipped"][str(it["slot"])] = uid
    return {"error": ""}


def merge_gear(profile: dict, uids: list) -> dict:
    ensure(profile)
    need = int(cfg("equipment")["merge"])
    if not isinstance(uids, list) or len(uids) != need:
        return {"error": "bad_request"}
    items = []
    for u in uids:
        it = _gear_find(profile, int(u))
        if not it or any(it is x for x in items):
            return {"error": "not_owned"}
        items.append(it)
    slot = str(items[0]["slot"])
    rarity = str(items[0]["rarity"])
    for it in items:
        if str(it["slot"]) != slot or str(it["rarity"]) != rarity:
            return {"error": "mismatch"}
    ri = RARITY_ORDER.index(rarity)
    if ri >= len(RARITY_ORDER) - 1:
        return {"error": "max_level"}
    top = 1
    was_equipped = False
    g = profile["gear"]
    for it in items:
        top = max(top, int(it["level"]))
        if int(g["equipped"].get(slot, 0)) == int(it["uid"]):
            was_equipped = True
        g["bag"] = [x for x in g["bag"] if x is not it]
    if was_equipped:
        g["equipped"][slot] = 0
    new_rarity = RARITY_ORDER[ri + 1]
    made = gear_add(profile, slot, new_rarity)
    made["level"] = min(top, gear_level_max(new_rarity))
    return {"error": "", "item": made}


# --- 戰鬥加成 ---------------------------------------------------------------

def battle_bonus(profile: dict) -> dict:
    ensure(profile)
    out = {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0,
           "pet_x": 1.0, "skill_x": 1.0, "cd_x": 1.0, "elem_x": {}, "pet_elem_x": {}, "counter_x": {}, "skill": "", "skill_evolved": False}
    ch = profile["character"]
    out["crit"] += stat_value("crit", int(ch.get("crit", 0)))
    out["rate_x"] += stat_value("haste", int(ch.get("haste", 0)))
    # 造型：冷卻、剋制、屬性武器要等裝備和技能樹算完再加
    skin = skin_total(profile)
    for k in ("attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x"):
        out[k] = float(out[k]) + float(skin.get(k, 0.0))
    g = profile["gear"]
    stat_of = cfg("equipment")["stat"]
    gsum = {"elem_x": {}}
    for slot in g["equipped"]:
        it = _gear_find(profile, int(g["equipped"][slot]))
        if not it:
            continue
        out[str(stat_of[str(it["slot"])])] += gear_stat_value(str(it["slot"]), str(it["rarity"]), int(it["level"]))
        ge = gear_element(it)
        for bonus in gear_bonuses(it):
            bs, bv = str(bonus["stat"]), float(bonus["value"])
            if bs == "elem_x":
                gsum["elem_x"][ge] = float(gsum["elem_x"].get(ge, 0.0)) + bv
            else:
                gsum[bs] = float(gsum.get(bs, 0.0)) + bv
    for pet in battle_pets(profile):
        info = pet_info(pet["id"])
        s = info["stats"]
        lv = int(pet["level"])
        role = str(info["role"])
        if role == "crit":
            out["crit"] += float(s["crit"]) + float(s["per_level"]) * (lv - 1)
        elif role == "rate":
            out["rate_x"] += float(s["rate"]) + float(s["per_level"]) * (lv - 1)
        elif role == "chest":
            out["chest_x"] += float(s["chest_x"])
    caps = cfg("equipment")["caps"]
    for k in ("attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x"):
        v = float(gsum.get(k, 0.0))
        if k in caps:
            v = min(v, float(caps[k]))
        out[k] = float(out[k]) + v
    out["cd_x"] = 1.0 - min(float(gsum.get("cd_x", 0.0)), float(caps["cd_x"])) - float(skin.get("cd_x", 0.0))
    tree = skill_bonus(profile)
    for e in balance.elements():
        out["elem_x"][e] = 1.0 + float(gsum["elem_x"].get(e, 0.0)) + float(tree["weapon"][e]) + float(skin.get("elem_" + e, 0.0))
        out["pet_elem_x"][e] = 1.0 + float(tree["pet"][e])
        out["counter_x"][e] = float(tree["counter"][e]) + float(skin.get("counter_x", 0.0))
    act = str(profile["skills"].get("active", ""))
    if act and skill_level(profile, act, 1) > 0:
        out["skill"] = act
        out["skill_evolved"] = skill_level(profile, act, 5) > 0
        out["cd_x"] = max(float(cfg("skills")["cooldown_min_x"]), float(out["cd_x"]) - float(tree["cd"][act]))
    return out


# --- 0.13 指揮官技能樹（和客戶端 Meta 一致）---------------------------------

def skill_points_total(profile: dict) -> int:
    c = cfg("skills")
    pr = profile.get("progress", {})
    return int(pr.get("normal", 0)) // int(c["points_normal"]) + int(pr.get("hard", 0)) // int(c["points_hard"]) + int(pr.get("hell", 0)) // int(c["points_hell"])


def skill_points_used(profile: dict) -> int:
    ensure(profile)
    return sum(int(v) for e in profile["skills"]["levels"] for v in profile["skills"]["levels"][e])


def skill_points_free(profile: dict) -> int:
    return skill_points_total(profile) - skill_points_used(profile)


def skill_level(profile: dict, element: str, idx: int) -> int:
    lv = profile.get("skills", {}).get("levels", {}).get(element)
    if not isinstance(lv, list) or idx < 0 or idx >= len(lv):
        return 0
    return int(lv[idx])


def skill_requires(idx: int) -> list:
    nodes = cfg("skills")["nodes"]
    if idx < 0 or idx >= len(nodes):
        return []
    return list(nodes[idx].get("requires", [idx - 1] if idx > 0 else []))


def skill_learn_check(profile: dict, element: str, idx: int) -> str:
    ensure(profile)
    nodes = cfg("skills")["nodes"]
    if element not in balance.elements() or idx < 0 or idx >= len(nodes):
        return "bad_request"
    if skill_level(profile, element, idx) >= int(nodes[idx]["max"]):
        return "max_level"
    for r in skill_requires(idx):
        if skill_level(profile, element, int(r)) <= 0:
            return "locked"
    if skill_points_free(profile) <= 0:
        return "no_points"
    return ""


def learn_skill(profile: dict, element: str, idx: int) -> dict:
    err = skill_learn_check(profile, element, idx)
    if err:
        return {"error": err}
    lv = profile["skills"]["levels"][element]
    lv[idx] = int(lv[idx]) + 1
    if str(cfg("skills")["nodes"][idx]["kind"]) == "active" and str(profile["skills"]["active"]) == "":
        profile["skills"]["active"] = element
    return {"error": "", "level": int(lv[idx]), "free": skill_points_free(profile)}


def respec_skills(profile: dict) -> dict:
    ensure(profile)
    if skill_points_used(profile) <= 0:
        return {"error": "nothing"}
    cost = int(cfg("skills")["respec_gems"])
    if int(profile.get("gems", 0)) < cost:
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile["gems"]) - cost
    for e in profile["skills"]["levels"]:
        profile["skills"]["levels"][e] = [0, 0, 0, 0, 0, 0]
    profile["skills"]["active"] = ""
    return {"error": "", "free": skill_points_free(profile)}


def set_active_skill(profile: dict, element: str) -> dict:
    ensure(profile)
    if element and skill_level(profile, element, 1) <= 0:
        return {"error": "locked"}
    profile["skills"]["active"] = element
    return {"error": ""}


def skill_bonus(profile: dict) -> dict:
    nodes = cfg("skills")["nodes"]
    out = {"weapon": {}, "pet": {}, "counter": {}, "cd": {}}
    kind_key = {"weapon": "weapon", "pet": "pet", "effect": "counter", "cooldown": "cd"}
    for e in balance.elements():
        for k in kind_key.values():
            out[k][e] = 0.0
        for i, n in enumerate(nodes):
            kind = str(n["kind"])
            if kind in kind_key:
                key = kind_key[kind]
                out[key][e] = float(out[key][e]) + float(n["value"]) * skill_level(profile, e, i)
    return out


def battle_pets(profile: dict) -> list:
    ensure(profile)
    out = []
    slots = profile["pets"]["slots"]
    for i in range(min(len(slots), pet_slots_open(profile))):
        pid = str(slots[i])
        if pid == "" or pid not in profile["pets"]["owned"]:
            continue
        p = profile["pets"]["owned"][pid]
        out.append({"id": pid, "level": int(p["level"]), "star": int(p["star"]),
                    "power": pet_power(pid, int(p["level"]), int(p["star"]))})
    return out


def pet_economy(profile: dict) -> dict:
    out = {"gold": 0.0, "egg": 0.0}
    for pet in battle_pets(profile):
        info = pet_info(pet["id"])
        s = info["stats"]
        if info["role"] == "gold":
            out["gold"] += float(s["gold"]) + float(s["per_level"]) * (int(pet["level"]) - 1)
        elif info["role"] == "egg":
            out["egg"] += float(s["egg"])
    return out


# --- 關卡進度寶箱 -----------------------------------------------------------

def stage_chest_reward(stage: int, milestone: int) -> dict:
    c = cfg("stage_chests")
    if milestone not in c["milestones"]:
        return {}
    i = c["milestones"].index(milestone)
    gold = rnd(balance.first_clear_gold(stage) * float(c["gold_x"][i]))
    gems = int(c["gems"][i])
    items = {}
    if milestone == 100:
        if balance.is_checkpoint(stage):
            gems = int(c["checkpoint_gems"])
        if stage % int(c["egg_every"]) == 0:
            items["egg_common"] = 1
    return {"gold": gold, "gems": gems, "items": items}


def record_stage_progress(profile: dict, stage: int, percent: int) -> None:
    ensure(profile)
    best = profile["stage_best"]
    key = str(stage)
    best[key] = max(int(best.get(key, 0)), min(100, max(0, percent)))


def claim_stage_chest(profile: dict, stage: int, milestone: int) -> dict:
    ensure(profile)
    reward = stage_chest_reward(stage, milestone)
    if not reward:
        return {"error": "bad_request"}
    key = str(stage)
    if int(profile["stage_best"].get(key, 0)) < milestone:
        return {"error": "not_done"}
    claims = profile["stage_claims"]
    got = list(claims.get(key, []))
    if milestone in got:
        return {"error": "already_claimed"}
    got.append(milestone)
    claims[key] = got
    _grant(profile, reward)
    return {"error": "", "reward": reward}


def _grant(profile: dict, reward: dict) -> None:
    profile["gold"] = int(profile.get("gold", 0)) + int(reward.get("gold", 0))
    profile["gems"] = int(profile.get("gems", 0)) + int(reward.get("gems", 0))
    profile["tickets"] = int(profile.get("tickets", 0)) + int(reward.get("tickets", 0))
    add_items(profile, reward.get("items", {}))


def after_battle(profile: dict, stage: int, difficulty: str, cleared: bool, kills: int, now: int, gold: int) -> dict:
    ensure(profile)
    out = {"pet_gold": 0, "items": {}, "energy_refund": 0, "percent": 0}
    if difficulty == "normal":
        cells = int(balance.stage_params(stage, "normal")["cells"])
        pct = 100 if cleared else min(99, max(0, (max(0, kills) * 100) // max(1, cells)))
        record_stage_progress(profile, stage, pct)
        out["percent"] = pct
    eco = pet_economy(profile)
    if cleared and eco["gold"] > 0.0:
        out["pet_gold"] = rnd(gold * eco["gold"])
        profile["gold"] = int(profile.get("gold", 0)) + out["pet_gold"]
    if cleared and eco["egg"] > 0.0:
        n = int(profile.get("stats", {}).get("battles", 0))
        if balance.fnv1a32("%s|egg|%d" % (str(profile.get("player_id", "")), n)) % 100 < int(eco["egg"] * 100.0):
            out["items"] = {"egg_common": 1}
            add_items(profile, out["items"])
    # 0.13：關主關（每 10 關）過關有機會掉裝備箱
    bd = cfg("equipment")["boss_drop"]
    if cleared and stage % int(bd["every"]) == 0:
        n2 = int(profile.get("stats", {}).get("battles", 0))
        if balance.fnv1a32("%s|gearbox|%d|%d" % (str(profile.get("player_id", "")), stage, n2)) % 100 < int(bd.get(difficulty, 0)):
            items = out["items"]
            items["gear_box"] = int(items.get("gear_box", 0)) + 1
            add_items(profile, {"gear_box": 1})
    if not cleared and now >= 0:
        refund = min(stage_energy_cost(stage, difficulty), int(cfg("energy")["fail_refund"]))
        if refund > 0:
            energy_add(profile, now, refund)
            out["energy_refund"] = refund
    return out


# --- 復活-------------------------------------------------------------
#
# profile["revive"] = {"battle": 開戰憑證, "paid": [{"w": 錢包, "p": 價格, "done": 用掉了沒}], "back": 退過費沒}
# 付錢 → 打 → 這場回報結果時結清。沒有等到結果（斷線、重新整理、關掉遊戲）就在下次登入時退還，
# 只退「復活後還沒再輸一次」的那幾筆：再走到終點一次、或自己放棄，那次復活就算用掉了。

def revive_price(stage: int, difficulty: str, n: int) -> dict:
    """第 n 次復活（1 起算）的價格 {"wallet", "price"}；超過次數上限回傳空字典。difficulty 是 normal／hard／hell。"""
    c = cfg("revive")
    if n < 1 or n > len(c["currency"]):
        return {}
    wallet = str(c["currency"][n - 1])
    if n == 1 and difficulty == "normal" and stage <= int(c["free_until_stage"]):
        return {"wallet": wallet, "price": 0}
    if wallet == "gems":
        base = 0
        for row in c["gems"]:
            if stage >= int(row[0]):
                base = int(row[1])
        # 進位到 5 的倍數
        return {"wallet": wallet, "price": (rnd(base * float(c["gems_difficulty_x"][difficulty]) * 10.0) + 49) // 50 * 5}
    e = cfg("economy")
    gold = float(e["first_clear_gold_base"]) * float(e["gold_growth"]) ** (stage - 1)
    p = max(int(c["gold_min"]), rnd(gold * float(c["gold_x"]) * float(balance.difficulty_info(difficulty)["gold_x"])))
    # 只留兩位有效數字，價格好讀（174 → 170）
    k = 1
    while p // k >= 100:
        k *= 10
    return {"wallet": wallet, "price": (p + k // 2) // k * k}


def revive_mode(session_difficulty: str) -> str:
    """開戰憑證上的「難度」→ 模式：stage、challenge、dungeon、hall。"""
    if ":" in session_difficulty:
        return session_difficulty.split(":", 1)[0]
    return "challenge" if session_difficulty == "challenge" else "stage"


def _revive_state(profile: dict, battle: str) -> dict:
    r = profile.get("revive")
    return r if isinstance(r, dict) and str(r.get("battle", "")) == battle else {}


def revive_pay(profile: dict, battle: str, stage: int, difficulty: str, n: int) -> dict:
    """付第 n 次復活的錢。同一場同一次重送（連點、網路重試）不會再扣。"""
    r = _revive_state(profile, battle)
    if not r:
        revive_refund(profile)  # 上一場沒打完的先退
        r = {"battle": battle, "paid": [], "back": False}
    if bool(r.get("back", False)):
        return {"error": "bad_revive"}
    paid = r["paid"]
    if 1 <= n <= len(paid):
        return {"error": "", "wallet": str(paid[n - 1]["w"]), "price": int(paid[n - 1]["p"])}
    cost = revive_price(stage, difficulty, n)
    if not cost or n != len(paid) + 1:
        return {"error": "revive_limit"}
    w = str(cost["wallet"])
    if int(profile.get(w, 0)) < int(cost["price"]):
        return {"error": "not_enough_" + w}
    profile[w] = int(profile.get(w, 0)) - int(cost["price"])
    paid.append({"w": w, "p": int(cost["price"]), "done": False})
    profile["revive"] = r
    return {"error": "", "wallet": w, "price": int(cost["price"])}


def revive_done(profile: dict, battle: str, k: int) -> None:
    """前 k 次復活已經用掉（又走到終點、或自己放棄離開），之後不退。"""
    r = _revive_state(profile, battle)
    if r and not bool(r.get("back", False)):
        for e in r["paid"][:max(0, k)]:
            e["done"] = True


def revive_settle(profile: dict, battle: str, used: int) -> dict:
    """這場回報結果：真的復活了 used 次。付了卻沒復活成的退還；登入時退過、這場卻打完了的補扣（最多扣到 0）。"""
    out = {"gold": 0, "gems": 0}
    r = _revive_state(profile, battle)
    if not r:
        return out
    paid = r["paid"]
    used = min(max(0, used), len(paid))
    for i, e in enumerate(paid):
        if bool(e.get("done", False)):
            continue
        w, p = str(e["w"]), int(e["p"])
        if bool(r.get("back", False)):
            if i < used:
                profile[w] = max(0, int(profile.get(w, 0)) - p)
        elif i >= used:
            profile[w] = int(profile.get(w, 0)) + p
            out[w] += p
    st = profile.setdefault("stats", {})
    if used > 0:
        st["revives"] = int(st.get("revives", 0)) + used
    del profile["revive"]
    return out


def revive_refund(profile: dict) -> dict:
    """沒有打完的那一場：退還還沒用掉的復活費。登入時呼叫，退過就不會再退。"""
    out = {"gold": 0, "gems": 0}
    r = profile.get("revive")
    if not isinstance(r, dict) or bool(r.get("back", False)):
        return out
    for e in r.get("paid", []):
        if not bool(e.get("done", False)):
            out[str(e["w"])] += int(e["p"])
    for w in ("gold", "gems"):
        profile[w] = int(profile.get(w, 0)) + out[w]
    r["back"] = True
    return out


# --- 副本 -------------------------------------------------------------------

def dungeon_ids() -> list:
    return list(cfg("dungeons")["unlock_stage"].keys())


def dungeon_level(profile: dict) -> int:
    return int(profile.get("progress", {}).get("normal", 0)) // 10 + 1


def dungeon_stage(profile: dict) -> int:
    return min(balance.max_stage(), max(1, int(profile.get("progress", {}).get("normal", 0))))


def dungeons_left(profile: dict, dungeon: str, day: str) -> int:
    ensure(profile)
    d = profile["dungeons"]
    if str(d.get("day", "")) != day:
        return int(cfg("dungeons")["attempts"])
    return max(0, int(cfg("dungeons")["attempts"]) - int(d.get("used", {}).get(dungeon, 0)))


def dungeon_unlocked(profile: dict, dungeon: str) -> bool:
    return int(profile.get("progress", {}).get("normal", 0)) >= int(cfg("dungeons")["unlock_stage"].get(dungeon, 999999))


def dungeon_reward_preview(profile: dict, dungeon: str) -> dict:
    r = cfg("dungeons")["reward"][dungeon]
    lv = dungeon_level(profile)
    if dungeon == "gold":
        return {"gold": rnd(balance.first_clear_gold(dungeon_stage(profile)) * float(r["gold_x"]))}
    if dungeon == "shard":
        return {"shards": int(r["shards_base"]) + int(r["shards_per_10"]) * (lv - 1)}
    if dungeon == "egg":
        return {"items": {str(r["full"]): 1}}
    if dungeon == "gear":
        return {"gear": int(r["pieces_full"])}
    return {}


def check_dungeon_start(profile: dict, dungeon: str, day: str) -> str:
    if dungeon not in cfg("dungeons")["unlock_stage"]:
        return "bad_request"
    if not dungeon_unlocked(profile, dungeon):
        return "locked"
    if dungeons_left(profile, dungeon, day) <= 0:
        return "no_attempts"
    return ""


def dungeon_params(profile: dict, dungeon: str) -> dict:
    """副本戰鬥參數（和客戶端 Meta.dungeon_params 一樣）：0.12.6 每種副本自己的速度、血量、機制、前段盔甲、副本關主。"""
    c = cfg("dungeons")
    play = c.get("play", {}).get(dungeon, {})
    variant = {"layout": str(c["layout"][dungeon]), "mechanics": list(play.get("mechanics", [])), "cells": int(c["cells"]),
               "hp_x": float(c["hp_x"]) * float(play.get("hp_x", 1.0)), "element": str(cfg("elements")["dungeon"].get(dungeon, ""))}
    p = balance.stage_params(dungeon_stage(profile), "normal", variant)
    p["speed"] = float(p["speed"]) * float(play.get("speed_x", 1.0))
    kinds = p["kinds"]
    hps = p["hps"]
    front = int(math.floor(float(play.get("armored_front", 0.0)) * len(kinds)))
    for i in range(1, min(front + 1, len(kinds))):
        if str(kinds[i]) == "normal":
            kinds[i] = "armored"
    boss_x = float(play.get("boss_hp_x", 0.0))
    if boss_x > 0.0 and len(kinds) > 1:
        kinds[0] = "boss"
        hps[0] = max(1, rnd(float(hps[0]) * boss_x))
    p["dungeon"] = dungeon
    p["boss_art"] = "dungeon_boss_" + dungeon
    p["bg_art"] = "bg_dungeon_" + dungeon
    return p


def apply_dungeon(profile: dict, dungeon: str, percent: int, day: str, rng) -> dict:
    ensure(profile)
    d = profile["dungeons"]
    if str(d.get("day", "")) != day:
        d["day"] = day
        d["used"] = {}
    used = d.get("used", {})
    used[dungeon] = int(used.get(dungeon, 0)) + 1
    d["used"] = used
    percent = min(100, max(0, percent))
    r = cfg("dungeons")["reward"][dungeon]
    out = {"error": "", "gold": 0, "gems": 0, "shards": {}, "items": {}, "gear": [], "percent": percent}
    progression.track(profile, "dungeons", 1, day)
    if dungeon == "gold":
        g = rnd(balance.first_clear_gold(dungeon_stage(profile)) * float(r["gold_x"]) * percent / 100.0)
        profile["gold"] = int(profile.get("gold", 0)) + g
        out["gold"] = g
    elif dungeon == "shard":
        total = rnd((int(r["shards_base"]) + int(r["shards_per_10"]) * (dungeon_level(profile) - 1)) * percent / 100.0)
        owned_list = [w for w in balance.weapon_ids() if int(profile["weapons"].get(w, {}).get("level", 0)) > 0]
        w = str(profile.get("selected_weapon", "cannon"))
        if w not in owned_list:
            w = owned_list[0] if owned_list else "cannon"
        if total > 0:
            balance.add_shards(profile["weapons"], w, total)
            out["shards"] = {w: total}
    elif dungeon == "egg":
        egg = ""
        if percent >= 100:
            egg = str(r["full"])
        elif percent >= 50:
            egg = str(r["half"])
        if egg:
            add_items(profile, {egg: 1})
            out["items"] = {egg: 1}
    elif dungeon == "gear":
        n = 0
        if percent >= 100:
            n = int(r["pieces_full"])
        elif percent >= 50:
            n = int(r["pieces_half"])
        for _ in range(n):
            out["gear"].append(gear_roll(profile, dungeon_level(profile), rng))
    return out


# --- 挑戰大廳（每週） --------------------------------------------------------

def hall_state(profile: dict, week: str) -> dict:
    ensure(profile)
    h = profile["hall"]
    if str(h.get("week", "")) != week:
        h["week"] = week
        h["best"] = {}
        h["claimed"] = {}
    return h


def hall_tier(tier: str) -> dict:
    for t in cfg("challenge_hall")["tiers"]:
        if str(t["id"]) == tier:
            return t
    return {}


def hall_unlocked(profile: dict) -> bool:
    return int(profile.get("progress", {}).get("normal", 0)) >= int(cfg("challenge_hall")["unlock_stage"])


def hall_params(profile: dict, tier: str, week: str) -> dict:
    c = cfg("challenge_hall")
    t = hall_tier(tier)
    layouts = ["coil_zig_l", "coil_zig_r", "coil_pin_l", "coil_pin_r", "coil_spiral_cw", "coil_spiral_ccw", "coil_loop_l", "coil_loop_r"]
    layout = layouts[balance.fnv1a32(week + "|" + tier) % len(layouts)]
    mechs = ["enrage", "regen", "surge", "evolve"]
    mech = mechs[balance.fnv1a32(week + "#" + tier) % len(mechs)]
    variant = {"layout": layout, "mechanics": [mech], "cells": int(c["cells"]), "hp_x": float(t["hp_x"])}
    return balance.stage_params(dungeon_stage(profile), "normal", variant)


def hall_reward(tier: str, milestone: int) -> dict:
    c = cfg("challenge_hall")
    if milestone not in c["milestones"]:
        return {}
    i = c["milestones"].index(milestone)
    ti = 0
    for k, t in enumerate(c["tiers"]):
        if str(t["id"]) == tier:
            ti = k
    x = int(c["reward"]["tier_x"][ti])
    items = {}
    if milestone == int(c["reward"].get("gear_box_at", -1)):
        items[str(c["reward"]["gear_box"][ti])] = 1
    return {"tickets": int(c["reward"]["tickets"][i]) * x, "gems": int(c["reward"]["gems"][i]) * x, "gold": 0, "items": items}


def apply_hall(profile: dict, tier: str, percent: int, week: str) -> dict:
    if not hall_tier(tier):
        return {"error": "bad_request"}
    h = hall_state(profile, week)
    best = h["best"]
    p = min(100, max(0, percent))
    improved = p > int(best.get(tier, 0))
    best[tier] = max(int(best.get(tier, 0)), p)
    return {"error": "", "percent": p, "best": int(best[tier]), "improved": improved}


def claim_hall(profile: dict, tier: str, milestone: int, week: str) -> dict:
    reward = hall_reward(tier, milestone)
    if not reward or not hall_tier(tier):
        return {"error": "bad_request"}
    h = hall_state(profile, week)
    if int(h["best"].get(tier, 0)) < milestone:
        return {"error": "not_done"}
    claimed = h["claimed"]
    got = list(claimed.get(tier, []))
    if milestone in got:
        return {"error": "already_claimed"}
    got.append(milestone)
    claimed[tier] = got
    _grant(profile, reward)
    return {"error": "", "reward": reward}


# --- 商店 -------------------------------------------------------------------

def _shop_state(profile: dict, day: str) -> dict:
    ensure(profile)
    s = profile["shop2"]
    if str(s.get("day", "")) != day:
        s["day"] = day
        s["refreshes"] = 0
        s["refills"] = 0
        s["extra"] = {}
    return s


def shop_key(profile: dict, day: str) -> str:
    n = int(_shop_state(profile, day).get("refreshes", 0))
    return day if n == 0 else "%s#%d" % (day, n)


def shop_refresh_cost(profile: dict, day: str) -> int:
    costs = cfg("shop2")["refresh_gems"]
    n = int(_shop_state(profile, day).get("refreshes", 0))
    return -1 if n >= len(costs) else int(costs[n])


def shop_refresh(profile: dict, day: str) -> dict:
    cost = shop_refresh_cost(profile, day)
    if cost < 0:
        return {"error": "sold_out"}
    if int(profile.get("gems", 0)) < cost:
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile["gems"]) - cost
    s = _shop_state(profile, day)
    s["refreshes"] = int(s["refreshes"]) + 1
    s["extra"] = {}
    profile["shop"] = {"day": shop_key(profile, day), "bought": {}}
    return {"error": ""}


def extra_offers(profile: dict, day: str) -> list:
    out = []
    unit = balance.shard_gold_value(int(profile.get("progress", {}).get("normal", 0)))
    discounts = cfg("shop2")["discounts"]
    key = shop_key(profile, day)
    for slot in cfg("shop2")["extra_slots"]:
        sid = str(slot["id"])
        disc = float(discounts[balance.fnv1a32(str(profile.get("player_id", "")) + "|" + key + "|" + sid) % len(discounts)])
        offer = {"slot": sid, "item": str(slot["item"]), "currency": str(slot["currency"]), "limit": int(slot["limit"]), "discount": disc}
        if offer["currency"] == "gems":
            offer["price"] = max(1, rnd(int(slot["gems"]) * disc))
        else:
            offer["price"] = max(1, rnd(unit * float(slot["price_x"]) * disc))
        if "amount" in slot:
            offer["amount"] = int(slot["amount"])
        out.append(offer)
    return out


def buy_extra(profile: dict, slot_id: str, day: str, now: int, rng) -> dict:
    offer = next((o for o in extra_offers(profile, day) if o["slot"] == slot_id), None)
    if offer is None:
        return {"error": "bad_slot"}
    s = _shop_state(profile, day)
    bought = s.get("extra", {})
    if int(bought.get(slot_id, 0)) >= int(offer["limit"]):
        return {"error": "sold_out"}
    wallet = "gems" if offer["currency"] == "gems" else "gold"
    if int(profile.get(wallet, 0)) < int(offer["price"]):
        return {"error": "not_enough_" + wallet}
    profile[wallet] = int(profile[wallet]) - int(offer["price"])
    bought[slot_id] = int(bought.get(slot_id, 0)) + 1
    s["extra"] = bought
    progression.track(profile, "shop_buys", 1, day)
    if offer["item"] == "energy":
        energy_add(profile, now, int(offer["amount"]))
        return {"error": "", "energy": int(offer["amount"])}
    if offer["item"] == "gear":
        return {"error": "", "gear": [gear_roll(profile, dungeon_level(profile), rng)]}
    add_items(profile, {offer["item"]: 1})
    return {"error": "", "items": {offer["item"]: 1}}


def gacha_level(profile: dict) -> int:
    ensure(profile)
    pulls = int(profile["shop2"].get("pulls", 0))
    return sum(1 for t in cfg("shop2")["gacha"]["levels"] if pulls >= int(t))


def gacha_pull(profile: dict, count: int, rng) -> dict:
    ensure(profile)
    g = cfg("shop2")["gacha"]
    if count not in (1, 10):
        return {"error": "bad_request"}
    cost = int(g["single"]) if count == 1 else int(g["ten"])
    if int(profile.get("gems", 0)) < cost:
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile["gems"]) - cost
    results = []
    for _ in range(count):
        lv = gacha_level(profile)
        add_items(profile, {"chest_rare": 1})
        opened = _open_chest_rng(profile, "chest_rare", rng, 1.0 + 0.1 * (lv - 1))
        gear = {}
        if rng.randint(1, 100) <= int(float(g["gear_chance"]) * 100.0):
            gear = gear_roll(profile, 5 * lv, rng)
        opened["gear"] = gear
        results.append(opened)
        profile["shop2"]["pulls"] = int(profile["shop2"].get("pulls", 0)) + 1
    return {"error": "", "results": results, "level": gacha_level(profile)}


def _open_chest_rng(profile: dict, item_id: str, rng, shard_x: float) -> dict:
    bag = profile.setdefault("items", {})
    bag[item_id] = int(bag.get(item_id, 0)) - 1
    if int(bag[item_id]) <= 0:
        del bag[item_id]
    info = balance.item_info(item_id)
    owned_list = [w for w in balance.weapon_ids() if int(profile["weapons"].get(w, {}).get("level", 0)) > 0]
    pool = list(owned_list)
    nxt = balance.upcoming_weapon(owned_list)
    if nxt:
        pool.append(nxt)
    shards: dict = {}
    for _ in range(int(info["rolls"])):
        w = pool[rng.randint(0, len(pool) - 1)]
        shards[w] = int(shards.get(w, 0)) + rnd(rng.randint(int(info["shards_min"]), int(info["shards_max"])) * shard_x)
    gold = rnd(balance.first_clear_gold(max(1, int(profile["progress"].get("normal", 0)))) * float(info["gold_x"]))
    profile["gold"] = int(profile.get("gold", 0)) + gold
    new_weapons = []
    for w, n in shards.items():
        new_weapons.extend(balance.add_shards(profile["weapons"], w, int(n)))
    return {"gold": gold, "shards": shards, "new_weapons": new_weapons}


def limited_offers() -> list:
    return cfg("shop2")["limited"]


def buy_limited(profile: dict, pack: str, day: str, now: int) -> dict:
    ensure(profile)
    offer = next((o for o in limited_offers() if o["id"] == pack), None)
    if offer is None:
        return {"error": "bad_slot"}
    s = profile["shop2"]
    week = week_of(day)
    if str(s.get("week", "")) != week:
        s["week"] = week
        s["limited"] = []
    if pack in s["limited"]:
        return {"error": "sold_out"}
    if int(profile.get("gems", 0)) < int(offer["gems"]):
        return {"error": "not_enough_gems"}
    profile["gems"] = int(profile["gems"]) - int(offer["gems"])
    s["limited"].append(pack)
    c = offer["contents"]
    reward = {"gold": rnd(balance.first_clear_gold(max(1, int(profile.get("progress", {}).get("normal", 0)))) * float(c.get("gold_x", 0.0))),
              "gems": 0, "items": dict(c.get("items", {}))}
    _grant(profile, reward)
    if "energy" in c:
        energy_add(profile, now, int(c["energy"]))
    return {"error": "", "reward": reward, "energy": int(c.get("energy", 0))}


def buy_exchange(profile: dict, offer_id: str, now: int) -> dict:
    ensure(profile)
    offer = next((o for o in cfg("shop2")["exchange"] if o["id"] == offer_id), None)
    if offer is None:
        return {"error": "bad_slot"}
    if "skin" in offer and offer["skin"] in profile["character"]["skins"]:
        return {"error": "already_owned"}
    if int(profile.get("tickets", 0)) < int(offer["tickets"]):
        return {"error": "not_enough_tickets"}
    profile["tickets"] = int(profile["tickets"]) - int(offer["tickets"])
    if "skin" in offer:
        profile["character"]["skins"].append(str(offer["skin"]))
    if "items" in offer:
        add_items(profile, offer["items"])
    if "energy" in offer:
        energy_add(profile, now, int(offer["energy"]))
    return {"error": "", "offer": offer_id}


def biome(stage: int) -> str:
    out = "grassland"
    for b in cfg("biomes"):
        if stage >= int(b["from"]):
            out = str(b["id"])
    return out


def dispatch(profile: dict, action: str, args: dict, now: int, day: str, rng) -> dict:
    ensure(profile)
    a = args if isinstance(args, dict) else {}

    def _int(k, default=0):
        try:
            return int(a.get(k, default))
        except (TypeError, ValueError):
            return default

    if action == "energy_refill":
        return energy_refill(profile, now, day)
    if action == "upgrade_stat":
        return upgrade_stat(profile, str(a.get("stat", "")), _int("count", 1))
    if action == "buy_skin":
        return buy_skin(profile, str(a.get("skin", "")))
    if action == "equip_skin":
        return equip_skin(profile, str(a.get("skin", "")))
    if action == "hatch":
        return hatch(profile, str(a.get("item", "")), rng, day)
    if action == "upgrade_pet":
        return upgrade_pet(profile, str(a.get("pet", "")))
    if action == "star_pet":
        return star_up_pet(profile, str(a.get("pet", "")))
    if action == "pet_slot":
        return set_pet_slot(profile, _int("slot", -1), str(a.get("pet", "")))
    if action == "weapon_slot":
        return set_weapon_slot(profile, _int("slot", -1), str(a.get("weapon", "")))
    if action == "upgrade_gear":
        return upgrade_gear(profile, _int("uid"))
    if action == "equip_gear":
        return equip_gear(profile, _int("uid"))
    if action == "merge_gear":
        uids = a.get("uids", [])
        try:
            uids = [int(u) for u in uids]
        except (TypeError, ValueError):
            return {"error": "bad_request"}
        return merge_gear(profile, uids)
    if action == "salvage_gear":
        uids = a.get("uids", [])
        try:
            uids = [int(u) for u in uids]
        except (TypeError, ValueError):
            return {"error": "bad_request"}
        return salvage_gear(profile, uids)
    if action == "open_gear":
        return open_gear_box(profile, str(a.get("item", "")), rng)
    if action == "learn_skill":
        return learn_skill(profile, str(a.get("element", "")), _int("node", -1))
    if action == "respec_skills":
        return respec_skills(profile)
    if action == "active_skill":
        return set_active_skill(profile, str(a.get("element", "")))
    if action == "stage_chest":
        return claim_stage_chest(profile, _int("stage"), _int("milestone"))
    if action == "hall_claim":
        return claim_hall(profile, str(a.get("tier", "")), _int("milestone"), week_of(day))
    if action == "shop_refresh":
        return shop_refresh(profile, day)
    if action == "buy_extra":
        return buy_extra(profile, str(a.get("slot", "")), day, now, rng)
    if action == "gacha":
        return gacha_pull(profile, _int("count", 1), rng)
    if action == "buy_limited":
        return buy_limited(profile, str(a.get("pack", "")), day, now)
    if action == "exchange":
        return buy_exchange(profile, str(a.get("offer", "")), now)
    return {"error": "bad_request"}


class DetRng:
    """一致性測試用的亂數（和 tests/det_rng.gd 同一套 32 位元 xorshift）。"""

    def __init__(self, seed: int = 12345):
        self.s = seed & 0xFFFFFFFF or 1

    def _next(self) -> int:
        x = self.s
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        self.s = x & 0xFFFFFFFF
        return self.s

    def randint(self, a: int, b: int) -> int:
        return a + self._next() % (b - a + 1)
