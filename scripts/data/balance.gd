class_name Balance
extends RefCounted
## 關卡與經濟公式（遊戲端）。數值來源：res://data/balance.json、res://data/layouts.json。
## 伺服器端的 server/balance.py 用同一份資料、同一套公式；
## server/tests/test_balance_parity.py 會比對兩邊 200 關的結果。
##
## 第二階段新增：
## - 路線（layout）：每關從排程挑一種路線，1～3 條怪物鏈，可能有擋子彈的岩石。
## - 關卡機制（mechanics）：狂暴加速、再生、分裂、突進、進化，依關卡排程出現。
## - 關主：每 10 關的怪物鏈最前面是一隻關主。
## - 武器等級與碎片、新武器入手、每日商店、防作弊用的最短過關時間與戰力檢查。

const BALANCE_PATH := "res://data/balance.json"
const LAYOUTS_PATH := "res://data/layouts.json"
const BAKED_PATH := "res://data/layouts_baked.json"

static var _config: Dictionary = {}
static var _layouts: Dictionary = {}
static var _baked: Dictionary = {}


static func config() -> Dictionary:
	if _config.is_empty():
		_config = _load_json(BALANCE_PATH)
	return _config


static func layouts() -> Dictionary:
	if _layouts.is_empty():
		_layouts = _load_json(LAYOUTS_PATH)
	return _layouts


static func baked() -> Dictionary:
	if _baked.is_empty() and ResourceLoader.exists(BAKED_PATH):
		_baked = _load_json(BAKED_PATH)
	return _baked


static func _load_json(path: String) -> Dictionary:
	var res := load(path) as JSON
	if res == null:
		push_error("Cannot load %s" % path)
		return {}
	return res.data


static func max_stage() -> int:
	return int(config()["stage"]["max_stage"])


static func is_checkpoint(stage: int) -> bool:
	var every := int(config()["stage"]["checkpoint_every"])
	return every > 0 and stage % every == 0


static func has_boss(stage: int) -> bool:
	return is_checkpoint(stage) and stage >= int(config()["stage"].get("boss_from", 10))


static func special_ratio(stage: int) -> float:
	var c: Dictionary = config()["stage"]
	if stage < int(c["armored_from"]):
		return 0.0
	var ratio := float(c["special_ratio_start"]) + float(c["special_ratio_per_stage"]) * (stage - int(c["armored_from"]))
	return minf(float(c["special_ratio_max"]), ratio)


static func rows_for(stage: int) -> int:
	return 6 if stage >= int(config()["stage"]["rows_6_from"]) else 5


# --- 路線與機制排程 ---------------------------------------------------------

static func _pick_from_schedule(schedule: Array, stage: int) -> String:
	var pool: Array = []
	for entry in schedule:
		if stage >= int(entry["from"]):
			pool = entry["pool"]
	if pool.is_empty():
		return "snake_l"
	return String(pool[(stage * 7 + 3) % pool.size()])


static func layout_id(stage: int) -> String:
	var l: Dictionary = config()["layouts"]
	if has_boss(stage):
		return _pick_from_schedule(l["boss_schedule"], stage)
	return _pick_from_schedule(l["schedule"], stage)


static func layout(stage: int) -> Dictionary:
	return layouts().get(layout_id(stage), layouts()["snake_l"])


## 這一關的特殊機制，依固定公式決定，兩端一致。困難、地獄會再多加幾種。
static func mechanics(stage: int, difficulty := "normal") -> Array:
	var m: Dictionary = config()["mechanics"]
	var unlocked: Array = []
	for id in m["order"]:
		if stage >= int(m[id]["from"]):
			unlocked.append(String(id))
	var out: Array = []
	if has_boss(stage):
		if stage >= int(m["boss_enrage_from"]):
			out.append("enrage")
		if stage >= int(m["boss_second_from"]):
			var others: Array = unlocked.filter(func(x: String) -> bool: return x != "enrage")
			if not others.is_empty():
				out.append(String(others[(stage / 10) % others.size()]))
	elif not unlocked.is_empty():
		var k := fnv1a32("mech|%d" % stage) % (unlocked.size() + 2)
		if k < unlocked.size():
			out.append(String(unlocked[k]))
	var extra := int(difficulty_info(difficulty)["extra_mechanics"])
	if extra > 0:
		var pool: Array = unlocked.duplicate() if not unlocked.is_empty() else ["enrage"]
		var first := (stage * 3) % pool.size()
		for i in pool.size():
			if extra <= 0:
				break
			var id := String(pool[(first + i) % pool.size()])
			if not out.has(id):
				out.append(id)
				extra -= 1
	return out


static func mechanic(id: String) -> Dictionary:
	return config()["mechanics"].get(id, {})


