class_name WeaponDB
extends RefCounted
## 主武器（在大廳選，一場戰鬥只帶一把）。
##
## 武器分類看兩件事：
## 1. 傷害屬性：動能 kinetic／能量 energy／爆炸 explosive。
##    裝甲怪抗動能、護盾怪抗能量（傷害減半），爆炸對所有怪都是全額。
## 2. 攻擊型態：直射、散射、貫穿、範圍、連鎖、冰凍、磁軌、拋射、重力、軌道。
## 3. 稀有度：綠（高級）、藍（稀有）、紫（史詩）、紅（英雄）、金（傳說），越稀有越晚拿到、基礎越強。
##
## 第二階段：每把武器都有自己的「專長」（special），一開始就有基本效果；
## 打寶箱怪抽到這把武器的「專屬卡」（SkillDB 的 sig_<武器>）會強化專長，第 3 級「覺醒」再多一個效果。
## 武器等級（碎片升級）達到 weapon_levels.sig_start_level 時，每場開場就自帶 1 級專屬卡。
## 解鎖關卡、等級、碎片在 data/balance.json；名稱與說明在 i18n/strings.csv。

const DAMAGE_TYPES := {
	"kinetic": {"color": Color(1.0, 0.85, 0.4)},
	"energy": {"color": Color(0.45, 0.85, 1.0)},
	"explosive": {"color": Color(1.0, 0.5, 0.3)},
}

const ORDER: Array[String] = ["cannon", "scatter", "beam", "missile", "arc", "cryo", "railgun", "mortar", "singularity", "orbital"]

