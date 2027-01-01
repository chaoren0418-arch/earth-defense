class_name Player
extends Node2D
## 玩家砲台：固定在畫面下方，只能左右移動，自動朝正前方（上方）開火。
## 手機：單指在畫面任何位置左右拖曳。電腦測試：滑鼠拖曳，或方向鍵、A/D 鍵。
##
## 攻擊由三部分組成：
##   主武器（大廳選的，WeaponDB）× 砲台等級倍率 × 武器等級倍率
##   武器專長（每把武器不同，專屬卡強化、第 3 級覺醒）
##   局內卡牌（SkillDB，打寶箱怪抽到的，帶稀有度、百分比累加）

const BULLET_SCENE := preload("res://scenes/player_bullet.tscn")
const BLADE_SCENE := preload("res://scenes/blade.tscn")

## 技能傷害的基準：10 × 火力倍率。
const SKILL_BASE_DAMAGE := 10.0

@export var keyboard_speed := 1500.0

var projectile_parent: Node
var effects_parent: Node
var chain: Chain
## 測試用：關掉就不開火。
var firing_enabled := true

var weapon_id := "cannon"
var weapon: Dictionary = {}
var special: Dictionary = {}
var turret_level := 1
var weapon_level := 1
var stage := 1
## 卡牌：levels = 每張卡抽了幾次；values = 累加的數值（百分比卡是 %）。
var skill_levels: Dictionary = {}
var skill_values: Dictionary = {}

# 以下由 _recompute() 依武器、等級、卡牌算出。
var damage_mult := 1.0
var main_damage := 10.0
var fire_interval := 0.2
var shots := 1
## 0.12.3：卡牌加的穿透數（打穿原本穿透數以外的怪，傷害打折）。
var card_pierce := 0
var pierce := 0
var crit_chance := 0.0
var crit_mult := 2.0
var area_x := 1.0
var elite_x := 1.0
var velocity_x := 1.0
## 第九階段卡牌：彈道變寬（子彈、光束、刀光變寬）、射程（電弧、飛輪、居合、長鞭等觸及範圍）。
var width_x := 1.0
var range_x := 1.0
var burst_ratio := 0.0
var skill_base := 10.0
## 專屬卡等級，0～3（武器等級夠高時，Battle 開場就給 1 級）。
var sig := 0

var _target_x := 540.0
var _timers := {"main": 0.0, "blade": 0.5, "drone": 0.3, "lightning": 1.0, "rail2": -1.0}
var _focus_id := 0
var _focus_stacks := 0
var _freeze_ready := {}
var _muzzle := 0.0
## 旋轉機槍：站著不動的累積秒數（移動就快速歸零）。
var _still := 0.0
## 冷兵器揮動動畫的剩餘時間。
var _swing := 0.0
var _last_x := 0.0
# 第九階段武器的狀態
var _cyl := 0
var _rewind_hits := 0
var _pin_ready := {}
var _dart_side := 1.0
var _zones: Array = []
var _laser_vis := 0.0
var _laser_top := 0.0
var _finisher_bonus := false
## 第十階段（REN）：近戰武器（刀劍、長兵）只打得到防線前方 reach 以內的怪，但傷害高、多穿透。
var melee := false
var reach := 0.0
## 角色養成（指揮官等級、裝備、造型）給的加成，Battle 開場由 Meta.battle_bonus() 設定。
## attack_x 攻擊倍率、crit 暴擊率加成、rate_x 射速倍率、elite_x 對菁英倍率、chest_x 對寶箱怪倍率。
## 指揮官造型（畫在砲台旁邊，冷兵器時由他揮刀）。
var skin := "commander"
## 0.12 多武器上陣：副武器也是一個 Player（support = true），跟著主角左右移動、不畫指揮官、傷害乘 loadout_x。
var support := false
var leader: Player = null
var follow_offset := 0.0
var loadout_x := 1.0
## 這把武器的擊退上限（多把武器時由戰鬥取最大的設給怪物鏈）
var knock_cap := 0.0
var meta := {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0}


func _ready() -> void:
	position.y = GameConfig.PLAYER_Y
	_target_x = position.x
	if weapon.is_empty():
		setup("cannon", 1)


## 設定這場戰鬥用的主武器與等級（卡牌會清空）。
func setup(new_weapon_id: String, level: int, new_weapon_level := 1, new_stage := 1) -> void:
	weapon_id = new_weapon_id
	weapon = WeaponDB.info(weapon_id)
	special = WeaponDB.special(weapon_id)
	turret_level = maxi(1, level)
	weapon_level = maxi(1, new_weapon_level)
	stage = new_stage
	skill_levels = {}
	skill_values = {}
	_recompute()
	queue_redraw()
	if chain and not chain.cell_died.is_connected(_on_cell_died):
		chain.cell_died.connect(_on_cell_died)


func apply_cards(levels: Dictionary, values: Dictionary) -> void:
	skill_levels = levels.duplicate()
	skill_values = values.duplicate()
	_recompute()
	queue_redraw()


func lv(skill_id: String) -> int:
	return int(skill_levels.get(skill_id, 0))


## 百分比卡累加的值，換成小數（22% → 0.22）。
func pct(skill_id: String) -> float:
	return float(skill_values.get(skill_id, 0.0)) / 100.0


## 武器等級達到門檻時，開場自帶 1 級專屬卡。
func starts_with_signature() -> bool:
	return weapon_level >= int(Balance.config()["weapon_levels"]["sig_start_level"])


func _recompute() -> void:
	var cards: Dictionary = Balance.config().get("cards", {})
	# 0.12.3：彈速卡也加一點傷害（原本幾乎沒有效果）：每 1% 彈速 +0.33% 傷害
	var vel_dmg := 1.0 + pct("velocity") * float(cards.get("velocity_damage_x", 0.0))
	damage_mult = Balance.turret_multiplier(turret_level) * Balance.weapon_multiplier(weapon_level) * (1.0 + pct("power")) * vel_dmg * float(meta.get("attack_x", 1.0)) * loadout_x
	# 0.13：該屬性武器增傷（技能樹＋裝備）
	damage_mult *= float(meta.get("elem_x", {}).get(Balance.weapon_element(weapon_id), 1.0))
	# 0.12.3：稀有度越高的武器基礎傷害多一點（藍 +5% … 金 +20%），解鎖和升級比較貴才划算
	var rar_x := float(Balance.config()["rarities"].get("damage_x", {}).get(Balance.weapon_rarity(weapon_id), 1.0))
	main_damage = float(weapon["damage"]) * damage_mult * rar_x
	skill_base = SKILL_BASE_DAMAGE * damage_mult
	fire_interval = float(weapon["interval"]) / ((1.0 + pct("rapid")) * float(meta.get("rate_x", 1.0)))
	shots = int(weapon["shots"]) + int(skill_values.get("spread", 0))
	pierce = int(weapon["pierce"])
	card_pierce = 0
	if pierce >= 0:
		card_pierce = int(skill_values.get("pierce", 0))
		pierce += card_pierce
	crit_chance = minf(0.75, pct("crit") + float(meta.get("crit", 0.0)))
	crit_mult = 2.0 + pct("critdmg")
	# 0.12.3：範圍卡的 +X% 是「涵蓋面積」：半徑 × √(1+X%)。急彎路線上怪排得很密，
	# 半徑直接放大會讓打到的隻數變成平方成長（冰牆、轟炸、長鞭疊滿時傷害 9～17 倍）。
	area_x = sqrt(1.0 + pct("area"))
	elite_x = (1.0 + pct("elite")) * float(meta.get("elite_x", 1.0))
	velocity_x = 1.0 + pct("velocity")
	width_x = 1.0 + pct("width")
	range_x = 1.0 + pct("range")
	var mcfg: Dictionary = Balance.config()["melee"]
	melee = (mcfg["categories"] as Array).has(String(Balance.config()["weapons"].get(weapon_id, {}).get("category", "")))
	# 0.12.3：射程卡對近戰只照 √ 放大（原本 4 張金卡射程 ×3.4，近戰變成打全畫面）
	reach = float(mcfg["range"]) * sqrt(range_x) if melee else 0.0
	if melee:
		main_damage *= float(mcfg["damage_x"])
		if pierce >= 0:
			pierce += int(mcfg["pierce_add"])
	burst_ratio = 0.0 if lv("burst") == 0 else (0.2 + 0.1 * lv("burst")) * (1.0 + _bonus("burst"))
	sig = mini(SkillDB.SIGNATURE_MAX, lv(SkillDB.signature_for(weapon_id)))
	knock_cap = 0.0
	if special.get("id", "") == "knockback":
		knock_cap = float(special["cap"]) + float(special["cap_lv"]) * sig
	if chain and not support:
		chain.speed_multiplier = 1.0 - minf(0.45, pct("frost"))
		chain.warp = minf(0.8, pct("warp"))
		chain.knock_cap_per_sec = knock_cap


## 召喚／範圍類卡的稀有度加成（抽到藍以上會額外提高傷害）。
func _bonus(skill_id: String) -> float:
	return pct(skill_id)


func awakened() -> bool:
	return sig >= SkillDB.SIGNATURE_MAX


## 直接指定要移動到的 x（自動測試用）。
func set_target_x(x: float) -> void:
	_target_x = x