## 回傳 normal / armored / shielded / chest / boss / splitter。用固定公式決定，兩端結果一致。
static func cell_kind(stage: int, index: int, chest_indices: Array, mechs: Array = []) -> String:
	if index == 0 and has_boss(stage):
		return "boss"
	if chest_indices.has(index):
		return "chest"
	var c: Dictionary = config()["stage"]
	var ratio := special_ratio(stage)
	if ratio > 0.0:
		var roll := (index * 37 + stage * 61) % 100
		if roll < ratio * 100.0:
			if stage < int(c["shielded_from"]):
				return "armored"
			return "armored" if (index + stage) % 2 == 0 else "shielded"
	if mechs.has("splitter"):
		var roll2 := (index * 53 + stage * 29) % 100
		if roll2 < float(mechanic("splitter")["ratio"]) * 100.0:
			return "splitter"
	return "normal"


## 這一關所有血量要乘的倍率：路線 × 機制 × 預期武器等級。
static func stage_hp_x(stage: int, difficulty := "normal", variant: Dictionary = {}) -> float:
	var x := float(layouts().get(String(variant.get("layout", layout_id(stage))), layout(stage)).get("hp_x", 1.0))
	for id in variant.get("mechanics", mechanics(stage, difficulty)):
		x *= float(mechanic(id).get("hp_x", 1.0))
	x *= weapon_multiplier(expected_weapon_level(stage))
	x *= float(difficulty_info(difficulty)["hp_x"])
	return x


## 第七階段起玩家有角色能力、裝備、寵物、造型：照「正常養成」預期多出來的戰力，在血量上補回來。
## stage.meta_hp_x 是 [[關卡, 倍率], ...]，中間線性內插。
## 關主關（每 10 關）用 stage.meta_hp_x_boss：關主是一隻血很厚的怪，靠單體火力，補的比例比一般關少。
static func meta_hp_x(stage: int) -> float:
	var key := "meta_hp_x_boss" if is_checkpoint(stage) and config()["stage"].has("meta_hp_x_boss") else "meta_hp_x"
	var pts: Array = config()["stage"].get(key, [])
	if pts.is_empty():
		return 1.0
	if stage <= int(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		var s1 := int(pts[i][0])
		if stage <= s1:
			var s0 := int(pts[i - 1][0])
			var x0 := float(pts[i - 1][1])
			var x1 := float(pts[i][1])
			return x0 + (x1 - x0) * float(stage - s0) / float(s1 - s0)
	return float(pts[pts.size() - 1][1])


## 第 stage 關（1 起算）、某個難度的完整參數。
## variant 可換掉路線（layout）和機制（mechanics），每日挑戰用；血量倍率跟著換。
static func stage_params(stage: int, difficulty := "normal", variant: Dictionary = {}) -> Dictionary:
	var c: Dictionary = config()["stage"]
	var s := maxi(1, stage)
	var cells := mini(int(c["cells_max"]), int(c["cells_base"]) + int(floor(float(c["cells_per_stage"]) * (s - 1))))
	## 副本、挑戰大廳：固定隻數、另外的血量倍率、沒有關主
	cells = int(variant.get("cells", cells))
	## 0.12.1（REN：血量數字太密）：一隻怪 = 3 圈節點、一個血量數字。原本每隻 2 圈，
	## 所以隻數 ÷ 1.5、間距 × 1.5（整條鏈一樣長）、一般怪血量 × 1.5（總血量不變）；寶箱、關主照舊。
	var merge := float(c.get("cell_merge", 1.0))
	cells = maxi(1, int(floor(float(cells) / merge + 0.5)))
	var speed := minf(float(c["speed_max"]), float(c["speed_base"]) + float(c["speed_per_stage"]) * (s - 1))
	speed *= float(difficulty_info(difficulty)["speed_x"])
	var hp_head := float(c["hp_base"]) * pow(float(c["hp_growth_per_stage"]), s - 1)
	if is_checkpoint(s):
		hp_head *= float(c["checkpoint_hp_x"]) + float(c.get("checkpoint_hp_x_per_stage", 0.0)) * s
		## 多條龍的關主關路線短、同時要顧好幾條，另外再降血；第二種機制加入後再降一點。
		hp_head *= float(c.get("checkpoint_layout_hp_x", {}).get(layout_id(s), 1.0))
		if s >= int(config()["mechanics"]["boss_second_from"]):
			hp_head *= float(c.get("checkpoint_second_hp_x", 1.0))
	var early: Array = c.get("early_hp_x", [])
	if s <= early.size():
		hp_head *= float(early[s - 1])
	hp_head *= meta_hp_x(s)
	hp_head *= stage_hp_x(s, difficulty, variant)
	hp_head *= float(variant.get("hp_x", 1.0))
	var chests_n := mini(int(c["chests_max"]), int(c["chests_base"]) + (s - 1) / int(c["chests_every_stages"]))
	var chests: Array = []
	for k in chests_n:
		chests.append(_round_half_even((k + 0.5) * cells * 0.85 / chests_n))
	var mechs: Array = variant.get("mechanics", mechanics(s, difficulty))
	var growth := float(c["chain_growth_base"]) + float(c["chain_growth_per_stage"]) * (s - 1)
	var hps: Array = []
	var kinds: Array = []
	for i in cells:
		var kind := cell_kind(s, i, chests, mechs)
		if kind == "boss" and variant.has("cells"):
			kind = "normal"
		var hp := hp_head * (1.0 + growth * float(i) / float(maxi(1, cells - 1)))
		if kind == "chest":
			hp *= float(c["chest_hp_x"])
		elif kind != "boss":
			hp *= float(c.get("cell_merge_hp_x", merge))
		elif kind == "boss":
			hp = hp_head * (float(c["boss_hp_x"]) + float(c.get("boss_hp_x_per_stage", 0.0)) * s)
		hps.append(maxi(1, _round_half_even(hp)))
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
		"boss": has_boss(s) and not variant.has("cells"),
		"resist_multiplier": float(c["resist_multiplier"]),
		"layout": String(variant.get("layout", layout_id(s))),
		"mechanics": mechs,
		"spacing": float(config()["layouts"]["spacing"]) * merge,
		"elements": stage_elements(s, String(variant.get("element", ""))),
	}


