class_name Meta
extends RefCounted
## 第七階段的養成與經濟規則（遊戲端）：體力、指揮官能力（暴擊、急速）、造型、寵物、裝備、
## 副本、挑戰大廳、關卡進度寶箱、商店（特惠刷新、寶箱抽獎、限時禮包、兌換）。
## 和 server/meta.py 一一對應（同名函式、同一份 data/balance.json）。連線時由伺服器執行，開發模式時在本機執行。
## 失敗時回傳 {"error": 錯誤代碼}，成功時 error 是空字串。
##
## 隨機的部分（孵蛋、掉裝備、抽寶箱）都由 rng 物件決定：正式遊戲用 RandomNumberGenerator，
## 一致性測試用 DetRng（兩邊同一套算法，結果完全一樣）。rng 只會用到 randi_range(a, b)。
##
## 存檔裡的欄位：
##   energy       {"value": 體力, "at": 這個值是哪個時間點（Unix 秒）的}
##   tickets      挑戰券（挑戰大廳給，兌換商店用）
##   character    {"crit": 暴擊等級, "haste": 急速等級, "train_v": 2＝等級已換算成 300 級制, "skin": 目前造型, "skins": [擁有的造型]}
##   pets         {"owned": {寵物: {"level", "star", "copies"}}, "slots": [出戰寵物 1, 出戰寵物 2]}
##   gear         {"next_id": 下一件的編號, "bag": [{"uid", "slot", "rarity", "level"}], "equipped": {部位: uid}}
##   dungeons     {"day": 日期, "used": {副本: 今天用了幾次}}
##   hall         {"week": 第幾週, "best": {難度: 最佳進度 %}, "claimed": {難度: [已領的進度 %]}}
##   stage_best   {關卡: 普通難度最佳進度 %}；stage_claims {關卡: [已領的進度 %]}
##   revive       {"battle", "paid": [{"w", "p", "done"}], "back"} 這場的復活費，打完就結清
##   shop2        {"day", "refreshes", "refills", "pulls", "week", "limited": [本週已買的禮包]}

const RARITY_ORDER := ["green", "blue", "red", "purple", "gold"]


## JSON 讀進來的數字是浮點數，用整數比對前先轉成整數陣列（Array.find 不會把 25 和 25.0 當成一樣）。
static func ints(arr: Array) -> Array:
	var out: Array = []
	for v in arr:
		out.append(int(v))
	return out


static func cfg(key: String) -> Variant:
	return Balance.config()[key]


static func rnd(x: float) -> int:
	return Balance._round_half_even(x)


static func ensure(profile: Dictionary) -> void:
	if typeof(profile.get("energy")) != TYPE_DICTIONARY:
		profile["energy"] = {"value": int(cfg("energy")["max"]), "at": 0}
	if not profile.has("tickets"):
		profile["tickets"] = 0
	if typeof(profile.get("character")) != TYPE_DICTIONARY:
		profile["character"] = {}
	var ch: Dictionary = profile["character"]
	for k in ["crit", "haste"]:
		if not ch.has(k):
			ch[k] = 0
	# 0.13.8：三項修煉同一個滿級，暴擊、攻速從 40 級改成 300 級。舊等級換算一次（進位，能力只會一樣或多一點點）
	if int(ch.get("train_v", 1)) < 2:
		for k in ["crit", "haste"]:
			ch[k] = stat_from_legacy(int(ch[k]))
		ch["train_v"] = 2
	if not ch.has("skin"):
		ch["skin"] = "commander"
	if typeof(ch.get("skins")) != TYPE_ARRAY:
		ch["skins"] = []
	for k in cfg("skins"):
		if bool(cfg("skins")[k].get("free", false)) and not ch["skins"].has(k):
			ch["skins"].append(k)
	if typeof(profile.get("pets")) != TYPE_DICTIONARY:
		profile["pets"] = {}
	var pets: Dictionary = profile["pets"]
	if typeof(pets.get("owned")) != TYPE_DICTIONARY:
		pets["owned"] = {}
	if typeof(pets.get("slots")) != TYPE_ARRAY:
		pets["slots"] = ["", ""]
	if typeof(profile.get("loadout")) != TYPE_ARRAY:
		profile["loadout"] = ["", ""]
	if typeof(profile.get("gear")) != TYPE_DICTIONARY:
		profile["gear"] = {}
	var gear: Dictionary = profile["gear"]
	if not gear.has("next_id"):
		gear["next_id"] = 1
	if typeof(gear.get("bag")) != TYPE_ARRAY:
		gear["bag"] = []
	if typeof(gear.get("equipped")) != TYPE_DICTIONARY:
		gear["equipped"] = {}
	for k in ["dungeons", "hall", "stage_best", "stage_claims", "shop2"]:
		if typeof(profile.get(k)) != TYPE_DICTIONARY:
			profile[k] = {}
	# 0.13：舊裝備補上 seed（決定屬性和隨機增益）
	for it in gear["bag"]:
		if not it.has("seed"):
			it["seed"] = gear_seed_for(profile, int(it["uid"]))
	if typeof(profile.get("skills")) != TYPE_DICTIONARY:
		profile["skills"] = {}
	var sk: Dictionary = profile["skills"]
	if typeof(sk.get("levels")) != TYPE_DICTIONARY:
		sk["levels"] = {}
	for e in Balance.elements():
		if typeof(sk["levels"].get(e)) != TYPE_ARRAY:
			sk["levels"][e] = [0, 0, 0, 0, 0, 0]
	if not sk.has("active"):
		sk["active"] = ""


static func pick_weighted(weights: Dictionary, rng) -> String:
	var total := 0
	for k in RARITY_ORDER:
		total += int(weights.get(k, 0))
	if total <= 0:
		return "green"
	var r: int = rng.randi_range(1, total)
	for k in RARITY_ORDER:
		r -= int(weights.get(k, 0))
		if r <= 0:
			return k
	return "gold"


static func week_of(day: String) -> String:
	## 以 2026-01-05（星期一）起算的第幾週（UTC），每週一 0 點換週。
	var y := int(day.substr(0, 4))
	var m := int(day.substr(4, 2))
	var d := int(day.substr(6, 2))
	var unix := int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 0, "minute": 0, "second": 0}))
	return str(int(floor((unix - 1767571200) / 604800.0)))


# --- 體力 -------------------------------------------------------------------

static func energy_now(profile: Dictionary, now: int) -> int:
	ensure(profile)
	var e: Dictionary = profile["energy"]
	var c: Dictionary = cfg("energy")
	var cap := int(c["max"])
	var v := int(e.get("value", cap))
	if v >= cap:
		return v
	var at := int(e.get("at", now))
	var gained := maxi(0, (now - at) / int(c["regen_seconds"]))
	return mini(cap, v + gained)


## 下一點體力還要幾秒（滿了回傳 0）。
static func energy_next_seconds(profile: Dictionary, now: int) -> int:
	var c: Dictionary = cfg("energy")
	if energy_now(profile, now) >= int(c["max"]):
		return 0
	var at := int(profile["energy"].get("at", now))
	var per := int(c["regen_seconds"])
	return per - posmod(now - at, per)


## 把體力改成 value（會先結算回復）。超過上限的部分保留（買來的體力可以超過上限）。
static func _energy_set(profile: Dictionary, now: int, value: int) -> void:
	var c: Dictionary = cfg("energy")
	var cur := energy_now(profile, now)
	var e: Dictionary = profile["energy"]
	var at := int(e.get("at", now))
	var per := int(c["regen_seconds"])
	# 保留回復到一半的進度：時間點只往前推整數格
	var new_at := now
	if cur < int(c["max"]):
		new_at = at + ((now - at) / per) * per
	e["value"] = maxi(0, value)
	e["at"] = new_at


static func energy_add(profile: Dictionary, now: int, amount: int) -> void:
	_energy_set(profile, now, energy_now(profile, now) + amount)


static func stage_energy_cost(stage: int, difficulty: String) -> int:
	var c: Dictionary = cfg("energy")
	if difficulty == "normal" and stage <= int(c["free_until_stage"]):
		return 0
	return int(c["stage_cost"])


static func energy_spend(profile: Dictionary, now: int, amount: int) -> String:
	if amount <= 0:
		return ""
	var cur := energy_now(profile, now)
	if cur < amount:
		return "not_enough_energy"
	_energy_set(profile, now, cur - amount)
	return ""


## 用寶石買體力（每天有次數上限）。
static func energy_refill(profile: Dictionary, now: int, day: String) -> Dictionary:
	ensure(profile)
	var r: Dictionary = cfg("energy")["refill"]
	var s: Dictionary = _shop_state(profile, day)
	if int(s.get("refills", 0)) >= int(r["daily_limit"]):
		return {"error": "sold_out"}
	if int(profile.get("gems", 0)) < int(r["gems"]):
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile["gems"]) - int(r["gems"])
	s["refills"] = int(s.get("refills", 0)) + 1
	energy_add(profile, now, int(r["amount"]))
	return {"error": "", "energy": int(r["amount"])}


