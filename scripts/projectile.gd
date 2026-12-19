class_name Projectile
extends Area2D
## 玩家的攻擊（子彈、迴旋刃）。只偵測怪物層，打到怪物就扣血。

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
var damage := 1
## 還能再穿透幾隻怪物；-1 表示無限穿透。
var pierce := 0

var _hit_ids: Dictionary = {}
var _spent := false


func _ready() -> void:
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	position += velocity * delta
	if spin_speed != 0.0:
		rotation += spin_speed * delta
	if position.y < -80.0 or position.x < -80.0 or position.x > GameConfig.SCREEN_SIZE.x + 80.0:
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
	cell.take_damage(damage)
	if pierce == 0:
		_spent = true
		queue_free()
	elif pierce > 0:
		pierce -= 1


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
