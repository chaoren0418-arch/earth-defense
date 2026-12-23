class_name Progression
extends RefCounted
## 每日任務、成就、七日登入獎勵（遊戲端），和 server/progression.py 一一對應。
## 連線時由伺服器執行；開發模式時遊戲在本機執行同一套規則。
## 存檔欄位說明見 server/progression.py 開頭。

const STAT_KEYS := [
	"battles", "clears", "kills", "boss_clears", "hard_clears", "hell_clears", "upgrades",
	"chests", "shop_buys", "challenge_clears", "raid_attempts", "raid_kills",
]


static func config() -> Dictionary:
	return Balance.config()["missions"]


static func _level(profile: Dictionary) -> int:
	return maxi(1, int(profile.get("progress", {}).get("normal", 0)))


static func resolve_reward(profile: Dictionary, reward: Dictionary) -> Dictionary:
	var gold := Balance._round_half_even(Balance.first_clear_gold(_level(profile)) * float(reward.get("gold_x", 0.0)))
	var items := {}
	var src: Dictionary = reward.get("items", {})
	for k in src:
		items[String(k)] = int(src[k])
	return {"gold": gold + int(reward.get("gold", 0)), "gems": int(reward.get("gems", 0)), "items": items}


static func grant(profile: Dictionary, reward: Dictionary) -> void:
	profile["gold"] = int(profile.get("gold", 0)) + int(reward["gold"])
	profile["gems"] = int(profile.get("gems", 0)) + int(reward["gems"])
	var bag: Dictionary = profile.get("items", {})
	for k in reward["items"]:
		bag[k] = int(bag.get(k, 0)) + int(reward["items"][k])
	profile["items"] = bag


static func _daily(profile: Dictionary, day: String) -> Dictionary:
	var d = profile.get("daily")
	if typeof(d) != TYPE_DICTIONARY or String(d.get("day", "")) != day:
		d = {"day": day, "count": {}, "claimed": [], "bonus": false}
		profile["daily"] = d
	return d


static func track(profile: Dictionary, key: String, n: int, day: String) -> void:
	if n <= 0:
		return
	var stats: Dictionary = profile.get("stats", {})
	stats[key] = int(stats.get(key, 0)) + n
	profile["stats"] = stats
	var d := _daily(profile, day)
	var count: Dictionary = d["count"]
	count[key] = int(count.get(key, 0)) + n


static func stat_value(profile: Dictionary, stat: String) -> int:
	if stat.begins_with("progress."):
		return int(profile.get("progress", {}).get(stat.substr(9), 0))
	if stat == "weapons_owned":
		var n := 0
		for id in profile.get("weapons", {}):
			if int(profile["weapons"][id].get("level", 0)) > 0:
				n += 1
		return n
	if stat == "turret_level":
		return int(profile.get("turret_level", 1))
	return int(profile.get("stats", {}).get(stat, 0))


static func _available(m: Dictionary, profile: Dictionary, online: bool) -> bool:
	if bool(m.get("online", false)) and not online:
		return false
	return int(profile.get("progress", {}).get("normal", 0)) >= int(m.get("unlock_stage", 0))


## 一場最多承認幾隻（分裂機制會多出小怪，所以給格子數的倍數）。
static func kills_cap(stage: int, variant: Dictionary = {}) -> int:
	var cells := int(Balance.stage_params(stage, "normal", variant)["cells"])
	return int(cells * float(config().get("kills_cap_x", 2.0)))


static func _ach_reward(a: Dictionary, tier: int) -> Dictionary:
	var r := {"gems": int(a["gems"][tier])}
	var items := {}
	# 0.13：關卡進度成就每一階都給裝備箱
	var each: Dictionary = a.get("items_each", {})
	for k in each:
		items[String(k)] = int(each[k])
	if tier == a["goals"].size() - 1 and a.has("items_last"):
		for k in a["items_last"]:
			items[String(k)] = int(items.get(String(k), 0)) + int(a["items_last"][k])
	if not items.is_empty():
		r["items"] = items
	return r


