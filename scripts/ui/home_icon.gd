class_name HomeIcon
extends Control
## 首頁兩側功能的圖示（0.11.3）。有 Muse 的 assets/art/home_<id>.png 就畫圖，
## 沒有就畫程式做的代替圖：彩色圓形底＋白色的簡單圖形（地圖、卷軸、信封、獎盃……）。
## 圖示規格見 docs/ART_BATCH6.md。

const COLORS := {
	"stage_list": Color(0.25, 0.62, 0.95), "missions": Color(0.95, 0.62, 0.2), "mail": Color(0.35, 0.75, 0.95),
	"ranking": Color(1.0, 0.78, 0.2), "social": Color(0.45, 0.8, 0.45), "daily": Color(0.95, 0.4, 0.45),
	"raid": Color(0.75, 0.35, 0.95), "shop": Color(1.0, 0.55, 0.3), "hall": Color(0.4, 0.55, 1.0), "dungeons": Color(0.55, 0.45, 0.4),
	"settings": Color(0.55, 0.6, 0.72),
}

var icon_id := "mail"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var tex := Art.texture("home_" + icon_id)
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	if tex:
		draw_texture_rect(tex, Rect2(o, Vector2(s, s)), false)
		return
	var c := size * 0.5
	var r := s * 0.48
	var col: Color = COLORS.get(icon_id, Color(0.5, 0.6, 0.9))
	# 圓形底：深色外框＋主色＋上半亮色（立體感）
	draw_circle(c + Vector2(0, s * 0.03), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, Color(0.12, 0.06, 0.04))
	draw_circle(c, r * 0.9, col.darkened(0.15))
	draw_circle(c + Vector2(0, -r * 0.12), r * 0.78, col)
	draw_circle(c + Vector2(-r * 0.3, -r * 0.42), r * 0.18, Color(1, 1, 1, 0.35))
	var k := s / 100.0
	var w := Color.WHITE
	var d := Color(0.15, 0.08, 0.05)
	draw_set_transform(c, 0.0, Vector2(k, k))
	match icon_id:
		"stage_list":
			draw_colored_polygon(PackedVector2Array([Vector2(-28, -20), Vector2(-10, -26), Vector2(10, -20), Vector2(28, -26), Vector2(28, 22), Vector2(10, 28), Vector2(-10, 22), Vector2(-28, 28)]), w)
			draw_line(Vector2(-10, -26), Vector2(-10, 22), col.darkened(0.3), 3)
			draw_line(Vector2(10, -20), Vector2(10, 28), col.darkened(0.3), 3)
			draw_circle(Vector2(4, -6), 8, Color(0.95, 0.25, 0.25))
			draw_colored_polygon(PackedVector2Array([Vector2(-3, -2), Vector2(11, -2), Vector2(4, 12)]), Color(0.95, 0.25, 0.25))
		"missions":
			draw_rect(Rect2(-22, -28, 44, 56), w)
			for i in 3:
				draw_line(Vector2(-12, -14 + i * 14), Vector2(14, -14 + i * 14), col.darkened(0.35), 4)
			draw_polyline(PackedVector2Array([Vector2(-30, 2), Vector2(-20, 14), Vector2(4, -14)]), Color(0.2, 0.75, 0.3), 7)
		"settings":
			# 齒輪：8 個齒＋中間的洞
			var pts := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				var rr := 30.0 if (i % 4) < 2 else 22.0
				pts.append(Vector2.RIGHT.rotated(a + TAU / 64.0) * rr)
			draw_colored_polygon(pts, w)
			draw_circle(Vector2.ZERO, 10.0, col)
		"mail":
			draw_rect(Rect2(-30, -20, 60, 42), w)
			draw_polyline(PackedVector2Array([Vector2(-30, -20), Vector2(0, 4), Vector2(30, -20)]), col.darkened(0.35), 4)
			draw_circle(Vector2(0, 4), 7, Color(0.95, 0.3, 0.3))
		"ranking":
			draw_colored_polygon(PackedVector2Array([Vector2(-22, -26), Vector2(22, -26), Vector2(18, -2), Vector2(0, 8), Vector2(-18, -2)]), Color(1.0, 0.95, 0.6))
			draw_arc(Vector2(-22, -16), 9, PI * 0.5, PI * 1.5, 10, Color(1.0, 0.95, 0.6), 4)
			draw_arc(Vector2(22, -16), 9, -PI * 0.5, PI * 0.5, 10, Color(1.0, 0.95, 0.6), 4)
			draw_rect(Rect2(-4, 6, 8, 12), Color(1.0, 0.95, 0.6))
			draw_rect(Rect2(-16, 18, 32, 10), w)
		"social":
			draw_circle(Vector2(-12, -10), 11, w)
			draw_circle(Vector2(14, -6), 10, Color(1, 1, 1, 0.85))
			draw_colored_polygon(PackedVector2Array([Vector2(-30, 26), Vector2(-26, 6), Vector2(2, 6), Vector2(6, 26)]), w)
			draw_colored_polygon(PackedVector2Array([Vector2(4, 26), Vector2(6, 10), Vector2(28, 10), Vector2(32, 26)]), Color(1, 1, 1, 0.85))
		"daily":
			draw_rect(Rect2(-26, -20, 52, 48), w)
			draw_rect(Rect2(-26, -26, 52, 14), Color(0.95, 0.3, 0.3))
			draw_line(Vector2(-14, -32), Vector2(-14, -20), d, 5)
			draw_line(Vector2(14, -32), Vector2(14, -20), d, 5)
			var star := PackedVector2Array()
			for i in 10:
				var rr := 14.0 if i % 2 == 0 else 6.0
				star.append(Vector2(0, 6) + Vector2.from_angle(-PI / 2 + i * PI / 5) * rr)
			draw_colored_polygon(star, Color(1.0, 0.8, 0.2))
		"raid":
			draw_line(Vector2(-24, -26), Vector2(22, 22), w, 7)
			draw_line(Vector2(24, -26), Vector2(-22, 22), w, 7)
			draw_line(Vector2(-6, 18), Vector2(16, 0), Color(1.0, 0.8, 0.3), 6)
			draw_line(Vector2(6, 18), Vector2(-16, 0), Color(1.0, 0.8, 0.3), 6)
		"shop":
			draw_rect(Rect2(-26, -6, 52, 32), w)
			for i in 4:
				draw_colored_polygon(PackedVector2Array([Vector2(-30 + i * 15, -24), Vector2(-15 + i * 15, -24), Vector2(-15 + i * 15, -8), Vector2(-30 + i * 15, -8)]), Color(0.95, 0.3, 0.3) if i % 2 == 0 else w)
			draw_rect(Rect2(-8, 6, 16, 20), col.darkened(0.3))
		"hall":
			draw_rect(Rect2(-24, -14, 48, 40), w)
			for i in 3:
				draw_rect(Rect2(-24 + i * 19, -24, 10, 10), w)
			draw_circle(Vector2(0, 10), 10, col.darkened(0.4))
			draw_rect(Rect2(-10, 10, 20, 16), col.darkened(0.4))
		"dungeons":
			draw_rect(Rect2(-26, -6, 52, 32), Color(0.85, 0.82, 0.78))
			draw_circle(Vector2(0, -6), 26, Color(0.85, 0.82, 0.78))
			draw_circle(Vector2(0, 0), 16, d)
			draw_rect(Rect2(-16, 0, 32, 26), d)
			draw_circle(Vector2(-6, 6), 3, Color(1.0, 0.8, 0.2))
			draw_circle(Vector2(6, 6), 3, Color(1.0, 0.8, 0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
