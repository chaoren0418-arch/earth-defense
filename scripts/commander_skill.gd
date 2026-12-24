class_name CommanderSkill
extends Node2D
## 0.13 指揮官主動技能：技能樹第 2 格解鎖，一次只裝一個。冷卻較長，一次放一招；
## 戰鬥畫面右下的技能按鈕按一下放出去，也可以開「自動」。指揮官本人不揮武器，招式都從天上或地面出現。
## 傷害以主武器的每秒傷害為單位（unit），乘上技能樹、裝備的技能傷害；剋到的屬性一樣有相剋加成。

signal cast(element: String)

var element := ""
var evolved := false
var cooldown := 10.0
var skill_x := 1.0
var auto := false
## 戰鬥時間（battle.elapsed 跟著走）；ready_at 之後可以放。
var clock := 0.0
var ready_at := 0.0
var battle: Node
var cfg: Dictionary = {}


static func color_of(e: String) -> Color:
	match e:
		"fire":
			return Color(1.0, 0.55, 0.3)
		"water":
			return Color(0.5, 0.85, 1.0)
		"wind":
			return Color(0.5, 1.0, 0.7)
		"earth":
			return Color(1.0, 0.8, 0.5)
		"thunder":
			return Color(1.0, 0.92, 0.35)
	return Color.WHITE


func setup(b: Node, meta: Dictionary) -> void:
	battle = b
	element = String(meta.get("skill", ""))
	if element == "":
		return
	evolved = bool(meta.get("skill_evolved", false))
	cfg = Balance.config()["skills"]["active"][element]
	cooldown = float(cfg["cooldown"]) * float(meta.get("cd_x", 1.0))
	skill_x = float(meta.get("skill_x", 1.0))
	# 開場先充一半
	ready_at = cooldown * 0.5


func active() -> bool:
	return element != ""


func remaining() -> float:
	return maxf(0.0, ready_at - clock)


func ratio() -> float:
	return clampf(remaining() / maxf(0.1, cooldown), 0.0, 1.0)


func is_ready() -> bool:
	return active() and remaining() <= 0.0


func tick(delta: float) -> void:
	var was := is_ready()
	clock += delta
	if not was and is_ready() and not auto and not GameFlow.simulation:
		Sfx.play("cskill_ready")
	if auto and is_ready() and _has_targets():
		try_cast()


func _has_targets() -> bool:
	var ch: Chain = battle.chain
	return ch != null and ch.front_cell() != null


func try_cast() -> bool:
	if not is_ready() or not _has_targets():
		return false
	ready_at = clock + cooldown
	match element:
		"fire":
			_fire()
		"earth":
			_earth()
		"thunder":
			_thunder()
		"water":
			_water()
		"wind":
			_wind()
	cast.emit(element)
	Sfx.play("cskill_" + element)
	return true


## 一單位傷害＝這場到目前為止全隊的每秒傷害（不含技能自己），再乘技能樹進化、裝備的技能傷害。
## 用實際打出來的傷害當基準，不會因為某把武器帳面數字特別高（雷射、近戰）而變成秒殺。
func unit() -> float:
	var dps := 0.0
	var t := float(battle.elapsed)
	if t >= 3.0:
		dps = float(battle.damage_total - battle.skill_damage_total) / t
	if dps <= 0.0:
		var p: Player = battle.player
		dps = p.main_damage * maxf(1.0, float(p.shots)) / maxf(0.05, p.fire_interval) * 0.5
	return dps * skill_x * (1.5 if evolved else 1.0)


func src() -> Dictionary:
	return {"weapon": "skill", "elem": element}


func _fx_parent() -> Node:
	return battle.effects


# --- 五招 -------------------------------------------------------------------

## 烈焰彈：一顆大火球從指揮官前方直線往上，穿過的怪受傷並持續燃燒。
func _fire() -> void:
	var p: Player = battle.player
	var bolt := SkillBolt.new()
	bolt.art_id = "skillfx_fire"
	bolt.art_w = 420.0
	# 第 3 格是最飽滿的火球（球心在格子中心往右 32、往上 92 像素的地方）；光和實心的亮芯對準球心
	bolt.frame_seq = [2]
	bolt.glow = Color(1.0, 0.55, 0.15, 0.75)
	bolt.glow_at = Vector2(32, -92) * (420.0 / 256.0)
	bolt.glow_r = 230.0
	bolt.core = 0.5
	bolt.hit_w = float(cfg["width"]) * (1.3 if evolved else 1.0)
	bolt.dir = Vector2.UP
	bolt.speed = 1500.0
	bolt.position = p.position + Vector2(0, -80)
	var dmg := unit() * float(cfg["damage"])
	var burn := unit() * float(cfg["burn"]) * (2.0 if evolved else 1.0)
	var bt := float(cfg["burn_time"])
	var s := src()
	bolt.on_hit = func(c: ChainCell) -> void:
		c.take_damage(dmg, "explosive", s)
		if is_instance_valid(c) and not c._dying:
			c.add_dot("burn", burn, bt, "explosive", s)
	_fx_parent().add_child(bolt)
	battle.shake(4.0)


