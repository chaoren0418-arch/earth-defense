extends SceneTree
## 武器 × 卡牌傷害矩陣（0.12.3 武器平衡與抽卡檢查）。
## 每把武器在同一個「打不死的靶」（血量 ×hp_x、沒有關主、固定路線、不帶寵物和角色能力）上打 secs 秒，
## 比較「沒有卡」和「某張卡疊到上限（全部金卡）」「全部卡疊滿」的傷害，順便抓：
##   - 傷害是 NaN、負數、0（卡有出但完全沒效果）
##   - 子彈／特效數量失控（同時存在的節點數）
##   - 主武器的卡影響到副武器（副武器傷害應該不變）
## 用法：
##   godot --headless --fixed-fps 60 --path . --script res://tests/card_matrix.gd -- \
##       weapons=all stage=60 secs=20 hp_x=400 mode=cards|sub|kill
## 結果每行 "CM {json}"。
##   mode=cards  每把武器：base、每張有效卡疊滿、all（全部疊滿）
##   mode=sub    每把武器當副武器（主武器 cannon）：主武器全部卡疊滿時，副武器的傷害要和沒卡時一樣
##   mode=kill   正常血量、全部卡疊滿，打到過關或 max_sec，看有沒有卡死、爆量

var _cfg := {"weapons": "all", "stage": "60", "secs": "20", "hp_x": "400", "mode": "cards", "max_sec": "120"}
var _jobs: Array = []
var _job: Dictionary = {}
var _battle = null
var _frames := 0
var _by_weapon: Dictionary = {}
var _max_nodes := 0
var _bad: Array = []
var _t0 := 0
## dps 模式：先把怪物鏈快轉到最前面那隻離指揮官約 approach 像素（近戰也打得到），再停住開始量。
var _approaching := false
var _max_danger := 0.0
var _sub_stats := {}
var _base_speed := 55.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	var flow = root.get_node("GameFlow")
	flow.simulation = true
	root.get_node("PlayerData").persist = false
	var weapons: Array = []
	if _cfg["weapons"] == "all":
		weapons = Array(WeaponDB.ORDER)
	else:
		weapons = Array(String(_cfg["weapons"]).split(","))
	var mode := String(_cfg["mode"])
	for w in weapons:
		if mode == "cards":
			_jobs.append({"weapon": w, "config": "base", "cards": {}})
			for id in card_ids():
				if SkillDB.applies(id, w):
					_jobs.append({"weapon": w, "config": id, "cards": {id: SkillDB.max_level(id)}})
			_jobs.append({"weapon": w, "config": "sig", "cards": {SkillDB.signature_for(w): SkillDB.SIGNATURE_MAX}})
			_jobs.append({"weapon": w, "config": "all", "cards": all_cards(w)})
		elif mode == "sub":
			if w == "cannon":
				continue
			_jobs.append({"weapon": "cannon", "sub": w, "config": "sub_base", "cards": {}})
			_jobs.append({"weapon": "cannon", "sub": w, "config": "sub_main_all", "cards": all_cards("cannon")})
		else:
			# 正常血量打到過關：沒卡、專屬卡 3 級（覺醒）、攻擊力卡 3 張金卡（對照組）
			_jobs.append({"weapon": w, "config": "kill_base", "cards": {}, "kill": true})
			_jobs.append({"weapon": w, "config": "kill_sig", "cards": {SkillDB.signature_for(w): SkillDB.SIGNATURE_MAX}, "kill": true})
			_jobs.append({"weapon": w, "config": "kill_power3", "cards": {"power": 3}, "kill": true})
			# 全部卡疊滿打正常血量：檢查連鎖爆炸、彈片、分裂等會不會失控（節點數、耗時）
			_jobs.append({"weapon": w, "config": "kill_all", "cards": all_cards(w), "kill": true})
	print("CMINFO jobs=", _jobs.size())
	_next.call_deferred()


static func card_ids() -> Array:
	var out: Array = []
	for id in SkillDB.SKILLS:
		if not SkillDB.RETIRED.has(id):
			out.append(id)
	return out


static func all_cards(w: String) -> Dictionary:
	var c := {}
	for id in card_ids():
		if SkillDB.applies(id, w):
			c[id] = SkillDB.max_level(id)
	c[SkillDB.signature_for(w)] = SkillDB.SIGNATURE_MAX
	return c