func _unhandled_input(event: InputEvent) -> void:
	if support:
		return
	var drag := event as InputEventScreenDrag
	if drag:
		# 相對拖曳：手指不會擋住砲台，從畫面任何位置拖都可以。
		_target_x += drag.relative.x


func _physics_process(delta: float) -> void:
	if support:
		if leader:
			position.x = leader.position.x + follow_offset
			position.y = leader.position.y - 84.0
			firing_enabled = leader.firing_enabled
		_target_x = position.x
	var axis := 0.0 if support else Input.get_axis("ui_left", "ui_right")
	if not support:
		if Input.is_physical_key_pressed(KEY_A):
			axis -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			axis += 1.0
		_target_x += clampf(axis, -1.0, 1.0) * keyboard_speed * delta
		_target_x = clampf(_target_x, GameConfig.PLAYER_MIN_X, GameConfig.PLAYER_MAX_X)
		position.x = _target_x
	if _muzzle > 0.0:
		_muzzle -= delta
		queue_redraw()
	if _swing > 0.0:
		_swing = maxf(0.0, _swing - delta)
		queue_redraw()
	if _laser_vis > 0.0:
		_laser_vis = maxf(0.0, _laser_vis - delta)
		queue_redraw()

	if not firing_enabled or projectile_parent == null:
		return
	if absf(position.x - _last_x) > 1.5:
		_still = maxf(0.0, _still - delta * 4.0)
	else:
		_still += delta
	_last_x = position.x
	if _tick("main", delta, fire_interval / spin_multiplier()):
		_fire_main()
	if _timers["rail2"] > 0.0:
		_timers["rail2"] -= delta
		if _timers["rail2"] <= 0.0:
			_fire_bullets(1)
	if lv("blade") > 0 and _tick("blade", delta, maxf(0.6, 2.2 - 0.3 * (lv("blade") - 1))):
		_fire_blade()
	if lv("drone") > 0 and _tick("drone", delta, 0.5 / (1.0 + 0.15 * (lv("drone") - 1))):
		_fire_drones()
	if lv("lightning") > 0 and _tick("lightning", delta, maxf(0.8, 2.4 - 0.3 * (lv("lightning") - 1))):
		_cast_lightning()


func _tick(key: String, delta: float, interval: float) -> bool:
	_timers[key] -= delta
	if _timers[key] <= 0.0:
		_timers[key] += interval
		if _timers[key] < 0.0:
			_timers[key] = interval
		return true
	return false


# --- 主武器 ---------------------------------------------------------------

func _fire_main() -> void:
	_muzzle = 0.06
	# 副武器小聲一點，主武器的聲音才清楚
	Sfx.play_weapon(weapon_id, -4.0 if support else 0.0)
	match String(special.get("id", "")):
		"shock":
			_fire_arc()
		"pool":
			_fire_mortar()
		"lockon":
			_fire_orbital()
		"headshot":
			_fire_snipe()
		"bounce", "bomblets":
			_fire_lob()
		"crescent":
			_fire_crescent()
		"quickdraw":
			_fire_quickdraw()
		"return":
			_fire_chakram()
		"rain":
			_fire_rain()
		"shockwave":
			_fire_quake()
		"corona":
			_fire_flare()
		"string":
			_fire_lob()
		"storm":
			_fire_cloud()
		"cutter":
			_fire_laser()
		"spin_zone":
			_fire_scythe()
		"minefield":
			_fire_mine()
		"wall":
			_fire_icewall()
		"carpet":
			_fire_bomber()
		"twister":
			_fire_tornado()
		"sever":
			_fire_sever()
		"meteor":
			_fire_meteor()
		"glacier":
			_fire_glacier()
		"lash":
			_fire_whip()
		_:
			_fire_bullets(shots)
			if special.get("id", "") == "breach" and awakened():
				_timers["rail2"] = 0.15
			elif special.get("id", "") == "cylinder":
				_cyl += 1
				if _cyl >= int(special["rounds"]):
					_cyl = 0
					_timers["main"] += float(special["reload"]) * (0.5 if awakened() else 1.0)


func _base_source() -> Dictionary:
	var src := {}
	var vs := elite_x
	if special.get("id", "") == "focus" and awakened():
		vs *= float(special["awaken_vs_elite"])
	if vs != 1.0:
		src["vs_elite"] = vs
	var chest_x := float(meta.get("chest_x", 1.0))
	if special.get("id", "") == "treasure":
		chest_x *= float(special["chest_x"]) + float(special["chest_x_lv"]) * sig
	if chest_x != 1.0:
		src["vs_chest"] = chest_x
	return src


func _fire_bullets(count: int) -> void:
	var spread := float(weapon["spread_deg"])
	var sid := String(special.get("id", ""))
	var origins: Array[Vector2] = [Vector2.ZERO]
	var origin_x: Array[float] = [1.0]
	if sid == "clones":
		var n := int(special["count"]) * (2 if awakened() else 1)
		var ratio := float(special["ratio"]) + float(special["ratio_lv"]) * sig
		for k in n:
			var off := float(special["offset"]) * (1 + k / 2) * (1.0 if k % 2 == 0 else -1.0)
			origins.append(Vector2(off, 30.0))
			origin_x.append(ratio)
	if sid == "twin" and awakened():
		count += 1
	if sid == "ricochet":
		_dart_side = -_dart_side
	var finisher_target: ChainCell = _finisher_target() if sid == "finisher" else null
	# 0.12.3：多重攻擊卡多出來的攻擊（最外側那幾發），每發只有 spread_extra_x 的傷害。
	# 原本每多 1 發就是 +100% 傷害，疊滿是 9 倍，遠超過其他卡。中間原本的攻擊照舊。
	var card_extra := mini(int(skill_values.get("spread", 0)), count - 1)
	var extra_lo := card_extra / 2
	var extra_hi := count - (card_extra - extra_lo)
	var extra_x := float(Balance.config().get("cards", {}).get("spread_extra_x", 1.0))
	for oi in origins.size():
		for i in count:
			var side := i - (count - 1) * 0.5
			var bullet := BULLET_SCENE.instantiate() as Projectile
			var gap := float(special["gap"]) if sid == "twin" else 22.0
			bullet.position = position + origins[oi] + Vector2(side * gap, -80.0)
			var ang := side * spread
			if sid == "ricochet":
				ang = float(special["angle"]) * _dart_side + side * 6.0
			bullet.velocity = Vector2.UP.rotated(deg_to_rad(ang)) * float(weapon["bullet_speed"]) * velocity_x
			var crit_add := 0.0
			if sid == "twin":
				crit_add = float(special["crit"]) + float(special["crit_lv"]) * sig
			bullet.is_crit = randf() < crit_chance + crit_add
			bullet.damage = main_damage * (crit_mult if bullet.is_crit else 1.0) * origin_x[oi] * (extra_x if (i < extra_lo or i >= extra_hi) else 1.0)
			bullet.damage_type = String(weapon["damage_type"])
			bullet.pierce = pierce
			if card_pierce > 0:
				bullet.card_pierce_from = pierce - card_pierce + 1
				bullet.card_pierce_x = float(Balance.config().get("cards", {}).get("pierce_extra_x", 1.0))
			bullet.splash_radius = float(weapon["splash_radius"]) * area_x
			bullet.splash_ratio = float(weapon["splash_ratio"])
			if burst_ratio > 0.0:
				bullet.burst_radius = 90.0 * area_x
				bullet.burst_ratio = burst_ratio
			bullet.art_id = String(weapon["bullet_art"])
			bullet.placeholder_shape = int(weapon.get("shape", 0))
			bullet.color = weapon["color"]
			bullet.chain = chain
			bullet.effects_parent = effects_parent
			bullet.weapon_id = weapon_id
			bullet.player = self
			bullet.extra_source = _base_source()
			match sid:
				"overcharge":
					bullet.overcharge = float(special["per_pierce"]) + float(special["per_pierce_lv"]) * sig
					bullet.overcharge_cap = float(special.get("cap", INF))
					bullet.pierce = -1 if awakened() else pierce + int(special["pierce_lv"]) * sig
				"breach":
					bullet.ignore_rocks = true
					bullet.damage *= 1.0 + float(special["damage_lv"]) * sig
					bullet.extra_source["armor_pierce"] = float(special["armor_x"]) + float(special["armor_x_lv"]) * sig
					bullet.art_size = Vector2(36, 120)
				"gravity":
					bullet.radius = 18.0
					bullet.art_size = Vector2(64, 64)
				"treasure":
					bullet.homing_target = _seek_target()
					bullet.ignore_rocks = bullet.homing_target != null
				"spinup":
					if awakened() and spin_multiplier() >= _spin_max() - 0.01:
						bullet.pierce = maxi(bullet.pierce, 1)
				"momentum":
					bullet.dist_bonus = float(special["per_100"]) + float(special["per_100_lv"]) * sig
					bullet.art_size = Vector2(30, 110)
					if awakened():
						bullet.hit_size = Vector2(40, 60)
						bullet.art_size = Vector2(54, 130)
				"bleed":
					bullet.art_size = Vector2(26, 52)
					bullet.placeholder_shape = 3
					bullet.radius = 8.0
				"poison":
					bullet.art_size = Vector2(26, 44)
				"ricochet":
					bullet.wall_bounces = int(special["bounces"]) + int(special["bounces_lv"]) * sig
					bullet.bounce_gain = float(special["awaken_x"]) if awakened() else 0.0
					bullet.art_size = Vector2(30, 56)
					bullet.rotation = bullet.velocity.angle() + PI * 0.5
				"cleave":
					bullet.splash_ratio += float(special["ratio_lv"]) * sig
					bullet.spin_speed = 16.0
					bullet.art_size = Vector2(64, 64)
					bullet.radius = 14.0
				"thorns":
					bullet.art_size = Vector2(28, 34)
				"pointblank":
					bullet.near_bonus = float(special["near"]) + float(special["near_lv"]) * sig
					if awakened():
						bullet.pierce = maxi(bullet.pierce, 1)
				"pin":
					bullet.art_size = Vector2(26, 120)
					if awakened():
						bullet.pierce = -1
				"impact":
					bullet.art_size = Vector2(40, 80)
				"cylinder":
					if _cyl == int(special["rounds"]) - 1:
						bullet.damage *= float(special["last_x"]) + float(special["last_x_lv"]) * sig
						bullet.pierce = 2
						bullet.art_size = Vector2(44, 90)
						bullet.radius = 16.0
				"finisher":
					bullet.homing_target = finisher_target
					bullet.ignore_rocks = finisher_target != null
					bullet.art_size = Vector2(24, 40)
					if _finisher_bonus:
						# 0.13.10：以前第 1、2 級專屬卡完全沒有效果，只有滿級加倍；改成每級都變痛，滿級一樣是 2 倍
						bullet.damage *= 1.0 + float(special["bonus"]) + float(special["bonus_lv"]) * sig + (float(special["bonus_max"]) if awakened() else 0.0)
				"crossfire":
					bullet.art_size = Vector2(24, 90)
				"clones":
					bullet.art_size = Vector2(26, 52)
					bullet.placeholder_shape = 3
					bullet.radius = 8.0
				"mark":
					bullet.art_size = Vector2(34, 130)
					if awakened():
						bullet.hit_size = Vector2(80, 60)
						bullet.art_size = Vector2(64, 140)
				"rewind":
					bullet.art_size = Vector2(22, 70)
			if melee:
				bullet.max_travel = reach
			bullet.far_bonus = range_x - 1.0
			if width_x > 1.0:
				bullet.radius *= width_x
				bullet.art_size *= Vector2(width_x, 1.0)
				if bullet.hit_size != Vector2.ZERO:
					bullet.hit_size.x *= width_x
			projectile_parent.add_child(bullet)
	_finisher_bonus = false


