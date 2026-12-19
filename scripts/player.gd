class_name Player
extends Node2D
## 玩家砲台：固定在畫面下方，只能左右移動，自動朝正前方（上方）開火。
## 手機：單指在畫面任何位置左右拖曳。電腦測試：滑鼠拖曳，或方向鍵、A/D 鍵。
##
## 攻擊由三部分組成：
##   主武器（大廳選的，WeaponDB）× 砲台等級倍率（大廳用金幣升級）
##   局內卡牌（SkillDB，打寶箱怪抽到的）

const BULLET_SCENE := preload("res://scenes/player_bullet.tscn")
const BLADE_SCENE := preload("res://scenes/blade.tscn")

## 技能傷害的基準：10 × 砲台倍率 × 強化彈頭加成。
const SKILL_BASE_DAMAGE := 10.0

@export var keyboard_speed := 1500.0

var projectile_parent: Node
var effects_parent: Node
var chain: Chain
## 測試用：關掉就不開火。
var firing_enabled := true

var weapon_id := "cannon"
var weapon: Dictionary = {}
var turret_level := 1
var skill_levels: Dictionary = {}

# 以下由 _recompute() 依武器、砲台等級、卡牌算出。
var damage_mult := 1.0
var main_damage := 10.0
var fire_interval := 0.2
var shots := 1
var pierce := 0
var crit_chance := 0.0
var burst_ratio := 0.0
var skill_base := 10.0

var _target_x := 540.0
var _timers := {"main": 0.0, "blade": 0.5, "drone": 0.3, "lightning": 1.0}


func _ready() -> void:
	position.y = GameConfig.PLAYER_Y
	_target_x = position.x
	if weapon.is_empty():
		setup("cannon", 1)


## 設定這場戰鬥用的主武器與砲台等級（卡牌會清空）。
func setup(new_weapon_id: String, level: int) -> void:
	weapon_id = new_weapon_id
	weapon = WeaponDB.info(weapon_id)
	turret_level = maxi(1, level)
	skill_levels = {}
	_recompute()
	queue_redraw()


func apply_skills(levels: Dictionary) -> void:
	skill_levels = levels.duplicate()
	_recompute()
	queue_redraw()


func lv(skill_id: String) -> int:
	return int(skill_levels.get(skill_id, 0))


func _recompute() -> void:
	damage_mult = Balance.turret_multiplier(turret_level) * (1.0 + 0.3 * lv("power"))
	main_damage = float(weapon["damage"]) * damage_mult
	skill_base = SKILL_BASE_DAMAGE * damage_mult
	fire_interval = float(weapon["interval"]) / (1.0 + 0.25 * lv("rapid"))
	shots = int(weapon["shots"]) + lv("spread")
	pierce = int(weapon["pierce"]) + lv("pierce")
	crit_chance = 0.12 * lv("crit")
	burst_ratio = 0.0 if lv("burst") == 0 else 0.2 + 0.1 * lv("burst")
	if chain:
		chain.speed_multiplier = 1.0 - 0.1 * lv("frost")


## 直接指定要移動到的 x（自動測試用）。
func set_target_x(x: float) -> void:
	_target_x = x


func _unhandled_input(event: InputEvent) -> void:
	var drag := event as InputEventScreenDrag
	if drag:
		# 相對拖曳：手指不會擋住砲台，從畫面任何位置拖都可以。
		_target_x += drag.relative.x


func _physics_process(delta: float) -> void:
	var axis := Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A):
		axis -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		axis += 1.0
	_target_x += clampf(axis, -1.0, 1.0) * keyboard_speed * delta
	_target_x = clampf(_target_x, GameConfig.PLAYER_MIN_X, GameConfig.PLAYER_MAX_X)
	position.x = _target_x

	if not firing_enabled or projectile_parent == null:
		return
	if _tick("main", delta, fire_interval):
		_fire_main()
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


