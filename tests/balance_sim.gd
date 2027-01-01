extends SceneTree
## 平衡模擬：用真正的戰鬥場景、無畫面快速跑很多場，輸出每場結果（JSON，一行一場）。
##
## 用法：
##   godot --headless --fixed-fps 60 --script res://tests/balance_sim.gd -- \
##       stages=1,10,50 weapons=cannon,beam offsets=0,-5 seeds=3 bot=chase difficulties=normal,hard
##
## 參數：
##   stages   要模擬的關卡
##   weapons  主武器；all = 照預期進度在該關已經擁有的全部武器（Balance.expected_weapons）
##            指定的武器沒擁有時，也用該關的預期平均等級模擬（看新武器如果提早拿到會怎樣）
##   offsets  砲台等級 = 建議等級（Balance.expected_turret_level）+ offset
##   seeds    每個組合跑幾場（不同亂數種子：抽到的卡不同）
##   difficulties  normal／hard／hell，可多個；困難、地獄的砲台等級會再加上建議戰力差
##   bot      chase = 追著最前面的怪打；still = 站在中間不動
##   max_sec  單場最長模擬秒數（預設 400）
##   revives  復活次數上限（預設 0 = 輸了就結束）；revive_to 退回到路線的幾成（預設用 balance.json revive.retreat_to）
##   subs     0.12 副武器（逗號分隔，傷害照 balance.json weapon_slots.sub_damage_x）
##   meta     1 = 套用「照進度正常養成的玩家」的角色能力、裝備、造型、寵物（expected_profile）；0 = 全部不算
##   skins    造型：few（預設，每 40 關多 1 套）／none（只有免費的）／all（20 套都有）；wear=造型 指定穿哪套
##   train    暴擊、攻速的等級：expected（預設）／max（滿級）／0
## 結果行以 "SIM " 開頭，方便 tools/run_balance.py 收集。

var _cfg := {}
var _jobs: Array = []
var _battle = null
var _job: Dictionary = {}
var _frames := 0
var _max_danger := 0.0


func _initialize() -> void:
	_cfg = {"stages": "1", "weapons": "cannon", "offsets": "0", "seeds": "1", "bot": "chase", "max_sec": "400", "difficulties": "normal"}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	var flow = root.get_node("GameFlow")
	flow.simulation = true
	# 校準用的覆寫：layout=twin mechanics=enrage|regen（none = 沒有機制） hp_x=0.8 no_boss=1
	var ov := {}
	if _cfg.has("layout"):
		ov["layout"] = _cfg["layout"]
	if _cfg.has("mechanics"):
		ov["mechanics"] = [] if _cfg["mechanics"] == "none" else Array(String(_cfg["mechanics"]).split("|"))
	if _cfg.has("hp_x"):
		ov["hp_x"] = float(_cfg["hp_x"])
	if _cfg.has("no_boss"):
		ov["no_boss"] = true
	flow.sim_overrides = ov
	root.get_node("PlayerData").persist = false
	for s_text in String(_cfg["stages"]).split(","):
		var stage := int(s_text)
		var expected := Balance.expected_weapons(stage)
		var weapons: Array = []
		if _cfg["weapons"] == "all":
			for id in WeaponDB.ORDER:
				if int(expected.get(id, 0)) > 0:
					weapons.append(id)
		else:
			for w in String(_cfg["weapons"]).split(","):
				weapons.append(w)
		for d in String(_cfg["difficulties"]).split(","):
			# 困難、地獄：玩家應該比普通強多少（血量倍率換算成砲台等級）
			var extra := roundi(Balance.recommended_power(stage, d) - Balance.recommended_power(stage, "normal"))
			for w in weapons:
				var wl: int = int(expected.get(w, 0))
				if wl <= 0:
					wl = Balance.expected_weapon_level(stage)
				for o_text in String(_cfg["offsets"]).split(","):
					for seed_i in int(_cfg["seeds"]):
						var level := clampi(Balance.expected_turret_level(stage) + extra + int(o_text), 1, Balance.turret_level_max())
						_jobs.append({"stage": stage, "difficulty": d, "weapon": w, "wlevel": wl, "offset": int(o_text), "level": level, "seed": seed_i})
	print("SIMINFO jobs=", _jobs.size())
	_next_job()


func _next_job() -> void:
	if _battle:
		_battle.queue_free()
		_battle = null
	paused = false
	if _jobs.is_empty():
		quit(0)
		return
	_job = _jobs.pop_front()
	seed(hash([_job["stage"], _job["difficulty"], _job["weapon"], _job["offset"], _job["seed"]]))
	var flow = root.get_node("GameFlow")
	flow.battle_stage = _job["stage"]
	flow.battle_difficulty = _job["difficulty"]
	flow.battle_weapon = _job["weapon"]
	flow.battle_turret_level = _job["level"]
	flow.battle_weapon_level = _job["wlevel"]
	# 0.12 副武器：-- subs=scatter,knives（等級用該關的預期武器等級）
	flow.battle_subs = []
	for sw in String(_cfg.get("subs", "")).split(",", false):
		if sw != _job["weapon"]:
			flow.battle_subs.append({"id": sw, "level": int(_job["wlevel"])})
	# 團隊討伐模擬：-- raid=1 時每關改打同等級的討伐（固定秒數，記錄總傷害）
	flow.battle_raid = Balance.raid_info("sim-%d-%d" % [_job["stage"], _job["seed"]], _job["stage"]) if _cfg.get("raid", "") == "1" else {}
	flow.battle_challenge = {}
	flow.battle_mode = "stage"
	if _cfg.get("meta", "0") == "1":
		var prof := expected_profile(int(_job["stage"]), String(_cfg.get("skins", "few")), String(_cfg.get("train", "expected")))
		if _cfg.has("wear"):
			prof["character"]["skin"] = _cfg["wear"]
		if _cfg.get("tree", "0") == "1":
			expected_tree(prof, Balance.weapon_element(String(_job["weapon"])))
		flow.battle_bonus = Meta.battle_bonus(prof)
		if _cfg.get("noskill", "0") == "1":
			flow.battle_bonus["skill"] = ""
		flow.battle_pets = Meta.battle_pets(prof)
	else:
		flow.battle_bonus = {}
		flow.battle_pets = []
	_battle = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
	_battle.sim_revives = int(_cfg.get("revives", "0"))
	if _cfg.has("revive_to"):
		_battle.sim_retreat_to = float(_cfg["revive_to"])
	_battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, _battle.skill_levels)
	root.add_child(_battle)
	_frames = 0
	_max_danger = 0.0