# --- 0.13 屬性 --------------------------------------------------------------

static func elements() -> Array:
	return config()["elements"]["order"]


## 舊資料的 ice 算水屬性。
static func norm_element(e: String) -> String:
	return "water" if e == "ice" else e


static func weapon_element(weapon_id: String) -> String:
	return String(config()["weapons"].get(weapon_id, {}).get("element", ""))


## a 剋 b？（水剋火、火剋風、風剋地、地剋雷、雷剋水）
static func element_beats(a: String, b: String) -> bool:
	return a != "" and b != "" and String(config()["elements"]["beats"].get(norm_element(a), "")) == norm_element(b)


## 剋 e 的那個屬性。
static func element_counter_of(e: String) -> String:
	var beats: Dictionary = config()["elements"]["beats"]
	for k in beats:
		if String(beats[k]) == norm_element(e):
			return String(k)
	return ""


## 關卡每條長龍的屬性（最多 3 條）。fixed 不是空的就全部用那個屬性（副本、討伐）。
static func stage_elements(stage: int, fixed := "") -> Array:
	var order := elements()
	var out: Array = []
	for i in 3:
		out.append(fixed if fixed != "" else String(order[fnv1a32("elem|%d|%d" % [stage, i]) % order.size()]))
	return out


## 把怪物依路線的 share 分到各條鏈：回傳每隻怪的 [鏈編號, 在那條鏈上的第幾隻]。
## 依序把每隻怪給「目前分到的數量 ÷ share」最小的那條鏈，所以每條鏈的強弱和寶箱分佈都平均。
static func assign_tracks(cells: int, shares: Array) -> Array:
	var counts: Array = []
	for _s in shares:
		counts.append(0)
	var out: Array = []
	for i in cells:
		var best := 0
		var best_v := INF
		for t in shares.size():
			var v: float = (counts[t] + 0.5) / maxf(0.0001, float(shares[t]))
			if v < best_v - 1e-9:
				best_v = v
				best = t
		out.append([best, counts[best]])
		counts[best] += 1
	return out


# --- 難度 -----------------------------------------------------------------

static func difficulties() -> Array:
	return config()["difficulties"]["order"]


static func difficulty_info(difficulty: String) -> Dictionary:
	var d: Dictionary = config()["difficulties"]
	return d.get(difficulty, d["normal"])


# --- 經濟：關卡獎勵 -----------------------------------------------------------

static func first_clear_gold(stage: int) -> int:
	var e: Dictionary = config()["economy"]
	var gold := float(e["first_clear_gold_base"]) * pow(float(e["gold_growth"]), stage - 1)
	if is_checkpoint(stage):
		gold *= float(e["checkpoint_gold_x"])
	return _round_half_even(gold)


## 普通難度第一次過關給的碎片數（困難、地獄再乘難度倍率）。
static func first_clear_shards(stage: int) -> int:
	var sh: Dictionary = config()["shards"]
	var n := int(sh["first_clear_base"]) + (stage - 1) / int(sh["first_clear_every"])
	if is_checkpoint(stage):
		n *= int(sh["boss_x"])
	return n


## 第 stage 關第一次過關送哪把武器的碎片：
## 新武器入手關（unlock_stage）前 window 關送那把新武器的碎片，集滿就得到它；
## 其他關輪流送已經擁有的武器（依那時候預期擁有的武器）。
static func reward_weapon(stage: int) -> String:
	var window := int(config()["shards"]["window"])
	for id in weapon_ids():
		var m := weapon_unlock_stage(String(id))
		if m > 0 and stage > m - window and stage <= m:
			return String(id)
	var owned: Array = []
	for id in weapon_ids():
		if weapon_unlock_stage(String(id)) < stage:
			owned.append(String(id))
	return String(owned[(stage * 3) % owned.size()])