# --- 指揮官能力、造型 -------------------------------------------------------

## 舊制（滿級 40）的暴擊、攻速等級換成現在的等級：進位，所以能力不會變低。
static func stat_from_legacy(level: int) -> int:
	var old_max := int(cfg("training")["legacy_stat_max"])
	return (clampi(level, 0, old_max) * Balance.training_max() + old_max - 1) / old_max


static func stat_cost(stat: String, level: int) -> int:
	var s: Dictionary = cfg("character")["stats"][stat]
	return maxi(1, rnd(float(s["cost_base"]) * pow(float(s["cost_growth"]), level)))


## 暴擊、攻速在這個等級給多少加成（滿級＝max_value）。
static func stat_value(stat: String, level: int) -> float:
	return float(cfg("character")["stats"][stat]["max_value"]) * level / Balance.training_max()


## 三項修煉（attack＝砲台等級、crit、haste）目前的等級、升下一級的金幣。
static func train_level(profile: Dictionary, stat: String) -> int:
	if stat == "attack":
		return int(profile.get("turret_level", 1))
	return int(profile["character"].get(stat, 0))


static func train_cost(stat: String, level: int) -> int:
	return Balance.upgrade_cost(level) if stat == "attack" else stat_cost(stat, level)


## 想一次升 count 級，實際能升幾級、總共多少金幣（金幣或上限不夠就升到能升的為止）。
## 回傳 {"error", "n", "cost"}；一級都升不了時 error 是原因（max_level／level_locked／not_enough_gold），cost 是下一級的價格。
static func train_plan(profile: Dictionary, stat: String, count: int) -> Dictionary:
	ensure(profile)
	if stat != "attack" and not cfg("character")["stats"].has(stat):
		return {"error": "bad_stat", "n": 0, "cost": 0}
	var lv := train_level(profile, stat)
	if lv >= Balance.training_max():
		return {"error": "max_level", "n": 0, "cost": 0}
	var cap := Balance.training_cap(int(profile.get("progress", {}).get("normal", 0)))
	if lv >= cap:
		return {"error": "level_locked", "n": 0, "cost": 0}
	var gold := int(profile.get("gold", 0))
	var n := 0
	var cost := 0
	while n < maxi(1, count) and lv + n < cap:
		var c := train_cost(stat, lv + n)
		if cost + c > gold:
			break
		cost += c
		n += 1
	if n == 0:
		return {"error": "not_enough_gold", "n": 0, "cost": train_cost(stat, lv)}
	return {"error": "", "n": n, "cost": cost}


static func train(profile: Dictionary, stat: String, count := 1) -> Dictionary:
	var plan := train_plan(profile, stat, count)
	if String(plan["error"]) != "":
		return {"error": plan["error"]}
	var lv := train_level(profile, stat) + int(plan["n"])
	profile["gold"] = int(profile["gold"]) - int(plan["cost"])
	if stat == "attack":
		profile["turret_level"] = lv
	else:
		profile["character"][stat] = lv
	return {"error": "", "level": lv, "n": int(plan["n"])}


static func upgrade_stat(profile: Dictionary, stat: String, count := 1) -> Dictionary:
	if stat == "attack":  # 攻擊走 Rules.upgrade_turret（要記每日任務）
		return {"error": "bad_stat"}
	return train(profile, stat, count)


const SKIN_STATS := ["attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x", "cd_x", "counter_x",
	"elem_fire", "elem_water", "elem_wind", "elem_earth", "elem_thunder"]


static func _add_stats(into: Dictionary, stats: Dictionary) -> void:
	for k in stats:
		into[String(k)] = float(into.get(String(k), 0.0)) + float(stats[k])


## 收藏加成：擁有的每一套造型都算，沒穿也算。
static func skin_own_total(profile: Dictionary) -> Dictionary:
	ensure(profile)
	var out := {}
	for k in profile["character"]["skins"]:
		_add_stats(out, cfg("skins").get(String(k), {}).get("own", {}))
	return out


## 造型的全部加成＝收藏加成＋身上這套的穿戴加成。
static func skin_total(profile: Dictionary) -> Dictionary:
	var out := skin_own_total(profile)
	_add_stats(out, cfg("skins").get(String(profile["character"].get("skin", "commander")), {}).get("wear", {}))
	return out


static func buy_skin(profile: Dictionary, skin: String) -> Dictionary:
	ensure(profile)
	var skins: Dictionary = cfg("skins")
	if not skins.has(skin):
		return {"error": "bad_skin"}
	var ch: Dictionary = profile["character"]
	if ch["skins"].has(skin):
		return {"error": "already_owned"}
	var price: Dictionary = skins[skin]["price"]
	if price.has("tickets"):
		return {"error": "exchange_only"}
	var gems := int(price.get("gems", 0))
	if int(profile.get("gems", 0)) < gems:
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile.get("gems", 0)) - gems
	ch["skins"].append(skin)
	return {"error": "", "skin": skin}


static func equip_skin(profile: Dictionary, skin: String) -> Dictionary:
	ensure(profile)
	var ch: Dictionary = profile["character"]
	if not ch["skins"].has(skin):
		return {"error": "not_owned"}
	ch["skin"] = skin
	return {"error": ""}


# --- 寵物 -------------------------------------------------------------------

static func pet_info(pet: String) -> Dictionary:
	return cfg("pets")["list"].get(pet, {})


static func pet_ids() -> Array:
	return cfg("pets")["list"].keys()


static func pet_level_cost(level: int) -> int:
	var p: Dictionary = cfg("pets")
	return maxi(1, rnd(float(p["level_cost_base"]) * pow(float(p["level_cost_growth"]), level - 1)))


## 寵物的戰力倍率（稀有度 × 等級 × 星級），寵物攻擊 = 這個 × 指揮官的技能基礎傷害 × 寵物自己的係數。
static func pet_power(pet: String, level: int, star: int) -> float:
	var p: Dictionary = cfg("pets")
	var r := String(pet_info(pet).get("rarity", "green"))
	return float(p["rarity_x"][r]) * (1.0 + float(p["level_x"]) * (level - 1)) * (1.0 + float(p["star_x"]) * (star - 1))


static func pet_slots_open(profile: Dictionary) -> int:
	var n := 0
	var best := int(profile.get("progress", {}).get("normal", 0))
	for s in cfg("pets")["slots"]:
		if best >= int(s):
			n += 1
	return n


## 孵蛋：依蛋的機率抽稀有度，再從那個稀有度的寵物裡平均抽一隻。重複的變成升星用的複製體。
static func hatch(profile: Dictionary, egg: String, rng, day: String) -> Dictionary:
	ensure(profile)
	var eggs: Dictionary = cfg("pets")["eggs"]
	if not eggs.has(egg):
		return {"error": "bad_item"}
	var bag: Dictionary = profile.get("items", {})
	if int(bag.get(egg, 0)) <= 0:
		return {"error": "no_item"}
	bag[egg] = int(bag[egg]) - 1
	if int(bag[egg]) <= 0:
		bag.erase(egg)
	profile["items"] = bag
	var rarity := pick_weighted(eggs[egg], rng)
	var pool: Array = []
	for id in pet_ids():
		if String(pet_info(id)["rarity"]) == rarity:
			pool.append(String(id))
	var pet := String(pool[rng.randi_range(0, pool.size() - 1)])
	var owned: Dictionary = profile["pets"]["owned"]
	var is_new := not owned.has(pet)
	if is_new:
		owned[pet] = {"level": 1, "star": 1, "copies": 0}
		_auto_slot(profile, pet)
	else:
		owned[pet]["copies"] = int(owned[pet].get("copies", 0)) + 1
	Progression.track(profile, "eggs", 1, day)
	return {"error": "", "pet": pet, "new": is_new, "rarity": rarity}


## 新寵物自動放進空的出戰位置。
static func _auto_slot(profile: Dictionary, pet: String) -> void:
	var slots: Array = profile["pets"]["slots"]
	for i in mini(slots.size(), pet_slots_open(profile)):
		if String(slots[i]) == "":
			slots[i] = pet
			return


static func upgrade_pet(profile: Dictionary, pet: String) -> Dictionary:
	ensure(profile)
	var owned: Dictionary = profile["pets"]["owned"]
	if not owned.has(pet):
		return {"error": "not_owned"}
	var lv := int(owned[pet]["level"])
	if lv >= int(cfg("pets")["level_max"]):
		return {"error": "max_level"}
	var cost := pet_level_cost(lv)
	if int(profile.get("gold", 0)) < cost:
		return {"error": "not_enough_gold"}
	profile["gold"] = int(profile["gold"]) - cost
	owned[pet]["level"] = lv + 1
	return {"error": "", "level": lv + 1}