## 集火（機砲專長）：連續打同一隻，每發加成累積；換目標就歸零。
func focus_multiplier(cell: ChainCell) -> float:
	if special.get("id", "") != "focus":
		return 1.0
	var id := cell.get_instance_id()
	if id == _focus_id:
		_focus_stacks += 1
	else:
		_focus_id = id
		_focus_stacks = 0
	var per := float(special["per_hit"]) + float(special["per_hit_lv"]) * sig
	var cap := float(special["cap"]) + float(special["cap_lv"]) * sig
	return 1.0 + minf(cap, per * _focus_stacks)


## 主武器子彈命中後：處理各武器的專長效果。
func on_projectile_hit(cell: ChainCell, proj: Projectile) -> void:
	if chain == null:
		return
	match String(special.get("id", "")):
		"knockback":
			chain.knock_back(cell.track, float(special["px"]) + float(special["px_lv"]) * sig)
		"chill":
			var cap := float(special["cap"]) + float(special["cap_lv"]) * sig
			chain.add_chill(cell.track, float(special["per_hit"]) + float(special["per_hit_lv"]) * sig, cap)
			if awakened() and chain.track_chill(cell.track) >= cap - 0.001 and chain.time >= float(_freeze_ready.get(cell.track, 0.0)):
				chain.freeze(cell.track, float(special["freeze"]))
				_freeze_ready[cell.track] = chain.time + float(special["freeze_cd"])
		"gravity":
			# 0.12.3：卡牌多穿透的那幾隻不再各生一個黑洞
			if proj._hits - 1 < proj.card_pierce_from:
				_spawn_gravity(cell.position, proj.damage)
		"refract":
			if proj.can_split and proj._hits - 1 < proj.card_pierce_from:
				_refract.call_deferred(cell.position, proj.damage)
		"bleed":
			var ratio := (float(special["ratio"]) + float(special["ratio_lv"]) * sig) * (2.0 if awakened() else 1.0)
			cell.add_dot("bleed", proj.damage * ratio / float(special["duration"]) * 2.0, float(special["duration"]), "kinetic", {"weapon": weapon_id})
		"poison":
			_add_poison(cell, proj.damage)
		"thorns":
			_spawn_thorns(cell.position)
		"pin":
			if chain.time >= float(_pin_ready.get(cell.track, 0.0)):
				chain.freeze(cell.track, float(special["stun"]) + float(special["stun_lv"]) * sig)
				_pin_ready[cell.track] = chain.time + float(special["cd"])
		"impact":
			chain.pull_back(cell.track, float(special["knock"]) + float(special["knock_lv"]) * sig)
			if awakened():
				_spawn_zone("fire", cell.position, float(weapon["splash_radius"]) * area_x * 0.8, float(special["fire_time"]), 0.25, main_damage * float(special["fire"]), "explosive")
		"crossfire":
			if proj.can_split:
				_crossfire.call_deferred(cell.position, proj.damage)
		"rewind":
			var pull := float(special["pull"]) + float(special["pull_lv"]) * sig
			for i in chain.tracks.size():
				chain.pull_back(i, pull)
			_rewind_hits += 1
			if _rewind_hits >= int(special["stop_hits"]):
				_rewind_hits = 0
				for i in chain.tracks.size():
					chain.freeze(i, float(special["awaken_stop"]) if awakened() else float(special["stop"]))
				_screen_flash(Color(0.8, 0.7, 1.0))
		"mark":
			cell.shock_until = maxf(cell.shock_until, cell.clock + float(special["duration"]))
			cell.shock_bonus = maxf(cell.shock_bonus, float(special["bonus"]) + float(special["bonus_lv"]) * sig)


func _on_cell_died(cell: ChainCell) -> void:
	var src: Dictionary = cell.last_source
	var sid := String(special.get("id", ""))
	if sid == "detonate" and String(src.get("weapon", "")) == "missile":
		var depth := int(src.get("depth", 0))
		if depth < int(special["max_depth"]):
			_detonate.call_deferred(cell.position, depth + 1)
	elif sid == "knockback" and awakened() and String(src.get("weapon", "")) == "scatter" and not bool(src.get("shrapnel", false)):
		_shrapnel.call_deferred(cell.position)
	elif sid == "poison" and cell.poison_stacks > 0:
		_spread_poison.call_deferred(cell.position, cell.poison_stacks)
	elif sid == "headshot" and awakened() and String(src.get("weapon", "")) == "sniper" and not bool(src.get("dot", false)):
		_timers["main"] = minf(float(_timers["main"]), 0.12)
	elif sid == "finisher" and String(src.get("weapon", "")) == weapon_id and not bool(src.get("dot", false)):
		_timers["main"] = minf(float(_timers["main"]), 0.04)
		_finisher_bonus = true


## 誘爆（飛彈專長）：被飛彈打死的怪再爆一次，可以連鎖。
func _detonate(at: Vector2, depth: int) -> void:
	if chain == null:
		return
	var r := float(special["radius"]) * area_x * (float(special["awaken_radius_x"]) if awakened() else 1.0)
	var dmg := main_damage * (float(special["ratio"]) + float(special["ratio_lv"]) * sig)
	var src := _base_source()
	src["weapon"] = "missile"
	src["depth"] = depth
	for c in chain.cells_near(at, r):
		c.take_damage(dmg, "explosive", src)
	_spawn_explosion(at, r, Color(1.0, 0.5, 0.2), 6)
	Sfx.play("explode", 4.0)
	Battle.shake_current(4.0)


## 散射砲覺醒：打死怪時炸出彈片。
func _shrapnel(at: Vector2) -> void:
	if projectile_parent == null:
		return
	var n := int(special["shrapnel"])
	for i in n:
		var b := BULLET_SCENE.instantiate() as Projectile
		b.position = at
		b.velocity = Vector2.UP.rotated(deg_to_rad(-40.0 + 80.0 * i / maxf(1.0, n - 1))) * 1500.0
		b.damage = main_damage * float(special["shrapnel_ratio"])
		b.damage_type = "kinetic"
		b.radius = 6.0
		b.art_id = String(weapon["bullet_art"])
		b.art_size = Vector2(20, 36)
		b.color = weapon["color"]
		b.chain = chain
		b.effects_parent = effects_parent
		# 0.12.3：彈片的傷害算在散射武器上（原本沒有來源），但彈片打死的怪不會再炸出彈片
		b.extra_source = {"weapon": weapon_id, "shrapnel": true}
		projectile_parent.add_child(b)


