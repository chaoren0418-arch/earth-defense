class_name Explosion
extends Node2D
## 爆炸／死亡爆散：外擴的光圈 + 中心閃光 + 往外噴的碎片。

@export var duration := 0.35
@export var max_radius := 60.0
@export var color := Color(1.0, 0.7, 0.3)
## 碎片數（0 = 只有光圈，例如飛彈的範圍爆炸）。
@export var debris := 0

var _t := 0.0
var _parts: Array[Vector2] = []


func _ready() -> void:
	for i in debris:
		_parts.append(Vector2.RIGHT.rotated(randf() * TAU) * randf_range(0.5, 1.0))


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	var c := color
	c.a = 1.0 - k
	if k < 0.25:
		draw_circle(Vector2.ZERO, max_radius * 0.5 * (1.0 - k * 2.0), Color(1, 1, 1, 0.8 * (1.0 - k * 4.0)))
	draw_circle(Vector2.ZERO, max_radius * k * 0.6, Color(c.r, c.g, c.b, c.a * 0.4))
	draw_arc(Vector2.ZERO, max_radius * k, 0.0, TAU, 32, c, 6.0 * (1.0 - k) + 1.0)
	for d in _parts:
		var p := d * max_radius * 1.3 * (1.0 - pow(1.0 - k, 2.0))
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), c)