## 一場戰鬥的獎勵：{"gold": int, "shards": {武器: 數量}, "gems": int, "items": {道具: 數量}}。
## 關主關第一次過關另外給寶箱（普通給一般寶箱、困難給稀有寶箱、地獄給史詩寶箱）。
## 第一次過關：金幣 + 這關指定武器的碎片（+ 寶石）；重打過關：部分金幣 + 這場用的武器 1 個碎片；失敗：少量金幣。
static func stage_rewards(stage: int, difficulty: String, cleared: bool, first_clear: bool, used_weapon: String) -> Dictionary:
	var e: Dictionary = config()["economy"]
	var d := difficulty_info(difficulty)
	var full := first_clear_gold(stage) * float(d["gold_x"])
	var out := {"gold": 0, "shards": {}, "gems": 0, "items": {}}
	if cleared and first_clear:
		out["gold"] = _round_half_even(full)
		out["shards"] = {reward_weapon(stage): first_clear_shards(stage) * int(d["shards_x"])}
		out["gems"] = int(d["gems"]) + (int(d["boss_gems"]) if is_checkpoint(stage) else 0)
		if has_boss(stage):
			out["items"] = {String(config()["boss_chest"][difficulty]): 1}
	elif cleared:
		out["gold"] = _round_half_even(full * float(e["replay_ratio"]))
		if used_weapon != "":
			out["shards"] = {used_weapon: int(config()["shards"]["replay"]) * int(d["shards_x"])}
	else:
		out["gold"] = _round_half_even(full * float(e["fail_ratio"]))
	return out


## 從 level 升到 level+1 要花的金幣（砲台）。
static func upgrade_cost(level: int) -> int:
	var e: Dictionary = config()["economy"]
	return _round_half_even(float(e["upgrade_cost_base"]) * pow(float(e["upgrade_cost_growth"]), level - 1))


static func turret_multiplier(level: int) -> float:
	return pow(float(config()["economy"]["turret_damage_per_level"]), level - 1)


## 攻擊（砲台等級）的滿級：和暴擊、攻速共用 training 的最後一段。
static func turret_level_max() -> int:
	return training_max()


# --- 修煉（角色頁的攻擊、暴擊、攻速）的等級上限 -----------------------------------

## 三項共用的滿級。
static func training_max() -> int:
	return int(config()["training"]["steps"][-1]["level"])


## 普通難度打過第 cleared 關時，目前開放到幾級。
static func training_cap(cleared: int) -> int:
	var cap := 0
	for s in config()["training"]["steps"]:
		if cleared >= int(s["stage"]):
			cap = int(s["level"])
	return cap


## 下一段：{"stage": 打過第幾關, "level": 開放到幾級}。level 已經超過的段落跳過（舊存檔），全開了回傳空字典。
static func training_next(cleared: int, level := 0) -> Dictionary:
	for s in config()["training"]["steps"]:
		if cleared < int(s["stage"]) and level < int(s["level"]):
			return {"stage": int(s["stage"]), "level": int(s["level"])}
	return {}


# --- 武器：稀有度、解鎖、等級 -------------------------------------------------------

static func weapon_ids() -> Array:
	return config()["weapons"].keys()


static func weapon_rarity(weapon_id: String) -> String:
	return String(config()["weapons"].get(weapon_id, {}).get("rarity", "green"))


static func rarity_index(rarity: String) -> int:
	return maxi(0, (config()["rarities"]["order"] as Array).find(rarity))


## 新武器入手關：通過這一關前後，碎片就會集滿。大廳用來提示「第幾關可得到」。
static func weapon_unlock_stage(weapon_id: String) -> int:
	var w: Dictionary = config()["weapons"].get(weapon_id, {})
	return int(w.get("unlock_stage", 999999))


## 集滿幾個碎片可以得到這把武器（依稀有度）。
static func weapon_unlock_shards(weapon_id: String) -> int:
	if weapon_unlock_stage(weapon_id) <= 0:
		return 0
	return int(config()["shards"]["unlock"][weapon_rarity(weapon_id)])


static func weapon_level_max() -> int:
	return int(config()["weapon_levels"]["max"])


static func weapon_multiplier(level: int) -> float:
	return 1.0 + float(config()["weapon_levels"]["damage_per_level"]) * (maxi(1, level) - 1)


## 武器從 level 升到 level+1 要幾個碎片（依稀有度；滿級回傳 0）。
static func weapon_upgrade_shards(weapon_id: String, level: int) -> int:
	var wl: Dictionary = config()["weapon_levels"]
	var costs: Array = wl["shards"]
	if level < 1 or level > costs.size():
		return 0
	return maxi(1, _round_half_even(float(costs[level - 1]) * float(wl["rarity_shards_x"][weapon_rarity(weapon_id)])))