## 電弧砲：打中正前方最近的怪，再往附近的怪連鎖跳；被打到的怪「感電」。
func _fire_arc() -> void:
	if chain == null:
		return
	var arc_range := float(weapon["range_x"]) * area_x * range_x
	var first: ChainCell = null
	for c in _all_cells():
		if c.is_targetable() and absf(c.position.x - position.x) < arc_range and c.position.y < position.y:
			if first == null or c.position.y > first.position.y:
				first = c
	if first == null:
		return
	var jumps := int(weapon["jumps"]) + int(special["jumps_lv"]) * sig
	var crit := randf() < crit_chance
	var dmg := main_damage * (crit_mult if crit else 1.0)
	var bonus := float(special["bonus"]) + float(special["bonus_lv"]) * sig
	var pts := PackedVector2Array([position + Vector2(0, -80)])
	var hit: Array[ChainCell] = [first]
	var cur := first
	for k in jumps:
		var best: ChainCell = null
		var best_d := INF
		for c in chain.cells_near(cur.position, float(weapon["jump_range"]) * area_x * range_x):
			if hit.has(c):
				continue
			var d := c.position.distance_squared_to(cur.position)
			if d < best_d:
				best_d = d
				best = c
		if best == null:
			break
		hit.append(best)
		cur = best
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	for k in hit.size():
		var c := hit[k]
		pts.append(c.position)
		if k == 0:
			SheetFx.spawn(effects_parent, "wfx_shock", c.position, 170.0, 0.3)
		c.shock_until = c.clock + float(special["duration"])
		c.shock_bonus = bonus
		if awakened():
			chain.add_chill(c.track, float(special["awaken_chill"]), 0.3)
		c.take_damage(dmg * pow(float(weapon["jump_decay"]), k), String(weapon["damage_type"]), src)
	if effects_parent:
		var fx := LightningFx.new()
		fx.points = pts
		fx.color = Color(0.6, 0.85, 1.0)
		effects_parent.add_child(fx)


## 電漿迫擊砲：往最危險的怪拋一發，落地爆炸留下電漿池；覺醒後同時拋第二發給第二危險的怪。
func _fire_mortar() -> void:
	if chain == null or effects_parent == null:
		return
	var targets := _front_cells()
	var n := 2 if awakened() else 1
	for i in mini(n, targets.size()):
		var shell := MortarShell.new()
		shell.start = position + Vector2(0, -80)
		shell.target = targets[i].position
		shell.flight = 0.55 / velocity_x
		shell.art_id = String(weapon.get("bullet_art", shell.art_id))  # 火球，不是舊的砲彈圖
		shell.art_px = 84.0
		shell.landed.connect(_on_mortar_landed)
		effects_parent.add_child(shell)


func _on_mortar_landed(shell: MortarShell) -> void:
	if chain == null:
		return
	var crit := randf() < crit_chance
	var dmg := main_damage * (crit_mult if crit else 1.0)
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	var r := float(weapon["splash_radius"]) * area_x
	var near := chain.cells_near(shell.position, r)
	for c in near:
		c.take_damage(dmg if c == near[0] else dmg * float(weapon["splash_ratio"]), "explosive", src)
	_spawn_explosion(shell.position, r, Color(1.0, 0.5, 0.15), 4)
	var pool := PlasmaPool.new()
	pool.chain = chain
	pool.position = shell.position
	pool.radius = float(special["radius"]) * area_x
	pool.duration = float(special["duration"]) + float(special["duration_lv"]) * sig
	pool.tick_damage = main_damage * (float(special["tick"]) + float(special["tick_lv"]) * sig)
	pool.source = {"weapon": weapon_id}
	effects_parent.add_child.call_deferred(pool)
	Sfx.play("explode", 0.0)


func _spawn_gravity(at: Vector2, hit_damage: float) -> void:
	if effects_parent == null:
		return
	var well := GravityWell.new()
	well.chain = chain
	well.position = at
	var ax := 1.3 if awakened() else 1.0
	well.radius = float(special["radius"]) * area_x * ax
	well.duration = (float(special["duration"]) + float(special["duration_lv"]) * sig) * (1.5 if awakened() else 1.0)
	well.tick_damage = hit_damage * (float(special["tick"]) + float(special["tick_lv"]) * sig)
	well.pull_per_sec = float(special["pull"]) + float(special["pull_lv"]) * sig
	well.source = {"weapon": weapon_id}
	effects_parent.add_child.call_deferred(well)
	Sfx.play("vortex")


## 軌道雷射：從天上打下光柱跟著最危險的怪；覺醒後多一道跟著第二危險的怪。
func _fire_orbital() -> void:
	if chain == null or effects_parent == null:
		return
	var targets := _front_cells()
	if targets.is_empty():
		return
	var n := 2 if awakened() else 1
	for i in mini(n, targets.size()):
		var beam := OrbitalBeam.new()
		beam.chain = chain
		beam.follow_rank = i
		beam.position = Vector2(targets[i].position.x, 0.0)
		beam.duration = float(special["duration"])
		beam.width = (float(special["width"]) + float(special["width_lv"]) * sig) * area_x * width_x
		beam.track_speed = float(special["track_speed"]) + float(special["track_speed_lv"]) * sig
		# 0.12.3：光柱原本不會暴擊（暴擊卡沒效果），改成照暴擊率算平均傷害
		beam.tick_damage = main_damage * (1.0 + crit_chance * (crit_mult - 1.0))
		var src := _base_source()
		src["weapon"] = weapon_id
		beam.source = src
		effects_parent.add_child(beam)


# --- 第七階段新武器 -----------------------------------------------------------

## 旋轉機槍：站著不動時射速倍率（1 → 最高）；其他武器固定 1。
func spin_multiplier() -> float:
	if special.get("id", "") != "spinup":
		return 1.0
	var k := clampf(_still / float(special["spin_time"]), 0.0, 1.0)
	return lerpf(0.6, _spin_max(), k)


func _spin_max() -> float:
	return float(special["max_x"]) + float(special["max_x_lv"]) * sig


## 尋寶砲的追蹤目標：畫面上的寶箱怪（最前面的）；覺醒後沒有寶箱怪時追關主。
func _seek_target() -> ChainCell:
	if chain == null:
		return null
	var best: ChainCell = null
	for c in _front_cells():
		if c.is_chest and c.position.y < position.y - 60.0:
			return c
		if awakened() and best == null and c.kind == "boss":
			best = c
	return best


## 狙擊砲：瞄準最前面 10 隻裡血最多的怪（一樣多時選比較前面的），子彈很快、無視岩石。
## 只看前段：鏈子越後面血越多，看整條會一直打到最後面，前面的怪就衝下來了。
const SNIPE_FRONT := 10

func _fire_snipe() -> void:
	if chain == null:
		return
	var target: ChainCell = null
	var seen := 0
	for c in _front_cells():
		if c.position.y > position.y - 60.0:
			continue
		seen += 1
		if seen > SNIPE_FRONT:
			break
		if target == null or c.hp > target.hp:
			target = c
	if target == null:
		return
	var b := BULLET_SCENE.instantiate() as Projectile
	b.position = position + Vector2(0, -90.0)
	b.velocity = (target.position - b.position).normalized() * float(weapon["bullet_speed"]) * velocity_x
	b.homing_target = target
	b.ignore_rocks = true
	b.is_crit = randf() < crit_chance + float(special["crit"]) + float(special["crit_lv"]) * sig
	b.damage = main_damage * (crit_mult if b.is_crit else 1.0)
	b.damage_type = String(weapon["damage_type"])
	b.art_id = String(weapon["bullet_art"])
	b.art_size = Vector2(24, 110)
	b.color = weapon["color"]
	b.chain = chain
	b.effects_parent = effects_parent
	b.weapon_id = weapon_id
	b.player = self
	b.extra_source = _base_source()
	projectile_parent.add_child(b)


## 稜鏡砲：打中第一隻後往上分出幾道光。
func _refract(at: Vector2, dmg: float) -> void:
	if projectile_parent == null:
		return
	var n := int(special["beams"]) + int(special["beams_lv"]) * sig + (2 if awakened() else 0)
	for i in n:
		var b := BULLET_SCENE.instantiate() as Projectile
		var ang := -50.0 + 100.0 * i / maxf(1.0, n - 1)
		b.position = at + Vector2(0, -30)
		b.velocity = Vector2.UP.rotated(deg_to_rad(ang)) * 1700.0
		b.damage = dmg * float(special["ratio"])
		b.damage_type = String(weapon["damage_type"])
		b.pierce = 1
		b.can_split = false
		b.radius = 6.0
		b.art_id = String(weapon["bullet_art"])
		b.art_size = Vector2(18, 70)
		b.color = weapon["color"]
		b.chain = chain
		b.effects_parent = effects_parent
		b.weapon_id = weapon_id
		b.player = self
		b.extra_source = _base_source()
		projectile_parent.add_child(b)


## 手榴彈、子母彈：拋過岩石落在最前面的怪。
func _fire_lob() -> void:
	if chain == null or effects_parent == null:
		return
	var targets := _front_cells()
	if targets.is_empty():
		return
	var shell := MortarShell.new()
	shell.start = position + Vector2(0, -80)
	shell.target = targets[0].position if special["id"] in ["bounce", "string"] else targets[mini(targets.size() - 1, randi() % 3)].position
	shell.flight = 0.45 / velocity_x
	shell.art_id = String(weapon["bullet_art"])
	shell.color = weapon["color"]
	shell.art_px = 46.0
	shell.data = {"bounces": int(special.get("bounces", 0)) + int(special.get("bounces_lv", 0)) * sig, "ratio": 1.0, "depth": 0}
	shell.landed.connect(_on_lob_landed)
	effects_parent.add_child(shell)


