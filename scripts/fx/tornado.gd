class_name Tornado
extends Node2D
## 龍捲風：從一條鏈的鏈頭沿著路線往後捲，經過的每一隻怪受傷一次，並把那條鏈往回推一點。

var chain: Chain
var track := 0
var damage := 40.0
var damage_type := "kinetic"
var source: Dictionary = {}
var distance := 1400.0
var speed := 1100.0
var knock := 0.8

var _s := 0.0  # 目前在路線上的位置（距離起點）
var _start := 0.0
var _hit := {}
var _t := 0.0


func _ready() -> void:
	if chain == null or track >= chain.tracks.size():
		queue_free()
		return
	var t := chain.tracks[track]
	_start = minf(t.head, t.length)
	_s = _start
	position = t.curve.sample_baked(_s)


func _physics_process(delta: float) -> void:
	_t += delta
	if chain == null or track >= chain.tracks.size():
		queue_free()
		return
	var t := chain.tracks[track]
	_s -= speed * delta
	if _start - _s > distance or _s < 0.0:
		queue_free()
		return
	position = t.curve.sample_baked(clampf(_s, 0.0, t.length))
	for c in t.cells:
		if not is_instance_valid(c) or not c.is_targetable():
			continue
		var id := c.get_instance_id()
		if _hit.has(id):
			continue
		if absf(c.progress - _s) < 60.0:
			_hit[id] = true
			c.take_damage(damage, damage_type, source)
			chain.pull_back(track, knock)
	queue_redraw()


func _draw() -> void:
	# 0.12.6：風神戟的龍捲風圖（第十一批 wfx_tornado，4 格旋轉循環）
	if Art.draw_sheet(self, "wfx_tornado", 4, Art.sheet_frame(4, _t / 0.4, true), Vector2(0, -60), 170.0):
		return
	for k in 5:
		var y := -10.0 - k * 22.0
		var w := 26.0 + k * 12.0
		var a := _t * 14.0 + k
		draw_arc(Vector2(sin(a) * 6.0, y), w, 0.0, TAU, 20, Color(0.85, 0.97, 0.95, 0.75 - k * 0.1), 5.0)
	draw_circle(Vector2(0, 0), 18.0, Color(1, 1, 1, 0.35))
