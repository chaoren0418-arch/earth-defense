class_name SkillDB
extends RefCounted
## 卡牌（局內增益）。只會從寶箱怪掉落：打倒寶箱怪時三選一。每場戰鬥重新開始，卡牌不帶出戰鬥。
##
## 第二階段：每張卡抽出來時會帶一個稀有度（綠 < 藍 < 紫 < 紅 < 金），稀有度越高，加成的百分比越大。
## 同一張卡可以重複抽，數值累加；一場最多持有 GameConfig.MAX_SKILLS 種。
##
## 分類（共 15 種一般卡 + 每把武器 1 張專屬卡）：
##   強化類 stat     ：攻擊力、射速、暴擊率、暴擊傷害、範圍、對菁英傷害（百分比累加）
##   彈道類 ballistic：多發、貫穿（數量）、彈速
##   召喚類 summon   ：迴旋刃、衛星僚機（等級 + 稀有度加成）
##   範圍類 area     ：連鎖閃電、爆裂彈頭（等級 + 稀有度加成）
##   控制類 control  ：冰凍力場（怪物鏈緩速）、時間扭曲（關卡機制的加速打折）
##   專屬類 signature：sig_<武器>，只在帶那把武器時出現，強化武器專長；第 3 級覺醒（見 WeaponDB）
## 名稱與說明在 i18n/strings.csv（skill.<id>.name / .desc，{value} 換成這張卡的數值）。

## 由低到高：綠（高級）＜藍（稀有）＜紅（英雄）＜紫（史詩）＜金（傳說），REN 2026-12-19 決定紫高於紅。
const RARITIES: Array[String] = ["green", "blue", "red", "purple", "gold"]
const RARITY_COLORS := {
	"green": Color(0.35, 0.85, 0.4),
	"blue": Color(0.3, 0.6, 1.0),
	"purple": Color(0.72, 0.42, 1.0),
	"red": Color(1.0, 0.32, 0.3),
	"gold": Color(1.0, 0.8, 0.2),
}
## 抽到各稀有度的基本權重（綠最多、金最少）；關卡越後面越容易出高稀有度。
const RARITY_WEIGHTS: Array[float] = [50.0, 28.0, 14.0, 6.0, 2.0]
const RARITY_SHIFT_PER_50: Array[float] = [-6.0, 2.0, 2.0, 1.5, 0.5]

const CATEGORIES := {
	"stat": {"color": Color(0.9, 0.3, 0.3)},
	"ballistic": {"color": Color(0.35, 0.8, 0.35)},
	"summon": {"color": Color(0.3, 0.8, 0.95)},
	"area": {"color": Color(0.95, 0.6, 0.2)},
	"control": {"color": Color(0.6, 0.4, 0.9)},
	"signature": {"color": Color(1.0, 0.78, 0.2)},
}

## values：五種稀有度各給多少（百分比卡是 %，數量卡是個數，等級卡是額外傷害 %）。
## max_picks：最多抽幾次；kind：percent（顯示成 +X%）、count（+X）、level（等級 +1，稀有度給額外傷害）。
const SKILLS := {
	"power": {"category": "stat", "kind": "percent", "values": [10, 15, 22, 32, 45], "max_picks": 6},
	"rapid": {"category": "stat", "kind": "percent", "values": [8, 12, 18, 26, 36], "max_picks": 6},
	"crit": {"category": "stat", "kind": "percent", "values": [5, 8, 12, 17, 24], "max_picks": 5},
	"critdmg": {"category": "stat", "kind": "percent", "values": [20, 30, 45, 65, 90], "max_picks": 5},
	"area": {"category": "stat", "kind": "percent", "values": [10, 15, 22, 32, 45], "max_picks": 5},
	"elite": {"category": "stat", "kind": "percent", "values": [15, 22, 32, 45, 65], "max_picks": 5},
	"spread": {"category": "ballistic", "kind": "count", "values": [1, 1, 1, 2, 2], "max_picks": 4},
	"pierce": {"category": "ballistic", "kind": "count", "values": [1, 1, 1, 2, 2], "max_picks": 3},
	"velocity": {"category": "ballistic", "kind": "percent", "values": [15, 22, 32, 45, 60], "max_picks": 4},
	"blade": {"category": "summon", "kind": "level", "values": [0, 10, 20, 35, 55], "max_picks": 5, "damage_type": "kinetic"},
	"drone": {"category": "summon", "kind": "level", "values": [0, 10, 20, 35, 55], "max_picks": 5, "damage_type": "energy"},
	"lightning": {"category": "area", "kind": "level", "values": [0, 10, 20, 35, 55], "max_picks": 5, "damage_type": "energy"},
	"burst": {"category": "area", "kind": "level", "values": [0, 10, 20, 35, 55], "max_picks": 4, "damage_type": "explosive"},
	"frost": {"category": "control", "kind": "percent", "values": [4, 6, 8, 11, 15], "max_picks": 4},
	"warp": {"category": "control", "kind": "percent", "values": [10, 15, 22, 30, 40], "max_picks": 3},
	# 第九階段：強化手上武器的卡
	"width": {"category": "ballistic", "kind": "percent", "values": [15, 22, 32, 45, 60], "max_picks": 4},
	"range": {"category": "ballistic", "kind": "percent", "values": [15, 22, 32, 45, 60], "max_picks": 4},
}