func _on_lob_landed(shell: MortarShell) -> void:
	if chain == null:
		return
	var crit := randf() < crit_chance
	var dmg := main_damage * float(shell.data["ratio"]) * (crit_mult if crit else 1.0)
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	var r := float(weapon["splash_radius"]) * area_x * (0.6 if int(shell.data["depth"]) > 0 and special["id"] == "bomblets" else 1.0)
	var near := chain.cells_near(shell.position, r)
	for c in near:
		c.take_damage(dmg if c == near[0] else dmg * float(weapon["splash_ratio"]), "explosive", src)
	_spawn_explosion(shell.position, r, weapon["color"], 3)
	Sfx.play("explode", -2.0)
	if special["id"] == "string":
		_firecracker_string(shell.position, dmg)
	elif special["id"] == "bounce" and int(shell.data["bounces"]) > 0:
		# 往後彈到後面一點的怪
		var next: ChainCell = null
		for c in _front_cells():
			if c.position.distance_to(shell.position) > r * 0.8 and c.position.distance_to(shell.position) < 420.0:
				next = c
				break
		if next != null:
			var b := MortarShell.new()
			b.start = shell.position
			b.target = next.position
			b.flight = 0.3
			b.arc_height = 120.0
			b.art_id = shell.art_id
			b.color = shell.color
			b.art_px = 40.0
			b.data = {"bounces": int(shell.data["bounces"]) - 1, "ratio": float(shell.data["ratio"]) * float(special["ratio"]), "depth": int(shell.data["depth"]) + 1}
			b.landed.connect(_on_lob_landed)
			effects_parent.add_child.call_deferred(b)
	elif special["id"] == "bomblets" and int(shell.data["depth"]) < (2 if awakened() else 1):
		var n := int(special["count"]) + int(special["count_lv"]) * sig
		if int(shell.data["depth"]) > 0:
			n = 3
		for i in n:
			var b := MortarShell.new()
			b.start = shell.position
			b.target = shell.position + Vector2.RIGHT.rotated(TAU * i / n + randf() * 0.4) * float(special["spread"]) * randf_range(0.5, 1.0)
			b.flight = 0.32
			b.arc_height = 90.0
			b.art_id = shell.art_id
			b.color = shell.color
			b.art_px = 26.0
			b.data = {"bounces": 0, "ratio": float(special["ratio"]), "depth": int(shell.data["depth"]) + 1}
			b.landed.connect(_on_lob_landed)
			effects_parent.add_child.call_deferred(b)


## 劍氣：月牙刀光往上飛，穿過岩石、砍中路上所有怪。
func _fire_crescent() -> void:
	var w := (float(special["width"]) + float(special["width_lv"]) * sig) * area_x * width_x
	var angles := [-9.0, 9.0] if awakened() else [0.0]
	for ang in angles:
		var b := BULLET_SCENE.instantiate() as Projectile
		b.position = position + Vector2(0, -100.0)
		b.velocity = Vector2.UP.rotated(deg_to_rad(ang)) * float(weapon["bullet_speed"]) * velocity_x
		b.is_crit = randf() < crit_chance
		b.damage = main_damage * (crit_mult if b.is_crit else 1.0)
		b.damage_type = "kinetic"
		b.pierce = -1
		b.ignore_rocks = true
		b.hit_size = Vector2(w, 46.0)
		b.art_id = String(weapon["bullet_art"])
		b.art_size = Vector2(w + 30.0, 70.0)
		b.placeholder_shape = 2
		if melee:
			b.max_travel = reach
		b.color = weapon["color"]
		b.chain = chain
		b.effects_parent = effects_parent
		b.weapon_id = weapon_id
		b.player = self
		b.extra_source = _base_source()
		projectile_parent.add_child(b)
	_swing = 0.18


## 射程卡讓居合、斬鐵多斬幾隻：每 +100% 射程多 range_targets_per 隻（0.12.3：原本 ×5，疊滿多 12 隻，太強）。
func _range_targets() -> int:
	return int(round((range_x - 1.0) * float(Balance.config().get("cards", {}).get("range_targets_per", 5.0))))


## 居合斬：瞬間斬中最前面的幾隻怪。
func _fire_quickdraw() -> void:
	if chain == null:
		return
	var targets := _front_cells()
	var n := mini(targets.size(), int(special["targets"]) + int(special["targets_lv"]) * sig + _range_targets())
	if n == 0:
		return
	var src := _base_source()
	src["weapon"] = weapon_id
	for i in n:
		var c := targets[i]
		var crit := randf() < crit_chance
		var s2 := src.duplicate()
		s2["crit"] = crit
		if awakened() and c.kind != "boss" and c.hp <= c.max_hp * float(special["execute"]):
			c.take_damage(float(c.hp) * 50.0, "explosive", s2)
		else:
			c.take_damage(main_damage * (crit_mult if crit else 1.0), "kinetic", s2)
		if effects_parent:
			var fx := SlashFx.new()
			fx.position = c.position
			fx.angle = randf_range(-0.9, -0.3) if i % 2 == 0 else randf_range(0.3, 0.9)
			fx.size = c.radius * 2.6
			fx.color = Color(0.75, 0.95, 1.0)
			fx.sheet_id = "wfx_quickdraw"
			effects_parent.add_child(fx)
	_swing = 0.18
	Sfx.play("hit_slash", 4.0, 0.08)


## 飛輪：飛出去再飛回來。
func _fire_chakram() -> void:
	var count := 2 if awakened() else 1
	for k in count:
		var b := BULLET_SCENE.instantiate() as Projectile
		var ang := 0.0 if count == 1 else (-10.0 if k == 0 else 10.0)
		b.position = position + Vector2(0, -90.0)
		b.velocity = Vector2.UP.rotated(deg_to_rad(ang)) * float(weapon["bullet_speed"]) * velocity_x
		b.is_crit = randf() < crit_chance
		b.damage = main_damage * (crit_mult if b.is_crit else 1.0)
		b.damage_type = "kinetic"
		b.pierce = -1
		b.return_after = (float(special["range"]) + float(special["range_lv"]) * sig) * range_x
		b.return_to = self
		b.back_x = float(special["back_x"]) + float(special["back_x_lv"]) * sig
		b.spin_speed = 14.0
		b.radius = 34.0
		b.hit_size = Vector2(70, 70)
		b.art_id = String(weapon["bullet_art"])
		b.art_size = Vector2(80, 80)
		b.placeholder_shape = 4
		b.color = weapon["color"]
		b.chain = chain
		b.effects_parent = effects_parent
		b.weapon_id = weapon_id
		b.player = self
		b.extra_source = _base_source()
		projectile_parent.add_child(b)
	_swing = 0.18


## 劍雨：天上落下一陣劍，偏向前半段的怪。
func _fire_rain() -> void:
	if chain == null or effects_parent == null:
		return
	var targets := _front_cells()
	if targets.is_empty():
		return
	var n := int(special["swords"]) + int(special["swords_lv"]) * sig
	var half := maxi(1, targets.size() / 2)
	for i in n:
		var c := targets[mini(targets.size() - 1, randi() % half)]
		var d := SwordDrop.new()
		d.target = c.position + Vector2(randf_range(-14, 14), randf_range(-14, 14))
		d.fall_time = 0.22 + 0.03 * i
		d.color = weapon["color"]
		d.landed.connect(_on_sword_landed)
		effects_parent.add_child(d)


func _on_sword_landed(drop: SwordDrop) -> void:
	if chain == null:
		return
	var crit := randf() < crit_chance
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	var dmg := main_damage * (crit_mult if crit else 1.0)
	var r := float(weapon["splash_radius"]) * area_x
	var near := chain.cells_near(drop.position, r)
	for c in near:
		c.take_damage(dmg if c == near[0] else dmg * float(weapon["splash_ratio"]), "kinetic", src)
	if effects_parent:
		var fx := HitSpark.new()
		fx.position = drop.position
		fx.color = weapon["color"]
		effects_parent.add_child.call_deferred(fx)


## 毒液槍：每發疊一層毒。
func _add_poison(cell: ChainCell, hit_damage: float) -> void:
	var cap := int(special["max_stacks"])
	cell.poison_stacks = mini(cap, cell.poison_stacks + 1)
	var per := float(special["per_stack"]) + float(special["per_stack_lv"]) * sig
	cell.add_dot("poison", hit_damage * per * cell.poison_stacks * 4.0, float(special["duration"]), "energy", {"weapon": weapon_id})


