class_name SkillWave
extends Node2D
## 0.13 寒潮：一道冰浪從畫面下方往上推（招式圖左右重複貼滿），碰到的怪受傷一次。

const DURATION := 1.1
const TILE := 280.0
var dmg := 1.0
var src: Dictionary = {}
var max_hits := 40
var chain: Chain
var _t := 0.0
var _hits := 0
var _hit: Dictionary = {}


func _ready() -> void:
	z_index = 4


func _wave_y() -> float:
	return lerpf(1700.0, -200.0, _t / DURATION)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	var y := _wave_y()
	if chain and _hits < max_hits:
		for c in chain.all_cells():
			if _hits >= max_hits:
				break
			if not is_instance_valid(c) or not c.is_targetable():
				continue
			var id := c.get_instance_id()
			if _hit.has(id) or c.position.y < y - 40.0:
				continue
			_hit[id] = true
			_hits += 1
			c.take_damage(dmg, "kinetic", src)
	queue_redraw()


func _draw() -> void:
	var y := _wave_y()
	var f := Art.sheet_frame(4, _t / 0.45, true)
	var a := clampf((DURATION - _t) / 0.25, 0.0, 1.0)
	var n := int(ceil(1080.0 / TILE)) + 1
	for i in n:
		if not Art.draw_sheet(self, "skillfx_water", 4, f, Vector2(i * TILE - 10.0, y), TILE + 20.0, Color(1, 1, 1, a)):
			draw_rect(Rect2(0, y - 40, 1080, 80), Color(0.5, 0.85, 1.0, 0.5 * a))
			return