## 第九階段（REN：寶箱的卡要對應手上的武器）：寶箱只出「強化你這把武器」的卡。
## 召喚僚機、迴旋刃、連鎖閃電、爆裂彈頭、冰凍力場、時間扭曲這類和武器無關的卡不再出現（舊存檔的數值照算）。
const RETIRED: Array[String] = ["blade", "drone", "lightning", "burst", "frost", "warp"]
## 不是用「射子彈」攻擊的武器專長（散射、貫穿、彈速、彈道變寬這些子彈卡對它們沒有意義）。
const NON_BULLET := ["shock", "pool", "lockon", "headshot", "bounce", "bomblets", "crescent", "quickdraw", "return", "rain",
	"shockwave", "corona", "string", "storm", "cutter", "spin_zone", "minefield", "wall", "carpet", "twister", "sever",
	"meteor", "glacier", "lash"]
## 範圍卡（擴散場）有效的專長：有爆炸、區域、跳躍範圍。
const AREA := ["shock", "pool", "gravity", "rain", "corona", "spin_zone", "minefield", "wall", "carpet", "meteor", "lash",
	"thorns", "bomblets", "bounce", "string", "detonate", "lockon", "crescent", "shockwave", "impact", "cutter", "storm"]
## 射程卡對子彈武器是「打越遠傷害越高」；對這些專長是觸及範圍、跳躍距離、飛行距離、目標數。
const RANGE := ["shock", "return", "quickdraw", "lash", "sever", "minefield", "twister"]
## 彈速卡也對拋射、飛行物有效。
const VELOCITY_EXTRA := ["bounce", "bomblets", "pool", "string", "twister", "meteor", "return", "crescent", "headshot"]
## 彈道變寬卡也對刀光、光束、迴旋區域有效。
const WIDTH_EXTRA := ["crescent", "lockon", "cutter", "spin_zone"]


## 這張卡對這把武器有沒有用（寶箱只出有用的卡）。
static func applies(id: String, weapon_id: String) -> bool:
	if is_signature(id):
		return weapon_of(id) == weapon_id
	if RETIRED.has(id):
		return false
	if weapon_id == "":
		return true
	var w := WeaponDB.info(weapon_id)
	var sid := String(w.get("special", {}).get("id", ""))
	var bullets := not NON_BULLET.has(sid)
	match id:
		"spread":
			return bullets
		"pierce":
			return bullets and int(w["pierce"]) >= 0
		"velocity":
			return (bullets and float(w["bullet_speed"]) > 0.0) or VELOCITY_EXTRA.has(sid)
		"width":
			return bullets or WIDTH_EXTRA.has(sid)
		"area":
			return float(w["splash_radius"]) > 0.0 or AREA.has(sid)
		"range":
			return bullets or RANGE.has(sid)
	return true