func _next() -> void:
	if _battle:
		_battle.queue_free()
		_battle = null
	paused = false
	if _jobs.is_empty():
		quit(0)
		return
	_job = _jobs.pop_front()
	seed(hash([_job["weapon"], _job["config"], _job.get("sub", "")]))
	var stage := int(_cfg["stage"])
	var flow = root.get_node("GameFlow")
	flow.battle_stage = stage
	flow.battle_difficulty = "normal"
	flow.battle_weapon = _job["weapon"]
	flow.battle_turret_level = Balance.expected_turret_level(stage)
	flow.battle_weapon_level = Balance.expected_weapon_level(stage)
	flow.battle_subs = []
	if _job.has("sub"):
		flow.battle_subs.append({"id": _job["sub"], "level": Balance.expected_weapon_level(stage)})
	flow.battle_raid = {}
	flow.battle_challenge = {}
	flow.battle_mode = "stage"
	flow.battle_bonus = {}
	flow.battle_pets = []
	var kill := bool(_job.get("kill", false))
	flow.sim_overrides = {"layout": "coil_zig_l", "no_boss": true, "mechanics": [], "hp_x": 1.0 if kill else float(_cfg["hp_x"])}
	_battle = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
	# 卡牌全部由這支程式指定；萬一開到寶箱，選第一張但馬上還原
	_battle.auto_pick = func(_options: Array) -> int: return 0
	root.add_child(_battle)
	_by_weapon = {}
	_max_nodes = 0
	_max_danger = 0.0
	_bad = []
	_frames = 0
	_t0 = Time.get_ticks_msec()
	_battle.chain.cell_damaged.connect(_on_damaged)
	_approaching = not kill
	_apply_cards.call_deferred()


func _apply_cards() -> void:
	var w := String(_job["weapon"])
	var lv := {}
	var vals := {}
	for id in _job["cards"]:
		var n := int(_job["cards"][id])
		lv[id] = n
		if not SkillDB.is_signature(id):
			vals[id] = SkillDB.value_of(id, "gold") * n
	_battle.skill_levels[w] = lv
	_battle.skill_values[w] = vals
	var g = _battle.gunner(w)
	g.apply_cards(lv, vals)
	_battle._sync_chain()
	# 副武器的數值：主武器套卡後立刻記錄（之後開到寶箱抽的卡不算）
	if _job.has("sub"):
		var sg = _battle.gunner(String(_job["sub"]))
		_sub_stats = {"dmg": snappedf(sg.main_damage, 0.01), "interval": snappedf(sg.fire_interval, 0.0001), "shots": sg.shots,
			"pierce": sg.pierce, "crit": snappedf(sg.crit_chance, 0.001), "area": snappedf(sg.area_x, 0.001), "range": snappedf(sg.range_x, 0.001)}
	if _approaching:
		_base_speed = _battle.chain.speed
		_battle.chain.speed = 900.0
		for gg in _battle.gunners:
			gg.firing_enabled = false


func _on_damaged(cell, amount: int, _crit: bool) -> void:
	var src: Dictionary = cell.last_source
	var w := String(src.get("weapon", "?"))
	_by_weapon[w] = int(_by_weapon.get(w, 0)) + int(cell.last_effective)
	if amount < 0:
		_bad.append("negative %d from %s" % [amount, w])


func _physics_process(_delta: float) -> bool:
	if _battle == null or not is_instance_valid(_battle):
		return false
	if _approaching:
		var f = _battle.chain.front_cell()
		TestBot.steer(_battle)
		if f and f.position.y > GameConfig.PLAYER_Y - float(_cfg.get("approach", "420")):
			_approaching = false
			_battle.chain.speed = 0.0
			for gg in _battle.gunners:
				gg.firing_enabled = true
			_by_weapon = {}
		return false
	_frames += 1
	var kill := bool(_job.get("kill", false))
	var limit := int(float(_cfg["max_sec"] if kill else _cfg["secs"]) * 60.0)
	_max_danger = maxf(_max_danger, _battle.chain.danger_ratio())
	if _frames % 30 == 0:
		var n: int = _battle.effects.get_child_count() + _battle.player.projectile_parent.get_child_count()
		_max_nodes = maxi(_max_nodes, n)
	TestBot.steer(_battle)
	if _battle.is_cleared() or _battle.is_game_over() or _frames >= limit:
		_report()
		_next.call_deferred()
	return false


func _report() -> void:
	var total := 0
	for k in _by_weapon:
		total += int(_by_weapon[k])
	var g = _battle.gunner(String(_job["weapon"]))
	var out := {
		"weapon": _job["weapon"], "sub": _job.get("sub", ""), "config": _job["config"],
		"secs": snappedf(_frames / 60.0, 0.1), "damage": total, "by_weapon": _by_weapon,
		"cleared": _battle.is_cleared(), "game_over": _battle.is_game_over(),
		"remaining": _battle.chain.remaining(), "total": _battle.chain.total_cells, "max_danger": snappedf(_max_danger, 0.001),
		"max_nodes": _max_nodes, "wall_ms": Time.get_ticks_msec() - _t0, "cards_drawn": _battle.cards_drawn,
		"stats": {"dmg": snappedf(g.main_damage, 0.01), "interval": snappedf(g.fire_interval, 0.0001), "shots": g.shots,
			"pierce": g.pierce, "crit": snappedf(g.crit_chance, 0.001), "crit_x": snappedf(g.crit_mult, 0.01)},
		"bad": _bad,
	}
	if _job.has("sub"):
		out["sub_stats"] = _sub_stats
	if is_nan(g.main_damage) or is_inf(g.main_damage) or g.fire_interval <= 0.0:
		out["bad"].append("bad stats")
	print("CM ", JSON.stringify(out))
