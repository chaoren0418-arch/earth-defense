extends SceneTree
## 把遊戲端算出的 200 關 × 3 種難度數值、獎勵、武器養成、商店輸出成 JSON，
## 給 server/tests/test_balance_parity.py 比對伺服器端的計算是否一致。
## 用法：godot --headless --script res://tests/dump_balance.gd -- <輸出路徑>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://balance_dump.json"
	var stages: Array = []
	for s in range(1, Balance.max_stage() + 1):
		for d in Balance.difficulties():
			var p := Balance.stage_params(s, d)
			stages.append({
				"stage": s, "difficulty": d, "cells": p["cells"], "rows": p["rows"], "speed": p["speed"],
				"chests": p["chests"], "hps": p["hps"], "kinds": p["kinds"], "layout": p["layout"],
				"mechanics": p["mechanics"],
				"first": Balance.stage_rewards(s, d, true, true, "cannon"),
				"replay": Balance.stage_rewards(s, d, true, false, "cannon"),
				"fail": Balance.stage_rewards(s, d, false, false, "cannon"),
				"min_seconds": Balance.min_clear_seconds(s, d),
				"power": Balance.recommended_power(s, d),
			})
	var levels: Array = []
	for lv in range(1, Balance.turret_level_max() + 1):
		levels.append({"level": lv, "cost": Balance.upgrade_cost(lv), "mult": Balance.turret_multiplier(lv)})
	var progress: Array = []
	for s in range(1, Balance.max_stage() + 2):
		progress.append({"stage": s, "weapons": Balance.expected_weapons(s), "turret": Balance.expected_turret_level(s)})
	var weapon_costs := {}
	for id in Balance.weapon_ids():
		var costs: Array = []
		for lv in range(1, Balance.weapon_level_max() + 1):
			costs.append(Balance.weapon_upgrade_shards(String(id), lv))
		weapon_costs[id] = {"unlock": Balance.weapon_unlock_shards(String(id)), "levels": costs}
	var shops: Array = []
	for case in [["p-abc", "20261219", 0, ["cannon"]], ["p-xyz", "20270101", 57, ["cannon", "scatter", "beam"]],
			["local-1", "20261231", 199, Balance.weapon_ids()]]:
		shops.append({"args": case, "offers": Balance.shop_offers(case[0], case[1], case[2], case[3])})
	var challenges: Array = []
	for day in ["20261219", "20261220", "20270101", "20270315", "20271231"]:
		for highest in [4, 5, 10, 37, 120, 200]:
			var info := Balance.challenge_info(day, highest)
			var row := {"day": day, "highest": highest, "info": info}
			if not info.is_empty():
				var cp := Balance.challenge_params(info)
				row["hps"] = cp["hps"]
				row["kinds"] = cp["kinds"]
				row["min_seconds"] = Balance.challenge_min_seconds(info)
			challenges.append(row)
	var raids: Array = []
	for seed_text in ["r-0001", "r-abcdef", "r-zz9"]:
		for level in [10, 37, 120, 200]:
			for phase in [1, 2]:
				var info := Balance.raid_info(seed_text, level, phase)
				var rp := Balance.raid_params(info)
				raids.append({"seed": seed_text, "level": level, "phase": phase, "info": info, "hps": rp["hps"], "kinds": rp["kinds"],
					"chests": rp["chests"], "expected": Balance.raid_expected_damage(level), "hp": Balance.raid_hp(level, 3),
					"kill": Balance.raid_rewards(level, "kill", true), "expire": Balance.raid_rewards(level, "expire", false, 0.37)})
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"stages": stages, "levels": levels, "progress": progress,
		"weapon_costs": weapon_costs, "shops": shops, "challenges": challenges, "raids": raids, "fnv": Balance.fnv1a32("地球|earth|42")}))
	f.close()
	print("dumped ", stages.size(), " stage/difficulty rows to ", out_path)
	quit(0)
