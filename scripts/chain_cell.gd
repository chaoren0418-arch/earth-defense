class_name ChainCell
extends Area2D
## 怪物鏈上的一隻怪物。頭上顯示剩餘血量。
## 種類 kind：
##   normal   一般怪
##   armored  裝甲怪：動能傷害減半
##   shielded 護盾怪：能量傷害減半
##   chest    寶箱怪：打倒可抽卡

signal died(cell: ChainCell)

const RADIUS := 46.0
const ART_IDS := {
	"normal": "enemy_cell",
	"armored": "enemy_armored",
	"shielded": "enemy_shielded",
	"chest": "enemy_chest",
}

var max_hp := 1
var hp := 1
var kind := "normal"
## 抗性屬性受到的傷害倍率（例：0.5 = 減半）。
var resist_multiplier := 0.5
## 與鏈頭的距離（像素）。鏈子前進時，這隻怪的位置 = 鏈頭進度 - offset。
var offset := 0.0
## 是否已經進到路線上（還沒進場的不能被打）。
var on_path := false
## 沿路線走了多遠（由 Chain 每格更新），用來判斷誰在最前面。
var progress := 0.0

var is_chest: bool:
	get:
		return kind == "chest"

var _flash := 0.0
var _dying := false


func setup(hp_value: int, cell_kind: String, chain_offset: float, resist: float) -> void:
	max_hp = maxi(1, hp_value)
	hp = max_hp
	kind = cell_kind
	offset = chain_offset
	resist_multiplier = resist
	visible = false


func is_targetable() -> bool:
	return on_path and not _dying


func set_on_path(value: bool) -> void:
	if on_path == value:
		return
	on_path = value
	visible = value


## 這種怪對某屬性的傷害倍率。
func damage_multiplier(damage_type: String) -> float:
	if kind == "armored" and damage_type == "kinetic":
		return resist_multiplier
	if kind == "shielded" and damage_type == "energy":
		return resist_multiplier
	return 1.0


func take_damage(amount: float, damage_type: String) -> void:
	if not is_targetable():
		return
	var dealt := maxi(1, roundi(amount * damage_multiplier(damage_type)))
	hp -= dealt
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
	if not Art.draw_centered(self, String(ART_IDS.get(kind, "enemy_cell")), Vector2(RADIUS, RADIUS) * 2.4, tint):
		_draw_placeholder()
	var font := ThemeDB.fallback_font
	var text := Art.format_number(hp)
	var size := 34 if text.length() <= 3 else (28 if text.length() <= 5 else 24)
	var pos := Vector2(-RADIUS, size * 0.35)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2, size, 8, Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2, size, Color.WHITE)


func _draw_placeholder() -> void:
	if _flash > 0.0:
		draw_circle(Vector2.ZERO, RADIUS, Color(1.0, 0.72, 0.85))
		return
	match kind:
		"chest":
			draw_circle(Vector2.ZERO, RADIUS + 10, Color(1.0, 0.85, 0.2, 0.25))
			var rect := Rect2(-RADIUS, -RADIUS, RADIUS * 2, RADIUS * 2)
			draw_rect(rect, Color(0.95, 0.68, 0.12))
			draw_rect(rect.grow(-8), Color(1.0, 0.82, 0.3))
			draw_rect(Rect2(-RADIUS, -6, RADIUS * 2, 12), Color(0.6, 0.35, 0.08))
		"armored":
			# 裝甲怪：灰色八角形外殼
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.RIGHT.rotated(TAU * (i + 0.5) / 8.0) * (RADIUS + 2))
			draw_colored_polygon(pts, Color(0.45, 0.48, 0.55))
			draw_circle(Vector2.ZERO, RADIUS - 12, Color(0.62, 0.22, 0.45))
		"shielded":
			# 護盾怪：外圍一圈藍色能量盾
			draw_circle(Vector2.ZERO, RADIUS, Color(0.3, 0.6, 1.0, 0.35))
			draw_arc(Vector2.ZERO, RADIUS - 2, 0.0, TAU, 32, Color(0.55, 0.85, 1.0), 5.0)
			draw_circle(Vector2.ZERO, RADIUS - 12, Color(0.86, 0.3, 0.58))
		_:
			draw_circle(Vector2.ZERO, RADIUS, Color(0.55, 0.15, 0.4))
			draw_circle(Vector2.ZERO, RADIUS - 6, Color(0.86, 0.3, 0.58))
			draw_circle(Vector2(-14, -14), 8, Color(1, 1, 1, 0.35))
