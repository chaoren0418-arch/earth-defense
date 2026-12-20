class_name ShowcaseGlow
extends Control
## 展示台光效（武器頁、寵物頁的大圖後面）：一圈慢慢轉的光芒 + 柔和的圓形光暈 + 地面的橢圓光盤。
## color 用稀有度或屬性的顏色；strength 0~1（金、紫比較亮）。只畫光，不吃滑鼠。

var color := Color(1.0, 0.8, 0.3)
var strength := 0.7
var rays := true
var floor_disc := true
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	if floor_disc:
		# 地面光盤：壓扁的同心橢圓，越外面越淡
		draw_set_transform(Vector2(c.x, size.y * 0.9), 0.0, Vector2(1.0, 0.28))
		for i in 6:
			var k := 1.0 - i * 0.15
			draw_circle(Vector2.ZERO, r * 0.78 * k, Color(color, 0.05 + 0.05 * strength))
		draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 48, Color(color, 0.55 * strength), 6.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 柔和光暈
	for i in 8:
		var k := 1.0 - i * 0.11
		draw_circle(c, r * k, Color(color, 0.025 + 0.02 * strength))
	# 旋轉光芒
	if rays:
		var n := 12
		var a0 := _t * 0.35
		for i in n:
			var a := a0 + i * TAU / n
			var w := 0.09
			var pts := PackedVector2Array([c, c + Vector2.from_angle(a - w) * r, c + Vector2.from_angle(a + w) * r])
			var cols := PackedColorArray([Color(color, 0.32 * strength), Color(color, 0.0), Color(color, 0.0)])
			draw_polygon(pts, cols)
	# 中心亮點
	var pulse := 0.5 + 0.5 * sin(_t * 2.2)
	draw_circle(c, r * 0.32, Color(1, 1, 1, (0.05 + 0.05 * pulse) * strength))
