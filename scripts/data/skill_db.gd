class_name SkillDB
extends RefCounted
## 卡牌（技能）資料。卡牌只會從寶箱怪掉落，打倒寶箱怪時三選一。
## 每種技能可以重複抽到來升級，持有種類上限是 GameConfig.MAX_SKILLS。

const SKILLS := {
	"power": {
		"name": "強化彈頭",
		"icon": "icon_power",
		## 沒有圖示時，佔位用的底色
		"color": Color(0.9, 0.3, 0.3),
		"max_level": 5,
		"desc": "子彈傷害 +1",
	},
	"rapid": {
		"name": "連射模組",
		"icon": "icon_rapid",
		## 沒有圖示時，佔位用的底色
		"color": Color(0.95, 0.6, 0.2),
		"max_level": 5,
		"desc": "射擊速度 +25%",
	},
	"spread": {
		"name": "散射砲",
		"icon": "icon_spread",
		## 沒有圖示時，佔位用的底色
		"color": Color(0.35, 0.8, 0.35),
		"max_level": 4,
		"desc": "每次多射出 1 發子彈",
	},
	"pierce": {
		"name": "穿甲彈",
		"icon": "icon_pierce",
		## 沒有圖示時，佔位用的底色
		"color": Color(0.6, 0.4, 0.9),
		"max_level": 3,
		"desc": "子彈可多穿透 1 隻怪物",
	},
	"blade": {
		"name": "迴旋刃",
		"icon": "icon_blade",
		## 沒有圖示時，佔位用的底色
		"color": Color(0.3, 0.8, 0.95),
		"max_level": 5,
		"desc": "定時射出穿透一切的旋轉刀刃；升級加傷害、縮短間隔",
	},
}


static func info(id: String) -> Dictionary:
	return SKILLS.get(id, {})


## 隨機挑出最多 count 張可選的卡：已滿級的不出；持有種類已滿時只出已持有的。
static func offer(levels: Dictionary, count: int) -> Array[String]:
	var candidates: Array[String] = []
	var held := 0
	for id in levels:
		if int(levels[id]) > 0:
			held += 1
	for id: String in SKILLS:
		var lv := int(levels.get(id, 0))
		if lv >= int(SKILLS[id]["max_level"]):
			continue
		if lv == 0 and held >= GameConfig.MAX_SKILLS:
			continue
		candidates.append(id)
	candidates.shuffle()
	return candidates.slice(0, count)
