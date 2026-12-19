extends SceneTree
## 把遊戲端算出的 200 關數值與經濟數值輸出成 JSON，
## 給 server/tests/test_balance_parity.py 比對伺服器端的計算是否一致。
## 用法：godot --headless --script res://tests/dump_balance.gd -- <輸出路徑>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://balance_dump.json"
	var stages: Array = []
	for s in range(1, Balance.max_stage() + 1):
		var p := Balance.stage_params(s)
		stages.append({
			"stage": s, "cells": p["cells"], "rows": p["rows"], "speed": p["speed"],
			"chests": p["chests"], "hps": p["hps"], "kinds": p["kinds"],
			"first_clear_gold": Balance.first_clear_gold(s),
			"replay_gold": Balance.battle_reward(s, true, false),
			"fail_gold": Balance.battle_reward(s, false, false),
		})
	var levels: Array = []
	for lv in range(1, Balance.turret_level_max() + 1):
		levels.append({"level": lv, "cost": Balance.upgrade_cost(lv), "mult": Balance.turret_multiplier(lv)})
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"stages": stages, "levels": levels}))
	f.close()
	print("dumped ", stages.size(), " stages to ", out_path)
	quit(0)