static func star_up_pet(profile: Dictionary, pet: String) -> Dictionary:
	ensure(profile)
	var owned: Dictionary = profile["pets"]["owned"]
	if not owned.has(pet):
		return {"error": "not_owned"}
	var star := int(owned[pet]["star"])
	var p: Dictionary = cfg("pets")
	if star >= int(p["star_max"]):
		return {"error": "max_level"}
	var need := int(p["star_copies"][star - 1])
	if int(owned[pet].get("copies", 0)) < need:
		return {"error": "not_enough_copies"}
	owned[pet]["copies"] = int(owned[pet]["copies"]) - need
	owned[pet]["star"] = star + 1
	return {"error": "", "star": star + 1}


## 設定出戰寵物（pet 空字串 = 卸下）。同一隻不能同時放兩格。
static func set_pet_slot(profile: Dictionary, slot: int, pet: String) -> Dictionary:
	ensure(profile)
	if slot < 0 or slot >= pet_slots_open(profile):
		return {"error": "slot_locked"}
	var slots: Array = profile["pets"]["slots"]
	if pet != "" and not profile["pets"]["owned"].has(pet):
		return {"error": "not_owned"}
	for i in slots.size():
		if pet != "" and String(slots[i]) == pet:
			slots[i] = ""
	slots[slot] = pet
	return {"error": ""}


# --- 副武器（0.12：多武器上陣）-------------------------------------------------
# 主武器是 profile.selected_weapon；副武器放在 profile.loadout（兩格，空字串 = 空格）。
# 副武器格照普通難度進度開放（balance.json weapon_slots.stages），傷害乘 sub_damage_x。

static func weapon_slots_open(profile: Dictionary) -> int:
	var n := 0
	var best := int(profile.get("progress", {}).get("normal", 0))
	for s in cfg("weapon_slots")["stages"]:
		if best >= int(s):
			n += 1
	return n


static func owns_weapon(profile: Dictionary, weapon: String) -> bool:
	return int(profile.get("weapons", {}).get(weapon, {}).get("level", 0)) > 0


## 把武器放進副武器第 slot 格（0 或 1；weapon 空字串 = 卸下）。主武器不能放；同一把不能放兩格。
static func set_weapon_slot(profile: Dictionary, slot: int, weapon: String) -> Dictionary:
	ensure(profile)
	if slot < 0 or slot >= weapon_slots_open(profile):
		return {"error": "slot_locked"}
	if weapon != "" and not owns_weapon(profile, weapon):
		return {"error": "weapon_locked"}
	if weapon != "" and weapon == String(profile.get("selected_weapon", "")):
		return {"error": "is_main"}
	var slots: Array = profile["loadout"]
	while slots.size() < 2:
		slots.append("")
	for i in slots.size():
		if weapon != "" and String(slots[i]) == weapon:
			slots[i] = ""
	slots[slot] = weapon
	return {"error": ""}


## 換主武器時：如果新的主武器原本在副武器格，就把那格空出來（同一把不會同時是主和副）。
static func drop_from_loadout(profile: Dictionary, weapon: String) -> void:
	ensure(profile)
	var slots: Array = profile["loadout"]
	for i in slots.size():
		if String(slots[i]) == weapon:
			slots[i] = ""


## 這場戰鬥要帶的副武器：[{"id", "level"}]（只算已開放的格子、已擁有、不是主武器的）。
static func battle_subs(profile: Dictionary) -> Array:
	ensure(profile)
	var out: Array = []
	var main := String(profile.get("selected_weapon", ""))
	var slots: Array = profile["loadout"]
	for i in mini(slots.size(), weapon_slots_open(profile)):
		var id := String(slots[i])
		if id == "" or id == main or not owns_weapon(profile, id):
			continue
		out.append({"id": id, "level": int(profile["weapons"][id]["level"])})
	return out


# --- 裝備 -------------------------------------------------------------------

static func gear_stat_value(slot: String, rarity: String, level: int) -> float:
	var e: Dictionary = cfg("equipment")
	var base := float(e["base"][slot][RARITY_ORDER.find(rarity)])
	return base * (1.0 + float(e["level_x"]) * (level - 1))


static func gear_level_max(rarity: String) -> int:
	return int(cfg("equipment")["level_max"][RARITY_ORDER.find(rarity)])


static func gear_level_cost(rarity: String, level: int) -> int:
	var e: Dictionary = cfg("equipment")
	var rx := 1.0 + 0.5 * RARITY_ORDER.find(rarity)
	return maxi(1, rnd(float(e["level_cost_base"]) * rx * pow(float(e["level_cost_growth"]), level - 1)))


## 依「副本等級」決定掉落稀有度的機率表（用不超過等級的最高那一級）。
static func gear_drop_table(level: int) -> Dictionary:
	var drop: Dictionary = cfg("equipment")["drop"]
	var best := "1"
	for k in drop:
		if int(k) <= level and int(k) >= int(best):
			best = String(k)
	return drop[best]


static func gear_add(profile: Dictionary, slot: String, rarity: String) -> Dictionary:
	ensure(profile)
	var g: Dictionary = profile["gear"]
	var item := {"uid": int(g["next_id"]), "slot": slot, "rarity": rarity, "level": 1}
	item["seed"] = gear_seed_for(profile, int(item["uid"]))
	g["next_id"] = int(g["next_id"]) + 1
	g["bag"].append(item)
	# 那個部位還沒穿就直接穿上
	if int(g["equipped"].get(slot, 0)) == 0:
		g["equipped"][slot] = int(item["uid"])
	return item


static func gear_roll(profile: Dictionary, level: int, rng) -> Dictionary:
	var slots: Array = cfg("equipment")["slots"]
	var slot := String(slots[rng.randi_range(0, slots.size() - 1)])
	var rarity := pick_weighted(gear_drop_table(level), rng)
	return gear_add(profile, slot, rarity)


## 0.13：裝備的 seed（屬性、隨機增益都由它決定；兩端算法相同，不用存增益本身）。
static func gear_seed_for(profile: Dictionary, uid: int) -> int:
	return Balance.fnv1a32("gear|%s|%d" % [String(profile.get("player_id", "")), uid])


static func gear_element(it: Dictionary) -> String:
	var order := Balance.elements()
	return String(order[int(it.get("seed", 0)) % order.size()])


## 隨機增益：條數＝稀有度（綠 1 … 金 5），同一件不重複；數值隨等級提高（每級 +5%）。
static func gear_bonuses(it: Dictionary) -> Array:
	var e: Dictionary = cfg("equipment")
	var pool: Dictionary = e["bonus_pool"]
	var keys := pool.keys()
	var ri := RARITY_ORDER.find(String(it["rarity"]))
	var tier := float(e["tier_x"][ri])
	var lv_x := 1.0 + float(e["level_x"]) * 0.5 * (int(it.get("level", 1)) - 1)
	var seed := int(it.get("seed", 0))
	var used: Array = []
	var out: Array = []
	for k in ri + 1:
		var h := Balance.fnv1a32("gb|%d|%d" % [seed, k])
		var idx := h % keys.size()
		while used.has(idx):
			idx = (idx + 1) % keys.size()
		used.append(idx)
		var roll := 0.6 + 0.4 * float((h >> 8) % 1000) / 999.0
		var stat := String(keys[idx])
		out.append({"stat": stat, "value": snappedf(float(pool[stat]) * tier * roll * lv_x, 0.0001)})
	return out


## 分解：給金幣（稀有度底價＋已花升級金幣的一半）。穿著的不能分解。
static func gear_salvage_gold(it: Dictionary) -> int:
	var e: Dictionary = cfg("equipment")
	var ri := RARITY_ORDER.find(String(it["rarity"]))
	var spent := 0
	for lv in range(1, int(it["level"])):
		spent += gear_level_cost(String(it["rarity"]), lv)
	return int(e["salvage_gold"][ri]) + rnd(spent * float(e["salvage_refund"]))


static func salvage_gear(profile: Dictionary, uids: Array) -> Dictionary:
	ensure(profile)
	if uids.is_empty() or uids.size() > 20:
		return {"error": "bad_request"}
	var g: Dictionary = profile["gear"]
	var items: Array = []
	for u in uids:
		var it := _gear_find(profile, int(u))
		if it.is_empty() or items.has(it):
			return {"error": "not_owned"}
		if int(g["equipped"].get(String(it["slot"]), 0)) == int(it["uid"]):
			return {"error": "equipped"}
		items.append(it)
	var gold := 0
	for it in items:
		gold += gear_salvage_gold(it)
		g["bag"].erase(it)
	profile["gold"] = int(profile.get("gold", 0)) + gold
	return {"error": "", "gold": gold, "count": items.size()}