## 專長的數值：base 是沒抽卡時，per_lv 是每 1 級專屬卡加多少。
const WEAPONS := {
	"cannon": {
		"pattern": "direct", "damage_type": "kinetic",
		"damage": 10.0, "interval": 0.18, "shots": 1, "spread_deg": 4.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1900.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.9, 0.5), "sfx": "shot_cannon",
		# 集火：連續打同一隻，每發傷害累加，對關主與寶箱怪特別有用
		"special": {"id": "focus", "per_hit": 0.05, "per_hit_lv": 0.025, "cap": 0.5, "cap_lv": 0.25, "awaken_vs_elite": 1.5},
	},
	"scatter": {
		"pattern": "spread", "damage_type": "kinetic",
		"damage": 6.5, "interval": 0.32, "shots": 4, "spread_deg": 7.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1700.0,
		"bullet_art": "bullet_scatter", "color": Color(1.0, 0.75, 0.35), "sfx": "shot_scatter",
		# 衝擊：每顆彈丸把被打中的那條怪物鏈往回推
		"special": {"id": "knockback", "px": 1.0, "px_lv": 0.8, "cap": 18.0, "cap_lv": 12.0, "shrapnel": 3, "shrapnel_ratio": 0.35},
	},
	"beam": {
		"pattern": "pierce", "damage_type": "energy",
		"damage": 16.0, "interval": 0.34, "shots": 1, "spread_deg": 0.0, "pierce": 2,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2300.0,
		"bullet_art": "bullet_beam", "color": Color(0.45, 0.9, 1.0), "sfx": "shot_beam",
		# 過載：每穿過一隻，後面的傷害越高；覺醒後無限貫穿
		"special": {"id": "overcharge", "per_pierce": 0.15, "per_pierce_lv": 0.1, "pierce_lv": 1},
	},
	"missile": {
		"pattern": "area", "damage_type": "explosive",
		"damage": 31.0, "interval": 0.62, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 120.0, "splash_ratio": 0.5, "bullet_speed": 1300.0,
		"bullet_art": "bullet_missile", "color": Color(1.0, 0.55, 0.35), "sfx": "shot_missile",
		# 誘爆：被飛彈打死的怪會再爆炸一次，可以連鎖
		"special": {"id": "detonate", "ratio": 0.4, "ratio_lv": 0.2, "radius": 110.0, "awaken_radius_x": 1.5, "max_depth": 3},
	},
	"arc": {
		"pattern": "chain", "damage_type": "energy",
		"damage": 14.0, "interval": 0.42, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.6, 0.85, 1.0), "sfx": "shot_arc",
		"range_x": 170.0, "jump_range": 190.0, "jumps": 3, "jump_decay": 0.85,
		# 感電：被電到的怪短時間內受到的所有傷害提高；覺醒後被電的那條鏈也會變慢
		"special": {"id": "shock", "bonus": 0.12, "bonus_lv": 0.06, "duration": 1.5, "jumps_lv": 1, "awaken_chill": 0.05},
	},
	"cryo": {
		"pattern": "frost", "damage_type": "kinetic",
		"damage": 15.0, "interval": 0.16, "shots": 1, "spread_deg": 3.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2000.0,
		"bullet_art": "bullet_cryo", "color": Color(0.7, 0.95, 1.0), "sfx": "shot_cryo",
		# 凍結：每發讓被打中的那條鏈變慢；覺醒後減速滿了會整條凍住
		"special": {"id": "chill", "per_hit": 0.02, "per_hit_lv": 0.01, "cap": 0.25, "cap_lv": 0.08, "freeze": 1.2, "freeze_cd": 6.0},
	},
	"railgun": {
		"pattern": "rail", "damage_type": "kinetic",
		"damage": 46.0, "interval": 1.05, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 3200.0,
		"bullet_art": "bullet_rail", "color": Color(0.85, 0.9, 1.0), "sfx": "shot_rail",
		# 破甲：無限貫穿、穿過岩石，而且無視裝甲；覺醒後每次多補一發
		"special": {"id": "breach", "armor_x": 1.3, "armor_x_lv": 0.2, "damage_lv": 0.2},
	},
	"mortar": {
		"pattern": "lob", "damage_type": "explosive",
		"damage": 22.0, "interval": 0.8, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 100.0, "splash_ratio": 0.6, "bullet_speed": 0.0,
		"bullet_art": "bullet_mortar", "color": Color(1.0, 0.45, 0.9), "sfx": "shot_mortar",
		# 灼燒地帶：砲彈拋過岩石落在怪物鏈最前面，留下一灘電漿持續燒經過的怪
		"special": {"id": "pool", "duration": 2.5, "duration_lv": 1.0, "tick": 0.09, "tick_lv": 0.025, "radius": 90.0},
	},
	"singularity": {
		"pattern": "gravity", "damage_type": "explosive",
		"damage": 27.0, "interval": 1.4, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 900.0,
		"bullet_art": "bullet_singularity", "color": Color(0.75, 0.45, 1.0), "sfx": "shot_singularity",
		# 重力井：打中後原地形成黑洞，持續傷害範圍內的怪，並把那幾條鏈往回拉
		"special": {"id": "gravity", "duration": 2.0, "duration_lv": 0.5, "radius": 130.0, "tick": 0.08, "tick_lv": 0.03, "pull": 35.0, "pull_lv": 15.0},
	},
	"orbital": {
		"pattern": "orbital", "damage_type": "energy",
		"damage": 10.0, "interval": 1.6, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 0.95, 0.6), "sfx": "shot_orbital",
		# 鎖定：從天上打下一道直立的雷射，跟著最危險的怪移動，整條直線上的怪都吃傷害、無視岩石
		"special": {"id": "lockon", "duration": 1.2, "width": 70.0, "width_lv": 20.0, "tick": 0.1, "track_speed": 260.0, "track_speed_lv": 120.0},
	},
}


static func info(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["cannon"])


## 稀有度（綠／藍／紫／紅／金）在 data/balance.json，伺服器也要用。
static func rarity(id: String) -> String:
	return Balance.weapon_rarity(id)


static func rarity_color(id: String) -> Color:
	return SkillDB.rarity_color(rarity(id))


static func special(id: String) -> Dictionary:
	return info(id).get("special", {})


## 顯示文字一律走翻譯表：weapon.<id>.name / .desc / .special、damage.<type>、pattern.<id>。
static func name_key(id: String) -> String:
	return "weapon.%s.name" % id


static func desc_key(id: String) -> String:
	return "weapon.%s.desc" % id


static func special_key(id: String) -> String:
	return "weapon.%s.special" % id


static func damage_type_color(type: String) -> Color:
	return DAMAGE_TYPES.get(type, {}).get("color", Color.WHITE)
