class_name ResultFx
extends Control
## 結算框後面的特效（0.13.5）：過關是轉動的金光＋落下的彩紙；失守是四周一圈暗紅慢慢呼吸。
## 放在遮罩和結算框中間，不擋點擊；遊戲暫停時照樣動（HUD 是 PROCESS_MODE_ALWAYS）。

const PAPERS := 46
const COLORS := [Color(1.0, 0.8, 0.25), Color(1.0, 0.35, 0.4), Color(0.35, 0.75, 1.0), Color(0.45, 0.95, 0.5), Color(0.8, 0.5, 1.0)]

## ""：不畫；"win"：過關；"lose"：失守
var mode := "":
	set(v):
		if v != mode:
			mode = v
			_t = 0.0
		visible = v != ""
		queue_redraw()
var center := Vector2(540, 575)
var _t := 0.0
var _papers: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in PAPERS:
		_papers.append({"x": rng.randf_range(20.0, 1060.0), "y": rng.randf_range(-900.0, 0.0), "v": rng.randf_range(420.0, 760.0),
			"sway": rng.randf_range(20.0, 60.0), "ph": rng.randf_range(0.0, TAU), "spin": rng.randf_range(3.0, 8.0),
			"s": rng.randf_range(12.0, 22.0), "c": COLORS[i % COLORS.size()]})


func _process(delta: float) -> void:
	if mode == "":
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var a := clampf(_t / 0.3, 0.0, 1.0)
	if mode == "win":
		var rays := Art.texture("reward_rays")
		if rays:
			var s := 1700.0 * (0.8 + 0.2 * a)
			draw_set_transform(center, _t * 0.25, Vector2.ONE)
			draw_texture_rect(rays, Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(1.0, 0.86, 0.45, 0.85 * a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for p in _papers:
			var y := float(p["y"]) + float(p["v"]) * _t
			if y < -40.0 or y > 1960.0:
				continue
			var x := float(p["x"]) + sin(_t * 2.2 + float(p["ph"])) * float(p["sway"])
			var w := float(p["s"]) * cos(_t * float(p["spin"]) + float(p["ph"]))
			draw_set_transform(Vector2(x, y), sin(_t * 3.0 + float(p["ph"])) * 0.6, Vector2.ONE)
			draw_rect(Rect2(-absf(w), -float(p["s"]) * 0.7, maxf(2.0, absf(w) * 2.0), float(p["s"]) * 1.4), p["c"])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif mode == "lose":
		var k := (0.24 + 0.07 * sin(_t * 2.4)) * a
		var edge := Color(0.75, 0.05, 0.08, k)
		var none := Color(0.75, 0.05, 0.08, 0.0)
		var w := size.x
		var h := size.y
		var d := 330.0
		for q in [
			[Vector2(0, 0), Vector2(w, 0), Vector2(w - d * 0.5, d), Vector2(d * 0.5, d)],
			[Vector2(w, h), Vector2(0, h), Vector2(d * 0.5, h - d), Vector2(w - d * 0.5, h - d)],
			[Vector2(0, h), Vector2(0, 0), Vector2(d * 0.5, d), Vector2(d * 0.5, h - d)],
			[Vector2(w, 0), Vector2(w, h), Vector2(w - d * 0.5, h - d), Vector2(w - d * 0.5, d)],
		]:
			draw_polygon(PackedVector2Array(q), PackedColorArray([edge, edge, none, none]))
