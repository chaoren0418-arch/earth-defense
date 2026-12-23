class_name OrbitalBeam
extends Node2D
## 軌道雷射：從天上打下來的直立光柱，跟著最危險的怪左右移動，整條直線上的怪都吃傷害（無視岩石）。
## follow_rank = 0 跟著最危險的那隻；1 跟著第二危險（覺醒的第二道）。

var chain: Chain
var width := 70.0
var duration := 1.2
var tick_damage := 5.0
var track_speed := 260.0
var follow_rank := 0
var damage_type := "energy"
var source: Dictionary = {}

var _t := 0.0
var _next_tick := 0.0
const TICK := 0.1


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	if chain == null:
		return
	var targets := chain.cells_from_front()
	if targets.size() > follow_rank:
		var tx: float = targets[follow_rank].position.x
		position.x = move_toward(position.x, tx, track_speed * delta)
	if _t >= _next_tick:
		_next_tick += TICK
		for cell in chain.all_cells():
			if cell.is_targetable() and absf(cell.position.x - position.x) < width * 0.5 + cell.radius * 0.5 \
					and cell.position.y < GameConfig.PLAYER_Y - 60.0:
				cell.take_damage(tick_damage, damage_type, source)
	queue_redraw()


func _draw() -> void:
	var fade := clampf((duration - _t) / 0.2, 0.0, 1.0) * clampf(_t / 0.08, 0.0, 1.0)
	var h := GameConfig.PLAYER_Y - 60.0
	var w := width * (1.0 + 0.08 * sin(_t * 40.0))
	# 0.12.6：雷霆神錘的雷柱圖（第十一批 wfx_orbital，4 格循環），拉長到整條光柱
	var tex := Art.texture("wfx_orbital")
	if tex:
		var fw := tex.get_width() / 4.0
		var f := Art.sheet_frame(4, _t / 0.32, true)
		var bw := w * 2.6
		draw_texture_rect_region(tex, Rect2(-bw * 0.5, -position.y, bw, h + w * 0.6), Rect2(f * fw, 0, fw, tex.get_height()), Color(1, 1, 1, fade))
		return
	draw_rect(Rect2(-w * 0.5, -position.y, w, h), Color(1.0, 0.9, 0.4, 0.3 * fade))
	draw_rect(Rect2(-w * 0.18, -position.y, w * 0.36, h), Color(1.0, 1.0, 0.85, 0.85 * fade))
	draw_circle(Vector2(0, h - position.y), w * 0.7, Color(1.0, 0.95, 0.6, 0.5 * fade))
