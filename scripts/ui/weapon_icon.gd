class_name WeaponIcon
extends Control
## 武器圖示：有 assets/art/weapon_<id>.png 就畫圖，沒有就畫一個斜放的 Q 版剪影（依類別：弓、十字鏢、刀、長槍、法杖）。

var weapon_id := "cannon"
var dim := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var tint := Color(0.45, 0.45, 0.5) if dim else Color.WHITE
	var tex := Art.texture("weapon_" + weapon_id)
	var s := minf(size.x, size.y)
	if tex:
		draw_texture_rect(tex, Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)), false, tint)
		return
	var c := size * 0.5
	var col: Color = WeaponDB.info(weapon_id).get("color", Color.WHITE)
	col = col * tint
	var ol := Color(0.06, 0.07, 0.15)
	var cat := String(Balance.config()["weapons"].get(weapon_id, {}).get("category", "bow"))
	draw_set_transform(c, -PI / 4.0, Vector2.ONE)
	var k := s / 200.0
	var wood := Color(0.6, 0.42, 0.25) * tint
	var steel := Color(0.85, 0.92, 1.0) * tint
	match cat:
		"bow":
			# 弓：弧形弓臂 + 弓弦 + 一支箭
			draw_arc(Vector2(-10, 0) * k, 80 * k, -PI * 0.42, PI * 0.42, 24, ol, 18 * k)
			draw_arc(Vector2(-10, 0) * k, 80 * k, -PI * 0.42, PI * 0.42, 24, col, 10 * k)
			var tip := Vector2(-10, 0) * k + Vector2.from_angle(PI * 0.42) * 80 * k
			draw_line(Vector2(tip.x, -tip.y), tip, Color(1, 1, 1, 0.8) * tint, 3 * k)
			draw_line(Vector2(-20, 0) * k, Vector2(90, 0) * k, wood, 6 * k)
			draw_colored_polygon(PackedVector2Array([Vector2(100, 0) * k, Vector2(80, -10) * k, Vector2(80, 10) * k]), steel)
		"thrown":
			# 暗器：四角十字鏢
			draw_set_transform(c, 0.0, Vector2.ONE)
			var pts := PackedVector2Array()
			for i in 8:
				var r := (70.0 if i % 2 == 0 else 22.0) * k
				pts.append(Vector2.from_angle(i * TAU / 8.0) * r)
			draw_colored_polygon(pts, ol)
			var inner := PackedVector2Array()
			for p in pts:
				inner.append(p * 0.86)
			draw_colored_polygon(inner, col)
			draw_circle(Vector2.ZERO, 12 * k, ol)
		"sword":
			draw_colored_polygon(PackedVector2Array([Vector2(95, 0) * k, Vector2(70, -14) * k, Vector2(-40, -14) * k, Vector2(-40, 14) * k, Vector2(70, 14) * k]), ol)
			draw_colored_polygon(PackedVector2Array([Vector2(88, 0) * k, Vector2(66, -9) * k, Vector2(-36, -9) * k, Vector2(-36, 9) * k, Vector2(66, 9) * k]), steel)
			draw_rect(Rect2(Vector2(-50, -30) * k, Vector2(12, 60) * k), col)
			draw_rect(Rect2(Vector2(-86, -8) * k, Vector2(36, 16) * k), wood)
		"polearm":
			# 長兵：長柄 + 槍頭 + 紅纓
			draw_line(Vector2(-95, 0) * k, Vector2(55, 0) * k, ol, 14 * k)
			draw_line(Vector2(-95, 0) * k, Vector2(55, 0) * k, wood, 8 * k)
			draw_colored_polygon(PackedVector2Array([Vector2(100, 0) * k, Vector2(55, -16) * k, Vector2(45, 0) * k, Vector2(55, 16) * k]), steel)
			draw_circle(Vector2(45, 0) * k, 12 * k, col)
		_:
			# 法杖：木杖 + 發光寶珠
			draw_line(Vector2(-85, 0) * k, Vector2(50, 0) * k, ol, 18 * k)
			draw_line(Vector2(-85, 0) * k, Vector2(50, 0) * k, wood, 10 * k)
			draw_circle(Vector2(66, 0) * k, 34 * k, ol)
			draw_circle(Vector2(66, 0) * k, 28 * k, col)
			draw_circle(Vector2(60, -8) * k, 9 * k, Color(1, 1, 1, 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