func _fire_main() -> void:
	var spread := float(weapon["spread_deg"])
	for i in shots:
		var side := i - (shots - 1) * 0.5
		var bullet := BULLET_SCENE.instantiate() as Projectile
		bullet.position = position + Vector2(side * 22.0, -80.0)
		bullet.velocity = Vector2.UP.rotated(deg_to_rad(side * spread)) * float(weapon["bullet_speed"])
		bullet.is_crit = randf() < crit_chance
		bullet.damage = main_damage * (2.5 if bullet.is_crit else 1.0)
		bullet.damage_type = String(weapon["damage_type"])
		bullet.pierce = pierce
		bullet.splash_radius = float(weapon["splash_radius"])
		bullet.splash_ratio = float(weapon["splash_ratio"])
		if burst_ratio > 0.0:
			bullet.burst_radius = 90.0
			bullet.burst_ratio = burst_ratio
		bullet.art_id = String(weapon["bullet_art"])
		bullet.color = weapon["color"]
		bullet.chain = chain
		bullet.effects_parent = effects_parent
		projectile_parent.add_child(bullet)


func _fire_blade() -> void:
	var blade := BLADE_SCENE.instantiate() as Projectile
	blade.position = position + Vector2(0, -90.0)
	blade.velocity = Vector2.UP * 950.0
	blade.damage = 2.5 * skill_base * (1.0 + 0.5 * (lv("blade") - 1))
	blade.damage_type = "kinetic"
	blade.pierce = -1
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
	var target := chain.front_cell()
	if target == null:
		return
	for p in _drone_positions():
		var bullet := BULLET_SCENE.instantiate() as Projectile
		bullet.position = p
		bullet.velocity = (target.position - p).normalized() * 1500.0
		bullet.homing_target = target
		bullet.damage = 0.8 * skill_base * (1.0 + 0.2 * (lv("drone") - 1))
		bullet.damage_type = "energy"
		bullet.radius = 6.0
		bullet.art_id = "bullet_drone"
		bullet.art_size = Vector2(24, 40)
		bullet.color = Color(0.5, 0.9, 1.0)
		projectile_parent.add_child(bullet)


func _cast_lightning() -> void:
	if chain == null:
		return
	var targets := chain.cells_from_front()
	var hits := mini(targets.size(), 2 + 1 + lv("lightning") - 1)
	if hits == 0:
		return
	var dmg := 3.0 * skill_base * (1.0 + 0.2 * (lv("lightning") - 1))
	var pts := PackedVector2Array([position + Vector2(0, -80)])
	for i in hits:
		pts.append(targets[i].position)
	for i in hits:
		targets[i].take_damage(dmg, "energy")
	if effects_parent:
		var fx := LightningFx.new()
		fx.points = pts
		effects_parent.add_child(fx)


func _process(_delta: float) -> void:
	if lv("drone") > 0:
		queue_redraw()


func _draw() -> void:
	if not Art.draw_centered(self, "player", Vector2(200, 200)):
		var body := Color(0.37, 0.85, 1.0)
		var barrel: Color = weapon.get("color", Color(0.74, 0.96, 1.0))
		draw_rect(Rect2(-10, -80, 20, 62), barrel)
		draw_circle(Vector2(0, -14), 28, body)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-66, 32), Vector2(66, 32), Vector2(46, -8), Vector2(-46, -8),
		]), body)
		draw_circle(Vector2(-50, 36), 8, Color(1.0, 0.95, 0.6))
		draw_circle(Vector2(50, 36), 8, Color(1.0, 0.95, 0.6))
	# 衛星僚機
	for p in _drone_positions():
		var local := p - position
		if not Art.draw_centered(self, "drone", Vector2(70, 70), Color.WHITE, local):
			draw_colored_polygon(PackedVector2Array([
				local + Vector2(0, -22), local + Vector2(18, 0), local + Vector2(0, 22), local + Vector2(-18, 0),
			]), Color(0.5, 0.9, 1.0))