## 任務畫面要顯示的全部內容（不改存檔）。
static func view(profile: Dictionary, day: String, online: bool) -> Dictionary:
	var c := config()
	var d = profile.get("daily")
	if typeof(d) != TYPE_DICTIONARY or String(d.get("day", "")) != day:
		d = {"count": {}, "claimed": [], "bonus": false}
	var daily: Array = []
	var done := 0
	for m in c["daily"]:
		if not _available(m, profile, online):
			continue
		var prog := mini(int(m["goal"]), int(d["count"].get(m["stat"], 0)))
		var claimed: bool = d["claimed"].has(m["id"])
		if claimed:
			done += 1
		daily.append({"id": m["id"], "stat": m["stat"], "goal": int(m["goal"]), "progress": prog,
			"claimed": claimed, "claimable": prog >= int(m["goal"]) and not claimed,
			"reward": resolve_reward(profile, m["reward"])})
	var need := mini(int(c["daily_bonus"]["need"]), daily.size())
	var bonus_claimed := bool(d.get("bonus", false))
	var bonus := {"need": need, "done": done, "claimed": bonus_claimed,
		"claimable": done >= need and not bonus_claimed,
		"reward": resolve_reward(profile, c["daily_bonus"]["reward"])}
	var ach: Array = []
	var tiers = profile.get("achievements", {})
	if typeof(tiers) != TYPE_DICTIONARY:
		tiers = {}
	for a in c["achievements"]:
		if bool(a.get("online", false)) and not online:
			continue
		var tier := int(tiers.get(a["id"], 0))
		var goals: Array = a["goals"]
		var value := stat_value(profile, String(a["stat"]))
		var maxed := tier >= goals.size()
		var goal := int(goals[mini(tier, goals.size() - 1)])
		ach.append({"id": a["id"], "stat": a["stat"], "tier": tier, "tiers": goals.size(), "goal": goal,
			"progress": mini(value, goal), "maxed": maxed, "claimable": (not maxed) and value >= goal,
			"reward": {} if maxed else resolve_reward(profile, _ach_reward(a, tier))})
	var login = profile.get("login", {})
	if typeof(login) != TYPE_DICTIONARY:
		login = {}
	var n: int = c["login"].size()
	var index := posmod(int(login.get("index", 0)), n)
	var claimed_today := String(login.get("day", "")) == day
	var rewards: Array = []
	for r in c["login"]:
		rewards.append(resolve_reward(profile, r))
	return {
		"day": day,
		"daily": daily,
		"bonus": bonus,
		"achievements": ach,
		"login": {"index": posmod(index - 1, n) if claimed_today else index, "claimed_today": claimed_today, "rewards": rewards},
	}


static func claim_daily(profile: Dictionary, mission_id: String, day: String, online: bool) -> Dictionary:
	var m := {}
	for x in config()["daily"]:
		if String(x["id"]) == mission_id:
			m = x
	if m.is_empty() or not _available(m, profile, online):
		return {"error": "bad_mission"}
	var d := _daily(profile, day)
	if d["claimed"].has(mission_id):
		return {"error": "already_claimed"}
	if int(d["count"].get(m["stat"], 0)) < int(m["goal"]):
		return {"error": "not_done"}
	var reward := resolve_reward(profile, m["reward"])
	d["claimed"].append(mission_id)
	grant(profile, reward)
	return {"error": "", "reward": reward}


static func claim_bonus(profile: Dictionary, day: String, online: bool) -> Dictionary:
	var v: Dictionary = view(profile, day, online)["bonus"]
	if bool(v["claimed"]):
		return {"error": "already_claimed"}
	if not bool(v["claimable"]):
		return {"error": "not_done"}
	var d := _daily(profile, day)
	d["bonus"] = true
	var reward := resolve_reward(profile, config()["daily_bonus"]["reward"])
	grant(profile, reward)
	return {"error": "", "reward": reward}


static func claim_achievement(profile: Dictionary, ach_id: String, online: bool) -> Dictionary:
	var a := {}
	for x in config()["achievements"]:
		if String(x["id"]) == ach_id:
			a = x
	if a.is_empty() or (bool(a.get("online", false)) and not online):
		return {"error": "bad_mission"}
	var tiers = profile.get("achievements", {})
	if typeof(tiers) != TYPE_DICTIONARY:
		tiers = {}
	profile["achievements"] = tiers
	var tier := int(tiers.get(ach_id, 0))
	if tier >= a["goals"].size():
		return {"error": "already_claimed"}
	if stat_value(profile, String(a["stat"])) < int(a["goals"][tier]):
		return {"error": "not_done"}
	var reward := resolve_reward(profile, _ach_reward(a, tier))
	tiers[ach_id] = tier + 1
	grant(profile, reward)
	return {"error": "", "reward": reward}


static func claim_login(profile: Dictionary, day: String) -> Dictionary:
	var login = profile.get("login")
	if typeof(login) != TYPE_DICTIONARY:
		login = {"day": "", "index": 0}
	if String(login.get("day", "")) == day:
		return {"error": "already_claimed"}
	var rewards: Array = config()["login"]
	var index := posmod(int(login.get("index", 0)), rewards.size())
	var reward := resolve_reward(profile, rewards[index])
	profile["login"] = {"day": day, "index": (index + 1) % rewards.size()}
	grant(profile, reward)
	return {"error": "", "reward": reward, "index": index}


## 大廳按鈕上的紅點數字。
static func count_claimable(profile: Dictionary, day: String, online: bool) -> int:
	var v := view(profile, day, online)
	var n := 0
	for m in v["daily"]:
		if bool(m["claimable"]):
			n += 1
	for a in v["achievements"]:
		if bool(a["claimable"]):
			n += 1
	if bool(v["bonus"]["claimable"]):
		n += 1
	if not bool(v["login"]["claimed_today"]):
		n += 1
	return n
