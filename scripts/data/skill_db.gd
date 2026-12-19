class_name SkillDB
extends RefCounted
## 卡牌（局內技能）。只會從寶箱怪掉落：打倒寶箱怪時三選一。
## 同一張可以重複抽到來升級；一場最多同時持有 GameConfig.MAX_SKILLS 種。
## 每場戰鬥重新開始，卡牌不帶出戰鬥。
##
## 分類：
##   強化類：直接加強主武器的數值
##   彈道類：改變主武器子彈的數量與貫穿
##   召喚類：額外的自動攻擊單位
##   範圍類：一次打多隻
##   控制類：拖慢怪物鏈
## 名稱與說明在 i18n/strings.csv（skill.<id>.name / skill.<id>.desc）。
## 技能傷害以「砲台火力」為基準（10 × 砲台等級倍率 × 強化彈頭），和主武器選哪把無關。

const CATEGORIES := {
	"stat": {"color": Color(0.9, 0.3, 0.3)},
	"ballistic": {"color": Color(0.35, 0.8, 0.35)},
	"summon": {"color": Color(0.3, 0.8, 0.95)},
	"area": {"color": Color(0.95, 0.6, 0.2)},
	"control": {"color": Color(0.6, 0.4, 0.9)},
}

const SKILLS := {
	"power": {
		"category": "stat", "icon": "icon_power", "max_level": 5,
		"damage_type": "",
	},
	"rapid": {
		"category": "stat", "icon": "icon_rapid", "max_level": 5,
		"damage_type": "",
	},
	"crit": {
		"category": "stat", "icon": "icon_crit", "max_level": 4,
		"damage_type": "",
	},
	"spread": {
		"category": "ballistic", "icon": "icon_spread", "max_level": 4,
		"damage_type": "",
	},
	"pierce": {
		"category": "ballistic", "icon": "icon_pierce", "max_level": 3,
		"damage_type": "",
	},
	"blade": {
		"category": "summon", "icon": "icon_blade", "max_level": 5,
		"damage_type": "kinetic",
	},
	"drone": {
		"category": "summon", "icon": "icon_drone", "max_level": 5,
		"damage_type": "energy",
	},
	"lightning": {
		"category": "area", "icon": "icon_lightning", "max_level": 5,
		"damage_type": "energy",
	},
	"burst": {
		"category": "area", "icon": "icon_burst", "max_level": 4,
		"damage_type": "explosive",
	},
	"frost": {
		"category": "control", "icon": "icon_frost", "max_level": 3,
		"damage_type": "",
	},
}


static func info(id: String) -> Dictionary:
	return SKILLS.get(id, {})


## 顯示文字一律走翻譯表：skill.<id>.name / .desc、skillcat.<分類>。
static func name_key(id: String) -> String:
	return "skill.%s.name" % id


static func desc_key(id: String) -> String:
	return "skill.%s.desc" % id


static func category_key(id: String) -> String:
	return "skillcat.%s" % String(info(id).get("category", ""))


static func color(id: String) -> Color:
	var cat := String(info(id).get("category", ""))
	return CATEGORIES.get(cat, {}).get("color", Color.GRAY)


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
