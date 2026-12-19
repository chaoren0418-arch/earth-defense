class_name ChainCell
extends Area2D
## 怪物鏈上的一隻怪物。頭上顯示剩餘血量；寶箱怪被打倒時可以抽卡。

signal died(cell: ChainCell)

const RADIUS := 46.0

var max_hp := 1
var hp := 1
var is_chest := false
## 與鏈頭的距離（像素）。鏈子前進時，這隻怪的位置 = 鏈頭進度 - offset。
var offset := 0.0
## 是否已經進到路線上（還沒進場的不能被打）。
var on_path := false

var _flash := 0.0
var _dying := false


func setup(hp_value: int, chest: bool, chain_offset: float) -> void:
	max_hp = maxi(1, hp_value)
	hp = max_hp
	is_chest = chest
	offset = chain_offset
	visible = false


func is_targetable() -> bool:
	return on_path and not _dying


func set_on_path(value: bool) -> void:
	if on_path == value:
		return
	on_path = value
	visible = value


func take_damage(amount: int) -> void:
	if not is_targetable():
		return
	hp -= amount
	_flash = 0.06
	queue_redraw()
	if hp <= 0:
		_dying = true
		died.emit(self)
		queue_free()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			queue_redraw()


func _draw() -> void:
	var tint := Color(1.6, 1.6, 1.6) if _flash > 0.0 else Color.WHITE
	var art_id := "enemy_chest" if is_chest else "enemy_cell"
	if not Art.draw_centered(self, art_id, Vector2(RADIUS, RADIUS) * 2.4, tint):
		_draw_placeholder()
	var font := ThemeDB.fallback_font
	var text := Art.format_number(hp)
	var size := 34 if text.length() <= 3 else 28
	var pos := Vector2(-RADIUS, size * 0.35)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2, size, 8, Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2, size, Color.WHITE)


func _draw_placeholder() -> void:
	if _flash > 0.0:
		draw_circle(Vector2.ZERO, RADIUS, Color(1.0, 0.72, 0.85))
		return
	if is_chest:
		# 寶箱怪：金色圓角方塊加外發光
		draw_circle(Vector2.ZERO, RADIUS + 10, Color(1.0, 0.85, 0.2, 0.25))
		var rect := Rect2(-RADIUS, -RADIUS, RADIUS * 2, RADIUS * 2)
		draw_rect(rect, Color(0.95, 0.68, 0.12))
		draw_rect(rect.grow(-8), Color(1.0, 0.82, 0.3))
		draw_rect(Rect2(-RADIUS, -6, RADIUS * 2, 12), Color(0.6, 0.35, 0.08))
	else:
		# 一般怪：紫紅色細胞
		draw_circle(Vector2.ZERO, RADIUS, Color(0.55, 0.15, 0.4))
		draw_circle(Vector2.ZERO, RADIUS - 6, Color(0.86, 0.3, 0.58))
		draw_circle(Vector2(-14, -14), 8, Color(1, 1, 1, 0.35))