## 中毒的怪死掉時，毒傳給附近的怪。
func _spread_poison(at: Vector2, stacks: int) -> void:
	if chain == null:
		return
	var n := int(special["spread"]) * (2 if awakened() else 1)
	var near := chain.cells_near(at, 160.0)
	near.sort_custom(func(a: ChainCell, b: ChainCell) -> bool: return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	var per := float(special["per_stack"]) + float(special["per_stack_lv"]) * sig
	for i in mini(n, near.size()):
		var c := near[i]
		c.poison_stacks = maxi(c.poison_stacks, stacks)
		c.add_dot("poison", main_damage * per * stacks * 4.0, float(special["duration"]), "energy", {"weapon": weapon_id})
	if effects_parent:
		var fx := Explosion.new()
		fx.position = at
		fx.max_radius = 80.0
		fx.color = Color(0.5, 1.0, 0.35)
		effects_parent.add_child(fx)


## 地震錘：畫面上所有怪受傷並被往回推。
func _fire_quake() -> void:
	if chain == null:
		return
	var crit := randf() < crit_chance
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	var dmg := main_damage * (crit_mult if crit else 1.0)
	# 0.12.3：只推回、震暈真的有被打到的那幾條鏈。原本每次都推全部的鏈，
	# 射速夠快時怪物鏈永遠走不進近戰範圍：打不到、也輸不了，整場卡住。
	var hit_tracks := {}
	for c in _all_cells():
		if c.is_targetable():
			c.take_damage(dmg, "explosive", src)
			hit_tracks[c.track] = true
	var knock := float(special["knock"]) + float(special["knock_lv"]) * sig
	for i in hit_tracks:
		chain.knock_back(int(i), knock)
		if awakened():
			chain.freeze(int(i), float(special["stun"]))
	_spawn_explosion(position + Vector2(0, -40), reach if melee else 900.0, weapon["color"], 0)
	SheetFx.spawn(effects_parent, "wfx_shockwave", position + Vector2(0, -40), minf(1000.0, (reach if melee else 900.0) * 1.4), 0.5)
	_swing = 0.18
	Battle.shake_current(6.0)


## 日冕：在最前面的怪身上引爆小太陽。
func _fire_flare() -> void:
	if chain == null:
		return
	var targets := _front_cells()
	if targets.is_empty():
		return
	var spots: Array[Vector2] = [targets[0].position]
	if awakened() and targets.size() > 6:
		spots.append(targets[targets.size() / 2].position)
	var r := float(weapon["splash_radius"]) * area_x
	var burn := main_damage * (float(special["burn"]) + float(special["burn_lv"]) * sig)
	for at in spots:
		var crit := randf() < crit_chance
		var src := _base_source()
		src["weapon"] = weapon_id
		src["crit"] = crit
		for c in chain.cells_near(at, r):
			c.take_damage(main_damage * (crit_mult if crit else 1.0), "energy", src)
			c.add_dot("burn", burn, float(special["burn_time"]), "energy", {"weapon": weapon_id})
		_spawn_explosion(at, r, Color(1.0, 0.75, 0.25), 10)
		SheetFx.spawn(effects_parent, "wfx_corona", at, r * 2.2, 0.5)
	Sfx.play("explode", 4.0)
	Battle.shake_current(5.0)


func _spawn_explosion(at: Vector2, r: float, c: Color, debris: int) -> void:
	if effects_parent == null:
		return
	var fx := Explosion.new()
	fx.position = at
	fx.max_radius = r
	fx.color = c
	fx.debris = debris
	fx.use_art = debris > 0  # 爆破類（飛彈、迫擊砲、手榴彈、集束、日冕）用爆炸雲；地震錘的全畫面衝擊波不用
	effects_parent.add_child.call_deferred(fx)


# --- 卡牌召喚與範圍攻擊 -------------------------------------------------------

func _fire_blade() -> void:
	var blade := BLADE_SCENE.instantiate() as Projectile
	blade.position = position + Vector2(0, -90.0)
	blade.velocity = Vector2.UP * 950.0 * velocity_x
	blade.damage = 2.5 * skill_base * (1.0 + 0.5 * (lv("blade") - 1)) * (1.0 + _bonus("blade"))
	blade.damage_type = "kinetic"
	blade.pierce = -1
	blade.scale = Vector2.ONE * sqrt(area_x)
	blade.chain = chain
	blade.effects_parent = effects_parent
	projectile_parent.add_child(blade)


func _drone_positions() -> Array[Vector2]:
	var list: Array[Vector2] = []
	if lv("drone") <= 0:
		return list
	list.append(position + Vector2(-110, -40))
	if lv("drone") >= 3:
		list.append(position + Vector2(110, -40))
	return list


func _fire_drones() -> void:
	if chain == null:
		return
	var target := _front_cell()
	if target == null:
		return
	for p in _drone_positions():
		var bullet := BULLET_SCENE.instantiate() as Projectile
		bullet.position = p
		bullet.velocity = (target.position - p).normalized() * 1500.0
		bullet.homing_target = target
		bullet.damage = 0.8 * skill_base * (1.0 + 0.2 * (lv("drone") - 1)) * (1.0 + _bonus("drone"))
		bullet.damage_type = "energy"
		bullet.radius = 6.0
		bullet.ignore_rocks = true
		bullet.art_id = "bullet_drone"
		bullet.art_size = Vector2(24, 40)
		bullet.color = Color(0.5, 0.9, 1.0)
		bullet.chain = chain
		bullet.effects_parent = effects_parent
		projectile_parent.add_child(bullet)


func _cast_lightning() -> void:
	if chain == null:
		return
	var targets := _front_cells()
	var hits := mini(targets.size(), 2 + lv("lightning"))
	if hits == 0:
		return
	var dmg := 3.0 * skill_base * (1.0 + 0.2 * (lv("lightning") - 1)) * (1.0 + _bonus("lightning"))
	var pts := PackedVector2Array([position + Vector2(0, -80)])
	for i in hits:
		pts.append(targets[i].position)
	for i in hits:
		targets[i].take_damage(dmg, "energy", _base_source())
	if effects_parent:
		var fx := LightningFx.new()
		fx.points = pts
		effects_parent.add_child(fx)
	Sfx.play("thunder")


func _process(_delta: float) -> void:
	if lv("drone") > 0:
		queue_redraw()


func _draw() -> void:
	# 影分身：左右的影子（半透明的同一個指揮官）
	if special.get("id", "") == "clones":
		var n := int(special["count"]) * (2 if awakened() else 1)
		for k in n:
			var off := float(special["offset"]) * (1 + k / 2) * (1.0 if k % 2 == 0 else -1.0)
			draw_set_transform(Vector2(off, 30.0), 0.0, Vector2.ONE)
			CharacterArt.draw_commander(self, skin, Vector2(0, 70), 150.0, 0.0)
			draw_set_transform(Vector2.ZERO)
		# 影子用深紫色蓋一層
		for k in n:
			var off := float(special["offset"]) * (1 + k / 2) * (1.0 if k % 2 == 0 else -1.0)
			draw_circle(Vector2(off, -10.0), 60.0, Color(0.35, 0.25, 0.6, 0.35))
	# 切割雷射：從指揮官往上的光線
	if _laser_vis > 0.0:
		var w := (float(special["width"]) + float(special["width_lv"]) * sig) * width_x * area_x * (float(special["awaken_x"]) if awakened() else 1.0)
		var top := _laser_top - position.y
		var c: Color = weapon["color"]
		# 0.12.6：聖光法杖的光柱圖（第十一批 wfx_laser，4 格閃爍）
		var ltex := Art.texture("wfx_laser")
		if ltex:
			var fw := ltex.get_width() / 4.0
			var f := int(Time.get_ticks_msec() / 60) % 4
			# 以前上面又蓋一條白色長方形，圖的光紋全被蓋住；現在只畫圖，起點放一團金光
			draw_texture_rect_region(ltex, Rect2(-w * 1.5, top, w * 3.0, -92.0 - top), Rect2(f * fw, ltex.get_height() * 0.08, fw, ltex.get_height() * 0.74))
			for k in 3:
				draw_circle(Vector2(0, -92), w * (0.9 - 0.25 * k), Color(1.0, 0.86, 0.5, 0.28))
		else:
			draw_rect(Rect2(-w * 0.5, top, w, -90.0 - top), Color(c.r, c.g, c.b, 0.45))
			draw_rect(Rect2(-w * 0.18, top, w * 0.36, -90.0 - top), Color(1, 1, 1, 0.85))
			draw_circle(Vector2(0, -92), w * 0.7, Color(c.r, c.g, c.b, 0.7))
	# 指揮官站在防線上：拿著目前的武器；冷兵器揮刀時上方出現刀光。
	# 第十階段（REN）：指揮官不揮武器，攻擊時只出現武器的特效。
	if not support:
		CharacterArt.draw_commander(self, skin, Vector2(0, 70), 200.0, 0.0)
	else:
		# 副武器：指揮官旁邊漂著一把武器的小圖，攻擊從這裡發出
		draw_circle(Vector2(0, -20), 46.0, Color(0, 0, 0, 0.28))
		if not Art.draw_centered(self, "weapon_" + weapon_id, Vector2(92, 92), Color.WHITE, Vector2(0, -20)):
			draw_circle(Vector2(0, -20), 30.0, weapon.get("color", Color.WHITE))
	# 近戰射程：淡淡的一道弧線，讓玩家知道刀光打得到哪裡
	if melee:
		var rc: Color = weapon.get("color", Color.WHITE)
		draw_arc(Vector2.ZERO, reach, -PI * 0.92, -PI * 0.08, 48, Color(rc.r, rc.g, rc.b, 0.16), 3.0)
	# 砲口閃光
	if _muzzle > 0.0:
		var c: Color = weapon.get("color", Color.WHITE)
		c.a = _muzzle / 0.06
		# 特效加強：槍口火光變大，加上放射狀的光芒
		draw_circle(Vector2(0, -92), 34.0 * c.a + 8.0, Color(c.r, c.g, c.b, c.a * 0.55))
		draw_circle(Vector2(0, -92), 16.0 * c.a + 4.0, Color(1, 1, 1, c.a))
		for k in 6:
			var d := Vector2.UP.rotated(-1.1 + 2.2 * k / 5.0)
			draw_line(Vector2(0, -92) + d * 14.0, Vector2(0, -92) + d * (34.0 + 30.0 * c.a), Color(c.r, c.g, c.b, c.a), 4.0)
	# 衛星僚機
	for p in _drone_positions():
		var local := p - position
		if not Art.draw_centered(self, "drone", Vector2(70, 70), Color.WHITE, local):
			draw_colored_polygon(PackedVector2Array([
				local + Vector2(0, -22), local + Vector2(18, 0), local + Vector2(0, 22), local + Vector2(-18, 0),
			]), Color(0.5, 0.9, 1.0))


# --- 第九階段新武器 -----------------------------------------------------------

func _src(crit: bool) -> Dictionary:
	var src := _base_source()
	src["weapon"] = weapon_id
	src["crit"] = crit
	return src


func _roll() -> Array:
	var crit := randf() < crit_chance
	return [main_damage * (crit_mult if crit else 1.0), crit]


## 智慧槍：前段 front 隻裡血最少的怪（補刀）。
func _finisher_target() -> ChainCell:
	if chain == null:
		return null
	var best: ChainCell = null
	var seen := 0
	for c in _front_cells():
		if c.position.y > position.y - 60.0:
			continue
		seen += 1
		if seen > int(special["front"]):
			break
		if best == null or c.hp < best.hp:
			best = c
	return best


func _spawn_zone(style: String, at: Vector2, r: float, duration: float, tick: float, tick_damage: float, damage_type: String) -> Zone:
	var z := Zone.new()
	z.chain = chain
	z.style = style
	z.position = at
	z.radius = r
	z.duration = duration
	z.tick = tick
	z.tick_damage = tick_damage
	z.damage_type = damage_type
	z.source = {"weapon": weapon_id}
	z.color = weapon["color"]
	if effects_parent:
		effects_parent.add_child.call_deferred(z)
	_zones.append(z)
	return z


func _live_zones(style: String) -> Array:
	var out: Array = []
	for z in _zones:
		if is_instance_valid(z) and not z.is_queued_for_deletion() and (z as Zone).style == style:
			out.append(z)
	_zones = _zones.filter(func(z) -> bool: return is_instance_valid(z) and not z.is_queued_for_deletion())
	return out


## 荊棘：命中處長出荊棘叢（最多同時 max 叢，太多時不再長）。
func _spawn_thorns(at: Vector2) -> void:
	if _live_zones("thorn").size() >= int(special["max"]):
		return
	var z := _spawn_zone("thorn", at, float(special["radius"]) * area_x, float(special["duration"]) + float(special["duration_lv"]) * sig,
		0.25, main_damage * float(special["tick"]), "kinetic")
	z.chill = float(special["chill"])
	z.chill_cap = float(special["awaken_cap"]) if awakened() else float(special["cap"])


## 十字光：打中後往左右各射一道橫向光線（覺醒再往上一道）。
func _crossfire(at: Vector2, dmg: float) -> void:
	if projectile_parent == null:
		return
	var dirs: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT]
	if awakened():
		dirs.append(Vector2.UP)
	for d in dirs:
		var b := BULLET_SCENE.instantiate() as Projectile
		b.position = at + d * 30.0
		b.velocity = d * 1800.0
		b.rotation = d.angle() + PI * 0.5
		b.damage = dmg * (float(special["ratio"]) + float(special["ratio_lv"]) * sig)
		b.damage_type = String(weapon["damage_type"])
		b.pierce = -1
		b.can_split = false
		b.ignore_rocks = true
		b.radius = 10.0 * width_x
		b.art_id = String(weapon["bullet_art"])
		b.art_size = Vector2(22 * width_x, 90)
		b.color = weapon["color"]
		b.chain = chain
		b.effects_parent = effects_parent
		b.weapon_id = weapon_id
		b.player = self
		b.extra_source = _base_source()
		projectile_parent.add_child(b)


