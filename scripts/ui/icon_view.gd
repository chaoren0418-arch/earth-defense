class_name IconView
extends Control
## 小圖示：有 assets/art/<art_id>.png 就畫圖，沒有就依種類畫一個簡單的 Q 版圖形（金幣、寶石、體力、券、碎片、寶箱、蛋…）。

var art_id := ""
var fallback := Color.WHITE


func _draw() -> void:
	var tex := Art.texture(art_id)
	var r := Rect2(Vector2.ZERO, size)
	if tex:
		var s := minf(size.x, size.y)
		draw_texture_rect(tex, Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)), false)
		return
	var c := size * 0.5
	var rad := minf(size.x, size.y) * 0.42
	var ol := Color(0.06, 0.07, 0.15)
	match art_id:
		"icon_gold":
			draw_circle(c, rad + 3, ol)
			draw_circle(c, rad, Color(1.0, 0.8, 0.25))
			draw_circle(c, rad * 0.62, Color(1.0, 0.9, 0.5))
		"icon_gem":
			var pts := PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, -rad * 0.2), c + Vector2(0, rad), c + Vector2(-rad, -rad * 0.2)])
			draw_colored_polygon(pts, Color(0.45, 0.88, 1.0))
			draw_polyline(pts + PackedVector2Array([pts[0]]), ol, 3.0)
		"icon_energy":
			var pts := PackedVector2Array([c + Vector2(rad * 0.2, -rad), c + Vector2(-rad * 0.6, rad * 0.15), c + Vector2(-rad * 0.05, rad * 0.15), c + Vector2(-rad * 0.2, rad), c + Vector2(rad * 0.6, -rad * 0.15), c + Vector2(rad * 0.05, -rad * 0.15)])
			draw_colored_polygon(pts, Color(0.7, 1.0, 0.4))
		"icon_ticket":
			draw_rect(Rect2(c - Vector2(rad, rad * 0.6), Vector2(rad * 2, rad * 1.2)), Color(1.0, 0.6, 0.8))
			draw_circle(c, rad * 0.25, Color(1.0, 0.9, 0.95))
		"icon_shard":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad * 0.6, 0), c + Vector2(0, rad), c + Vector2(-rad * 0.6, 0)]), Color(0.75, 0.55, 1.0))
		"ui_check", "ui_info", "ui_offline", "ui_finger", "ui_sound", "ui_music", "ui_vibration", "ui_shake", "ui_number", "ui_globe":
			_draw_ui(art_id, c, rad, ol)
		_:
			if art_id.begins_with("item_egg"):
				draw_circle(c + Vector2(0, rad * 0.1), rad * 0.85, ol)
				draw_circle(c + Vector2(0, rad * 0.1), rad * 0.78, Color(0.98, 0.96, 0.88))
				draw_circle(c + Vector2(-rad * 0.3, -rad * 0.1), rad * 0.18, fallback)
				draw_circle(c + Vector2(rad * 0.3, rad * 0.3), rad * 0.15, fallback)
			elif art_id.begins_with("item_chest") or art_id == "item_progress_chest":
				var box := Rect2(c - Vector2(rad, rad * 0.7), Vector2(rad * 2, rad * 1.5))
				draw_rect(box.grow(3), ol)
				draw_rect(box, fallback.darkened(0.25))
				draw_rect(Rect2(box.position, Vector2(box.size.x, box.size.y * 0.4)), fallback)
				draw_rect(Rect2(c - Vector2(rad * 0.15, rad * 0.15), Vector2(rad * 0.3, rad * 0.3)), Color(1.0, 0.9, 0.4))
			elif art_id.begins_with("tab_") or art_id.begins_with("dungeon_") or art_id.begins_with("equip_") or art_id.begins_with("item_pack") or art_id == "item_gear":
				_draw_symbol(art_id.get_slice("_", 1) if not art_id.begins_with("item_") else art_id.trim_prefix("item_"), c, rad, ol)
			else:
				draw_circle(c, rad, fallback)