## 專屬卡出現的權重（一般卡是 1）。
const SIGNATURE_WEIGHT := 2.5
const SIGNATURE_MAX := 3


static func info(id: String) -> Dictionary:
	if is_signature(id):
		return {"category": "signature", "kind": "signature", "icon": "icon_" + id, "max_picks": SIGNATURE_MAX}
	var d: Dictionary = SKILLS.get(id, {}).duplicate()
	d["icon"] = "icon_" + id
	return d


static func is_signature(id: String) -> bool:
	return id.begins_with("sig_")


static func signature_for(weapon_id: String) -> String:
	return "sig_" + weapon_id


static func weapon_of(sig_id: String) -> String:
	return sig_id.substr(4)


static func max_level(id: String) -> int:
	return int(info(id).get("max_picks", 1))


## 某張卡在某稀有度的數值。專屬卡沒有數值（固定 +1 級）。
static func value_of(id: String, rarity: String) -> float:
	var values: Array = SKILLS.get(id, {}).get("values", [])
	var i := RARITIES.find(rarity)
	if values.is_empty() or i < 0:
		return 0.0
	return float(values[i])


static func rarity_color(rarity: String) -> Color:
	return RARITY_COLORS.get(rarity, Color.WHITE)


## 顯示文字一律走翻譯表：skill.<id>.name / .desc、skillcat.<分類>、rarity.<稀有度>。
static func name_key(id: String) -> String:
	return "skill.%s.name" % id


static func desc_key(id: String) -> String:
	return "skill.%s.desc" % id


static func category_key(id: String) -> String:
	return "skillcat.%s" % String(info(id).get("category", ""))


static func color(id: String) -> Color:
	var cat := String(info(id).get("category", ""))
	return CATEGORIES.get(cat, {}).get("color", Color.GRAY)


## 依關卡決定這張卡的稀有度。boss_floor 為 true 時最低是藍色（關主關的寶箱）。
static func roll_rarity(stage: int, boss_floor := false) -> String:
	var weights: Array[float] = []
	var shift := float(stage) / 50.0
	for i in RARITIES.size():
		weights.append(maxf(1.0, RARITY_WEIGHTS[i] + RARITY_SHIFT_PER_50[i] * shift))
	if boss_floor:
		weights[1] += weights[0]
		weights[0] = 0.0
	var total := 0.0
	for w in weights:
		total += w
	var roll := randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll <= 0.0:
			return RARITIES[i]
	return RARITIES[RARITIES.size() - 1]


## 隨機挑出最多 count 張可選的卡，每張帶稀有度：[{"id":…, "rarity":…}]。
## 已滿級的不出；持有種類已滿時只出已持有的。weapon_id 有給時，那把武器的專屬卡也會加入候選（權重較高、稀有度＝武器稀有度）。
static func offer(levels: Dictionary, count: int, weapon_id := "", stage := 1, boss_floor := false) -> Array:
	var ids: Array[String] = []
	var weights: Array[float] = []
	var held := 0
	for id in levels:
		if int(levels[id]) > 0:
			held += 1
	var pool: Array[String] = []
	for id: String in SKILLS:
		if applies(id, weapon_id):
			pool.append(id)
	if weapon_id != "":
		pool.append(signature_for(weapon_id))
	for id in pool:
		var lv := int(levels.get(id, 0))
		if lv >= max_level(id):
			continue
		if lv == 0 and held >= GameConfig.MAX_SKILLS:
			continue
		ids.append(id)
		weights.append(SIGNATURE_WEIGHT if is_signature(id) else 1.0)
	var out: Array = []
	while out.size() < count and not ids.is_empty():
		var total := 0.0
		for w in weights:
			total += w
		var roll := randf() * total
		var pick := ids.size() - 1
		for i in ids.size():
			roll -= weights[i]
			if roll <= 0.0:
				pick = i
				break
		var id := ids[pick]
		var rarity := roll_rarity(stage, boss_floor)
		if is_signature(id):
			rarity = Balance.weapon_rarity(weapon_of(id))
		out.append({"id": id, "rarity": rarity})
		ids.remove_at(pick)
		weights.remove_at(pick)
	return out