## 碎片不夠時，每缺一個碎片要補多少金幣。
static func gold_per_missing_shard(highest_cleared: int) -> int:
	return maxi(1, _round_half_even(shard_gold_value(highest_cleared) * float(config()["weapon_levels"]["gold_per_missing_shard_x"])))


## 收到碎片後的處理（兩端一致）：還沒擁有且碎片集滿 → 得到武器（1 級）。
## weapons 是 profile["weapons"]：{武器: {"level": 0=未擁有, "shards": 持有碎片}}。回傳這次新得到的武器。
static func add_shards(weapons: Dictionary, weapon_id: String, amount: int) -> Array:
	var got: Array = []
	if not config()["weapons"].has(weapon_id) or amount <= 0:
		return got
	var w: Dictionary = weapons.get(weapon_id, {"level": 0, "shards": 0})
	w["shards"] = int(w.get("shards", 0)) + amount
	var need := weapon_unlock_shards(weapon_id)
	if int(w.get("level", 0)) <= 0 and int(w["shards"]) >= need:
		w["shards"] = int(w["shards"]) - need
		w["level"] = 1
		got.append(weapon_id)
	weapons[weapon_id] = w
	return got


## 預期的武器養成進度：假設玩家照順序第一次通過普通難度的每一關、碎片一拿到就用（先升等級最低的）。
## 回傳 {武器: 等級}（打第 stage 關之前）。評估文件、平衡模擬、血量曲線都用這個當基準。
static var _progress_cache: Dictionary = {}


static func expected_weapons(stage: int) -> Dictionary:
	if _progress_cache.is_empty():
		var weapons := {}
		for id in weapon_ids():
			weapons[String(id)] = {"level": 1 if weapon_unlock_shards(String(id)) == 0 else 0, "shards": 0}
		for s in range(1, max_stage() + 2):
			var snap := {}
			for id in weapons:
				snap[id] = int(weapons[id]["level"])
			_progress_cache[s] = snap
			add_shards(weapons, reward_weapon(s), first_clear_shards(s))
			_spend_shards(weapons)
	return _progress_cache.get(clampi(stage, 1, max_stage() + 1), {})


static func _spend_shards(weapons: Dictionary) -> void:
	while true:
		var best := ""
		for id in weapons:
			var w: Dictionary = weapons[id]
			var lv := int(w["level"])
			if lv <= 0 or lv >= weapon_level_max():
				continue
			if int(w["shards"]) < weapon_upgrade_shards(id, lv):
				continue
			if best == "" or lv < int(weapons[best]["level"]):
				best = id
		if best == "":
			return
		var bw: Dictionary = weapons[best]
		bw["shards"] = int(bw["shards"]) - weapon_upgrade_shards(best, int(bw["level"]))
		bw["level"] = int(bw["level"]) + 1


## 打到第 stage 關時，擁有的武器平均等級（四捨五入）。血量曲線用它，讓武器升級的成長被吃進難度裡。
static func expected_weapon_level(stage: int) -> int:
	var levels := expected_weapons(stage)
	var total := 0
	var n := 0
	for id in levels:
		if int(levels[id]) > 0:
			total += int(levels[id])
			n += 1
	return maxi(1, _round_half_even(float(total) / maxi(1, n)))


# --- 戰力（防作弊與大廳建議用）------------------------------------------------

## 把砲台等級和武器等級換算成同一把尺：「相當於幾級砲台」。
static func power_level(turret_level: int, weapon_level: int) -> float:
	var per := float(config()["economy"]["turret_damage_per_level"])
	return turret_level + log(weapon_multiplier(weapon_level)) / log(per)


## 建議戰力：預期砲台等級 + 預期武器等級，困難、地獄再加上血量倍率換算的等級和額外等級。
static func recommended_power(stage: int, difficulty := "normal") -> float:
	var per := float(config()["economy"]["turret_damage_per_level"])
	var p := power_level(expected_turret_level(stage), expected_weapon_level(stage))
	## power_extra：怪物變快、多出來的機制，血量倍率算不到的部分（由模擬校準）
	var info := difficulty_info(difficulty)
	return p + log(float(info["hp_x"])) / log(per) + float(info.get("power_extra", 0))


## 只靠每關第一次過關的金幣、全部拿去升砲台時，打到第 stage 關時的砲台等級。
static func expected_turret_level(stage: int) -> int:
	var level := 1
	var gold := 0
	for s in range(1, stage):
		gold += first_clear_gold(s)
		while level < turret_level_max() and gold >= upgrade_cost(level):
			gold -= upgrade_cost(level)
			level += 1
	return level


