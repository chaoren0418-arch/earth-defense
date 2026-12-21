class_name WeaponBadge
extends Control
## 0.12：圓形武器徽章（卡牌中間、戰鬥下方、選卡畫面都用）：武器稀有度顏色的圓底＋亮邊＋武器圖。
## sig_level > 0 時右下角畫金色星星和數字（這場專長卡的等級）。

var weapon_id := "cannon"
var sig_level := 0
var ring := true
var _icon: WeaponIcon


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon = WeaponIcon.new()
	add_child(_icon)
	_layout()
	resized.connect(_layout)


func set_weapon(id: String, sig := 0) -> void:
	weapon_id = id
	sig_level = sig
	if _icon:
		_icon.weapon_id = id
		_icon.queue_redraw()
	queue_redraw()


func _layout() -> void:
	if _icon == null:
		return
	var s := minf(size.x, size.y)
	_icon.weapon_id = weapon_id
	_icon.position = (size - Vector2(s, s) * 0.78) * 0.5
	_icon.size = Vector2(s, s) * 0.78
	_icon.queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var col := SkillDB.rarity_color(WeaponDB.rarity(weapon_id))
	draw_circle(c + Vector2(0, r * 0.06), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, col.darkened(0.55))
	draw_circle(c + Vector2(0, -r * 0.18), r * 0.72, Color(col.r, col.g, col.b, 0.22))
	if ring:
		draw_arc(c, r - 2.0, 0.0, TAU, 48, col.lightened(0.25), maxf(3.0, r * 0.07))

