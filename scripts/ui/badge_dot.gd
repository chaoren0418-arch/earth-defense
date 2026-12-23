class_name BadgeDot
extends Control
## 紅點（第十二批 D `ui_badge_dot`）：有新東西、可以領。count > 0 顯示紅點和數字，0 就藏起來。
## 沒有圖時畫程式的紅圓點。

var count := 0:
	set(v):
		count = v
		visible = v > 0
		if _label:
			_label.text = str(v) if v < 100 else "99+"
		queue_redraw()

var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = UiKit.label(self, "", Rect2(Vector2.ZERO, size), 22, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color(0.45, 0.02, 0.05))
	_label.add_theme_constant_override("outline_size", 6)
	resized.connect(_fit)
	_fit()
	count = count


func _fit() -> void:
	if _label:
		_label.position = Vector2.ZERO
		_label.size = size


func _draw() -> void:
	var d := minf(size.x, size.y)
	var c := size * 0.5
	# 圖的紅圓直徑約佔 44/64，放大一點讓數字塞得下
	if Art.draw_centered(self, "ui_badge_dot", Vector2(d, d) * 1.35, Color.WHITE, c):
		return
	draw_circle(c, d * 0.48, Color(0.55, 0.04, 0.08))
	draw_circle(c, d * 0.42, Color(0.95, 0.2, 0.25))
	draw_circle(c + Vector2(-d * 0.14, -d * 0.14), d * 0.08, Color(1, 1, 1, 0.6))
