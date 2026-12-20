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

## 第七階段：5 類 × 5 稀有度 = 25 把，每把功能都不一樣（見 docs/PHASE_REVIEW_07.md 的武器表）。
## 類別：firearm 槍械（單體）、pierce 穿透散射、blast 爆破投擲、blade 冷兵器（刀光劍影）、element 元素。
const CATEGORIES: Array[String] = ["firearm", "pierce", "blast", "blade", "element"]
## 第九階段：REN 要每個稀有度 10 把 → 5 類 × 5 稀有度 × 2 = 50 把，功能都不重複（見 docs/PHASE_REVIEW_09.md）。
const ORDER: Array[String] = [
	"cannon", "scatter", "knives", "grenade", "venom", "twin", "dart", "axe", "firecracker", "thorn",
	"hunter", "beam", "swordwave", "missile", "cryo", "shotgun", "javelin", "whip", "rocket", "cloud",
	"sniper", "lance", "iaido", "cluster", "arc", "revolver", "laser", "scythe", "mine", "icewall",
	"gatling", "prism", "chakram", "mortar", "quake", "smartgun", "grid", "phantom", "bomber", "tornado",
	"railgun", "orbital", "swordrain", "singularity", "sunflare", "chrono", "holy", "zantetsu", "meteor", "glacier",
]

