class_name WeaponPoints
extends RefCounted
## 0.13：每把武器兩句短特色配的圖，和第三句是「覺醒」（A）還是「每升級」（L）。
## 文字在翻譯表：weapon.<id>.p1、.p2、.top；完整說明（weapon.<id>.special）收在詳情頁的「i」按鈕裡。

const DATA := {
	"cannon": ["icon_rapid", "icon_power", "A"],
	"scatter": ["icon_spread", "eff_push", "A"],
	"beam": ["icon_pierce", "icon_power", "A"],
	"missile": ["icon_burst", "icon_area", "A"],
	"arc": ["icon_lightning", "status_stun", "A"],
	"cryo": ["weapon_cryo", "status_slow", "A"],
	"railgun": ["icon_pierce", "eff_through", "A"],
	"mortar": ["eff_through", "eff_ground", "A"],
	"singularity": ["eff_pull", "eff_ground", "A"],
	"orbital": ["icon_lightning", "eff_homing", "A"],
	"hunter": ["eff_homing", "ui_chest_monster", "A"],
	"sniper": ["icon_power", "icon_crit", "A"],
	"gatling": ["icon_rapid", "ui_time", "A"],
	"lance": ["icon_pierce", "icon_range", "A"],
	"prism": ["icon_spread", "icon_pierce", "A"],
	"grenade": ["icon_burst", "eff_bounce", "L"],
	"cluster": ["eff_through", "icon_spread", "A"],
	"knives": ["icon_spread", "status_bleed", "A"],
	"swordwave": ["icon_width", "eff_through", "A"],
	"iaido": ["weapon_iaido", "eff_through", "A"],
	"chakram": ["eff_bounce", "icon_power", "A"],
	"swordrain": ["weapon_swordrain", "icon_area", "L"],
	"venom": ["status_poison", "eff_ground", "A"],
	"quake": ["icon_area", "eff_push", "A"],
	"sunflare": ["icon_burst", "status_burn", "A"],
	"twin": ["icon_spread", "icon_crit", "A"],
	"dart": ["eff_bounce", "icon_spread", "A"],
	"axe": ["icon_power", "icon_area", "A"],
	"firecracker": ["icon_burst", "icon_area", "A"],
	"thorn": ["eff_ground", "status_slow", "A"],
	"shotgun": ["icon_spread", "icon_power", "A"],
	"javelin": ["icon_pierce", "status_stun", "A"],
	"whip": ["icon_area", "weapon_whip", "A"],
	"rocket": ["icon_burst", "eff_push", "A"],
	"cloud": ["icon_lightning", "eff_homing", "A"],
	"revolver": ["icon_rapid", "icon_power", "A"],
	"laser": ["weapon_laser", "eff_homing", "A"],
	"scythe": ["weapon_scythe", "icon_area", "A"],
	"mine": ["eff_ground", "ui_number", "A"],
	"icewall": ["weapon_icewall", "status_frozen", "A"],
	"smartgun": ["eff_homing", "icon_rapid", "A"],
	"grid": ["weapon_grid", "icon_power", "A"],
	"phantom": ["icon_spread", "icon_power", "A"],
	"bomber": ["weapon_bomber", "icon_burst", "L"],
	"tornado": ["weapon_tornado", "eff_push", "A"],
	"chrono": ["eff_push", "ui_time", "A"],
	"holy": ["icon_pierce", "status_mark", "A"],
	"zantetsu": ["eff_execute", "eff_homing", "A"],
	"meteor": ["icon_burst", "status_slow", "A"],
	"glacier": ["status_frozen", "icon_power", "L"],
}


static func icons(w: String) -> Array:
	return DATA.get(w, ["icon_power", "icon_area", "A"])


