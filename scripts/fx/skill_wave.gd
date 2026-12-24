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
	var a := clampf((DURATION - _t) / 0.25, 0.0, 1.0)
	var tex := Art.texture("skillfx_water")
	if tex == null:
		draw_rect(Rect2(0, y - 40, 1080, 80), Color(0.5, 0.85, 1.0, 0.5 * a))
		return
	# 一格浪左右兩端不一樣，直接重複會看到接縫：相鄰兩格左右鏡射（接縫兩邊是同一條邊），
	# 也去掉每格最外側幾像素的雜邊。
	var f := Art.sheet_frame(4, _t / 0.45, true)
	var fw := tex.get_width() / 4.0
	var fh := float(tex.get_height())
	var src := Rect2(f * fw + 6.0, 0, fw - 12.0, fh)
	var h := TILE * fh / (fw - 12.0)
	var n := int(ceil(1080.0 / TILE)) + 1
	for i in n:
		var x := i * TILE
		if i % 2 == 1:
			draw_set_transform(Vector2(x + TILE, y), 0.0, Vector2(-1, 1))
		else:
			draw_set_transform(Vector2(x, y), 0.0, Vector2.ONE)
		# 浪只畫到格子的 85% 高，下面是空的：先裁掉空白，淡出才會落在浪的底
		Art.draw_faded_bottom(self, tex, Rect2(0, -h * 0.5, TILE, h * 0.85), Rect2(src.position, Vector2(src.size.x, fh * 0.85)), a, 0.55)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
