class_name Rules
extends RefCounted
## 遊戲進度規則（遊戲端），和 server/app.py 的同名函式一一對應：
##   apply_battle、upgrade_turret、upgrade_weapon、buy、max_playable。
## 連線時由伺服器執行；開發模式（沒設定伺服器）時遊戲在本機執行同一套規則。
## 失敗時回傳錯誤代碼（和伺服器的 error 相同），成功回傳空字串。


## 新存檔（和 server/app.py 的 default_profile 對應）。
static func default_profile(version := 2) -> Dictionary:
	var weapons := {}
	for id in Balance.weapon_ids():
		weapons[String(id)] = {"level": 1 if Balance.weapon_unlock_shards(String(id)) == 0 else 0, "shards": 0}
	return {
		"version": version,
		"player_id": "",
		"nickname": "",
		"gold": 0,
		"gems": 0,
		"turret_level": 1,
		"progress": {"normal": 0, "hard": 0, "hell": 0},
		"weapons": weapons,
		"items": {},
		"selected_weapon": "cannon",
		"shop": {"day": "", "bought": {}},
		"challenge": {"day": "", "cleared": false},
		"stats": {"battles": 0, "clears": 0},
		"revision": 0,
	}


## 前一個難度（困難的前一個是普通）。普通回傳空字串。
static func previous_difficulty(difficulty: String) -> String:
	var order := Balance.difficulties()
	var i := order.find(difficulty)
	return String(order[i - 1]) if i > 0 else ""


static func max_playable(profile: Dictionary, difficulty: String) -> int:
	var progress: Dictionary = profile.get("progress", {})
	var n := mini(int(progress.get(difficulty, 0)) + 1, Balance.max_stage())
	var prev := previous_difficulty(difficulty)
	if prev != "":
		n = mini(n, int(progress.get(prev, 0)))
	return n


## 這一區的每日重置在 UTC 幾點（+8 = 台北午夜）。連線登入時由伺服器告訴遊戲（見 data/regions.json）；
## 開發模式是 0（UTC 0 點、台灣時間早上 8 點換日），和伺服器的 dev 區一樣。
static var day_offset_hours := 0.0


## 今天的日期（依這一區的每日重置時間）：商店、每日任務、副本次數都用這個換日。
static func today() -> String:
	return day_at(int(Time.get_unix_time_from_system()))


## 某個時間點在這一區是哪一天（和伺服器 server/regions.py 的 day_of 一樣）。
static func day_at(unix: int) -> String:
	var d := Time.get_date_dict_from_unix_time(unix + int(day_offset_hours * 3600.0))
	return "%04d%02d%02d" % [d["year"], d["month"], d["day"]]


## 距離下一次每日重置還有幾秒。
static func seconds_to_daily_reset(now_unix: int) -> int:
	return 86400 - posmod(now_unix + int(day_offset_hours * 3600.0), 86400)


## 距離下一次每週重置（週一，依這一區的每日重置時間）還有幾秒。
static func seconds_to_weekly_reset(now_unix: int) -> int:
	return 604800 - posmod(now_unix + int(day_offset_hours * 3600.0) - 1767571200, 604800)


static func apply_battle(profile: Dictionary, stage: int, difficulty: String, cleared: bool, weapon_id: String, kills := 0, day := "", now := -1) -> Dictionary:
	var progress: Dictionary = profile["progress"]
	var first_clear := cleared and stage > int(progress.get(difficulty, 0))
	var used := weapon_id if int(profile["weapons"].get(weapon_id, {}).get("level", 0)) > 0 else ""
	var rewards := Balance.stage_rewards(stage, difficulty, cleared, first_clear, used)
	profile["gold"] = int(profile.get("gold", 0)) + int(rewards["gold"])
	profile["gems"] = int(profile.get("gems", 0)) + int(rewards["gems"])
	var new_weapons: Array = []
	for w in rewards["shards"]:
		new_weapons.append_array(Balance.add_shards(profile["weapons"], String(w), int(rewards["shards"][w])))
	add_items(profile, rewards["items"])
	if first_clear:
		progress[difficulty] = stage
	if day == "":
		day = today()
	Progression.track(profile, "battles", 1, day)
	Progression.track(profile, "kills", clampi(kills, 0, Progression.kills_cap(stage)), day)
	if cleared:
		Progression.track(profile, "clears", 1, day)
		if Balance.is_checkpoint(stage):
			Progression.track(profile, "boss_clears", 1, day)
		if difficulty == "hard" or difficulty == "hell":
			Progression.track(profile, difficulty + "_clears", 1, day)
	var extra := Meta.after_battle(profile, stage, difficulty, cleared, kills, now, int(rewards["gold"]))
	var items: Dictionary = rewards["items"].duplicate()
	for k in extra["items"]:
		items[k] = int(items.get(k, 0)) + int(extra["items"][k])
	return {
		"reward": int(rewards["gold"]),
		"gold": int(rewards["gold"]),
		"gems": int(rewards["gems"]),
		"shards": rewards["shards"],
		"items": items,
		"first_clear": first_clear,
		"new_weapons": new_weapons,
		"pet_gold": int(extra["pet_gold"]),
		"energy_refund": int(extra["energy_refund"]),
		"percent": int(extra["percent"]),
	}


