extends SceneTree
## 平衡模擬：用真正的戰鬥場景、無畫面快速跑很多場，輸出每場結果（JSON，一行一場）。
##
## 用法：
##   godot --headless --fixed-fps 60 --script res://tests/balance_sim.gd -- \
##       stages=1,10,50 weapons=cannon,beam offsets=0,-5 seeds=3 bot=chase
##
## 參數：
##   stages   要模擬的關卡
##   weapons  主武器；all = 該關已解鎖的全部武器
##   offsets  砲台等級 = 建議等級（Balance.expected_turret_level）+ offset
##   seeds    每個組合跑幾場（不同亂數種子：抽到的卡不同）
##   bot      chase = 追著最前面的怪打；still = 站在中間不動
##   max_sec  單場最長模擬秒數（預設 400）
## 結果行以 "SIM " 開頭，方便 tools/run_balance.py 收集。

var _cfg := {}
var _jobs: Array = []
var _battle = null
var _job: Dictionary = {}
var _frames := 0
var _max_danger := 0.0


func _initialize() -> void:
	_cfg = {"stages": "1", "weapons": "cannon", "offsets": "0", "seeds": "1", "bot": "chase", "max_sec": "400"}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	var flow = root.get_node("GameFlow")
	flow.simulation = true
	root.get_node("PlayerData").persist = false
	for s_text in String(_cfg["stages"]).split(","):
		var stage := int(s_text)
		var weapons: Array = []
		if _cfg["weapons"] == "all":
			for id in WeaponDB.ORDER:
				if Balance.weapon_unlocked(id, stage - 1):
					weapons.append(id)
		else:
			for w in String(_cfg["weapons"]).split(","):
				if Balance.weapon_unlocked(w, stage - 1):
					weapons.append(w)
		for w in weapons:
			for o_text in String(_cfg["offsets"]).split(","):
				for seed_i in int(_cfg["seeds"]):
					var level := clampi(Balance.expected_turret_level(stage) + int(o_text), 1, Balance.turret_level_max())
					_jobs.append({"stage": stage, "weapon": w, "offset": int(o_text), "level": level, "seed": seed_i})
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
	seed(hash([_job["stage"], _job["weapon"], _job["offset"], _job["seed"]]))
	var flow = root.get_node("GameFlow")
	flow.battle_stage = _job["stage"]
	flow.battle_weapon = _job["weapon"]
	flow.battle_turret_level = _job["level"]
	_battle = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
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
		"stage": _job["stage"], "weapon": _job["weapon"], "offset": _job["offset"], "level": _job["level"],
		"seed": _job["seed"], "bot": _cfg["bot"],
		"cleared": _battle.is_cleared(), "time": snappedf(_battle.elapsed, 0.1),
		"cards": _battle.cards_drawn, "remaining": _battle.chain.remaining(),
		"total": _battle.chain.total_cells, "max_danger": snappedf(_max_danger, 0.001),
		"skills": _battle.skill_levels,
	}
	print("SIM ", JSON.stringify(out))
