class_name PlasmaPool
extends Node2D
## 熔岩法杖留在地上的岩漿：持續燒經過的怪（無視岩石）。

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


## 岩漿：不規則的一灘橘紅色，邊緣亮、中間有泡泡（以前是一個粉紅色的圓圈，看不出是岩漿）。
func _draw() -> void:
	var fade := clampf((duration - _t) / 0.4, 0.0, 1.0) * clampf(_t / 0.15, 0.0, 1.0)
	draw_colored_polygon(_blob(1.0), Color(0.62, 0.1, 0.02, 0.34 * fade))
	draw_colored_polygon(_blob(0.8), Color(1.0, 0.36, 0.05, 0.34 * fade))
	draw_colored_polygon(_blob(0.45), Color(1.0, 0.78, 0.25, 0.3 * fade))
	var rim := _blob(1.0)
	rim.append(rim[0])
	draw_polyline(rim, Color(1.0, 0.55, 0.12, 0.4 * fade), 4.0, true)
	for i in 5:
		var life := fposmod(_t * 1.4 + i * 0.37, 1.0)
		var at := Vector2.from_angle(i * 2.4 + position.x) * radius * (0.25 + 0.12 * i)
		draw_circle(at, radius * 0.09 * sin(life * PI), Color(1.0, 0.86, 0.4, 0.6 * fade * (1.0 - life)))


func _blob(k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		var w := 0.93 + 0.05 * sin(a * 3.0 + position.y) + 0.035 * sin(a * 5.0 + _t * 3.0)
		out.append(Vector2.from_angle(a) * radius * k * w)
	return out