func _screen_flash(c: Color) -> void:
	if effects_parent == null:
		return
	var fx := Explosion.new()
	fx.position = Vector2(GameConfig.SCREEN_SIZE.x * 0.5, GameConfig.SCREEN_SIZE.y * 0.45)
	fx.max_radius = 1100.0
	fx.duration = 0.45
	fx.color = c
	effects_parent.add_child(fx)


## 鞭炮：從落點那隻開始沿著鏈往後一隻一隻炸。
func _firecracker_string(at: Vector2, dmg: float) -> void:
	if chain == null or effects_parent == null:
		return
	var order := _front_cells()
	var start := 0
	var best_d := INF
	for i in order.size():
		var d := order[i].position.distance_squared_to(at)
		if d < best_d:
			best_d = d
			start = i
	var seq := BlastSequence.new()
	seq.chain = chain
	var n := int(special["pops"]) + int(special["pops_lv"]) * sig
	for k in range(1, n + 1):
		if start + k >= order.size():
			break
		seq.spots.append(order[start + k].position)
	seq.gap = 0.09
	seq.radius = float(weapon["splash_radius"]) * area_x * 0.8
	seq.damage = dmg * float(special["ratio"])
	seq.ratio = 0.5
	seq.source = _src(false)
	seq.color = weapon["color"]
	seq.knock = float(special["knock"]) if awakened() else 0.0
	effects_parent.add_child.call_deferred(seq)


## 雷雲：跟著最前面的怪往下打雷。
func _fire_cloud() -> void:
	if chain == null or effects_parent == null:
		return
	var targets := _front_cells()
	if targets.is_empty():
		return
	var cloud := ThunderCloud.new()
	cloud.chain = chain
	cloud.position = targets[0].position + Vector2(0, -150)
	cloud.duration = float(special["duration"]) + float(special["duration_lv"]) * sig
	cloud.every = float(special["every"]) / sqrt(1.0 + pct("rapid"))
	cloud.damage = main_damage * (1.0 + crit_chance * (crit_mult - 1.0))
	cloud.chains = 1 if awakened() else 0
	cloud.source = _src(false)
	effects_parent.add_child(cloud)


## 切割雷射：指揮官正上方一道光，光上所有怪受傷；最下面的岩石擋住光。
func _fire_laser() -> void:
	if chain == null:
		return
	var w := (float(special["width"]) + float(special["width_lv"]) * sig) * width_x * area_x * (float(special["awaken_x"]) if awakened() else 1.0)
	var top := -60.0
	for r in chain.rocks:
		if absf(r.x - position.x) < r.z + w * 0.5 and r.y < position.y:
			top = maxf(top, r.y)
	_laser_top = top
	_laser_vis = 0.12
	var roll := _roll()
	var src := _src(bool(roll[1]))
	for c in _all_cells():
		if c.is_targetable() and c.position.y < position.y - 40.0 and c.position.y > top \
				and absf(c.position.x - position.x) < w * 0.5 + c.radius * 0.6:
			c.take_damage(float(roll[0]), "energy", src)
	queue_redraw()


## 鐮刀：飛到最前面的怪身上原地旋轉。
func _fire_scythe() -> void:
	if chain == null:
		return
	var targets := _front_cells()
	var n := mini(targets.size(), 2 if awakened() else 1)
	for i in n:
		var at := targets[i * 3 if i * 3 < targets.size() else 0].position
		var z := _spawn_zone("scythe", at, float(special["radius"]) * area_x * width_x, float(special["duration"]) + float(special["duration_lv"]) * sig,
			float(special["tick"]), main_damage * (1.0 + crit_chance * (crit_mult - 1.0)), "kinetic")
		z.art_id = String(weapon["bullet_art"])
	_swing = 0.18


## 地雷：埋在最危險那條鏈前面的路上。
func _fire_mine() -> void:
	if chain == null:
		return
	var limit := int(special["max"]) + int(special["max_lv"]) * sig
	if _live_zones("mine").size() >= limit:
		return
	var front := _front_cell()
	if front == null:
		return
	var t: Chain.Track = chain.tracks[front.track]
	var ahead := float(special["ahead"]) * range_x
	# 已經有地雷的位置往前再放一點，不要疊在同一格
	# 0.12.3：最多往前推 2 格（專屬卡讓地雷變多時，原本會一路往前埋到怪還要很久才踩到的地方）
	var extra := 0.0
	for z in _live_zones("mine"):
		if (z as Zone).hold_track == -2 - front.track:
			extra += 120.0
	ahead += minf(extra, 240.0)
	var d := minf(t.head + ahead, t.length - 40.0)
	var z := _spawn_zone("mine", t.curve.sample_baked(d), float(weapon["splash_radius"]) * area_x, 14.0, 1.0, 0.0, "explosive")
	z.hold_track = -2 - front.track  # 只拿來記錄是哪條鏈的地雷（負數 = 不擋鏈）
	var roll := _roll()
	z.blast_damage = float(roll[0])
	z.blast_ratio = float(weapon["splash_ratio"])
	z.trigger = float(special["trigger"])
	z.freeze_on_blast = float(special["freeze"]) if awakened() else 0.0
	z.source = _src(bool(roll[1]))
	z.art_id = String(weapon["bullet_art"])


