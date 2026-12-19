class_name SkillIcon
extends Control
## 技能圖示：有 assets/art/icon_<技能>.png 就畫圖，沒有就畫色塊加技能名第一個字。
## skill_id 為空字串時畫空格子。

var skill_id := ""
var level := 0
var show_level := true


func set_skill(id: String, lv: int) -> void:
	skill_id = id
	level = lv
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var center := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	if skill_id == "":
		draw_circle(center, r - 2.0, Color(1, 1, 1, 0.08))
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 1, 1, 0.25), 2.0)
		return
	var info := SkillDB.info(skill_id)
	var tex := Art.texture(String(info.get("icon", "")))
	if tex:
		draw_texture_rect(tex, rect, false)
	else:
		var color: Color = info.get("color", Color.GRAY)
		draw_circle(center, r - 2.0, color)
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 3.0)
		var name: String = info.get("name", "?")
		var font := ThemeDB.fallback_font
		var fs := int(r * 0.9)
		draw_string(font, Vector2(0, center.y + fs * 0.35), name.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE)
	if show_level and level > 0:
		var font := ThemeDB.fallback_font
		var fs := int(maxf(16.0, r * 0.45))
		var pos := Vector2(0, size.y - 2)
		var text := "Lv%d" % level
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs, 6, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs, Color(1, 0.95, 0.5))