## 0.13.10：三選一專屬卡上的數字（REN 2027-01-01：說明要清楚）。每把武器挑「每一級真的會變」的那個數值：
## u 單位（翻譯表 card.unit.<u>）；k 專長數值的名稱，每級加 <k>_lv；x 顯示前乘多少；
## rel 改成「原本＝100%」（推退距離、寬度這類玩家看不懂像素的）；one 從 1 開始算（只有每級加成、沒有基本值的倍率）；
## base 基本值改看武器本身的欄位；i 卡片中間的圖（沒寫就用第二句特色的圖）；ax／aa 滿級時再乘／再加多少（和 Player 的覺醒效果一致）。
const CARD := {
	"cannon": {"u": "pct", "k": "per_hit", "x": 100.0},
	"scatter": {"u": "pct", "k": "px", "rel": true},
	"beam": {"u": "pct", "k": "per_pierce", "x": 100.0},
	"missile": {"u": "pct", "k": "ratio", "x": 100.0},
	"arc": {"i": "icon_lightning", "u": "pct", "k": "bonus", "x": 100.0},
	"cryo": {"u": "pct", "k": "cap", "x": 100.0},
	"railgun": {"i": "icon_power", "u": "pct", "k": "damage", "x": 100.0, "one": true},
	"mortar": {"u": "sec", "k": "duration"},
	"singularity": {"i": "eff_pull", "u": "sec", "k": "duration", "ax": 1.5},
	"orbital": {"i": "icon_width", "u": "pct", "k": "width", "rel": true},
	"hunter": {"i": "ui_chest_monster", "u": "x", "k": "chest_x"},
	"sniper": {"i": "icon_crit", "u": "pct", "k": "crit", "x": 100.0},
	"gatling": {"u": "x", "k": "max_x"},
	"lance": {"u": "pct", "k": "per_100", "x": 1000.0},
	"prism": {"i": "icon_spread", "u": "dao", "k": "beams", "aa": 2.0},
	"grenade": {"u": "ci", "k": "bounces"},
	"cluster": {"u": "pian", "k": "count"},
	"knives": {"u": "pct", "k": "ratio", "x": 100.0, "ax": 2.0},
	"swordwave": {"i": "icon_width", "u": "pct", "k": "width", "rel": true},
	"iaido": {"u": "zhi", "k": "targets"},
	"chakram": {"u": "pct", "k": "back_x", "x": 100.0},
	"swordrain": {"i": "icon_spread", "u": "ba", "k": "swords"},
	"venom": {"i": "status_poison", "u": "pct", "k": "per_stack", "x": 100.0},
	"quake": {"u": "pct", "k": "knock", "rel": true},
	"sunflare": {"u": "pct", "k": "burn", "x": 100.0},
	"twin": {"u": "pct", "k": "crit", "x": 100.0},
	"dart": {"i": "eff_bounce", "u": "ci", "k": "bounces"},
	"axe": {"u": "pct", "k": "ratio", "x": 100.0, "base": "splash_ratio"},
	"firecracker": {"i": "icon_burst", "u": "ci", "k": "pops"},
	"thorn": {"i": "eff_ground", "u": "sec", "k": "duration"},
	"shotgun": {"u": "pct", "k": "near", "x": 100.0},
	"javelin": {"i": "ui_time", "u": "sec", "k": "stun"},
	"whip": {"u": "pct", "k": "radius", "rel": true},
	"rocket": {"u": "pct", "k": "knock", "rel": true},
	"cloud": {"i": "ui_time", "u": "sec", "k": "duration"},
	"revolver": {"u": "x", "k": "last_x"},
	"laser": {"i": "icon_width", "u": "pct", "k": "width", "rel": true, "ax": 1.6},
	"scythe": {"i": "ui_time", "u": "sec", "k": "duration"},
	"mine": {"i": "eff_ground", "u": "ge", "k": "max"},
	"icewall": {"u": "sec", "k": "hold"},
	"smartgun": {"u": "pct", "k": "bonus", "x": 100.0, "aa": 0.1},
	"grid": {"i": "icon_width", "u": "pct", "k": "ratio", "x": 100.0},
	"phantom": {"u": "pct", "k": "ratio", "x": 100.0},
	"bomber": {"u": "ke", "k": "bombs"},
	"tornado": {"i": "icon_range", "u": "pct", "k": "distance", "rel": true},
	"chrono": {"u": "pct", "k": "pull", "rel": true},
	"holy": {"u": "pct", "k": "bonus", "x": 100.0},
	"zantetsu": {"i": "eff_execute", "u": "pct", "k": "pct", "x": 100.0},
	"meteor": {"u": "sec", "k": "crater"},
	"glacier": {"i": "status_frozen", "u": "sec", "k": "freeze"},
}


## 專屬卡 lv 級時的數值（已換成要顯示的單位）。
static func card_value(w: String, lv: int) -> float:
	var c: Dictionary = CARD.get(w, {})
	if c.is_empty():
		return 0.0
	var sp := WeaponDB.special(w)
	var k := String(c["k"])
	var base := float(WeaponDB.info(w)[c["base"]]) if c.has("base") else float(sp.get(k, 0.0))
	if c.get("one", false):
		base = 1.0
	var v := base + float(sp.get(k + "_lv", 0.0)) * lv
	if lv >= SkillDB.SIGNATURE_MAX:
		v = v * float(c.get("ax", 1.0)) + float(c.get("aa", 0.0))
	if c.get("rel", false):
		return v / base * 100.0
	return v * float(c.get("x", 1.0))


static func card_unit(w: String) -> String:
	return String(CARD.get(w, {}).get("u", "pct"))


static func card_icon(w: String) -> String:
	return String(CARD.get(w, {}).get("i", icons(w)[1]))