## 冰牆：在最危險那條鏈（覺醒後每條）的鏈頭前立冰牆。
func _fire_icewall() -> void:
	if chain == null:
		return
	var front := _front_cell()
	if front == null:
		return
	var tracks: Array[int] = [front.track]
	if awakened():
		tracks.clear()
		for i in chain.tracks.size():
			tracks.append(i)
	for ti in tracks:
		var t: Chain.Track = chain.tracks[ti]
		var at := t.curve.sample_baked(minf(t.head + 70.0, t.length - 20.0))
		var z := _spawn_zone("wall", at, float(weapon["splash_radius"]) * area_x, float(special["hold"]) + float(special["hold_lv"]) * sig,
			float(special["tick"]), main_damage * 0.5, "energy")
		z.hold_track = ti
		z.vuln = float(special["vuln"])
		var roll := _roll()
		for c in chain.cells_near(at, float(weapon["splash_radius"]) * area_x):
			c.take_damage(float(roll[0]), "energy", _src(bool(roll[1])))


## 地毯轟炸：沿著最前面那一排丟一整排炸彈。
func _fire_bomber() -> void:
	if chain == null or effects_parent == null:
		return
	var front := _front_cell()
	if front == null:
		return
	var n := int(special["bombs"]) + int(special["bombs_lv"]) * sig
	var seq := BlastSequence.new()
	seq.chain = chain
	var y := front.position.y
	for k in n:
		var x := lerpf(70.0, GameConfig.SCREEN_SIZE.x - 70.0, float(k) / maxf(1.0, n - 1))
		seq.spots.append(Vector2(x, y + randf_range(-30.0, 30.0)))
	seq.gap = 0.07
	seq.plane = true
	seq.radius = float(weapon["splash_radius"]) * area_x
	seq.damage = main_damage * (1.0 + crit_chance * (crit_mult - 1.0))
	seq.ratio = float(weapon["splash_ratio"])
	seq.source = _src(false)
	seq.color = weapon["color"]
	effects_parent.add_child(seq)


## 龍捲風：從鏈頭沿著怪物鏈往後捲。
func _fire_tornado() -> void:
	if chain == null or effects_parent == null:
		return
	var front := _front_cell()
	if front == null:
		return
	var tracks: Array[int] = [front.track]
	if awakened():
		tracks.clear()
		for i in chain.tracks.size():
			tracks.append(i)
	for ti in tracks:
		var tw := Tornado.new()
		tw.chain = chain
		tw.track = ti
		tw.damage = main_damage * (1.0 + crit_chance * (crit_mult - 1.0))
		tw.distance = (float(special["distance"]) + float(special["distance_lv"]) * sig) * range_x
		tw.speed = float(special["speed"]) * velocity_x
		tw.knock = float(special["knock"])
		tw.source = _src(false)
		effects_parent.add_child(tw)


## 斬鐵：斬前段血最多的怪，額外削掉目前血量的一定比例。
func _fire_sever() -> void:
	if chain == null:
		return
	var front := _front_cells().slice(0, int(special["front"]) + _range_targets())
	front.sort_custom(func(a: ChainCell, b: ChainCell) -> bool: return a.hp > b.hp)
	var n := mini(front.size(), 2 if awakened() else 1)
	for i in n:
		var c: ChainCell = front[i]
		var roll := _roll()
		var p := float(special["pct"]) + float(special["pct_lv"]) * sig
		if c.kind == "boss":
			p *= float(special["boss_x"])
		c.take_damage(float(roll[0]) + float(c.hp) * p, "kinetic", _src(bool(roll[1])))
		if effects_parent:
			var fx := SlashFx.new()
			fx.position = c.position
			fx.angle = -0.7
			fx.size = c.radius * 4.0
			fx.color = Color(1.0, 0.85, 0.85)
			fx.sheet_id = "wfx_sever"
			fx.sheet_duration = 0.4
			effects_parent.add_child(fx)
	_swing = 0.18
	Battle.shake_current(3.0)


## 隕石：砸向怪最密集的地方。
func _fire_meteor() -> void:
	if chain == null or effects_parent == null:
		return
	var cells := _front_cells()
	if cells.is_empty():
		return
	var best := cells[0].position
	var best_n := -1
	for i in mini(cells.size(), 40):
		var n := chain.cells_near(cells[i].position, 160.0).size()
		if n > best_n:
			best_n = n
			best = cells[i].position
	var shell := MortarShell.new()
	shell.start = best + Vector2(260.0, -900.0)
	shell.target = best
	shell.flight = 0.5 / velocity_x
	shell.arc_height = 40.0
	shell.art_id = String(weapon["bullet_art"])
	shell.color = weapon["color"]
	shell.art_px = 110.0
	shell.landed.connect(_on_meteor_landed)
	effects_parent.add_child(shell)


func _on_meteor_landed(shell: MortarShell) -> void:
	if chain == null:
		return
	var roll := _roll()
	var r := float(weapon["splash_radius"]) * area_x
	var near := chain.cells_near(shell.position, r)
	for c in near:
		c.take_damage(float(roll[0]) if c == near[0] else float(roll[0]) * float(weapon["splash_ratio"]), "explosive", _src(bool(roll[1])))
	_spawn_explosion(shell.position, r, weapon["color"], 12)
	var z := _spawn_zone("crater", shell.position, r * 0.8, float(special["crater"]) + float(special["crater_lv"]) * sig, 0.3, 0.0, "explosive")
	z.chill = float(special["chill"])
	z.chill_cap = 0.35
	if awakened() and effects_parent:
		var seq := BlastSequence.new()
		seq.chain = chain
		for k in 3:
			seq.spots.append(shell.position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(120.0, 260.0))
		seq.gap = 0.15
		seq.radius = r * 0.6
		seq.damage = float(roll[0]) * 0.4
		seq.source = _src(false)
		seq.color = weapon["color"]
		effects_parent.add_child.call_deferred(seq)
	Sfx.play("explode", 6.0)
	Battle.shake_current(8.0)


## 冰河期：所有鏈停住、畫面上的怪都受傷並且受到的傷害提高。
func _fire_glacier() -> void:
	if chain == null:
		return
	var t := float(special["freeze"]) + float(special["freeze_lv"]) * sig
	var roll := _roll()
	var src := _src(bool(roll[1]))
	# 0.12.3：只凍住真的有被打到的鏈。原本每次都凍全部的鏈，射速夠快時怪物鏈一出場就被凍住、
	# 永遠走不進近戰範圍：打不到、也輸不了，整場卡住。
	var hit_tracks := {}
	for c in _all_cells():
		if c.is_targetable():
			c.take_damage(float(roll[0]), "energy", src)
			c.shock_until = maxf(c.shock_until, c.clock + t)
			c.shock_bonus = maxf(c.shock_bonus, float(special["vuln"]))
			hit_tracks[c.track] = true
	for i in hit_tracks:
		chain.freeze(int(i), t)
	if hit_tracks.is_empty():
		return
	_screen_flash(Color(0.7, 0.95, 1.0))
	SheetFx.spawn(effects_parent, "wfx_glacier", Vector2(540, 760), 1080.0, 0.7)
	Battle.shake_current(5.0)


## 長鞭：掃指揮官前方一大片範圍內所有的怪；範圍內沒有就抽最前面那隻。
func _fire_whip() -> void:
	if chain == null:
		return
	var center := position + Vector2(0, -160.0)
	# 0.12.3：射程卡和範圍卡取比較大的那個、只算一半（原本相乘，兩種都疊滿時半徑 11 倍、掃到整條鏈）
	var r := (float(special["radius"]) + float(special["radius_lv"]) * sig) * (1.0 + 0.5 * (maxf(sqrt(range_x), area_x) - 1.0))
	var hit := chain.cells_near(center, r)
	if hit.is_empty():
		var f := _front_cell()
		if f:
			hit = [f]
	var tracks := {}
	for c in hit:
		var roll := _roll()
		c.take_damage(float(roll[0]), "kinetic", _src(bool(roll[1])))
		tracks[c.track] = true
	if awakened():
		for t in tracks:
			chain.pull_back(int(t), float(special["knock"]))
	if effects_parent:
		var fx := SlashFx.new()
		fx.position = center
		fx.angle = randf_range(-0.3, 0.3)
		# 圖寬＝2.4 × size。以前畫成範圍的將近兩倍，看起來打得到其實打不到，圖也糊掉
		fx.size = r * 1.05
		fx.color = weapon["color"]
		fx.sheet_id = "wfx_lash"
		fx.sheet_duration = 0.36
		effects_parent.add_child(fx)
		for c in hit.slice(0, 8):
			var sp := HitSpark.new()
			sp.position = c.position
			sp.color = weapon["color"]
			effects_parent.add_child(sp)
	_swing = 0.18


# --- 近戰射程（第十階段） --------------------------------------------------------

## 這隻怪在不在近戰射程內（不是近戰武器時永遠是 true）。
func in_reach(c: ChainCell) -> bool:
	return not melee or c.position.distance_to(position) <= reach


func _front_cells() -> Array[ChainCell]:
	var out: Array[ChainCell] = []
	if chain == null:
		return out
	for c in chain.cells_from_front():
		if in_reach(c):
			out.append(c)
	return out


func _all_cells() -> Array[ChainCell]:
	var out: Array[ChainCell] = []
	if chain == null:
		return out
	for c in chain.all_cells():
		if in_reach(c):
			out.append(c)
	return out


func _front_cell() -> ChainCell:
	if chain == null:
		return null
	var f := chain.front_cell()
	return f if f != null and in_reach(f) else null