## 理論上最快的過關秒數（最後一隻怪物進場的時間 × 寬限比例）。
## 怪物要走進路線才能被打，所以再強也不可能比這個快。伺服器用它擋掉假的過關回報。
static func min_clear_seconds(stage: int, difficulty := "normal", variant: Dictionary = {}) -> float:
	var p := stage_params(stage, difficulty, variant)
	var lay: Dictionary = layouts()[String(p["layout"])]
	var tracks: Array = lay["tracks"]
	var shares: Array = []
	for t in tracks:
		shares.append(float(t["share"]))
	var assign := assign_tracks(int(p["cells"]), shares)
	var last_index: Array = []
	for _t in tracks:
		last_index.append(-1)
	for a in assign:
		last_index[int(a[0])] = maxi(int(last_index[int(a[0])]), int(a[1]))
	var lengths := track_lengths(String(p["layout"]), int(p["rows"]))
	var ac: Dictionary = config()["anti_cheat"]
	var fast := float(p["speed"]) * float(ac["max_speed_x"])
	var rush_speed := 900.0
	var worst := 0.0
	for t in tracks.size():
		var off := float(p["spacing"]) * maxi(0, int(last_index[t])) + float(tracks[t].get("delay", 0.0))
		var rush_len := float(p["rush_ratio"]) * float(lengths[mini(t, lengths.size() - 1)])
		var secs := minf(off, rush_len) / rush_speed + maxf(0.0, off - rush_len) / fast
		worst = maxf(worst, secs)
	return worst * float(ac["min_time_ratio"])


## tools/bake_layouts.gd 預先算好的每條路線長度（像素）。
static func track_lengths(layout_name: String, rows: int) -> Array:
	var entry: Dictionary = baked().get(layout_name, {})
	return entry.get(str(rows), entry.get("*", [7000.0]))


# --- 每日商店 -------------------------------------------------------------

## 一個碎片換算多少金幣（商店價格與「用金幣補碎片」的基準），跟著玩家進度成長。
static func shard_gold_value(highest_cleared: int) -> float:
	return float(config()["shop"]["shard_price_x"]) * first_clear_gold(maxi(1, highest_cleared))


## 商店每一格的內容：哪把武器的碎片、幾個、價格。用玩家 ID + 日期決定，兩端一致。
## owned 是已擁有的武器；標了 upcoming 的格子賣「下一把還沒拿到的武器」的碎片。
static func shop_offers(player_id: String, day: String, highest_cleared: int, owned: Array) -> Array:
	var sh: Dictionary = config()["shop"]
	var mine: Array = []
	for id in weapon_ids():
		if owned.has(String(id)):
			mine.append(String(id))
	if mine.is_empty():
		mine.append("cannon")
	var next := upcoming_weapon(owned)
	var unit := shard_gold_value(highest_cleared)
	var out: Array = []
	for slot in sh["slots"]:
		var sid := String(slot["id"])
		var weapon := ""
		if bool(slot.get("upcoming", false)):
			if next == "":
				continue
			weapon = next
		else:
			weapon = String(mine[fnv1a32("%s|%s|%s" % [player_id, day, sid]) % mine.size()])
		var offer := {
			"slot": sid,
			"weapon": weapon,
			"shards": int(slot["shards"]),
			"currency": String(slot["currency"]),
			"limit": int(slot["limit"]),
		}
		if offer["currency"] == "gems":
			offer["price"] = int(slot["gems"])
		else:
			var rx := float(config()["rarities"]["shop_price_x"][weapon_rarity(weapon)])
			offer["price"] = maxi(1, _round_half_even(int(slot["shards"]) * unit * float(slot["price_x"]) * rx))
		out.append(offer)
	for slot in sh.get("item_slots", []):
		var item := String(slot["item"])
		var offer := {"slot": String(slot["id"]), "item": item, "weapon": "", "shards": 0,
			"currency": String(slot["currency"]), "limit": int(slot["limit"])}
		if offer["currency"] == "gems":
			offer["price"] = int(slot["gems"])
		else:
			offer["price"] = maxi(1, _round_half_even(unit * float(slot["price_x"])))
		if item == "gold":
			offer["gold"] = _round_half_even(first_clear_gold(maxi(1, highest_cleared)) * float(slot["gold_x"]))
		out.append(offer)
	return out


static func item_info(item_id: String) -> Dictionary:
	return config()["items"].get(item_id, {})


## 還沒擁有的武器裡最早解鎖的那把（商店的「下一把武器」格）。
static func upcoming_weapon(owned: Array) -> String:
	var best := ""
	for id in weapon_ids():
		if owned.has(String(id)):
			continue
		if best == "" or weapon_unlock_stage(String(id)) < weapon_unlock_stage(best):
			best = String(id)
	return best


static func fnv1a32(text: String) -> int:
	var h := 2166136261
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## 和 Python 的 round() 一樣用「四捨六入五成雙」，兩端數字才會完全一致。
static func _round_half_even(x: float) -> int:
	var f: float = floorf(x)
	var diff: float = x - f
	if diff > 0.5:
		return int(f) + 1
	if diff < 0.5:
		return int(f)
	return int(f) if int(f) % 2 == 0 else int(f) + 1


