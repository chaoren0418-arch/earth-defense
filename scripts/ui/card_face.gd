class_name CardFace
extends Control
## 戰鬥寶箱三選一的卡面（第九階段）：深色卡身 + 稀有度顏色的漸層、上方稀有度緞帶、中間發光的徽章、
## 金色和紫色卡多一圈光芒與閃點。有 Muse 的 card_frame_<稀有度>.png 時，外框改用圖（卡身仍由程式畫，文字也由程式疊上去）。

var rarity := "green"
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if rarity == "gold" or rarity == "purple":
		queue_redraw()


func _draw() -> void:
	var c := SkillDB.rarity_color(rarity)
	var w := size.x
	var h := size.y
	var r := 26.0
	# 外發光（高稀有度）
	if rarity == "gold" or rarity == "purple" or rarity == "red":
		var glow := 0.25 + 0.12 * sin(_t * 3.0)
		for k in 3:
			var g := 6.0 + k * 7.0
			_round_rect(Rect2(-g, -g, w + g * 2, h + g * 2), r + g, Color(c.r, c.g, c.b, glow / (k + 1)))
	# 卡身：上淺下深的漸層
	var top := c.darkened(0.45)
	var bottom := Color(0.06, 0.07, 0.15)
	var steps := 12
	for i in steps:
		var y0 := h * i / steps
		var y1 := h * (i + 1) / steps
		var col := top.lerp(bottom, float(i) / (steps - 1))
		if i == 0:
			_round_rect_top(Rect2(0, y0, w, y1 - y0 + 1), r, col)
		elif i == steps - 1:
			_round_rect_bottom(Rect2(0, y0, w, y1 - y0), r, col)
		else:
			draw_rect(Rect2(0, y0, w, y1 - y0 + 1), col)
	# 中間的光芒（徽章後面）
	var center := Vector2(w * 0.5, 135.0)
	var rays := 12
	for i in rays:
		var a := TAU * i / rays + _t * 0.4
		var p1 := center + Vector2.RIGHT.rotated(a - 0.09) * 150.0
		var p2 := center + Vector2.RIGHT.rotated(a + 0.09) * 150.0
		draw_colored_polygon(PackedVector2Array([center, p1, p2]), Color(c.r, c.g, c.b, 0.10))
	draw_circle(center, 92.0, Color(c.r, c.g, c.b, 0.18))
	draw_circle(center, 80.0, Color(0, 0, 0, 0.25))
	# 下半部說明區的底板
	_round_rect(Rect2(14, 340, w - 28, h - 354), 18.0, Color(0, 0, 0, 0.34))
	# 上方稀有度緞帶
	var rib := PackedVector2Array([Vector2(w * 0.18, 10), Vector2(w * 0.82, 10), Vector2(w * 0.76, 52), Vector2(w * 0.24, 52)])
	draw_colored_polygon(rib, c.darkened(0.15))
	draw_polyline(PackedVector2Array([rib[0], rib[1], rib[2], rib[3], rib[0]]), c.lightened(0.4), 2.0)
	# 外框：有圖用圖，沒有就畫兩層邊
	var frame := Art.texture("card_frame_" + rarity)
	if frame:
		draw_texture_rect(frame, Rect2(Vector2.ZERO, size), false)
	else:
		_round_outline(Rect2(0, 0, w, h), r, c, 7.0 if rarity == "gold" or rarity == "purple" else 5.0)
		_round_outline(Rect2(9, 9, w - 18, h - 18), r - 8.0, Color(c.r, c.g, c.b, 0.35), 2.0)
		# 四個角的小寶石
		for p in [Vector2(18, 18), Vector2(w - 18, 18), Vector2(18, h - 18), Vector2(w - 18, h - 18)]:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0)]), c.lightened(0.3))
	# 閃點
	if rarity == "gold" or rarity == "purple":
		for i in 6:
			var k := fmod(_t * 0.6 + i / 6.0, 1.0)
			var p := Vector2(w * (0.12 + 0.76 * fmod(i * 0.37, 1.0)), h * (0.36 - 0.3 * k))  # 只在圖的附近飄，不要飄到字旁邊（看起來像標點）
			var a := sin(k * PI)
			draw_circle(p, 3.0 + 2.0 * a, Color(1, 1, 0.85, 0.8 * a))


func _round_rect(rect: Rect2, radius: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	draw_style_box(sb, rect)


func _round_rect_top(rect: Rect2, radius: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = int(radius)
	sb.corner_radius_top_right = int(radius)
	draw_style_box(sb, rect)


func _round_rect_bottom(rect: Rect2, radius: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_bottom_left = int(radius)
	sb.corner_radius_bottom_right = int(radius)
	draw_style_box(sb, rect)


func _round_outline(rect: Rect2, radius: float, col: Color, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = col
	sb.set_border_width_all(int(width))
	sb.set_corner_radius_all(int(radius))
	draw_style_box(sb, rect)
