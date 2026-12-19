class_name Explosion
extends Node2D
## 擊毀時的簡單爆炸圈（佔位特效）。

@export var duration := 0.35
@export var max_radius := 60.0
@export var color := Color(1.0, 0.7, 0.3)

var _t := 0.0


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
	draw_circle(Vector2.ZERO, max_radius * k * 0.6, Color(c.r, c.g, c.b, c.a * 0.4))
	draw_arc(Vector2.ZERO, max_radius * k, 0.0, TAU, 32, c, 6.0 * (1.0 - k) + 1.0)