## 開裝備箱：依目前副本等級的掉落表抽一件；gear_box_epic 至少紅色。
static func open_gear_box(profile: Dictionary, item_id: String, rng) -> Dictionary:
	ensure(profile)
	var info := Balance.item_info(item_id)
	if String(info.get("kind", "")) != "gear":
		return {"error": "bad_item"}
	var bag: Dictionary = profile.get("items", {})
	if int(bag.get(item_id, 0)) <= 0:
		return {"error": "no_item"}
	bag[item_id] = int(bag[item_id]) - 1
	if int(bag[item_id]) <= 0:
		bag.erase(item_id)
	var item := gear_roll(profile, dungeon_level(profile), rng)
	var floor_r := RARITY_ORDER.find(String(info.get("min", "green")))
	if RARITY_ORDER.find(String(item["rarity"])) < floor_r:
		item["rarity"] = RARITY_ORDER[floor_r]
	return {"error": "", "gear": [item]}


static func _gear_find(profile: Dictionary, uid: int) -> Dictionary:
	for it in profile["gear"]["bag"]:
		if int(it["uid"]) == uid:
			return it
	return {}


static func upgrade_gear(profile: Dictionary, uid: int) -> Dictionary:
	ensure(profile)
	var it := _gear_find(profile, uid)
	if it.is_empty():
		return {"error": "not_owned"}
	var lv := int(it["level"])
	if lv >= gear_level_max(String(it["rarity"])):
		return {"error": "max_level"}
	var cost := gear_level_cost(String(it["rarity"]), lv)
	if int(profile.get("gold", 0)) < cost:
		return {"error": "not_enough_gold"}
	profile["gold"] = int(profile["gold"]) - cost
	it["level"] = lv + 1
	return {"error": "", "level": lv + 1}


static func equip_gear(profile: Dictionary, uid: int) -> Dictionary:
	ensure(profile)
	var it := _gear_find(profile, uid)
	if it.is_empty():
		return {"error": "not_owned"}
	profile["gear"]["equipped"][String(it["slot"])] = uid
	return {"error": ""}


## 合成：同部位、同稀有度的 3 件 → 1 件高一階（等級取最高那件，不超過新稀有度的上限）。
static func merge_gear(profile: Dictionary, uids: Array) -> Dictionary:
	ensure(profile)
	var need := int(cfg("equipment")["merge"])
	if uids.size() != need:
		return {"error": "bad_request"}
	var items: Array = []
	for u in uids:
		var it := _gear_find(profile, int(u))
		if it.is_empty() or items.has(it):
			return {"error": "not_owned"}
		items.append(it)
	var slot := String(items[0]["slot"])
	var rarity := String(items[0]["rarity"])
	for it in items:
		if String(it["slot"]) != slot or String(it["rarity"]) != rarity:
			return {"error": "mismatch"}
	var ri := RARITY_ORDER.find(rarity)
	if ri >= RARITY_ORDER.size() - 1:
		return {"error": "max_level"}
	var top := 1
	var was_equipped := false
	var g: Dictionary = profile["gear"]
	for it in items:
		top = maxi(top, int(it["level"]))
		if int(g["equipped"].get(slot, 0)) == int(it["uid"]):
			was_equipped = true
		g["bag"].erase(it)
	if was_equipped:
		g["equipped"][slot] = 0
	var new_rarity := String(RARITY_ORDER[ri + 1])
	var made := gear_add(profile, slot, new_rarity)
	made["level"] = mini(top, gear_level_max(new_rarity))
	return {"error": "", "item": made}


# --- 戰鬥加成 ---------------------------------------------------------------

## 開場時給 Player 的加成（指揮官能力、造型、裝備、寵物的被動）。
static func battle_bonus(profile: Dictionary) -> Dictionary:
	ensure(profile)
	var out := {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0,
		"pet_x": 1.0, "skill_x": 1.0, "cd_x": 1.0, "elem_x": {}, "pet_elem_x": {}, "counter_x": {}, "skill": "", "skill_evolved": false}
	var ch: Dictionary = profile["character"]
	out["crit"] = float(out["crit"]) + stat_value("crit", int(ch.get("crit", 0)))
	out["rate_x"] = float(out["rate_x"]) + stat_value("haste", int(ch.get("haste", 0)))
	# 造型：冷卻、剋制、屬性武器要等裝備和技能樹算完再加
	var skin := skin_total(profile)
	for k in ["attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x"]:
		out[k] = float(out[k]) + float(skin.get(k, 0.0))
	var g: Dictionary = profile["gear"]
	var stat_of: Dictionary = cfg("equipment")["stat"]
	var gsum := {"elem_x": {}}
	for slot in g["equipped"]:
		var it := _gear_find(profile, int(g["equipped"][slot]))
		if it.is_empty():
			continue
		var k := String(stat_of[String(it["slot"])])
		out[k] = float(out[k]) + gear_stat_value(String(it["slot"]), String(it["rarity"]), int(it["level"]))
		var ge := gear_element(it)
		for bonus in gear_bonuses(it):
			var bs := String(bonus["stat"])
			var bv := float(bonus["value"])
			if bs == "elem_x":
				gsum["elem_x"][ge] = float(gsum["elem_x"].get(ge, 0.0)) + bv
			else:
				gsum[bs] = float(gsum.get(bs, 0.0)) + bv
	# 寵物被動（霹靂貓的暴擊、雲朵羊的射速、尋寶犬的寶箱傷害）
	for pet in battle_pets(profile):
		var info := pet_info(String(pet["id"]))
		var s: Dictionary = info["stats"]
		var lv := int(pet["level"])
		match String(info["role"]):
			"crit":
				out["crit"] = float(out["crit"]) + float(s["crit"]) + float(s["per_level"]) * (lv - 1)
			"rate":
				out["rate_x"] = float(out["rate_x"]) + float(s["rate"]) + float(s["per_level"]) * (lv - 1)
			"chest":
				out["chest_x"] = float(out["chest_x"]) + float(s["chest_x"])
	# 0.13：裝備的隨機增益（加總有上限）
	var caps: Dictionary = cfg("equipment")["caps"]
	for k in ["attack_x", "crit", "rate_x", "elite_x", "chest_x", "pet_x", "skill_x"]:
		var v := float(gsum.get(k, 0.0))
		if caps.has(k):
			v = minf(v, float(caps[k]))
		out[k] = float(out[k]) + v
	out["cd_x"] = 1.0 - minf(float(gsum.get("cd_x", 0.0)), float(caps["cd_x"])) - float(skin.get("cd_x", 0.0))
	# 0.13：技能樹
	var tree := skill_bonus(profile)
	for e in Balance.elements():
		out["elem_x"][e] = 1.0 + float(gsum["elem_x"].get(e, 0.0)) + float(tree["weapon"][e]) + float(skin.get("elem_" + String(e), 0.0))
		out["pet_elem_x"][e] = 1.0 + float(tree["pet"][e])
		out["counter_x"][e] = float(tree["counter"][e]) + float(skin.get("counter_x", 0.0))
	var act := String(profile["skills"].get("active", ""))
	if act != "" and skill_level(profile, act, 1) > 0:
		out["skill"] = act
		out["skill_evolved"] = skill_level(profile, act, 5) > 0
		out["cd_x"] = maxf(float(cfg("skills")["cooldown_min_x"]), float(out["cd_x"]) - float(tree["cd"][act]))
	return out


# --- 0.13 指揮官技能樹 -----------------------------------------------------

static func skill_points_total(profile: Dictionary) -> int:
	var c: Dictionary = cfg("skills")
	var pr: Dictionary = profile.get("progress", {})
	return int(pr.get("normal", 0)) / int(c["points_normal"]) + int(pr.get("hard", 0)) / int(c["points_hard"]) + int(pr.get("hell", 0)) / int(c["points_hell"])


static func skill_points_used(profile: Dictionary) -> int:
	ensure(profile)
	var n := 0
	for e in profile["skills"]["levels"]:
		for v in profile["skills"]["levels"][e]:
			n += int(v)
	return n


static func skill_points_free(profile: Dictionary) -> int:
	return skill_points_total(profile) - skill_points_used(profile)


static func skill_level(profile: Dictionary, element: String, idx: int) -> int:
	var lv = profile.get("skills", {}).get("levels", {}).get(element)
	if typeof(lv) != TYPE_ARRAY or idx < 0 or idx >= (lv as Array).size():
		return 0
	return int(lv[idx])


## 這一格要先點亮哪幾格（內圈）。
static func skill_requires(idx: int) -> Array:
	var nodes: Array = cfg("skills")["nodes"]
	if idx < 0 or idx >= nodes.size():
		return []
	return nodes[idx].get("requires", [idx - 1] if idx > 0 else [])


