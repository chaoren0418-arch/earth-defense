class_name PlasmaPool
extends Node2D
## 電漿迫擊砲留在地上的電漿池：持續燒經過的怪（無視岩石）。

var chain: Chain
var radius := 90.0
var duration := 2.5
var tick_damage := 5.0
var damage_type := "explosive"
var source: Dictionary = {}

var _t := 0.0
var _next_tick := 0.0
const TICK := 0.25


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	if _t >= _next_tick:
		_next_tick += TICK
		if chain:
			for cell in chain.cells_near(position, radius):
				cell.take_damage(tick_damage, damage_type, source)
	queue_redraw()


func _draw() -> void:
	var fade := clampf((duration - _t) / 0.4, 0.0, 1.0) * clampf(_t / 0.15, 0.0, 1.0)
	var wobble := 1.0 + 0.05 * sin(_t * 12.0)
	draw_circle(Vector2.ZERO, radius * wobble, Color(0.95, 0.3, 0.85, 0.28 * fade))
	draw_arc(Vector2.ZERO, radius * wobble, 0.0, TAU, 36, Color(1.0, 0.55, 0.95, 0.85 * fade), 4.0)
	draw_circle(Vector2.ZERO, radius * 0.45, Color(1.0, 0.75, 1.0, 0.25 * fade))
