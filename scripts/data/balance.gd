class_name Balance
extends RefCounted
## 關卡與經濟公式（遊戲端）。數值來源：res://data/balance.json。
## 伺服器端的 server/balance.py 用同一份資料、同一套公式；
## server/tests/test_balance_parity.py 會比對兩邊 200 關的結果。

const BALANCE_PATH := "res://data/balance.json"

static var _config: Dictionary = {}


static func config() -> Dictionary:
	if _config.is_empty():
		var res := load(BALANCE_PATH) as JSON
		if res == null:
			push_error("Cannot load %s" % BALANCE_PATH)
			return {}
		_config = res.data
	return _config


static func max_stage() -> int:
	return int(config()["stage"]["max_stage"])


static func is_checkpoint(stage: int) -> bool:
	var every := int(config()["stage"]["checkpoint_every"])
	return every > 0 and stage % every == 0


static func special_ratio(stage: int) -> float:
	var c: Dictionary = config()["stage"]
	if stage < int(c["armored_from"]):
		return 0.0
	var ratio := float(c["special_ratio_start"]) + float(c["special_ratio_per_stage"]) * (stage - int(c["armored_from"]))
	return minf(float(c["special_ratio_max"]), ratio)


## 回傳 "normal" / "armored" / "shielded" / "chest"。用固定公式決定，兩端結果一致。
static func cell_kind(stage: int, index: int, chest_indices: Array) -> String:
	if chest_indices.has(index):
		return "chest"
	var c: Dictionary = config()["stage"]
	var ratio := special_ratio(stage)
	if ratio <= 0.0:
		return "normal"
	var roll := (index * 37 + stage * 61) % 100
	if roll >= ratio * 100.0:
		return "normal"
	if stage < int(c["shielded_from"]):
		return "armored"
	return "armored" if (index + stage) % 2 == 0 else "shielded"


## 第 stage 關（1 起算）的完整參數。
static func stage_params(stage: int) -> Dictionary:
	var c: Dictionary = config()["stage"]
	var s := maxi(1, stage)
	var cells := mini(int(c["cells_max"]), int(c["cells_base"]) + int(floor(float(c["cells_per_stage"]) * (s - 1))))
	var rows := 6 if s >= int(c["rows_6_from"]) else 5
	var speed := minf(float(c["speed_max"]), float(c["speed_base"]) + float(c["speed_per_stage"]) * (s - 1))
	var hp_head := float(c["hp_base"]) * pow(float(c["hp_growth_per_stage"]), s - 1)
	if is_checkpoint(s):
		hp_head *= float(c["checkpoint_hp_x"])
	var early: Array = c.get("early_hp_x", [])
	if s <= early.size():
		hp_head *= float(early[s - 1])
	var chests_n := mini(int(c["chests_max"]), int(c["chests_base"]) + (s - 1) / int(c["chests_every_stages"]))
	var chests: Array = []
	for k in chests_n:
		chests.append(_round_half_even((k + 0.5) * cells * 0.85 / chests_n))
	var hps: Array = []
	var kinds: Array = []
	for i in cells:
		var kind := cell_kind(s, i, chests)
		var hp := hp_head * (1.0 + float(c["hp_growth_along_chain"]) * i)
		if kind == "chest":
			hp *= float(c["chest_hp_x"])
		hps.append(maxi(1, _round_half_even(hp)))
		kinds.append(kind)
	return {
		"stage": s,
		"cells": cells,
		"rows": rows,
		"speed": speed,
		"rush_ratio": float(c["rush_ratio"]),
		"chests": chests,
		"hps": hps,
		"kinds": kinds,
		"checkpoint": is_checkpoint(s),
		"resist_multiplier": float(c["resist_multiplier"]),
	}


static func first_clear_gold(stage: int) -> int:
	var e: Dictionary = config()["economy"]
	var gold := float(e["first_clear_gold_base"]) * pow(float(e["gold_growth"]), stage - 1)
	if is_checkpoint(stage):
		gold *= float(e["checkpoint_gold_x"])
	return _round_half_even(gold)


static func battle_reward(stage: int, cleared: bool, first_clear: bool) -> int:
	var e: Dictionary = config()["economy"]
	var full := first_clear_gold(stage)
	if cleared and first_clear:
		return full
	if cleared:
		return _round_half_even(full * float(e["replay_ratio"]))
	return _round_half_even(full * float(e["fail_ratio"]))


## 從 level 升到 level+1 要花的金幣。
static func upgrade_cost(level: int) -> int:
	var e: Dictionary = config()["economy"]
	return _round_half_even(float(e["upgrade_cost_base"]) * pow(float(e["upgrade_cost_growth"]), level - 1))


static func turret_multiplier(level: int) -> float:
	return pow(float(config()["economy"]["turret_damage_per_level"]), level - 1)


static func turret_level_max() -> int:
	return int(config()["economy"]["turret_level_max"])


static func weapon_unlock_stage(weapon_id: String) -> int:
	var w: Dictionary = config()["weapons"].get(weapon_id, {})
	return int(w.get("unlock_stage", 999999))


static func weapon_unlocked(weapon_id: String, highest_cleared: int) -> bool:
	return highest_cleared >= weapon_unlock_stage(weapon_id)


## 只靠每關第一次過關的金幣、全部拿去升砲台時，打到第 stage 關時的砲台等級。
## 大廳用它當「建議砲台等級」，評估文件也用同一個基準。
static func expected_turret_level(stage: int) -> int:
	var level := 1
	var gold := 0
	for s in range(1, stage):
		gold += first_clear_gold(s)
		while level < turret_level_max() and gold >= upgrade_cost(level):
			gold -= upgrade_cost(level)
			level += 1
	return level


## 和 Python 的 round() 一樣用「四捨六入五成雙」，兩端數字才會完全一致。
static func _round_half_even(x: float) -> int:
	var f: float = floorf(x)
	var diff: float = x - f
	if diff > 0.5:
		return int(f) + 1
	if diff < 0.5:
		return int(f)
	return int(f) if int(f) % 2 == 0 else int(f) + 1