## 能不能點這一格：內圈（前一格）至少 1 級、還沒滿、有點數。回傳錯誤碼，空字串＝可以。
static func skill_learn_check(profile: Dictionary, element: String, idx: int) -> String:
	ensure(profile)
	var nodes: Array = cfg("skills")["nodes"]
	if not Balance.elements().has(element) or idx < 0 or idx >= nodes.size():
		return "bad_request"
	if skill_level(profile, element, idx) >= int(nodes[idx]["max"]):
		return "max_level"
	for r in skill_requires(idx):
		if skill_level(profile, element, int(r)) <= 0:
			return "locked"
	if skill_points_free(profile) <= 0:
		return "no_points"
	return ""


static func learn_skill(profile: Dictionary, element: String, idx: int) -> Dictionary:
	var err := skill_learn_check(profile, element, idx)
	if err != "":
		return {"error": err}
	var lv: Array = profile["skills"]["levels"][element]
	lv[idx] = int(lv[idx]) + 1
	# 第一次解鎖主動技能、身上還沒裝：直接裝上
	if String(cfg("skills")["nodes"][idx]["kind"]) == "active" and String(profile["skills"]["active"]) == "":
		profile["skills"]["active"] = element
	return {"error": "", "level": int(lv[idx]), "free": skill_points_free(profile)}


static func respec_skills(profile: Dictionary) -> Dictionary:
	ensure(profile)
	if skill_points_used(profile) <= 0:
		return {"error": "nothing"}
	var cost := int(cfg("skills")["respec_gems"])
	if int(profile.get("gems", 0)) < cost:
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile["gems"]) - cost
	for e in profile["skills"]["levels"]:
		profile["skills"]["levels"][e] = [0, 0, 0, 0, 0, 0]
	profile["skills"]["active"] = ""
	return {"error": "", "free": skill_points_free(profile)}


static func set_active_skill(profile: Dictionary, element: String) -> Dictionary:
	ensure(profile)
	if element != "" and skill_level(profile, element, 1) <= 0:
		return {"error": "locked"}
	profile["skills"]["active"] = element
	return {"error": ""}


## 技能樹的被動加成：{weapon: {屬性: +x}, pet, counter, cd}。
static func skill_bonus(profile: Dictionary) -> Dictionary:
	var nodes: Array = cfg("skills")["nodes"]
	var out := {"weapon": {}, "pet": {}, "counter": {}, "cd": {}}
	var kind_key := {"weapon": "weapon", "pet": "pet", "effect": "counter", "cooldown": "cd"}
	for e in Balance.elements():
		for k in kind_key.values():
			out[k][e] = 0.0
		for i in nodes.size():
			var kind := String(nodes[i]["kind"])
			if kind_key.has(kind):
				var key := String(kind_key[kind])
				out[key][e] = float(out[key][e]) + float(nodes[i]["value"]) * skill_level(profile, e, i)
	return out


## 出戰的寵物：[{"id", "level", "star", "power"}]。
static func battle_pets(profile: Dictionary) -> Array:
	ensure(profile)
	var out: Array = []
	var slots: Array = profile["pets"]["slots"]
	for i in mini(slots.size(), pet_slots_open(profile)):
		var id := String(slots[i])
		if id == "" or not profile["pets"]["owned"].has(id):
			continue
		var p: Dictionary = profile["pets"]["owned"][id]
		out.append({"id": id, "level": int(p["level"]), "star": int(p["star"]), "power": pet_power(id, int(p["level"]), int(p["star"]))})
	return out


## 寶石鼠、金蛋雞：過關後額外的金幣比例與掉蛋機率（%）。
static func pet_economy(profile: Dictionary) -> Dictionary:
	var out := {"gold": 0.0, "egg": 0.0}
	for pet in battle_pets(profile):
		var info := pet_info(String(pet["id"]))
		var s: Dictionary = info["stats"]
		if String(info["role"]) == "gold":
			out["gold"] = float(out["gold"]) + float(s["gold"]) + float(s["per_level"]) * (int(pet["level"]) - 1)
		elif String(info["role"]) == "egg":
			out["egg"] = float(out["egg"]) + float(s["egg"])
	return out


# --- 關卡進度寶箱 -----------------------------------------------------------

static func stage_chest_reward(stage: int, milestone: int) -> Dictionary:
	var c: Dictionary = cfg("stage_chests")
	var i: int = ints(c["milestones"]).find(milestone)
	if i < 0:
		return {}
	var gold := rnd(Balance.first_clear_gold(stage) * float(c["gold_x"][i]))
	var gems := int(c["gems"][i])
	var items := {}
	if milestone == 100:
		if Balance.is_checkpoint(stage):
			gems = int(c["checkpoint_gems"])
		if stage % int(c["egg_every"]) == 0:
			items["egg_common"] = 1
	return {"gold": gold, "gems": gems, "items": items}


## 普通難度打完一場時記錄最佳進度（0～100）。
static func record_stage_progress(profile: Dictionary, stage: int, percent: int) -> void:
	ensure(profile)
	var best: Dictionary = profile["stage_best"]
	var key := str(stage)
	best[key] = maxi(int(best.get(key, 0)), clampi(percent, 0, 100))


static func claim_stage_chest(profile: Dictionary, stage: int, milestone: int) -> Dictionary:
	ensure(profile)
	var reward := stage_chest_reward(stage, milestone)
	if reward.is_empty():
		return {"error": "bad_request"}
	var key := str(stage)
	if int(profile["stage_best"].get(key, 0)) < milestone:
		return {"error": "not_done"}
	var claims: Dictionary = profile["stage_claims"]
	var got: Array = ints(claims.get(key, []))
	if got.has(milestone):
		return {"error": "already_claimed"}
	got.append(milestone)
	claims[key] = got
	_grant(profile, reward)
	return {"error": "", "reward": reward}


static func _grant(profile: Dictionary, reward: Dictionary) -> void:
	profile["gold"] = int(profile.get("gold", 0)) + int(reward.get("gold", 0))
	profile["gems"] = int(profile.get("gems", 0)) + int(reward.get("gems", 0))
	profile["tickets"] = int(profile.get("tickets", 0)) + int(reward.get("tickets", 0))
	Rules.add_items(profile, reward.get("items", {}))


## 一場關卡打完後（Rules.apply_battle 最後呼叫）：記錄普通難度的進度、寵物的金幣與掉蛋、失敗退還體力。
## now < 0 表示不處理體力（舊的呼叫）。
static func after_battle(profile: Dictionary, stage: int, difficulty: String, cleared: bool, kills: int, now: int, gold: int) -> Dictionary:
	ensure(profile)
	var out := {"pet_gold": 0, "items": {}, "energy_refund": 0, "percent": 0}
	if difficulty == "normal":
		var cells := int(Balance.stage_params(stage, "normal")["cells"])
		var pct := 100 if cleared else clampi((maxi(0, kills) * 100) / maxi(1, cells), 0, 99)
		record_stage_progress(profile, stage, pct)
		out["percent"] = pct
	var eco := pet_economy(profile)
	if cleared and float(eco["gold"]) > 0.0:
		out["pet_gold"] = rnd(gold * float(eco["gold"]))
		profile["gold"] = int(profile.get("gold", 0)) + int(out["pet_gold"])
	if cleared and float(eco["egg"]) > 0.0:
		var n := int(profile.get("stats", {}).get("battles", 0))
		if Balance.fnv1a32("%s|egg|%d" % [String(profile.get("player_id", "")), n]) % 100 < int(float(eco["egg"]) * 100.0):
			out["items"] = {"egg_common": 1}
			Rules.add_items(profile, out["items"])
	# 0.13：關主關（每 10 關）過關有機會掉裝備箱
	var bd: Dictionary = cfg("equipment")["boss_drop"]
	if cleared and stage % int(bd["every"]) == 0:
		var n2 := int(profile.get("stats", {}).get("battles", 0))
		if Balance.fnv1a32("%s|gearbox|%d|%d" % [String(profile.get("player_id", "")), stage, n2]) % 100 < int(bd.get(difficulty, 0)):
			var items: Dictionary = out["items"]
			items["gear_box"] = int(items.get("gear_box", 0)) + 1
			Rules.add_items(profile, {"gear_box": 1})
	if not cleared and now >= 0:
		var refund := mini(stage_energy_cost(stage, difficulty), int(cfg("energy")["fail_refund"]))
		if refund > 0:
			energy_add(profile, now, refund)
			out["energy_refund"] = refund
	return out


# --- 復活（說明見 server/meta.py）-----------------------------------