## 分頁、副本、裝備部位、禮包的簡單圖形（美術圖還沒來之前用）。
func _draw_symbol(kind: String, c: Vector2, rad: float, ol: Color) -> void:
	var col := fallback
	match kind:
		"shop":  # 購物袋
			var bag := Rect2(c + Vector2(-rad * 0.8, -rad * 0.35), Vector2(rad * 1.6, rad * 1.3))
			draw_rect(bag.grow(3), ol)
			draw_rect(bag, Color(1.0, 0.75, 0.3))
			draw_arc(c + Vector2(0, -rad * 0.35), rad * 0.42, PI, TAU, 16, ol, 7.0)
			draw_arc(c + Vector2(0, -rad * 0.35), rad * 0.42, PI, TAU, 16, Color(1.0, 0.9, 0.6), 4.0)
			draw_circle(c + Vector2(0, rad * 0.3), rad * 0.18, Color(1.0, 0.95, 0.7))
		"character":  # 人頭和肩膀
			draw_circle(c + Vector2(0, rad * 0.55), rad * 0.85 + 3, ol)
			draw_circle(c + Vector2(0, rad * 0.55), rad * 0.85, Color(0.35, 0.6, 1.0))
			draw_circle(c + Vector2(0, -rad * 0.3), rad * 0.5 + 3, ol)
			draw_circle(c + Vector2(0, -rad * 0.3), rad * 0.5, Color(1.0, 0.86, 0.72))
			draw_arc(c + Vector2(0, -rad * 0.38), rad * 0.5, PI, TAU, 16, Color(0.45, 0.3, 0.2), rad * 0.3)
		"pets":  # 腳掌
			var paw := Color(1.0, 0.6, 0.7)
			draw_circle(c + Vector2(0, rad * 0.3), rad * 0.5 + 3, ol)
			draw_circle(c + Vector2(0, rad * 0.3), rad * 0.5, paw)
			for k in 4:
				var a := -PI * 0.5 + (k - 1.5) * 0.55
				var p := c + Vector2(0, rad * 0.1) + Vector2(cos(a), sin(a)) * rad * 0.78
				draw_circle(p, rad * 0.2 + 3, ol)
				draw_circle(p, rad * 0.2, paw)
		"battle":  # 交叉的劍
			for sgn in [-1.0, 1.0]:
				var a := c + Vector2(-rad * 0.8 * sgn, rad * 0.8)
				var b := c + Vector2(rad * 0.75 * sgn, -rad * 0.75)
				draw_line(a, b, ol, rad * 0.32)
				draw_line(a, b, Color(0.85, 0.92, 1.0), rad * 0.2)
				var g := a.lerp(b, 0.25)
				var n := Vector2(1, sgn).normalized() * rad * 0.3
				draw_line(g - n, g + n, Color(1.0, 0.75, 0.3), rad * 0.16)
		"weapons":  # 砲管
			var body := Rect2(c + Vector2(-rad * 0.9, -rad * 0.25), Vector2(rad * 1.5, rad * 0.5))
			draw_rect(body.grow(3), ol)
			draw_rect(body, Color(0.75, 0.8, 0.9))
			draw_rect(Rect2(c + Vector2(-rad * 0.6, 0), Vector2(rad * 0.4, rad * 0.8)), Color(0.5, 0.55, 0.7))
			draw_circle(c + Vector2(rad * 0.7, 0), rad * 0.18, Color(1.0, 0.6, 0.3))
		"events":  # 旗子
			draw_line(c + Vector2(-rad * 0.6, rad), c + Vector2(-rad * 0.6, -rad), ol, 8.0)
			draw_line(c + Vector2(-rad * 0.6, rad), c + Vector2(-rad * 0.6, -rad), Color(0.9, 0.9, 1.0), 4.0)
			var flag := PackedVector2Array([c + Vector2(-rad * 0.55, -rad), c + Vector2(rad * 0.9, -rad * 0.6), c + Vector2(-rad * 0.55, -rad * 0.15)])
			draw_colored_polygon(flag, Color(1.0, 0.4, 0.4))
			draw_polyline(flag + PackedVector2Array([flag[0]]), ol, 3.0)
		"gold":
			draw_circle(c, rad + 3, ol)
			draw_circle(c, rad, Color(1.0, 0.8, 0.25))
			draw_circle(c, rad * 0.62, Color(1.0, 0.9, 0.5))
		"shard":
			var pts := PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad * 0.6, -rad * 0.1), c + Vector2(rad * 0.2, rad), c + Vector2(-rad * 0.5, rad * 0.5), c + Vector2(-rad * 0.6, -rad * 0.3)])
			draw_colored_polygon(pts, Color(0.6, 0.7, 1.0))
			draw_polyline(pts + PackedVector2Array([pts[0]]), ol, 3.0)
		"egg":
			draw_circle(c + Vector2(0, rad * 0.1), rad * 0.85, ol)
			draw_circle(c + Vector2(0, rad * 0.1), rad * 0.78, Color(0.98, 0.96, 0.88))
			draw_circle(c + Vector2(-rad * 0.3, -rad * 0.1), rad * 0.18, Color(0.5, 0.85, 0.5))
			draw_circle(c + Vector2(rad * 0.3, rad * 0.3), rad * 0.15, Color(0.5, 0.85, 0.5))
		"gear", "helmet":
			draw_arc(c + Vector2(0, rad * 0.2), rad * 0.8, PI, TAU, 24, ol, rad * 0.9)
			draw_arc(c + Vector2(0, rad * 0.2), rad * 0.75, PI, TAU, 24, col if kind == "helmet" else Color(0.75, 0.8, 0.95), rad * 0.8)
			draw_rect(Rect2(c + Vector2(-rad * 0.9, rad * 0.15), Vector2(rad * 1.8, rad * 0.25)), Color(1.0, 0.8, 0.3))
		"armor":
			var pts := PackedVector2Array([c + Vector2(-rad * 0.8, -rad * 0.7), c + Vector2(rad * 0.8, -rad * 0.7), c + Vector2(rad * 0.7, rad * 0.3), c + Vector2(0, rad), c + Vector2(-rad * 0.7, rad * 0.3)])
			draw_colored_polygon(pts, col)
			draw_polyline(pts + PackedVector2Array([pts[0]]), ol, 4.0)
		"gloves":
			draw_rect(Rect2(c + Vector2(-rad * 0.5, -rad * 0.4), Vector2(rad, rad * 1.2)), col)
			for k in 3:
				draw_rect(Rect2(c + Vector2(-rad * 0.5 + k * rad * 0.34, -rad * 0.85), Vector2(rad * 0.28, rad * 0.5)), col)
			draw_rect(Rect2(c + Vector2(rad * 0.45, -rad * 0.15), Vector2(rad * 0.3, rad * 0.45)), col)
		"boots":
			draw_rect(Rect2(c + Vector2(-rad * 0.5, -rad * 0.8), Vector2(rad * 0.6, rad * 1.3)), col)
			draw_rect(Rect2(c + Vector2(-rad * 0.5, rad * 0.3), Vector2(rad * 1.3, rad * 0.45)), col)
			draw_rect(Rect2(c + Vector2(-rad * 0.55, rad * 0.7), Vector2(rad * 1.4, rad * 0.12)), ol)
		_:  # 禮包：蝴蝶結禮盒
			var box := Rect2(c - Vector2(rad * 0.85, rad * 0.55), Vector2(rad * 1.7, rad * 1.4))
			draw_rect(box.grow(3), ol)
			draw_rect(box, col)
			draw_rect(Rect2(c + Vector2(-rad * 0.12, -rad * 0.55), Vector2(rad * 0.24, rad * 1.4)), Color(1.0, 0.9, 0.5))
			draw_rect(Rect2(c + Vector2(-rad * 0.95, -rad * 0.8), Vector2(rad * 1.9, rad * 0.3)), col.lightened(0.2))
			draw_circle(c + Vector2(-rad * 0.25, -rad * 0.85), rad * 0.22, Color(1.0, 0.9, 0.5))
			draw_circle(c + Vector2(rad * 0.25, -rad * 0.85), rad * 0.22, Color(1.0, 0.9, 0.5))


