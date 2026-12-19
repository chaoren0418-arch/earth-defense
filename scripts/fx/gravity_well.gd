class_name GravityWell
extends Node2D
## 奇點砲的黑洞：持續傷害範圍內的怪，並把那幾條怪物鏈往回拉。

var chain: Chain
var radius := 130.0
var duration := 2.0
var tick_damage := 6.0
var pull_per_sec := 35.0
var damage_type := "explosive"
var source: Dictionary = {}

var _t := 0.0
var _next_tick := 0.0
const TICK := 0.2


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	if chain == null:
		return
	var tracks_hit := {}
	for cell in chain.cells_near(position, radius):
		tracks_hit[cell.track] = true
	for t in tracks_hit:
		chain.pull_back(int(t), pull_per_sec * delta)
	if _t >= _next_tick:
		_next_tick += TICK
		for cell in chain.cells_near(position, radius):
			cell.take_damage(tick_damage, damage_type, source)
	queue_redraw()


func _draw() -> void:
	var fade := clampf((duration - _t) / 0.3, 0.0, 1.0) * clampf(_t / 0.12, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius, Color(0.45, 0.2, 0.75, 0.22 * fade))
	for i in 3:
		var a := _t * 5.0 + i * TAU / 3.0
		draw_arc(Vector2.ZERO, radius * (0.4 + 0.2 * i), a, a + 2.2, 18, Color(0.8, 0.55, 1.0, 0.8 * fade), 4.0)
	draw_circle(Vector2.ZERO, 26.0, Color(0.05, 0.0, 0.1, fade))
	draw_arc(Vector2.ZERO, 28.0, 0.0, TAU, 24, Color(0.9, 0.7, 1.0, fade), 3.0)