## 第 n 次復活（1 起算）的價格 {"wallet", "price"}；超過次數上限回傳空字典。difficulty 是 normal／hard／hell。
static func revive_price(stage: int, difficulty: String, n: int) -> Dictionary:
	var c: Dictionary = cfg("revive")
	if n < 1 or n > (c["currency"] as Array).size():
		return {}
	var wallet := String(c["currency"][n - 1])
	if n == 1 and difficulty == "normal" and stage <= int(c["free_until_stage"]):
		return {"wallet": wallet, "price": 0}
	if wallet == "gems":
		var base := 0
		for row in c["gems"]:
			if stage >= int(row[0]):
				base = int(row[1])
		return {"wallet": wallet, "price": (rnd(base * float(c["gems_difficulty_x"][difficulty]) * 10.0) + 49) / 50 * 5}
	var e: Dictionary = cfg("economy")
	var gold := float(e["first_clear_gold_base"]) * pow(float(e["gold_growth"]), stage - 1)
	var p := maxi(int(c["gold_min"]), rnd(gold * float(c["gold_x"]) * float(Balance.difficulty_info(difficulty)["gold_x"])))
	var k := 1
	while p / k >= 100:
		k *= 10
	return {"wallet": wallet, "price": (p + k / 2) / k * k}


static func revive_max() -> int:
	return (cfg("revive")["currency"] as Array).size()


static func _revive_state(profile: Dictionary, battle: String) -> Dictionary:
	var r = profile.get("revive")
	return r if typeof(r) == TYPE_DICTIONARY and String(r.get("battle", "")) == battle else {}


## 付第 n 次復活的錢。同一場同一次重送（連點、網路重試）不會再扣。
static func revive_pay(profile: Dictionary, battle: String, stage: int, difficulty: String, n: int) -> Dictionary:
	var r := _revive_state(profile, battle)
	if r.is_empty():
		revive_refund(profile)
		r = {"battle": battle, "paid": [], "back": false}
	if bool(r.get("back", false)):
		return {"error": "bad_revive"}
	var paid: Array = r["paid"]
	if n >= 1 and n <= paid.size():
		return {"error": "", "wallet": String(paid[n - 1]["w"]), "price": int(paid[n - 1]["p"])}
	var cost := revive_price(stage, difficulty, n)
	if cost.is_empty() or n != paid.size() + 1:
		return {"error": "revive_limit"}
	var w := String(cost["wallet"])
	if int(profile.get(w, 0)) < int(cost["price"]):
		return {"error": "not_enough_" + w}
	profile[w] = int(profile.get(w, 0)) - int(cost["price"])
	paid.append({"w": w, "p": int(cost["price"]), "done": false})
	profile["revive"] = r
	return {"error": "", "wallet": w, "price": int(cost["price"])}


## 前 k 次復活已經用掉（又走到終點、或自己放棄離開），之後不退。
static func revive_done(profile: Dictionary, battle: String, k: int) -> void:
	var r := _revive_state(profile, battle)
	if r.is_empty() or bool(r.get("back", false)):
		return
	var paid: Array = r["paid"]
	for i in mini(k, paid.size()):
		paid[i]["done"] = true


## 這場回報結果：真的復活了 used 次。付了卻沒復活成的退還；登入時退過、這場卻打完了的補扣（最多扣到 0）。
static func revive_settle(profile: Dictionary, battle: String, used: int) -> Dictionary:
	var out := {"gold": 0, "gems": 0}
	var r := _revive_state(profile, battle)
	if r.is_empty():
		return out
	var paid: Array = r["paid"]
	used = clampi(used, 0, paid.size())
	for i in paid.size():
		var e: Dictionary = paid[i]
		if bool(e.get("done", false)):
			continue
		var w := String(e["w"])
		var p := int(e["p"])
		if bool(r.get("back", false)):
			if i < used:
				profile[w] = maxi(0, int(profile.get(w, 0)) - p)
		elif i >= used:
			profile[w] = int(profile.get(w, 0)) + p
			out[w] += p
	if typeof(profile.get("stats")) != TYPE_DICTIONARY:
		profile["stats"] = {}
	if used > 0:
		profile["stats"]["revives"] = int(profile["stats"].get("revives", 0)) + used
	profile.erase("revive")
	return out


## 沒有打完的那一場：退還還沒用掉的復活費。登入時呼叫，退過就不會再退。
static func revive_refund(profile: Dictionary) -> Dictionary:
	var out := {"gold": 0, "gems": 0}
	var r = profile.get("revive")
	if typeof(r) != TYPE_DICTIONARY or bool(r.get("back", false)):
		return out
	for e in r.get("paid", []):
		if not bool(e.get("done", false)):
			out[String(e["w"])] += int(e["p"])
	for w in ["gold", "gems"]:
		profile[w] = int(profile.get(w, 0)) + int(out[w])
	r["back"] = true
	return out


# --- 副本 -------------------------------------------------------------------

static func dungeon_ids() -> Array:
	return cfg("dungeons")["unlock_stage"].keys()


## 副本等級：普通難度每過 10 關升 1 級（獎勵和敵人強度跟著變）。
static func dungeon_level(profile: Dictionary) -> int:
	return int(profile.get("progress", {}).get("normal", 0)) / 10 + 1


static func dungeon_stage(profile: Dictionary) -> int:
	return clampi(int(profile.get("progress", {}).get("normal", 0)), 1, Balance.max_stage())


static func dungeons_left(profile: Dictionary, dungeon: String, day: String) -> int:
	ensure(profile)
	var d: Dictionary = profile["dungeons"]
	if String(d.get("day", "")) != day:
		return int(cfg("dungeons")["attempts"])
	return maxi(0, int(cfg("dungeons")["attempts"]) - int(d.get("used", {}).get(dungeon, 0)))


static func dungeon_unlocked(profile: Dictionary, dungeon: String) -> bool:
	return int(profile.get("progress", {}).get("normal", 0)) >= int(cfg("dungeons")["unlock_stage"].get(dungeon, 999999))


## 副本獎勵預覽（打滿 100% 的話）。
static func dungeon_reward_preview(profile: Dictionary, dungeon: String) -> Dictionary:
	var r: Dictionary = cfg("dungeons")["reward"][dungeon]
	var lv := dungeon_level(profile)
	match dungeon:
		"gold":
			return {"gold": rnd(Balance.first_clear_gold(dungeon_stage(profile)) * float(r["gold_x"]))}
		"shard":
			return {"shards": int(r["shards_base"]) + int(r["shards_per_10"]) * (lv - 1)}
		"egg":
			return {"items": {String(r["full"]): 1}}
		"gear":
			return {"gear": int(r["pieces_full"])}
	return {}


static func check_dungeon_start(profile: Dictionary, dungeon: String, day: String) -> String:
	if not cfg("dungeons")["unlock_stage"].has(dungeon):
		return "bad_request"
	if not dungeon_unlocked(profile, dungeon):
		return "locked"
	if dungeons_left(profile, dungeon, day) <= 0:
		return "no_attempts"
	return ""


## 副本戰鬥參數：用目前進度那關的血量，固定 60 隻、固定路線。
## 0.12.6：每種副本有自己的玩法（dungeons.play）：速度、血量、機制、前段穿盔甲，鏈頭換成副本關主。
static func dungeon_params(profile: Dictionary, dungeon: String) -> Dictionary:
	var c: Dictionary = cfg("dungeons")
	var play: Dictionary = c.get("play", {}).get(dungeon, {})
	var variant := {"layout": String(c["layout"][dungeon]), "mechanics": Array(play.get("mechanics", [])).duplicate(), "cells": int(c["cells"]),
		"hp_x": float(c["hp_x"]) * float(play.get("hp_x", 1.0)), "element": String(cfg("elements")["dungeon"].get(dungeon, ""))}
	var p := Balance.stage_params(dungeon_stage(profile), "normal", variant)
	p["speed"] = float(p["speed"]) * float(play.get("speed_x", 1.0))
	var kinds: Array = p["kinds"]
	var hps: Array = p["hps"]
	var front := int(floor(float(play.get("armored_front", 0.0)) * kinds.size()))
	for i in range(1, mini(front + 1, kinds.size())):
		if String(kinds[i]) == "normal":
			kinds[i] = "armored"
	var boss_x := float(play.get("boss_hp_x", 0.0))
	if boss_x > 0.0 and kinds.size() > 1:
		kinds[0] = "boss"
		hps[0] = maxi(1, rnd(float(hps[0]) * boss_x))
	p["dungeon"] = dungeon
	p["boss_art"] = "dungeon_boss_" + dungeon
	p["bg_art"] = "bg_dungeon_" + dungeon
	return p