# --- 每日挑戰 -------------------------------------------------------------
## 每天（UTC）一關：用玩家普通難度打到的進度當關卡、換成當天的路線和 2 種機制，
## 一天只領一次獎勵（寶石、金幣、碎片）。沒解鎖回傳空字典。

static func challenge_config() -> Dictionary:
	return config()["challenge"]


static func challenge_info(day: String, highest: int) -> Dictionary:
	var c := challenge_config()
	if highest < int(c["unlock_stage"]):
		return {}
	var stage := clampi(highest, 1, max_stage())
	if is_checkpoint(stage):
		stage -= 1
	var pool: Array = c["layouts"]
	var lay := String(pool[fnv1a32("chal-l|" + day) % pool.size()])
	var unlocked: Array = []
	for id in config()["mechanics"]["order"]:
		if stage >= int(mechanic(String(id))["from"]):
			unlocked.append(String(id))
	if unlocked.is_empty():
		unlocked = [String(config()["mechanics"]["order"][0])]
	var mechs: Array = []
	var h := fnv1a32("chal-m|" + day)
	for k in mini(int(c["mechanics"]), unlocked.size()):
		var left: Array = unlocked.filter(func(x: String) -> bool: return not mechs.has(x))
		mechs.append(String(left[(h >> (k * 5)) % left.size()]))
	var weapon := reward_weapon(stage)
	return {
		"day": day,
		"stage": stage,
		"layout": lay,
		"mechanics": mechs,
		"rewards": {
			"gold": _round_half_even(first_clear_gold(stage) * float(c["gold_x"])),
			"gems": int(c["gems"]),
			"shards": {weapon: int(c["shards"])},
		},
	}