func _physics_process(_delta: float) -> bool:
	if _battle == null:
		return false
	_frames += 1
	if _battle.is_cleared() or _battle.is_game_over() or _frames > int(_cfg["max_sec"]) * 60:
		_report()
		_next_job.call_deferred()
		return false
	if _cfg["bot"] == "chase":
		TestBot.steer(_battle)
	else:
		_battle.player.set_target_x(540.0)
	_max_danger = maxf(_max_danger, _battle.chain.danger_ratio())
	return false


func _report() -> void:
	var out := {
		"stage": _job["stage"], "difficulty": _job["difficulty"], "weapon": _job["weapon"], "wlevel": _job["wlevel"],
		"offset": _job["offset"], "level": _job["level"], "seed": _job["seed"], "bot": _cfg["bot"],
		"layout": _battle.params["layout"], "mechanics": _battle.params["mechanics"], "boss": _battle.params["boss"],
		"cleared": _battle.is_cleared(), "time": snappedf(_battle.elapsed, 0.1),
		"revives": _battle.revives_used, "breaches": _battle.breaches,
		"cards": _battle.cards_drawn, "remaining": _battle.chain.remaining(),
		"total": _battle.chain.total_cells, "max_danger": snappedf(_max_danger, 0.001),
		"skills": _battle.skill_levels,
		"damage": _battle.damage_total,
		"skill_damage": _battle.skill_damage_total,
		"skill": String(_battle.player.meta.get("skill", "")),
	}
	print("SIM ", JSON.stringify(out))


## 0.13 技能樹的預期點法（-- tree=1）：點數全部先點主武器的屬性，由內往外
## （武器 1 → 主動技能 → 武器滿 → 寵物 → 剋制 → 冷卻 → 進化），點滿了換下一個屬性。
static func expected_tree(p: Dictionary, first: String) -> void:
	var order: Array = [first]
	for e in Balance.elements():
		if not order.has(e):
			order.append(e)
	var plan := [0, 1, 0, 0, 2, 2, 2, 3, 3, 4, 4, 5]
	for e in order:
		for i in plan:
			if Meta.skill_points_free(p) <= 0:
				return
			Meta.learn_skill(p, String(e), int(i))


## 照進度正常養成的玩家（平衡用的「預期」模型，故意偏保守）：
## - 角色暴擊、急速：每 8 關各升 7.5 級（和 0.13.7 以前每 8 關 1 級、滿級 40 一樣多），不超過目前開放的上限
## - 裝備：4 個部位都有，稀有度每 50 關升一階（綠→金），等級約 關卡/10
## - 造型：每 40 關多買 1 套付費造型（收藏加成），第 40 關起穿武士
## - 寵物：第 5 關起 1 隻（火焰犬，等級 關卡/6），第 30 關起第 2 隻（電氣鼠），每 60 關多 1 星
static func expected_profile(stage: int, skins := "few", train := "expected") -> Dictionary:
	var p := {"progress": {"normal": stage}}
	Meta.ensure(p)
	var lv := mini(Meta.stat_from_legacy(stage / 8), Balance.training_cap(stage - 1))
	if train == "max":
		lv = Balance.training_max()
	elif train == "0":
		lv = 0
	p["character"]["crit"] = lv
	p["character"]["haste"] = lv
	var paid := ["cadet", "samurai", "pirate", "viking", "knight"]
	if skins == "all":
		p["character"]["skins"] = Balance.config()["skins"].keys()
		p["character"]["skin"] = "samurai"
	elif skins == "few":
		for i in mini(paid.size(), stage / 40):
			p["character"]["skins"].append(paid[i])
		if stage >= 40:
			p["character"]["skin"] = "samurai"
	var rarities := ["green", "blue", "red", "purple", "gold"]
	var ri := mini(4, stage / 50)
	for slot in Balance.config()["equipment"]["slots"]:
		var it := Meta.gear_add(p, String(slot), String(rarities[ri]))
		it["level"] = clampi(stage / 10, 1, Meta.gear_level_max(String(rarities[ri])))
	var star := mini(5, 1 + stage / 60)
	if stage >= 5:
		p["pets"]["owned"]["flame_dog"] = {"level": clampi(stage / 6, 1, 30), "star": star, "copies": 0}
		p["pets"]["slots"][0] = "flame_dog"
	if stage >= 30:
		p["pets"]["owned"]["spark_mouse"] = {"level": clampi(stage / 7, 1, 30), "star": star, "copies": 0}
		p["pets"]["slots"][1] = "spark_mouse"
	return p