## 打完副本：照進度（擊殺比例 0～100）給獎勵，用掉一次次數。
static func apply_dungeon(profile: Dictionary, dungeon: String, percent: int, day: String, rng) -> Dictionary:
	ensure(profile)
	var d: Dictionary = profile["dungeons"]
	if String(d.get("day", "")) != day:
		d["day"] = day
		d["used"] = {}
	var used: Dictionary = d.get("used", {})
	used[dungeon] = int(used.get(dungeon, 0)) + 1
	d["used"] = used
	percent = clampi(percent, 0, 100)
	var r: Dictionary = cfg("dungeons")["reward"][dungeon]
	var out := {"error": "", "gold": 0, "gems": 0, "shards": {}, "items": {}, "gear": [], "percent": percent}
	Progression.track(profile, "dungeons", 1, day)
	match dungeon:
		"gold":
			var g := rnd(Balance.first_clear_gold(dungeon_stage(profile)) * float(r["gold_x"]) * percent / 100.0)
			profile["gold"] = int(profile.get("gold", 0)) + g
			out["gold"] = g
		"shard":
			var total := rnd((int(r["shards_base"]) + int(r["shards_per_10"]) * (dungeon_level(profile) - 1)) * percent / 100.0)
			var owned: Array = []
			for id in Balance.weapon_ids():
				if int(profile["weapons"].get(id, {}).get("level", 0)) > 0:
					owned.append(String(id))
			var w := String(profile.get("selected_weapon", "cannon"))
			if not owned.has(w):
				w = String(owned[0]) if not owned.is_empty() else "cannon"
			if total > 0:
				Balance.add_shards(profile["weapons"], w, total)
				out["shards"] = {w: total}
		"egg":
			var egg := ""
			if percent >= 100:
				egg = String(r["full"])
			elif percent >= 50:
				egg = String(r["half"])
			if egg != "":
				Rules.add_items(profile, {egg: 1})
				out["items"] = {egg: 1}
		"gear":
			var n := 0
			if percent >= 100:
				n = int(r["pieces_full"])
			elif percent >= 50:
				n = int(r["pieces_half"])
			for i in n:
				out["gear"].append(gear_roll(profile, dungeon_level(profile), rng))
	return out


# --- 挑戰大廳（每週） --------------------------------------------------------

static func hall_state(profile: Dictionary, week: String) -> Dictionary:
	ensure(profile)
	var h: Dictionary = profile["hall"]
	if String(h.get("week", "")) != week:
		h["week"] = week
		h["best"] = {}
		h["claimed"] = {}
	return h


static func hall_tier(tier: String) -> Dictionary:
	for t in cfg("challenge_hall")["tiers"]:
		if String(t["id"]) == tier:
			return t
	return {}


static func hall_unlocked(profile: Dictionary) -> bool:
	return int(profile.get("progress", {}).get("normal", 0)) >= int(cfg("challenge_hall")["unlock_stage"])


static func hall_params(profile: Dictionary, tier: String, week: String) -> Dictionary:
	var c: Dictionary = cfg("challenge_hall")
	var t := hall_tier(tier)
	var layouts: Array = ["coil_zig_l", "coil_zig_r", "coil_pin_l", "coil_pin_r", "coil_spiral_cw", "coil_spiral_ccw", "coil_loop_l", "coil_loop_r"]
	var layout := String(layouts[Balance.fnv1a32(week + "|" + tier) % layouts.size()])
	var mechs: Array = ["enrage", "regen", "surge", "evolve"]
	var mech := String(mechs[Balance.fnv1a32(week + "#" + tier) % mechs.size()])
	var variant := {"layout": layout, "mechanics": [mech], "cells": int(c["cells"]), "hp_x": float(t["hp_x"])}
	return Balance.stage_params(dungeon_stage(profile), "normal", variant)


static func hall_reward(tier: String, milestone: int) -> Dictionary:
	var c: Dictionary = cfg("challenge_hall")
	var i: int = ints(c["milestones"]).find(milestone)
	var ti := 0
	for k in c["tiers"].size():
		if String(c["tiers"][k]["id"]) == tier:
			ti = k
	if i < 0:
		return {}
	var x := int(c["reward"]["tier_x"][ti])
	var items := {}
	if milestone == int(c["reward"].get("gear_box_at", -1)):
		items[String(c["reward"]["gear_box"][ti])] = 1
	return {"tickets": int(c["reward"]["tickets"][i]) * x, "gems": int(c["reward"]["gems"][i]) * x, "gold": 0, "items": items}


static func apply_hall(profile: Dictionary, tier: String, percent: int, week: String) -> Dictionary:
	if hall_tier(tier).is_empty():
		return {"error": "bad_request"}
	var h := hall_state(profile, week)
	var best: Dictionary = h["best"]
	var p := clampi(percent, 0, 100)
	var improved := p > int(best.get(tier, 0))
	best[tier] = maxi(int(best.get(tier, 0)), p)
	return {"error": "", "percent": p, "best": int(best[tier]), "improved": improved}


static func claim_hall(profile: Dictionary, tier: String, milestone: int, week: String) -> Dictionary:
	var reward := hall_reward(tier, milestone)
	if reward.is_empty() or hall_tier(tier).is_empty():
		return {"error": "bad_request"}
	var h := hall_state(profile, week)
	if int(h["best"].get(tier, 0)) < milestone:
		return {"error": "not_done"}
	var claimed: Dictionary = h["claimed"]
	var got: Array = ints(claimed.get(tier, []))
	if got.has(milestone):
		return {"error": "already_claimed"}
	got.append(milestone)
	claimed[tier] = got
	_grant(profile, reward)
	return {"error": "", "reward": reward}


# --- 商店：特惠刷新、額外格、寶箱抽獎、限時禮包、兌換 ------------------------

static func _shop_state(profile: Dictionary, day: String) -> Dictionary:
	ensure(profile)
	var s: Dictionary = profile["shop2"]
	if String(s.get("day", "")) != day:
		s["day"] = day
		s["refreshes"] = 0
		s["refills"] = 0
		s["extra"] = {}
	return s


## 特惠商店用的「日期鍵」：刷新過就換一組商品（用這個鍵算商品，兩端一致）。
static func shop_key(profile: Dictionary, day: String) -> String:
	var n := int(_shop_state(profile, day).get("refreshes", 0))
	return day if n == 0 else "%s#%d" % [day, n]


static func shop_refresh_cost(profile: Dictionary, day: String) -> int:
	var costs: Array = cfg("shop2")["refresh_gems"]
	var n := int(_shop_state(profile, day).get("refreshes", 0))
	return -1 if n >= costs.size() else int(costs[n])


## 刷新特惠商品：花寶石換一組新商品，購買次數重算。
static func shop_refresh(profile: Dictionary, day: String) -> Dictionary:
	var cost := shop_refresh_cost(profile, day)
	if cost < 0:
		return {"error": "sold_out"}
	if int(profile.get("gems", 0)) < cost:
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile["gems"]) - cost
	var s := _shop_state(profile, day)
	s["refreshes"] = int(s["refreshes"]) + 1
	s["extra"] = {}
	profile["shop"] = {"day": shop_key(profile, day), "bought": {}}
	return {"error": ""}


## 特惠商店的額外格（體力、寵物蛋、裝備），價格依進度與今天的折扣。
static func extra_offers(profile: Dictionary, day: String) -> Array:
	var out: Array = []
	var unit := Balance.shard_gold_value(int(profile.get("progress", {}).get("normal", 0)))
	var discounts: Array = cfg("shop2")["discounts"]
	var key := shop_key(profile, day)
	for slot in cfg("shop2")["extra_slots"]:
		var sid := String(slot["id"])
		var disc := float(discounts[Balance.fnv1a32(String(profile.get("player_id", "")) + "|" + key + "|" + sid) % discounts.size()])
		var offer := {"slot": sid, "item": String(slot["item"]), "currency": String(slot["currency"]), "limit": int(slot["limit"]), "discount": disc}
		if offer["currency"] == "gems":
			offer["price"] = maxi(1, rnd(int(slot["gems"]) * disc))
		else:
			offer["price"] = maxi(1, rnd(unit * float(slot["price_x"]) * disc))
		if slot.has("amount"):
			offer["amount"] = int(slot["amount"])
		out.append(offer)
	return out