## 專長的數值：base 是沒抽卡時，per_lv 是每 1 級專屬卡加多少。
const WEAPONS := {
	"cannon": {
		"pattern": "direct", "damage_type": "kinetic",
		"damage": 17.5, "interval": 0.18, "shots": 1, "spread_deg": 4.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1900.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.9, 0.5), "sfx": "shot_cannon",
		# 集火：連續打同一隻，每發傷害累加，對關主與寶箱怪特別有用
		"special": {"id": "focus", "per_hit": 0.05, "per_hit_lv": 0.025, "cap": 0.5, "cap_lv": 0.25, "awaken_vs_elite": 1.5},
	},
	"scatter": {
		"pattern": "spread", "damage_type": "kinetic",
		"damage": 8.4, "interval": 0.32, "shots": 4, "spread_deg": 7.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1700.0,
		"bullet_art": "bullet_scatter", "color": Color(1.0, 0.75, 0.35), "sfx": "shot_scatter",
		# 衝擊：每顆彈丸把被打中的那條怪物鏈往回推
		"special": {"id": "knockback", "px": 1.0, "px_lv": 0.8, "cap": 18.0, "cap_lv": 12.0, "shrapnel": 3, "shrapnel_ratio": 0.35},
	},
	"beam": {
		"pattern": "pierce", "damage_type": "energy",
		"damage": 13.5, "interval": 0.34, "shots": 1, "spread_deg": 0.0, "pierce": 2,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2300.0,
		"bullet_art": "bullet_beam", "color": Color(0.45, 0.9, 1.0), "sfx": "shot_beam",
		# 過載：每穿過一隻，後面的傷害越高；覺醒後無限貫穿
		"special": {"id": "overcharge", "per_pierce": 0.15, "per_pierce_lv": 0.1, "pierce_lv": 1},
	},
	"missile": {
		"pattern": "area", "damage_type": "explosive",
		"damage": 39.0, "interval": 0.62, "shots": 1, "spread_deg": 0.0, "pierce": 0,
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
		"damage": 16.0, "interval": 0.16, "shots": 1, "spread_deg": 3.0, "pierce": 0,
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
	# --- 第七階段新增 ----------------------------------------------------------
	"hunter": {
		"category": "firearm", "pattern": "seek", "damage_type": "kinetic",
		"damage": 26.0, "interval": 0.22, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1700.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.85, 0.35), "sfx": "shot_cannon",
		# 尋寶：子彈自動追向畫面上的寶箱怪，對寶箱怪傷害加倍；覺醒後沒有寶箱怪時改追關主與菁英
		"special": {"id": "treasure", "chest_x": 2.0, "chest_x_lv": 0.6},
	},
	"sniper": {
		"category": "firearm", "pattern": "snipe", "damage_type": "kinetic",
		"damage": 190.0, "interval": 1.25, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 4200.0,
		"bullet_art": "bullet_rail", "color": Color(1.0, 0.95, 0.8), "sfx": "shot_rail",
		# 爆頭：鎖定最前面 10 隻裡血最多的怪，暴擊率額外提高；覺醒後擊殺時立刻再裝填
		"special": {"id": "headshot", "crit": 0.25, "crit_lv": 0.12},
	},
	"gatling": {
		"category": "firearm", "pattern": "direct", "damage_type": "kinetic",
		"damage": 6.2, "interval": 0.07, "shots": 1, "spread_deg": 6.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2100.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.8, 0.45), "sfx": "shot_cannon",
		# 轉速：站著不動時射速越轉越快（最多 x倍），一移動就慢下來；覺醒後滿轉速時子彈貫穿 1 隻
		"special": {"id": "spinup", "max_x": 1.8, "max_x_lv": 0.3, "spin_time": 2.5},
	},
	"lance": {
		"category": "pierce", "pattern": "pierce", "damage_type": "energy",
		"damage": 23.0, "interval": 0.75, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1500.0,
		"bullet_art": "bullet_beam", "color": Color(0.6, 1.0, 0.85), "sfx": "shot_beam",
		# 助跑：無限貫穿，飛得越遠傷害越高（每 100 像素 +x%）；覺醒後光矛變寬
		"special": {"id": "momentum", "per_100": 0.08, "per_100_lv": 0.04},
	},
	"prism": {
		"category": "pierce", "pattern": "split", "damage_type": "energy",
		"damage": 30.0, "interval": 0.55, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1900.0,
		"bullet_art": "bullet_beam", "color": Color(0.9, 0.7, 1.0), "sfx": "shot_beam",
		# 折射：打中第一隻後分成幾道光往上斜射，每道貫穿 1 隻；覺醒後多分 2 道
		"special": {"id": "refract", "beams": 3, "beams_lv": 1, "ratio": 0.55},
	},
	"grenade": {
		"category": "blast", "pattern": "lob", "damage_type": "explosive",
		"damage": 20.5, "interval": 0.6, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 80.0, "splash_ratio": 0.6, "bullet_speed": 0.0,
		"bullet_art": "bullet_grenade", "color": Color(0.6, 0.9, 0.4), "sfx": "shot_mortar",
		# 彈跳：拋過岩石落在最前面的怪，爆炸後往後彈一次再炸（每級多彈 1 次）
		"special": {"id": "bounce", "bounces": 1, "bounces_lv": 1, "ratio": 0.65},
	},
	"cluster": {
		"category": "blast", "pattern": "lob", "damage_type": "explosive",
		"damage": 26.0, "interval": 1.1, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 90.0, "splash_ratio": 0.5, "bullet_speed": 0.0,
		"bullet_art": "bullet_grenade", "color": Color(1.0, 0.65, 0.25), "sfx": "shot_mortar",
		# 子母彈：落地後灑出一圈小炸彈，各自再炸一次；覺醒後小炸彈也會灑一次
		"special": {"id": "bomblets", "count": 5, "count_lv": 2, "ratio": 0.45, "spread": 150.0},
	},
	"knives": {
		"category": "blade", "pattern": "spread", "damage_type": "kinetic",
		"damage": 11.0, "interval": 0.3, "shots": 3, "spread_deg": 11.0, "pierce": 1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1800.0,
		"bullet_art": "bullet_knife", "color": Color(0.85, 0.95, 1.0), "sfx": "shot_scatter",
		# 流血：被飛刀劃到的怪會持續流血 2 秒；覺醒後流血傷害加倍
		"special": {"id": "bleed", "ratio": 0.5, "ratio_lv": 0.2, "duration": 2.0},
	},
	"swordwave": {
		"category": "blade", "pattern": "wave", "damage_type": "kinetic",
		"damage": 18.0, "interval": 0.85, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1050.0,
		"bullet_art": "fx_slash", "color": Color(0.7, 0.95, 1.0), "sfx": "shot_blade",
		# 劍氣：指揮官揮劍，一道月牙刀光往上飛，穿過岩石、砍中一路上所有怪；覺醒後一次揮出兩道
		"special": {"id": "crescent", "width": 150.0, "width_lv": 40.0},
	},
	"iaido": {
		"category": "blade", "pattern": "instant", "damage_type": "kinetic",
		"damage": 55.0, "interval": 1.1, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 1.0, 1.0), "sfx": "shot_blade",
		# 拔刀：不用飛行，瞬間斬中最前面的幾隻怪（無視岩石）；覺醒後血量低於 15% 的一般怪直接斬殺
		"special": {"id": "quickdraw", "targets": 3, "targets_lv": 1, "execute": 0.15},
	},
	"chakram": {
		"category": "blade", "pattern": "boomerang", "damage_type": "kinetic",
		"damage": 29.0, "interval": 0.9, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1300.0,
		"bullet_art": "bullet_chakram", "color": Color(1.0, 0.85, 0.5), "sfx": "shot_blade",
		# 迴旋：飛輪飛出去再飛回來，去回各砍一次；覺醒後一次丟兩個
		"special": {"id": "return", "range": 1100.0, "range_lv": 120.0, "back_x": 1.0, "back_x_lv": 0.2},
	},
	"swordrain": {
		"category": "blade", "pattern": "rain", "damage_type": "kinetic",
		"damage": 40.0, "interval": 1.3, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 60.0, "splash_ratio": 0.5, "bullet_speed": 0.0,
		"bullet_art": "fx_sword", "color": Color(0.85, 0.95, 1.0), "sfx": "shot_blade",
		# 劍雨：天上落下一陣劍，偏向前半段的怪，每把劍落地小範圍傷害；每級多落 2 把
		"special": {"id": "rain", "swords": 6, "swords_lv": 2},
	},
	"venom": {
		"category": "element", "pattern": "direct", "damage_type": "energy",
		"damage": 7.5, "interval": 0.2, "shots": 1, "spread_deg": 3.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1600.0,
		"bullet_art": "bullet_venom", "color": Color(0.55, 1.0, 0.35), "sfx": "shot_cryo",
		# 中毒：每發疊一層毒（最多 5 層，每層持續傷害），怪死掉時毒會傳給旁邊的怪；覺醒後傳得更多
		"special": {"id": "poison", "per_stack": 0.22, "per_stack_lv": 0.08, "max_stacks": 5, "duration": 3.0, "spread": 2},
	},
	"quake": {
		"category": "element", "pattern": "quake", "damage_type": "explosive",
		"damage": 22.0, "interval": 1.8, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.85, 0.65, 0.4), "sfx": "explode",
		# 震波：重錘敲地，畫面上所有怪都受傷並被往回推；覺醒後震暈（短暫停住）
		"special": {"id": "shockwave", "knock": 10.0, "knock_lv": 8.0, "stun": 0.5},
	},
	"sunflare": {
		"category": "element", "pattern": "flare", "damage_type": "energy",
		"damage": 70.0, "interval": 3.2, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 260.0, "splash_ratio": 1.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 0.8, 0.3), "sfx": "shot_orbital",
		# 日冕：在最前面的怪身上引爆小太陽，大範圍重傷並留下灼燒；覺醒後同時在第二危險處再爆一顆
		"special": {"id": "corona", "burn": 0.25, "burn_lv": 0.12, "burn_time": 3.0},
	},
	# --- 第九階段新增（每個稀有度多 5 把）------------------------------------------
	# 綠
	"twin": {
		"category": "firearm", "pattern": "direct", "damage_type": "kinetic",
		"damage": 10.5, "interval": 0.2, "shots": 2, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2000.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.85, 0.45), "sfx": "shot_cannon",
		# 雙槍：兩把槍同時射兩條平行彈道；每級暴擊率提高；覺醒後中間再多一發
		"special": {"id": "twin", "gap": 46.0, "crit": 0.04, "crit_lv": 0.06},
	},
	"dart": {
		"category": "pierce", "pattern": "ricochet", "damage_type": "kinetic",
		"damage": 24.0, "interval": 0.26, "shots": 1, "spread_deg": 0.0, "pierce": 1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1600.0,
		"bullet_art": "bullet_dart", "color": Color(0.8, 1.0, 0.7), "sfx": "shot_scatter",
		# 反彈：飛鏢斜斜射出，碰到畫面左右邊會反彈回來繼續打；覺醒後每反彈一次傷害 +30%
		"special": {"id": "ricochet", "angle": 20.0, "bounces": 3, "bounces_lv": 1, "awaken_x": 0.3},
	},
	"axe": {
		"category": "blade", "pattern": "direct", "damage_type": "kinetic",
		"damage": 26.5, "interval": 0.42, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 125.0, "splash_ratio": 0.45, "bullet_speed": 1300.0,
		"bullet_art": "bullet_axe", "color": Color(0.9, 0.85, 0.75), "sfx": "shot_blade",
		# 劈砍：飛斧砍中一隻時，前後相鄰的怪也一起受傷；覺醒後被劈到的怪會流血
		"special": {"id": "cleave", "ratio_lv": 0.15},
	},
	"firecracker": {
		"category": "blast", "pattern": "lob", "damage_type": "explosive",
		"damage": 15.0, "interval": 0.75, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 75.0, "splash_ratio": 0.6, "bullet_speed": 0.0,
		"bullet_art": "bullet_firecracker", "color": Color(1.0, 0.35, 0.3), "sfx": "shot_mortar",
		# 連環炮：落在最前面的怪，接著沿著怪物鏈往後一隻一隻劈哩啪啦炸下去；覺醒後每一響都把鏈往回推
		"special": {"id": "string", "pops": 4, "pops_lv": 2, "ratio": 0.5, "knock": 3.0},
	},
	"thorn": {
		"category": "element", "pattern": "direct", "damage_type": "kinetic",
		"damage": 9.0, "interval": 0.26, "shots": 1, "spread_deg": 3.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1500.0,
		"bullet_art": "bullet_seed", "color": Color(0.45, 0.85, 0.35), "sfx": "shot_cryo",
		# 荊棘：種子落地長出荊棘叢，經過的怪持續受傷並變慢（最多同時 4 叢）；覺醒後減速上限更高
		"special": {"id": "thorns", "radius": 85.0, "duration": 2.5, "duration_lv": 0.8, "tick": 0.22, "chill": 0.05, "cap": 0.2, "awaken_cap": 0.35, "max": 4},
	},
	# 藍
	"shotgun": {
		"category": "firearm", "pattern": "spread", "damage_type": "kinetic",
		"damage": 11.0, "interval": 0.55, "shots": 6, "spread_deg": 8.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1900.0,
		"bullet_art": "bullet_scatter", "color": Color(1.0, 0.7, 0.4), "sfx": "shot_scatter",
		# 近距離：怪越靠近防線，彈丸傷害越高（最多 +x）；覺醒後彈丸貫穿 1 隻
		"special": {"id": "pointblank", "near": 0.9, "near_lv": 0.35},
	},
	"javelin": {
		"category": "pierce", "pattern": "pierce", "damage_type": "kinetic",
		"damage": 30.0, "interval": 0.7, "shots": 1, "spread_deg": 0.0, "pierce": 2,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1700.0,
		"bullet_art": "bullet_javelin", "color": Color(0.95, 0.85, 0.6), "sfx": "shot_beam",
		# 釘住：標槍打中的那條怪物鏈停住一下（同一條鏈有冷卻）；覺醒後無限貫穿
		"special": {"id": "pin", "stun": 0.25, "stun_lv": 0.1, "cd": 1.2},
	},
	"whip": {
		"category": "blade", "pattern": "instant", "damage_type": "kinetic",
		"damage": 28.0, "interval": 0.55, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 0.75, 0.45), "sfx": "shot_blade",
		# 橫掃：長鞭一甩，掃到指揮官前方一大片範圍內所有的怪（範圍內沒有怪時抽最前面那隻）；覺醒後掃到的鏈往回彈
		"special": {"id": "lash", "radius": 430.0, "radius_lv": 60.0, "knock": 6.0},
	},
	"rocket": {
		"category": "blast", "pattern": "area", "damage_type": "explosive",
		"damage": 40.0, "interval": 0.78, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 130.0, "splash_ratio": 0.55, "bullet_speed": 1200.0,
		"bullet_art": "bullet_missile", "color": Color(1.0, 0.5, 0.3), "sfx": "shot_missile",
		# 衝擊：火箭爆炸把被打中的那條鏈往後推；覺醒後落點留下一片火
		"special": {"id": "impact", "knock": 8.0, "knock_lv": 5.0, "fire": 0.12, "fire_time": 2.0},
	},
	"cloud": {
		"category": "element", "pattern": "cloud", "damage_type": "energy",
		"damage": 24.0, "interval": 2.6, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.75, 0.85, 1.0), "sfx": "zap",
		# 雷雲：召喚一朵雷雲跟著最前面的怪，每 0.3 秒往下打雷；覺醒後每道雷再跳到旁邊 1 隻
		"special": {"id": "storm", "duration": 3.0, "duration_lv": 0.6, "every": 0.3},
	},
	# 紅
	"revolver": {
		"category": "firearm", "pattern": "direct", "damage_type": "kinetic",
		"damage": 30.0, "interval": 0.12, "shots": 1, "spread_deg": 1.5, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2400.0,
		"bullet_art": "bullet", "color": Color(1.0, 0.9, 0.6), "sfx": "shot_cannon",
		# 轉輪：連開 6 槍再裝填，第 6 槍是重擊（傷害 x 倍、貫穿）；覺醒後裝填快一半
		"special": {"id": "cylinder", "rounds": 6, "reload": 1.0, "last_x": 3.0, "last_x_lv": 0.6},
	},
	"laser": {
		"category": "pierce", "pattern": "laser", "damage_type": "energy",
		"damage": 9.0, "interval": 0.1, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 0.35, 0.45), "sfx": "",
		# 切割：從指揮官往上的一道持續光線，光線上所有的怪都受傷（會被岩石擋）；指揮官移動，光線就跟著掃；覺醒後光線變粗
		"special": {"id": "cutter", "width": 46.0, "width_lv": 14.0, "awaken_x": 1.6},
	},
	"scythe": {
		"category": "blade", "pattern": "scythe", "damage_type": "kinetic",
		"damage": 14.0, "interval": 1.6, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "bullet_scythe", "color": Color(0.75, 0.6, 1.0), "sfx": "shot_blade",
		# 迴旋斬：鐮刀飛到最前面的怪身上原地旋轉，一直砍附近的怪；覺醒後同時丟兩把
		"special": {"id": "spin_zone", "radius": 115.0, "duration": 1.6, "duration_lv": 0.3, "tick": 0.15},
	},
	"mine": {
		"category": "blast", "pattern": "mine", "damage_type": "explosive",
		"damage": 170.0, "interval": 0.9, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 125.0, "splash_ratio": 0.7, "bullet_speed": 0.0,
		"bullet_art": "bullet_mine", "color": Color(1.0, 0.6, 0.2), "sfx": "shot_mortar",
		# 地雷：在怪物鏈前面的路上埋地雷，怪一踩到就爆（同時最多 3 顆）；覺醒後爆炸會讓那條鏈停住一下
		"special": {"id": "minefield", "max": 4, "max_lv": 1, "ahead": 170.0, "trigger": 90.0, "freeze": 0.4},
	},
	"icewall": {
		"category": "element", "pattern": "icewall", "damage_type": "energy",
		"damage": 24.0, "interval": 2.6, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 160.0, "splash_ratio": 1.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.65, 0.9, 1.0), "sfx": "shot_cryo",
		# 冰牆：在最危險那條鏈的鏈頭前立一道冰牆擋住它，冰牆附近的怪一直被凍傷、受到的傷害提高；覺醒後每條鏈都擋
		"special": {"id": "wall", "hold": 1.1, "hold_lv": 0.3, "vuln": 0.2, "tick": 0.35},
	},
	# 紫
	"smartgun": {
		"category": "firearm", "pattern": "seek", "damage_type": "kinetic",
		"damage": 28.0, "interval": 0.16, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1800.0,
		"bullet_art": "bullet_drone", "color": Color(0.5, 1.0, 0.85), "sfx": "shot_cannon",
		# 補刀：子彈自動追向前段血最少的怪；打死怪立刻再開一槍；覺醒後補刀那槍傷害加倍
		"special": {"id": "finisher", "front": 15},
	},
	"grid": {
		"category": "pierce", "pattern": "grid", "damage_type": "energy",
		"damage": 32.0, "interval": 0.6, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2000.0,
		"bullet_art": "bullet_beam", "color": Color(0.4, 1.0, 0.6), "sfx": "shot_beam",
		# 十字光：打中第一隻後往左右兩邊各射出一道橫向光線，橫掃那一排；覺醒後也往上射一道
		"special": {"id": "crossfire", "ratio": 0.5, "ratio_lv": 0.15},
	},
	"phantom": {
		"category": "blade", "pattern": "spread", "damage_type": "kinetic",
		"damage": 13.0, "interval": 0.3, "shots": 1, "spread_deg": 0.0, "pierce": 1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1800.0,
		"bullet_art": "bullet_knife", "color": Color(0.7, 0.6, 1.0), "sfx": "shot_scatter",
		# 影分身：指揮官左右各站一個影子，跟著一起丟苦無；覺醒後變成 4 個影子
		"special": {"id": "clones", "count": 2, "ratio": 0.6, "ratio_lv": 0.15, "offset": 250.0},
	},
	"bomber": {
		"category": "blast", "pattern": "bomber", "damage_type": "explosive",
		"damage": 34.0, "interval": 2.0, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 95.0, "splash_ratio": 1.0, "bullet_speed": 0.0,
		"bullet_art": "bullet_grenade", "color": Color(1.0, 0.6, 0.3), "sfx": "shot_missile",
		# 地毯轟炸：小飛機從畫面一側飛過最前面那一排，沿路丟下一整排炸彈；每級多 2 顆
		"special": {"id": "carpet", "bombs": 7, "bombs_lv": 2},
	},
	"tornado": {
		"category": "element", "pattern": "tornado", "damage_type": "kinetic",
		"damage": 40.0, "interval": 2.2, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.8, 0.95, 0.9), "sfx": "gravity",
		# 龍捲風：從鏈頭沿著怪物鏈往後捲過去，經過的每一隻都受傷、整條鏈往回推一點；覺醒後每條鏈各一個
		"special": {"id": "twister", "distance": 1400.0, "distance_lv": 350.0, "speed": 1100.0, "knock": 0.8},
	},
	# 金
	"chrono": {
		"category": "firearm", "pattern": "direct", "damage_type": "energy",
		"damage": 26.0, "interval": 0.17, "shots": 1, "spread_deg": 2.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 2100.0,
		"bullet_art": "bullet_beam", "color": Color(0.85, 0.75, 1.0), "sfx": "shot_beam",
		# 倒轉：每發都讓所有怪物鏈往回倒退一點；累積命中 60 發時時間停止，所有鏈停住；覺醒後停得更久
		"special": {"id": "rewind", "pull": 0.7, "pull_lv": 0.35, "stop_hits": 60, "stop": 1.5, "awaken_stop": 2.5},
	},
	"holy": {
		"category": "pierce", "pattern": "pierce", "damage_type": "energy",
		"damage": 34.0, "interval": 0.7, "shots": 1, "spread_deg": 0.0, "pierce": -1,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 1700.0,
		"bullet_art": "bullet_beam", "color": Color(1.0, 0.95, 0.6), "sfx": "shot_orbital",
		# 聖光：無限貫穿，被照到的怪 4 秒內受到所有傷害提高；覺醒後光變寬一倍
		"special": {"id": "mark", "bonus": 0.25, "bonus_lv": 0.1, "duration": 4.0},
	},
	"zantetsu": {
		"category": "blade", "pattern": "instant", "damage_type": "kinetic",
		"damage": 58.0, "interval": 1.0, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(1.0, 0.9, 0.9), "sfx": "shot_blade",
		# 斬鐵：一刀斬向前段血最多的怪，額外削掉牠目前血量的一定比例（對關主打折）；覺醒後一次斬兩隻
		"special": {"id": "sever", "pct": 0.18, "pct_lv": 0.05, "boss_x": 0.35, "front": 8},
	},
	"meteor": {
		"category": "blast", "pattern": "meteor", "damage_type": "explosive",
		"damage": 95.0, "interval": 2.4, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 175.0, "splash_ratio": 0.8, "bullet_speed": 0.0,
		"bullet_art": "bullet_meteor", "color": Color(1.0, 0.55, 0.25), "sfx": "explode",
		# 隕石：砸向怪最密集的地方，大範圍爆炸並留下一個減速的坑；覺醒後再落 3 顆小隕石
		"special": {"id": "meteor", "crater": 2.5, "crater_lv": 0.6, "chill": 0.06},
	},
	"glacier": {
		"category": "element", "pattern": "glacier", "damage_type": "energy",
		"damage": 900.0, "interval": 3.2, "shots": 1, "spread_deg": 0.0, "pierce": 0,
		"splash_radius": 0.0, "splash_ratio": 0.0, "bullet_speed": 0.0,
		"bullet_art": "", "color": Color(0.7, 0.95, 1.0), "sfx": "shot_cryo",
		# 冰河期：整個畫面結冰，所有怪物鏈停住、所有怪受傷，結冰期間受到的傷害提高；每級凍更久（凍太久後面的怪進不了畫面，所以凍結時間短）
		"special": {"id": "glacier", "freeze": 0.8, "freeze_lv": 0.1, "vuln": 0.3},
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