static func challenge_params(info: Dictionary) -> Dictionary:
	var p := stage_params(int(info["stage"]), "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})
	p["challenge"] = true
	return p


static func challenge_min_seconds(info: Dictionary) -> float:
	return min_clear_seconds(int(info["stage"]), "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})


# --- 團隊討伐（非同步：隊員各自打，傷害加到同一條血條）------------------------------
## 等級、血量、機制、傷害上限、獎勵都以伺服器（server/balance.py 同名函式）為準；
## 遊戲端用同一套公式，只為了畫出同樣的怪物鏈和顯示獎勵。

static func raid_config() -> Dictionary:
	return config()["raid"]


static func raid_info(seed_text: String, level: int, phase := 1) -> Dictionary:
	var c := raid_config()
	level = clampi(level, 1, max_stage())
	var pool: Array = c["layouts"]
	var lay := String(pool[fnv1a32("raid-l|" + seed_text) % pool.size()])
	var unlocked: Array = []
	for id in config()["mechanics"]["order"]:
		if level >= int(mechanic(String(id))["from"]):
			unlocked.append(String(id))
	var mechs: Array = []
	var h := fnv1a32("raid-m|" + seed_text)
	for k in mini(int(c["mechanics"]), unlocked.size()):
		var left: Array = unlocked.filter(func(x: String) -> bool: return not mechs.has(x))
		mechs.append(String(left[(h >> (k * 5)) % left.size()]))
	var boss := raid_boss(seed_text)
	var p2 := String(boss.get("phase2", c["phase2_mechanic"]))
	if phase >= 2 and not mechs.has(p2):
		mechs.append(p2)
	return {"seed": seed_text, "level": level, "layout": lay, "mechanics": mechs, "phase": phase, "boss": String(boss.get("id", ""))}


## 0.12.6：這場討伐是哪一隻巨獸（五隻輪替，依 seed 決定，伺服器同規則）。
static func raid_boss(seed_text: String) -> Dictionary:
	var bosses: Array = raid_config().get("bosses", [])
	if bosses.is_empty():
		return {}
	return bosses[fnv1a32("raid-b|" + seed_text) % bosses.size()]


static func raid_params(info: Dictionary) -> Dictionary:
	var c := raid_config()
	var level := int(info["level"])
	var p := stage_params(level, "normal", {"layout": info["layout"], "mechanics": info["mechanics"]})
	var base_hps: Array = p["hps"]
	var n := base_hps.size()
	var hps: Array = []
	var kinds: Array = []
	var chests: Array = []
	var base_sum := 0
	for v in base_hps:
		base_sum += int(v)
	for r in int(c["cells_x"]):
		for v in base_hps:
			hps.append(_round_half_even(float(v) * (1.0 + 0.15 * r)))
		for k in p["kinds"]:
			kinds.append("normal" if k == "boss" else String(k))
		for i in p["chests"]:
			if int(i) + r * n != 0:
				chests.append(int(i) + r * n)
	kinds[0] = "boss"
	hps[0] = maxi(1, _round_half_even(float(base_sum) / n * float(c["boss_hp_x"])))
	p["cells"] = hps.size()
	p["hps"] = hps
	p["kinds"] = kinds
	p["chests"] = chests
	p["checkpoint"] = false
	p["boss"] = true
	p["raid"] = true
	var bid := String(info.get("boss", ""))
	if bid != "":
		p["raid_boss"] = bid
		p["boss_art"] = "raid_boss_%s%s" % [bid, "_p2" if int(info.get("phase", 1)) >= 2 else ""]
		p["bg_art"] = "raid_bg_" + bid
		p["boss_radius"] = float(c.get("boss_radius", 0.0))
		for b in c.get("bosses", []):
			if String(b["id"]) == bid:
				p["elements"] = stage_elements(level, String(b.get("element", "")))
	return p


static func raid_expected_damage(level: int) -> float:
	var p := stage_params(maxi(1, level), "normal")
	var total := 0
	for v in p["hps"]:
		total += int(v)
	return float(raid_config()["expected_damage_x"]) * total


static func raid_hp(level: int, members: int) -> int:
	var c := raid_config()
	var m := maxi(int(c["min_members"]), members)
	return _round_half_even(raid_expected_damage(level) * int(c["attempts_per_day"]) * int(c["days"]) * m * float(c["fill"]))


static func raid_rewards(level: int, outcome: String, top: bool, progress := 1.0) -> Dictionary:
	var r: Dictionary = raid_config()["rewards"]
	var base: Dictionary = r["kill" if outcome == "kill" else "expire"]
	var items: Dictionary = base.get("items", {}).duplicate()
	if top and outcome == "kill":
		for k in r["top"]["items"]:
			items[k] = int(items.get(k, 0)) + int(r["top"]["items"][k])
	var ratio := 1.0 if outcome == "kill" else clampf(progress, 0.2, 1.0)
	return {"gold": _round_half_even(first_clear_gold(level) * float(base["gold_x"]) * ratio), "gems": int(base.get("gems", 0)), "items": items}


# --- 怪物圖鑑（第十階段：每種怪物有主題名稱和特色） ---------------------------

## 第幾章（每 10 關一章，第 10、20…關是那一章的關主）。
static func chapter(stage: int) -> int:
	return maxi(1, (maxi(1, stage) - 1) / 10 + 1)


## 那一章的關主：{"id", "tint"}。
static func chapter_boss(stage: int) -> Dictionary:
	var bosses: Array = config()["bestiary"]["bosses"]
	return bosses[clampi(chapter(stage) - 1, 0, bosses.size() - 1)]


static var _stage_monsters: Dictionary = {}
static var _stage_id_cache: Dictionary = {}


## 每一關的妖怪名單（data/stage_monsters.json，由 tools/monsters/build_roster.py 產生）。
## 伺服器不用這份資料：妖怪只影響造型和名字，屬性（stage_elements）、血量、獎勵都跟妖怪無關。
static func stage_monsters() -> Dictionary:
	if _stage_monsters.is_empty():
		_stage_monsters = JSON.parse_string(FileAccess.get_file_as_string("res://data/stage_monsters.json"))
	return _stage_monsters


## 第 stage 關的一般怪（0.13.10，REN 2027-01-01：每一關應該有不同的妖怪，以前一個地區 25 關都是同一隻）。
## 那一關自己的妖怪有圖（monster_<id> 和 chain_node_<id> 都到了）就用牠，不用改程式；還沒有圖先用替身（現有的圖重排，同一隻至少隔 25 關）。
static func stage_monster_id(stage: int) -> String:
	if _stage_id_cache.has(stage):
		return _stage_id_cache[stage]
	var d := stage_monsters()
	var list: Array = d["stages"]
	var i := clampi(stage, 1, list.size()) - 1
	var id := String(list[i])
	if id == "" or Art.texture("monster_" + id) == null or Art.texture("chain_node_" + id) == null:
		id = String(d["stand_in"][i])
	_stage_id_cache[stage] = id
	return id


## 這一關某種怪物的主題：一般怪每關一隻、關主依章節；其他種類沒有變化（回傳空 id）。
static func monster_theme(stage: int, kind: String) -> Dictionary:
	if stage <= 0:
		return {"id": "", "tint": [1.0, 1.0, 1.0]}
	if kind == "normal":
		var id := stage_monster_id(stage)
		return {"id": id, "tint": stage_monsters()["tint"].get(id, [1.0, 1.0, 1.0])}
	if kind == "boss":
		return chapter_boss(stage)
	return {"id": "", "tint": [1.0, 1.0, 1.0]}


## 怪物的顯示名稱 key：有主題用主題名，沒有用種類名。
static func monster_name_key(stage: int, kind: String) -> String:
	var th := monster_theme(stage, kind)
	return "monster.%s.name" % th["id"] if String(th["id"]) != "" else "monster." + kind
