class_name SwordDrop
extends Node2D
## 劍雨的一把劍：從畫面上方往下插到目標點，落地時呼叫 landed。

signal landed(drop: SwordDrop)

var target := Vector2.ZERO
var fall_time := 0.28
var color := Color(0.85, 0.95, 1.0)

var _t := 0.0
var _from := Vector2.ZERO


func _ready() -> void:
	_from = target + Vector2(randf_range(-30.0, 30.0), -520.0)
	position = _from


func _physics_process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / fall_time, 0.0, 1.0)
	position = _from.lerp(target, k * k)
	if k >= 1.0:
		landed.emit(self)
		queue_free()
	queue_redraw()


func _draw() -> void:
	if Art.draw_centered(self, "fx_sword", Vector2(40, 120)):
		return
	# 劍身往下：劍尖在下方
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -50), Vector2(7, -50), Vector2(7, 30), Vector2(0, 48), Vector2(-7, 30)]), color)
	draw_line(Vector2(0, -44), Vector2(0, 40), Color(1, 1, 1, 0.9), 2.0)
	draw_rect(Rect2(-18, -56, 36, 7), Color(1.0, 0.8, 0.35))
	draw_rect(Rect2(-4, -74, 8, 18), Color(0.55, 0.35, 0.2))
