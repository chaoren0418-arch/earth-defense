class_name Projectile
extends Area2D
## 玩家的攻擊（主武器子彈、迴旋刃、僚機子彈）。只偵測怪物層，打到怪物就扣血。

@export var radius := 10.0
## 對應 assets/art/<art_id>.png；沒有圖時畫佔位圖形。
@export var art_id := "bullet"
@export var art_size := Vector2(32, 56)
@export var color := Color(1.0, 0.96, 0.6)
## 每秒旋轉幾弧度（迴旋刃用）。
@export var spin_speed := 0.0
## 佔位圖形：0 = 子彈，1 = 刀刃。
@export var placeholder_shape := 0

var velocity := Vector2.UP * 1900.0
var damage := 1.0
var damage_type := "kinetic"
## 還能再穿透幾隻怪物；-1 表示無限穿透。
var pierce := 0
## 命中時的範圍傷害（飛彈莢艙）。
var splash_radius := 0.0
var splash_ratio := 0.0
## 爆裂彈頭技能附加的小爆炸（爆炸屬性）。
var burst_radius := 0.0
var burst_ratio := 0.0
## 追蹤目標（僚機子彈）。
var homing_target: ChainCell = null
## 需要範圍傷害時用來找周圍的怪、放特效。
var chain: Chain
var effects_parent: Node
var is_crit := false

var _hit_ids: Dictionary = {}
var _spent := false


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	if is_crit:
		scale = Vector2(1.5, 1.5)


func _physics_process(delta: float) -> void:
	if homing_target != null:
		if is_instance_valid(homing_target) and homing_target.is_targetable():
			velocity = (homing_target.position - position).normalized() * velocity.length()
		else:
			homing_target = null
	position += velocity * delta
	if spin_speed != 0.0:
		rotation += spin_speed * delta
	elif homing_target != null:
		rotation = velocity.angle() + PI * 0.5
	if position.y < -80.0 or position.y > GameConfig.SCREEN_SIZE.y + 80.0 \
			or position.x < -80.0 or position.x > GameConfig.SCREEN_SIZE.x + 80.0:
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _spent:
		return
	var cell := area as ChainCell
	if cell == null or not cell.is_targetable():
		return
	var id := cell.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	var hit_pos := cell.position
	cell.take_damage(damage, damage_type)
	if splash_radius > 0.0:
		_splash(hit_pos, cell, splash_radius, damage * splash_ratio, damage_type, Color(1.0, 0.6, 0.3))
	if burst_radius > 0.0:
		_splash(hit_pos, cell, burst_radius, damage * burst_ratio, "explosive", Color(1.0, 0.45, 0.2))
	if pierce == 0:
		_spent = true
		queue_free()
	elif pierce > 0:
		pierce -= 1


func _splash(center: Vector2, hit: ChainCell, radius_px: float, amount: float, type: String, fx_color: Color) -> void:
	if chain:
		for other in chain.cells_near(center, radius_px):
			if other != hit:
				other.take_damage(amount, type)
	if effects_parent:
		var fx := Explosion.new()
		fx.position = center
		fx.max_radius = radius_px
		fx.color = fx_color
		effects_parent.add_child.call_deferred(fx)


func _draw() -> void:
	if Art.draw_centered(self, art_id, art_size):
		return
	if placeholder_shape == 1:
		# 四角星形刀刃
		var pts := PackedVector2Array()
		for i in 8:
			var r := radius if i % 2 == 0 else radius * 0.35
			pts.append(Vector2.RIGHT.rotated(TAU * i / 8.0) * r)
		draw_colored_polygon(pts, color)
		draw_circle(Vector2.ZERO, radius * 0.2, Color.WHITE)
	else:
		draw_rect(Rect2(-radius * 0.6, -radius * 1.6, radius * 1.2, radius * 3.2), color)
		draw_circle(Vector2(0, -radius * 1.6), radius * 0.6, Color.WHITE)