## 每日挑戰（對應 server/app.py 的 challenge_today、challenge_done、apply_challenge）。
static func challenge_today(profile: Dictionary, day: String) -> Dictionary:
	return Balance.challenge_info(day, int(profile.get("progress", {}).get("normal", 0)))


static func challenge_done(profile: Dictionary, day: String) -> bool:
	var c: Dictionary = profile.get("challenge", {})
	return String(c.get("day", "")) == day and bool(c.get("cleared", false))


## day 是挑戰的日期（開戰那天），now_day 是任務計數用的日期（回報那天）。
static func apply_challenge(profile: Dictionary, day: String, cleared: bool, kills := 0, now_day := "") -> Dictionary:
	var info := challenge_today(profile, day)
	var out := {"reward": 0, "gold": 0, "gems": 0, "shards": {}, "items": {}, "first_clear": false, "new_weapons": [], "challenge": true}
	if now_day == "":
		now_day = day
	Progression.track(profile, "battles", 1, now_day)
	if not info.is_empty():
		var variant := {"layout": info["layout"], "mechanics": info["mechanics"]}
		Progression.track(profile, "kills", clampi(kills, 0, Progression.kills_cap(int(info["stage"]), variant)), now_day)
	if not cleared or info.is_empty() or challenge_done(profile, day):
		return out
	Progression.track(profile, "clears", 1, now_day)
	Progression.track(profile, "challenge_clears", 1, now_day)
	var r: Dictionary = info["rewards"]
	profile["gold"] = int(profile.get("gold", 0)) + int(r["gold"])
	profile["gems"] = int(profile.get("gems", 0)) + int(r["gems"])
	var new_weapons: Array = []
	for w in r["shards"]:
		new_weapons.append_array(Balance.add_shards(profile["weapons"], String(w), int(r["shards"][w])))
	profile["challenge"] = {"day": day, "cleared": true}
	out["reward"] = int(r["gold"])
	out["gold"] = int(r["gold"])
	out["gems"] = int(r["gems"])
	out["shards"] = r["shards"].duplicate()
	out["first_clear"] = true
	out["new_weapons"] = new_weapons
	return out


static func upgrade_turret(profile: Dictionary) -> String:
	var level := int(profile.get("turret_level", 1))
	if level >= Balance.turret_level_max():
		return "max_level"
	var cost := Balance.upgrade_cost(level)
	if int(profile.get("gold", 0)) < cost:
		return "not_enough_gold"
	profile["gold"] = int(profile["gold"]) - cost
	profile["turret_level"] = level + 1
	Progression.track(profile, "upgrades", 1, today())
	return ""


## 用碎片升級武器；碎片不夠時，use_gold 為 true 就用金幣補上缺的碎片。
static func weapon_upgrade_price(profile: Dictionary, weapon_id: String) -> Dictionary:
	var w: Dictionary = profile["weapons"].get(weapon_id, {})
	var level := int(w.get("level", 0))
	var need := Balance.weapon_upgrade_shards(weapon_id, level)
	var missing := maxi(0, need - int(w.get("shards", 0)))
	var progress: Dictionary = profile.get("progress", {})
	return {"shards": need, "missing": missing, "gold": missing * Balance.gold_per_missing_shard(int(progress.get("normal", 0)))}


