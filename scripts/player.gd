class_name Player
extends Node2D
## 玩家砲台：固定在畫面下方，只能左右移動，自動朝正前方（上方）開火。
## 手機：單指在畫面任何位置左右拖曳。電腦測試：滑鼠拖曳，或方向鍵、A/D 鍵。

const BULLET_SCENE := preload("res://scenes/player_bullet.tscn")
const BLADE_SCENE := preload("res://scenes/blade.tscn")

@export var keyboard_speed := 1500.0
@export var bullet_speed := 1900.0
@export var blade_speed := 950.0
@export var base_fire_interval := 0.2

## 子彈和刀刃要加到哪個節點底下（由 Main 指定）。
var projectile_parent: Node
## 測試用：關掉就不開火。
var firing_enabled := true

# 以下數值由 apply_skills() 依卡牌等級算出。
var damage := 1
var fire_interval := 0.2
var shots := 1
var pierce := 0
var blade_level := 0
var blade_interval := 2.0
var blade_damage := 4

var _target_x := 540.0
var _fire_cooldown := 0.0
var _blade_cooldown := 0.0


func _ready() -> void:
	position.y = GameConfig.PLAYER_Y
	_target_x = position.x
	apply_skills({})


## 依卡牌等級重算砲台能力。levels 例：{"power": 2, "blade": 1}
func apply_skills(levels: Dictionary) -> void:
	damage = 1 + int(levels.get("power", 0))
	fire_interval = base_fire_interval / (1.0 + 0.25 * int(levels.get("rapid", 0)))
	shots = 1 + int(levels.get("spread", 0))
	pierce = int(levels.get("pierce", 0))
	blade_level = int(levels.get("blade", 0))
	blade_interval = maxf(0.6, 2.2 - 0.35 * (blade_level - 1))
	blade_damage = 4 + 3 * (blade_level - 1)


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
	_fire_cooldown -= delta
	if _fire_cooldown <= 0.0:
		_fire_cooldown = fire_interval
		_fire_bullets()
	if blade_level > 0:
		_blade_cooldown -= delta
		if _blade_cooldown <= 0.0:
			_blade_cooldown = blade_interval
			_fire_blade()


func _fire_bullets() -> void:
	for i in shots:
		var side := i - (shots - 1) * 0.5
		var bullet := BULLET_SCENE.instantiate() as Projectile
		bullet.position = position + Vector2(side * 22.0, -80.0)
		bullet.velocity = Vector2.UP.rotated(deg_to_rad(side * 4.0)) * bullet_speed
		bullet.damage = damage
		bullet.pierce = pierce
		projectile_parent.add_child(bullet)


func _fire_blade() -> void:
	var blade := BLADE_SCENE.instantiate() as Projectile
	blade.position = position + Vector2(0, -90.0)
	blade.velocity = Vector2.UP * blade_speed
	blade.damage = blade_damage
	blade.pierce = -1
	projectile_parent.add_child(blade)


func _draw() -> void:
	if Art.draw_centered(self, "player", Vector2(200, 200)):
		return
	var body := Color(0.37, 0.85, 1.0)
	var barrel := Color(0.74, 0.96, 1.0)
	draw_rect(Rect2(-10, -80, 20, 62), barrel)
	draw_circle(Vector2(0, -14), 28, body)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-66, 32), Vector2(66, 32), Vector2(46, -8), Vector2(-46, -8),
	]), body)
	draw_circle(Vector2(-50, 36), 8, Color(1.0, 0.95, 0.6))
	draw_circle(Vector2(50, 36), 8, Color(1.0, 0.95, 0.6))
