class_name WeaponIcon
extends Control
## 武器圖示：有 assets/art/weapon_<id>.png 就畫圖，沒有就畫一個斜放的 Q 版武器剪影（依類別：槍、矛、炸彈、刀劍、法杖）。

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
	var cat := String(Balance.config()["weapons"].get(weapon_id, {}).get("category", "firearm"))
	draw_set_transform(c, -PI / 4.0, Vector2.ONE)
	var k := s / 200.0
	match cat:
		"firearm":
			draw_rect(Rect2(Vector2(-70, -18) * k, Vector2(140, 36) * k).grow(4), ol)
			draw_rect(Rect2(Vector2(-70, -18) * k, Vector2(140, 36) * k), col.darkened(0.2))
			draw_rect(Rect2(Vector2(10, -10) * k, Vector2(70, 20) * k), col)
			draw_rect(Rect2(Vector2(-60, 10) * k, Vector2(26, 46) * k), col.darkened(0.4))
		"pierce":
			draw_colored_polygon(PackedVector2Array([Vector2(90, 0) * k, Vector2(40, -22) * k, Vector2(-80, -10) * k, Vector2(-80, 10) * k, Vector2(40, 22) * k]), ol)
			draw_colored_polygon(PackedVector2Array([Vector2(82, 0) * k, Vector2(38, -16) * k, Vector2(-74, -6) * k, Vector2(-74, 6) * k, Vector2(38, 16) * k]), col)
		"blast":
			draw_circle(Vector2(10, 0) * k, 52 * k, ol)
			draw_circle(Vector2(10, 0) * k, 46 * k, col.darkened(0.15))
			draw_circle(Vector2(-4, -14) * k, 14 * k, col.lightened(0.4))
			draw_rect(Rect2(Vector2(55, -8) * k, Vector2(30, 16) * k), ol)
		"blade":
			draw_colored_polygon(PackedVector2Array([Vector2(95, 0) * k, Vector2(70, -14) * k, Vector2(-40, -14) * k, Vector2(-40, 14) * k, Vector2(70, 14) * k]), ol)
			draw_colored_polygon(PackedVector2Array([Vector2(88, 0) * k, Vector2(66, -9) * k, Vector2(-36, -9) * k, Vector2(-36, 9) * k, Vector2(66, 9) * k]), Color(0.85, 0.95, 1.0) * tint)
			draw_rect(Rect2(Vector2(-50, -30) * k, Vector2(12, 60) * k), col)
			draw_rect(Rect2(Vector2(-86, -8) * k, Vector2(36, 16) * k), Color(0.55, 0.35, 0.2) * tint)
		_:
			draw_line(Vector2(-85, 0) * k, Vector2(50, 0) * k, ol, 18 * k)
			draw_line(Vector2(-85, 0) * k, Vector2(50, 0) * k, Color(0.6, 0.42, 0.25) * tint, 10 * k)
			draw_circle(Vector2(66, 0) * k, 34 * k, ol)
			draw_circle(Vector2(66, 0) * k, 28 * k, col)
			draw_circle(Vector2(60, -8) * k, 9 * k, Color(1, 1, 1, 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
