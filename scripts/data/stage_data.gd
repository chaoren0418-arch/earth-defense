class_name StageData
extends RefCounted
## 關卡數值。每關是一條長長的怪物鏈，沿固定的 S 形路線往下走。
##
## cells       鏈上怪物數
## rows        S 形路線的橫排數
## hp_base     鏈頭怪物的血量
## hp_growth   往鏈尾每多一隻，血量多加多少（越後面越硬）
## speed       鏈子正常前進速度（像素/秒）
## rush_ratio  開場快速進場，直到鏈頭走到路線全長的這個比例為止
## chests      第幾隻是寶箱怪（從鏈頭數，0 起算），打倒可抽卡
## chest_hp_x  寶箱怪血量是同位置一般怪的幾倍

const STAGES: Array[Dictionary] = [
	{
		"cells": 32, "rows": 5, "hp_base": 4.0, "hp_growth": 0.7,
		"speed": 60.0, "rush_ratio": 0.25, "chests": [3, 12, 22], "chest_hp_x": 2.0,
	},
	{
		"cells": 40, "rows": 5, "hp_base": 12.0, "hp_growth": 1.5,
		"speed": 64.0, "rush_ratio": 0.25, "chests": [4, 14, 26, 34], "chest_hp_x": 2.0,
	},
	{
		"cells": 48, "rows": 6, "hp_base": 24.0, "hp_growth": 2.4,
		"speed": 68.0, "rush_ratio": 0.22, "chests": [5, 17, 29, 41], "chest_hp_x": 2.0,
	},
]


## 取得第 index 關（0 起算）。超過預設關卡數時，用最後一關往上加難度。
static func get_stage(index: int) -> Dictionary:
	if index < STAGES.size():
		return STAGES[index].duplicate(true)
	var stage: Dictionary = STAGES[STAGES.size() - 1].duplicate(true)
	var extra := index - STAGES.size() + 1
	stage["hp_base"] = float(stage["hp_base"]) * pow(1.6, extra)
	stage["hp_growth"] = float(stage["hp_growth"]) * pow(1.6, extra)
	stage["speed"] = minf(float(stage["speed"]) + 3.0 * extra, 80.0)
	return stage