static func buy_extra(profile: Dictionary, slot_id: String, day: String, now: int, rng) -> Dictionary:
	var offer := {}
	for o in extra_offers(profile, day):
		if String(o["slot"]) == slot_id:
			offer = o
	if offer.is_empty():
		return {"error": "bad_slot"}
	var s := _shop_state(profile, day)
	var bought: Dictionary = s.get("extra", {})
	if int(bought.get(slot_id, 0)) >= int(offer["limit"]):
		return {"error": "sold_out"}
	var wallet := "gems" if offer["currency"] == "gems" else "gold"
	if int(profile.get(wallet, 0)) < int(offer["price"]):
		return {"error": "not_enough_" + wallet}
	profile[wallet] = int(profile[wallet]) - int(offer["price"])
	bought[slot_id] = int(bought.get(slot_id, 0)) + 1
	s["extra"] = bought
	Progression.track(profile, "shop_buys", 1, day)
	match String(offer["item"]):
		"energy":
			energy_add(profile, now, int(offer["amount"]))
			return {"error": "", "energy": int(offer["amount"])}
		"gear":
			return {"error": "", "gear": [gear_roll(profile, dungeon_level(profile), rng)]}
		_:
			Rules.add_items(profile, {String(offer["item"]): 1})
			return {"error": "", "items": {String(offer["item"]): 1}}


## 寶箱等級：累積抽了幾次（等級越高，寶箱給的碎片越多、裝備越好）。
static func gacha_level(profile: Dictionary) -> int:
	ensure(profile)
	var pulls := int(profile["shop2"].get("pulls", 0))
	var lv := 0
	for t in cfg("shop2")["gacha"]["levels"]:
		if pulls >= int(t):
			lv += 1
	return lv


## 抽寶箱：count = 1 或 10。每抽一次 = 開一個稀有寶箱（碎片 + 金幣），另有機會多一件裝備。
static func gacha_pull(profile: Dictionary, count: int, rng) -> Dictionary:
	ensure(profile)
	var g: Dictionary = cfg("shop2")["gacha"]
	if count != 1 and count != 10:
		return {"error": "bad_request"}
	var cost := int(g["single"]) if count == 1 else int(g["ten"])
	if int(profile.get("gems", 0)) < cost:
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile["gems"]) - cost
	var results: Array = []
	for i in count:
		var lv := gacha_level(profile)
		Rules.add_items(profile, {"chest_rare": 1})
		var opened := _open_chest_rng(profile, "chest_rare", rng, 1.0 + 0.1 * (lv - 1))
		var gear := {}
		if rng.randi_range(1, 100) <= int(float(g["gear_chance"]) * 100.0):
			gear = gear_roll(profile, 5 * lv, rng)
		opened["gear"] = gear
		results.append(opened)
		profile["shop2"]["pulls"] = int(profile["shop2"].get("pulls", 0)) + 1
	return {"error": "", "results": results, "level": gacha_level(profile)}


## 和 Rules.open_chest 一樣，但用傳進來的 rng（兩端一致）並乘上碎片倍率。
static func _open_chest_rng(profile: Dictionary, item_id: String, rng, shard_x: float) -> Dictionary:
	var bag: Dictionary = profile.get("items", {})
	bag[item_id] = int(bag.get(item_id, 0)) - 1
	if int(bag[item_id]) <= 0:
		bag.erase(item_id)
	var info := Balance.item_info(item_id)
	var owned: Array = []
	for id in Balance.weapon_ids():
		if int(profile["weapons"].get(id, {}).get("level", 0)) > 0:
			owned.append(String(id))
	var pool := owned.duplicate()
	var next := Balance.upcoming_weapon(owned)
	if next != "":
		pool.append(next)
	var shards := {}
	for i in int(info["rolls"]):
		var w := String(pool[rng.randi_range(0, pool.size() - 1)])
		shards[w] = int(shards.get(w, 0)) + rnd(rng.randi_range(int(info["shards_min"]), int(info["shards_max"])) * shard_x)
	var gold := rnd(Balance.first_clear_gold(maxi(1, int(profile["progress"].get("normal", 0)))) * float(info["gold_x"]))
	profile["gold"] = int(profile.get("gold", 0)) + gold
	var new_weapons: Array = []
	for w in shards:
		new_weapons.append_array(Balance.add_shards(profile["weapons"], String(w), int(shards[w])))
	return {"gold": gold, "shards": shards, "new_weapons": new_weapons}


static func limited_offers() -> Array:
	return cfg("shop2")["limited"]


static func buy_limited(profile: Dictionary, pack: String, day: String, now: int) -> Dictionary:
	ensure(profile)
	var offer := {}
	for o in limited_offers():
		if String(o["id"]) == pack:
			offer = o
	if offer.is_empty():
		return {"error": "bad_slot"}
	var s: Dictionary = profile["shop2"]
	var week := week_of(day)
	if String(s.get("week", "")) != week:
		s["week"] = week
		s["limited"] = []
	if s["limited"].has(pack):
		return {"error": "sold_out"}
	if int(profile.get("gems", 0)) < int(offer["gems"]):
		return {"error": "not_enough_gems"}
	profile["gems"] = int(profile["gems"]) - int(offer["gems"])
	s["limited"].append(pack)
	var c: Dictionary = offer["contents"]
	var reward := {"gold": rnd(Balance.first_clear_gold(maxi(1, int(profile.get("progress", {}).get("normal", 0)))) * float(c.get("gold_x", 0.0))), "gems": 0, "items": c.get("items", {})}
	_grant(profile, reward)
	if c.has("energy"):
		energy_add(profile, now, int(c["energy"]))
	return {"error": "", "reward": reward, "energy": int(c.get("energy", 0))}


static func buy_exchange(profile: Dictionary, offer_id: String, now: int) -> Dictionary:
	ensure(profile)
	var offer := {}
	for o in cfg("shop2")["exchange"]:
		if String(o["id"]) == offer_id:
			offer = o
	if offer.is_empty():
		return {"error": "bad_slot"}
	if offer.has("skin") and profile["character"]["skins"].has(String(offer["skin"])):
		return {"error": "already_owned"}
	if int(profile.get("tickets", 0)) < int(offer["tickets"]):
		return {"error": "not_enough_tickets"}
	profile["tickets"] = int(profile["tickets"]) - int(offer["tickets"])
	if offer.has("skin"):
		profile["character"]["skins"].append(String(offer["skin"]))
	if offer.has("items"):
		Rules.add_items(profile, offer["items"])
	if offer.has("energy"):
		energy_add(profile, now, int(offer["energy"]))
	return {"error": "", "offer": offer_id}


## 地球景色：第幾關用哪個背景。
static func biome(stage: int) -> String:
	var out := "grassland"
	for b in cfg("biomes"):
		if stage >= int(b["from"]):
			out = String(b["id"])
	return out


# --- 統一入口（伺服器 POST /api/meta 對應） ---------------------------------

## action 和參數對應到上面的函式；伺服器的 r_meta 用同一張表。
static func dispatch(profile: Dictionary, action: String, args: Dictionary, now: int, day: String, rng) -> Dictionary:
	ensure(profile)
	match action:
		"energy_refill":
			return energy_refill(profile, now, day)
		"upgrade_stat":
			return upgrade_stat(profile, String(args.get("stat", "")), int(args.get("count", 1)))
		"buy_skin":
			return buy_skin(profile, String(args.get("skin", "")))
		"equip_skin":
			return equip_skin(profile, String(args.get("skin", "")))
		"hatch":
			return hatch(profile, String(args.get("item", "")), rng, day)
		"upgrade_pet":
			return upgrade_pet(profile, String(args.get("pet", "")))
		"star_pet":
			return star_up_pet(profile, String(args.get("pet", "")))
		"pet_slot":
			return set_pet_slot(profile, int(args.get("slot", -1)), String(args.get("pet", "")))
		"weapon_slot":
			return set_weapon_slot(profile, int(args.get("slot", -1)), String(args.get("weapon", "")))
		"upgrade_gear":
			return upgrade_gear(profile, int(args.get("uid", 0)))
		"equip_gear":
			return equip_gear(profile, int(args.get("uid", 0)))
		"merge_gear":
			return merge_gear(profile, args.get("uids", []))
		"salvage_gear":
			return salvage_gear(profile, args.get("uids", []))
		"open_gear":
			return open_gear_box(profile, String(args.get("item", "")), rng)
		"learn_skill":
			return learn_skill(profile, String(args.get("element", "")), int(args.get("node", -1)))
		"respec_skills":
			return respec_skills(profile)
		"active_skill":
			return set_active_skill(profile, String(args.get("element", "")))
		"stage_chest":
			return claim_stage_chest(profile, int(args.get("stage", 0)), int(args.get("milestone", 0)))
		"hall_claim":
			return claim_hall(profile, String(args.get("tier", "")), int(args.get("milestone", 0)), week_of(day))
		"shop_refresh":
			return shop_refresh(profile, day)
		"buy_extra":
			return buy_extra(profile, String(args.get("slot", "")), day, now, rng)
		"gacha":
			return gacha_pull(profile, int(args.get("count", 1)), rng)
		"buy_limited":
			return buy_limited(profile, String(args.get("pack", "")), day, now)
		"exchange":
			return buy_exchange(profile, String(args.get("offer", "")), now)
	return {"error": "bad_request"}
