class_name WeaponDB
extends RefCounted
## 主武器（在大廳選，一場戰鬥只帶一把）。
##
## 武器分類看兩件事：
## 1. 傷害屬性：動能 kinetic／能量 energy／爆炸 explosive。
##    裝甲怪抗動能、護盾怪抗能量（傷害減半），爆炸對所有怪都是全額。
## 2. 攻擊型態：直射（單發高射速）、散射（一次多發）、貫穿（一發打穿多隻）、範圍（命中後爆炸）。
## 解鎖條件在 data/balance.json 的 weapons（過到第幾關解鎖）。
## 名稱與說明在 i18n/strings.csv（weapon.<id>.name / weapon.<id>.desc）。

const DAMAGE_TYPES := {
	"kinetic": {"color": Color(1.0, 0.85, 0.4)},
	"energy": {"color": Color(0.45, 0.85, 1.0)},
	"explosive": {"color": Color(1.0, 0.5, 0.3)},
}

const ORDER: Array[String] = ["cannon", "scatter", "beam", "missile"]

const WEAPONS := {
	"cannon": {
		"pattern": "direct",
		"damage_type": "kinetic",
		"damage": 10.0,
		"interval": 0.18,
		"shots": 1,
		"spread_deg": 4.0,
		"pierce": 0,
		"splash_radius": 0.0,
		"splash_ratio": 0.0,
		"bullet_speed": 1900.0,
		"bullet_art": "bullet",
		"icon": "weapon_cannon",
		"color": Color(1.0, 0.9, 0.5),
	},
	"scatter": {
		"pattern": "spread",
		"damage_type": "kinetic",
		"damage": 7.0,
		"interval": 0.32,
		"shots": 4,
		"spread_deg": 7.0,
		"pierce": 0,
		"splash_radius": 0.0,
		"splash_ratio": 0.0,
		"bullet_speed": 1700.0,
		"bullet_art": "bullet_scatter",
		"icon": "weapon_scatter",
		"color": Color(1.0, 0.75, 0.35),
	},
	"beam": {
		"pattern": "pierce",
		"damage_type": "energy",
		"damage": 13.0,
		"interval": 0.34,
		"shots": 1,
		"spread_deg": 0.0,
		"pierce": 2,
		"splash_radius": 0.0,
		"splash_ratio": 0.0,
		"bullet_speed": 2300.0,
		"bullet_art": "bullet_beam",
		"icon": "weapon_beam",
		"color": Color(0.45, 0.9, 1.0),
	},
	"missile": {
		"pattern": "area",
		"damage_type": "explosive",
		"damage": 27.0,
		"interval": 0.62,
		"shots": 1,
		"spread_deg": 0.0,
		"pierce": 0,
		"splash_radius": 120.0,
		"splash_ratio": 0.5,
		"bullet_speed": 1300.0,
		"bullet_art": "bullet_missile",
		"icon": "weapon_missile",
		"color": Color(1.0, 0.55, 0.35),
	},
}


static func info(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["cannon"])


## 顯示文字一律走翻譯表：weapon.<id>.name / .desc、damage.<type>、pattern.<id>。
static func name_key(id: String) -> String:
	return "weapon.%s.name" % id


static func desc_key(id: String) -> String:
	return "weapon.%s.desc" % id


static func damage_type_color(type: String) -> Color:
	return DAMAGE_TYPES.get(type, {}).get("color", Color.WHITE)