## 0.13 介面小圖示（打勾、說明、斷線、手指、喇叭、音符、手機震動…），Muse 第十四批的圖到之前用。
func _draw_ui(kind: String, c: Vector2, rad: float, ol: Color) -> void:
	var w := Color.WHITE
	var k := rad / 40.0
	match kind:
		"ui_check":
			var pts := PackedVector2Array([c + Vector2(-30, 2) * k, c + Vector2(-8, 26) * k, c + Vector2(32, -24) * k])
			draw_polyline(pts, ol, 26 * k)
			draw_polyline(pts, Color(0.35, 0.95, 0.45), 15 * k)
		"ui_info":
			draw_circle(c, rad + 3, ol)
			draw_circle(c, rad, Color(0.25, 0.55, 1.0))
			draw_arc(c, rad * 0.94, 0, TAU, 40, Color(1, 1, 1, 0.85), 4 * k)
			draw_circle(c + Vector2(0, -18) * k, 6.5 * k, w)
			draw_line(c + Vector2(0, -4) * k, c + Vector2(0, 22) * k, w, 11 * k)
		"ui_offline":
			for i in 3:
				var r2 := (14.0 + i * 15.0) * k
				draw_arc(c + Vector2(0, 22) * k, r2, -PI * 0.78, -PI * 0.22, 20, ol, 14 * k)
				draw_arc(c + Vector2(0, 22) * k, r2, -PI * 0.78, -PI * 0.22, 20, Color(0.6, 0.68, 0.9), 8 * k)
			draw_circle(c + Vector2(0, 24) * k, 7 * k, Color(0.6, 0.68, 0.9))
			draw_line(c + Vector2(-28, -28) * k, c + Vector2(28, 32) * k, ol, 14 * k)
			draw_line(c + Vector2(-28, -28) * k, c + Vector2(28, 32) * k, Color(1.0, 0.35, 0.35), 8 * k)
		"ui_finger":
			for pass_i in 2:
				var g := 5.0 * k if pass_i == 0 else 0.0
				var col := ol if pass_i == 0 else Color(1.0, 0.86, 0.72)
				draw_line(c + Vector2(-4, -30) * k, c + Vector2(-4, 12) * k, col, 15 * k + g * 2)
				draw_circle(c + Vector2(-4, -30) * k, 7.5 * k + g, col)
				for j in 3:
					draw_circle(c + Vector2(9 + j * 9, -2 + j * 3) * k, 8 * k + g, col)
				draw_circle(c + Vector2(8, 18) * k, 19 * k + g, col)
				draw_line(c + Vector2(-22, 6) * k, c + Vector2(-2, 22) * k, col, 12 * k + g * 2)
		"ui_sound":
			var body := PackedVector2Array([c + Vector2(-32, -10) * k, c + Vector2(-16, -10) * k, c + Vector2(4, -28) * k, c + Vector2(4, 28) * k, c + Vector2(-16, 10) * k, c + Vector2(-32, 10) * k])
			draw_colored_polygon(body, w)
			draw_polyline(body + PackedVector2Array([body[0]]), ol, 4 * k)
			for i in 2:
				draw_arc(c + Vector2(6, 0) * k, (14 + i * 13) * k, -0.75, 0.75, 14, w, 6 * k)
		"ui_music":
			draw_line(c + Vector2(-12, 20) * k, c + Vector2(-12, -26) * k, w, 6 * k)
			draw_line(c + Vector2(22, 12) * k, c + Vector2(22, -32) * k, w, 6 * k)
			draw_line(c + Vector2(-14, -24) * k, c + Vector2(24, -32) * k, w, 11 * k)
			draw_circle(c + Vector2(-21, 22) * k, 12 * k, w)
			draw_circle(c + Vector2(13, 14) * k, 12 * k, w)
		"ui_vibration":
			draw_rect(Rect2(c + Vector2(-14, -28) * k, Vector2(28, 56) * k), w)
			draw_rect(Rect2(c + Vector2(-9, -20) * k, Vector2(18, 34) * k), Color(0.2, 0.3, 0.6))
			for sg in [-1.0, 1.0]:
				draw_arc(c, 27 * k, -0.6 if sg > 0 else PI - 0.6, 0.6 if sg > 0 else PI + 0.6, 12, w, 5 * k)
				draw_arc(c, 38 * k, -0.5 if sg > 0 else PI - 0.5, 0.5 if sg > 0 else PI + 0.5, 12, w, 5 * k)
		"ui_shake":
			draw_rect(Rect2(c + Vector2(-26, -20) * k, Vector2(52, 40) * k), w, false, 6 * k)
			for sg in [-1.0, 1.0]:
				draw_polyline(PackedVector2Array([c + Vector2(34 * sg, -20) * k, c + Vector2(40 * sg, -8) * k, c + Vector2(32 * sg, 4) * k, c + Vector2(40 * sg, 18) * k]), w, 5 * k)
			draw_line(c + Vector2(-10, 0) * k, c + Vector2(10, 0) * k, w, 6 * k)
		"ui_number":
			var pts := PackedVector2Array()
			for i in 20:
				pts.append(c + Vector2.from_angle(TAU * i / 20.0) * (38.0 if i % 2 == 0 else 26.0) * k)
			draw_colored_polygon(pts, Color(1.0, 0.8, 0.25))
			draw_line(c + Vector2(0, -16) * k, c + Vector2(0, 16) * k, Color(0.55, 0.1, 0.05), 9 * k)
			draw_line(c + Vector2(-9, -9) * k, c + Vector2(0, -16) * k, Color(0.55, 0.1, 0.05), 8 * k)
		"ui_globe":
			draw_circle(c, rad + 3, ol)
			draw_circle(c, rad, Color(0.3, 0.7, 1.0))
			draw_arc(c, rad * 0.95, 0, TAU, 40, w, 4 * k)
			draw_line(c + Vector2(-38, 0) * k, c + Vector2(38, 0) * k, w, 4 * k)
			draw_line(c + Vector2(0, -38) * k, c + Vector2(0, 38) * k, w, 4 * k)
			for sx in [0.5]:
				var e := PackedVector2Array()
				for i in 33:
					e.append(c + Vector2(cos(TAU * i / 32.0) * rad * sx, sin(TAU * i / 32.0) * rad * 0.95))
				draw_polyline(e, w, 4 * k)
