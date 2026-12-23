class_name SkillBolt
extends Node2D
## 0.13 指揮官技能的飛行招式（烈焰彈、天風斬）：直線飛出畫面，穿過的怪各打一次。

var art_id := ""
var frames := 4
var art_w := 240.0
var hit_w := 140.0
var dir := Vector2.UP
var speed := 1600.0
var rotate_art := false
## 飛行中循環播的格（空的＝全部 4 格）；glow＝後面墊一團光（招式的份量）。
var frame_seq: Array = []
var glow := Color(0, 0, 0, 0)
## 光的中心（相對於招式圖中心，畫面像素）和半徑；core＞0 時中心再墊一團實心的亮色（補火球中間半透明的地方）。
var glow_at := Vector2.ZERO
var glow_r := 120.0
var core := 0.0
var tint := Color.WHITE
static var _soft: GradientTexture2D


## 柔邊的圓形漸層（中心不透明、邊緣完全透明），整個專案共用一張。
static func soft_circle() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft
var on_hit: Callable
var _t := 0.0
var _hit: Dictionary = {}


func _ready() -> void:
	z_index = 4
	if rotate_art:
		rotation = dir.angle() + PI * 0.5


func _physics_process(delta: float) -> void:
	_t += delta
	position += dir * speed * delta
	var ch: Chain = Battle.current.chain if Battle.current else null
	if ch:
		for c in ch.cells_near(position, hit_w * 0.5 + 40.0):
			var id := c.get_instance_id()
			if _hit.has(id) or not c.is_targetable():
				continue
			_hit[id] = true
			if on_hit.is_valid():
				on_hit.call(c)
	if position.y < -300 or position.x < -300 or position.x > 1380:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var pulse := 1.0 + 0.06 * sin(_t * 30.0)
	if glow.a > 0.0:
		var tex := soft_circle()
		var r := glow_r * pulse
		draw_texture_rect(tex, Rect2(glow_at - Vector2(r, r), Vector2(r, r) * 2.0), false, glow)
		if core > 0.0:
			var cr := r * core
			draw_texture_rect(tex, Rect2(glow_at - Vector2(cr, cr), Vector2(cr, cr) * 2.0), false, Color(1.0, 0.68, 0.18, 1.0))
	var f := Art.sheet_frame(frames, _t / 0.4, true)
	if not frame_seq.is_empty():
		f = int(frame_seq[int(_t / 0.09) % frame_seq.size()])
	if not Art.draw_sheet(self, art_id, frames, f, Vector2.ZERO, art_w * pulse, tint):
		draw_circle(Vector2.ZERO, hit_w * 0.5, Color(1, 0.6, 0.2, 0.6))