static func upgrade_weapon(profile: Dictionary, weapon_id: String, use_gold: bool) -> String:
	if not profile["weapons"].has(weapon_id):
		return "bad_weapon"
	var w: Dictionary = profile["weapons"][weapon_id]
	var level := int(w.get("level", 0))
	if level <= 0:
		return "weapon_locked"
	if level >= Balance.weapon_level_max():
		return "max_level"
	var price := weapon_upgrade_price(profile, weapon_id)
	if int(price["missing"]) > 0:
		if not use_gold:
			return "not_enough_shards"
		if int(profile.get("gold", 0)) < int(price["gold"]):
			return "not_enough_gold"
		profile["gold"] = int(profile["gold"]) - int(price["gold"])
		w["shards"] = 0
	else:
		w["shards"] = int(w["shards"]) - int(price["shards"])
	w["level"] = level + 1
	Progression.track(profile, "upgrades", 1, today())
	return ""


static func buy(profile: Dictionary, slot: String, day: String) -> Dictionary:
	var owned: Array = []
	for id in profile["weapons"]:
		if int(profile["weapons"][id].get("level", 0)) > 0:
			owned.append(String(id))
	var key := Meta.shop_key(profile, day)
	var offers := Balance.shop_offers(String(profile.get("player_id", "")), key, int(profile["progress"].get("normal", 0)), owned)
	var offer: Dictionary = {}
	for o in offers:
		if String(o["slot"]) == slot:
			offer = o
	if offer.is_empty():
		return {"error": "bad_slot"}
	var shop: Dictionary = profile.get("shop", {})
	if String(shop.get("day", "")) != key:
		shop = {"day": key, "bought": {}}
	var bought: Dictionary = shop.get("bought", {})
	if int(bought.get(slot, 0)) >= int(offer["limit"]):
		return {"error": "sold_out"}
	var wallet := "gems" if offer["currency"] == "gems" else "gold"
	if int(profile.get(wallet, 0)) < int(offer["price"]):
		return {"error": "not_enough_" + wallet}
	profile[wallet] = int(profile[wallet]) - int(offer["price"])
	bought[slot] = int(bought.get(slot, 0)) + 1
	shop["bought"] = bought
	profile["shop"] = shop
	Progression.track(profile, "shop_buys", 1, day)
	var item := String(offer.get("item", ""))
	if item == "gold":
		profile["gold"] = int(profile.get("gold", 0)) + int(offer["gold"])
		return {"error": "", "gold": offer["gold"]}
	if item != "":
		add_items(profile, {item: 1})
		return {"error": "", "item": item}
	var got := Balance.add_shards(profile["weapons"], String(offer["weapon"]), int(offer["shards"]))
	return {"error": "", "weapon": offer["weapon"], "shards": offer["shards"], "new_weapons": got}


static func add_items(profile: Dictionary, items: Dictionary) -> void:
	var bag: Dictionary = profile.get("items", {})
	for id in items:
		bag[id] = int(bag.get(id, 0)) + int(items[id])
	profile["items"] = bag


## 開寶箱：隨機給幾種武器的碎片（已擁有的武器和下一把新武器）加上金幣。
## 隨機結果由執行的那一端決定（連線時是伺服器），所以兩端不需要一樣。
static func open_chest(profile: Dictionary, item_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var bag: Dictionary = profile.get("items", {})
	if int(bag.get(item_id, 0)) <= 0:
		return {"error": "no_item"}
	var info := Balance.item_info(item_id)
	if info.is_empty():
		return {"error": "bad_item"}
	bag[item_id] = int(bag[item_id]) - 1
	if int(bag[item_id]) <= 0:
		bag.erase(item_id)
	Progression.track(profile, "chests", 1, today())
	var owned: Array = []
	for id in profile["weapons"]:
		if int(profile["weapons"][id].get("level", 0)) > 0:
			owned.append(String(id))
	var pool := owned.duplicate()
	var next := Balance.upcoming_weapon(owned)
	if next != "":
		pool.append(next)
	var shards := {}
	for i in int(info["rolls"]):
		var w := String(pool[rng.randi_range(0, pool.size() - 1)])
		shards[w] = int(shards.get(w, 0)) + rng.randi_range(int(info["shards_min"]), int(info["shards_max"]))
	if next != "" and int(info.get("upcoming_bonus", 0)) > 0:
		shards[next] = int(shards.get(next, 0)) + int(info["upcoming_bonus"])
	var gold := roundi(Balance.first_clear_gold(maxi(1, int(profile["progress"].get("normal", 0)))) * float(info["gold_x"]))
	profile["gold"] = int(profile.get("gold", 0)) + gold
	var new_weapons: Array = []
	for w in shards:
		new_weapons.append_array(Balance.add_shards(profile["weapons"], String(w), int(shards[w])))
	return {"error": "", "gold": gold, "shards": shards, "new_weapons": new_weapons}