## 大地震：以最前面的怪為中心一大圈受傷、往後推。
func _earth() -> void:
	var ch: Chain = battle.chain
	var front := ch.front_cell()
	var r := float(cfg["radius"]) * (1.3 if evolved else 1.0)
	var at := front.position
	var fx := SheetFx.spawn(_fx_parent(), "skillfx_earth", at, r * 2.2, 0.6)
	if fx:
		fx.z_index = 4
	var dmg := unit() * float(cfg["damage"])
	var s := src()
	var pushed := {}
	for c in ch.cells_near(at, r):
		if not is_instance_valid(c):
			continue
		if not pushed.has(c.track):
			pushed[c.track] = true
		c.take_damage(dmg, "explosive", s)
	for t in pushed:
		ch.knock_back(int(t), float(cfg["knock"]) * (1.5 if evolved else 1.0))
	battle.shake(10.0)


## 召喚雷電：天上連劈幾道雷，各打一隻最前面的怪，打中的那條長龍麻痺。
func _thunder() -> void:
	var ch: Chain = battle.chain
	var n := int(cfg["bolts_evolved"] if evolved else cfg["bolts"])
	var targets: Array[ChainCell] = []
	for c in ch.cells_from_front():
		if c.is_targetable():
			targets.append(c)
		if targets.size() >= n:
			break
	var dmg := unit() * float(cfg["damage"])
	var stun := float(cfg["stun"])
	var s := src()
	for i in targets.size():
		var c := targets[i]
		get_tree().create_timer(0.08 * i, false).timeout.connect(func() -> void:
			if not is_instance_valid(c) or c._dying:
				return
			var fx := SheetFx.spawn(_fx_parent(), "skillfx_thunder", c.position, 240.0, 0.45)
			if fx:
				fx.anchor_y = -200.0
				fx.z_index = 4
				# 圖的上緣是平的，雷像從半空中長出來：再補一道從天上接下來的閃電
				var sky := LightningFx.new()
				sky.points = PackedVector2Array([Vector2(c.position.x + randf_range(-90.0, 90.0), -40.0), Vector2(c.position.x, c.position.y * 0.45), Vector2(c.position.x, c.position.y - 60.0)])
				sky.color = Color(1.0, 0.85, 0.3)
				sky.duration = 0.4
				sky.width = 34.0
				sky.z_index = 3
				_fx_parent().add_child(sky)
			ch.freeze(c.track, stun)
			c.take_damage(dmg, "energy", s)
			battle.shake(3.0))


## 寒潮：一道冰浪從畫面下方往上推，所有長龍凍住，碰到的怪受傷（最多 max_cells 隻）。
func _water() -> void:
	var ch: Chain = battle.chain
	var freeze_s := float(cfg["freeze_evolved"] if evolved else cfg["freeze"])
	for i in ch.tracks.size():
		ch.freeze(i, freeze_s)
	var wave := SkillWave.new()
	wave.dmg = unit() * float(cfg["damage"])
	wave.src = src()
	wave.max_hits = int(cfg["max_cells"])
	wave.chain = ch
	_fx_parent().add_child(wave)
	battle.shake(5.0)


## 天風斬：幾道巨大的風刃從下往上扇形飛出，穿透並把長龍往後吹。
func _wind() -> void:
	var p: Player = battle.player
	var ch: Chain = battle.chain
	var n := int(cfg["blades_evolved"] if evolved else cfg["blades"])
	var dmg := unit() * float(cfg["damage"])
	var s := src()
	var knock := float(cfg["knock"])
	var spread := deg_to_rad(16.0)
	for i in n:
		var a := (i - (n - 1) * 0.5) * spread
		var bolt := SkillBolt.new()
		bolt.art_id = "skillfx_wind"
		bolt.art_w = 320.0
		bolt.frame_seq = [0, 1]
		bolt.tint = Color(1.25, 1.45, 1.3)
		bolt.glow = Color(0.4, 1.0, 0.7, 0.45)
		bolt.glow_r = 170.0
		bolt.hit_w = float(cfg["width"])
		bolt.dir = Vector2.UP.rotated(a)
		bolt.rotate_art = true
		bolt.speed = 1500.0
		bolt.position = p.position + Vector2(0, -60)
		var pushed := {}
		bolt.on_hit = func(c: ChainCell) -> void:
			var tr := c.track
			c.take_damage(dmg, "energy", s)
			if not pushed.has(tr):
				pushed[tr] = true
				ch.knock_back(tr, knock)
		_fx_parent().add_child(bolt)
	battle.shake(4.0)
