class_name SpeedIcon
extends Control
## 0.12 戰鬥加速按鈕的圖示：有 Muse 的 battle_speed_<1|2|3>.png（或通用的 battle_speed.png）就用圖，
## 沒有就畫代替圖：綠色圓形的小妖怪頭（兩隻角、眼睛），倍數越高眼睛旁的速度線越多。圖裡沒有字。

var speed := 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var tex := Art.texture("battle_speed_%d" % speed)
	if tex == null:
		tex = Art.texture("battle_speed")
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	var col: Color = [Color(0.45, 0.78, 0.35), Color(0.95, 0.72, 0.2), Color(1.0, 0.42, 0.3)][clampi(speed - 1, 0, 2)]
	# 兩隻小角
	for sx in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([c + Vector2(sx * r * 0.55, -r * 0.55), c + Vector2(sx * r * 0.85, -r * 1.0), c + Vector2(sx * r * 0.25, -r * 0.78)]), col.darkened(0.45))
	draw_circle(c + Vector2(0, r * 0.06), r * 0.9, Color(0, 0, 0, 0.35))
	draw_circle(c, r * 0.86, col.darkened(0.5))
	draw_circle(c, r * 0.78, col)
	draw_circle(c + Vector2(-r * 0.2, -r * 0.28), r * 0.18, col.lightened(0.45))
	# 眼睛
	for sx in [-1.0, 1.0]:
		draw_circle(c + Vector2(sx * r * 0.3, -r * 0.02), r * 0.17, Color.WHITE)
		draw_circle(c + Vector2(sx * r * 0.3 + r * 0.05, r * 0.0), r * 0.09, Color(0.1, 0.08, 0.1))
	# 嘴巴
	draw_arc(c + Vector2(0, r * 0.22), r * 0.22, 0.25, PI - 0.25, 12, Color(0.15, 0.1, 0.08), 3.0)
	# 速度線（倍數越高越多）
	for k in speed - 1:
		var y := c.y - r * 0.35 + k * r * 0.35
		draw_line(Vector2(c.x - r * 1.05, y), Vector2(c.x - r * 0.7, y), Color(1, 1, 1, 0.9), 5.0)
