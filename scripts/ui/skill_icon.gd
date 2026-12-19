class_name SkillIcon
extends Control
## 技能圖示：有 assets/art/icon_<技能>.png 就畫圖，沒有就畫色塊加技能名第一個字。
## skill_id 為空字串時畫空格子。圖示本身不含文字（多語系規則）。

var skill_id := ""
var level := 0
var show_level := true
var _wicon: WeaponIcon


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
		if _wicon:
			_wicon.visible = false
		draw_circle(center, r - 2.0, Color(1, 1, 1, 0.08))
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 1, 1, 0.25), 2.0)
		return
	var info := SkillDB.info(skill_id)
	var tex := Art.texture(String(info.get("icon", "")))
	var font := ThemeDB.fallback_font
	var sig_silhouette := tex == null and SkillDB.is_signature(skill_id)
	if sig_silhouette:
		# 新武器還沒有圖時，專屬卡畫武器剪影，不畫文字
		if _wicon == null:
			_wicon = WeaponIcon.new()
			add_child(_wicon)
		_wicon.weapon_id = SkillDB.weapon_of(skill_id)
		_wicon.position = Vector2(r * 0.22, r * 0.22)
		_wicon.size = size - Vector2(r * 0.44, r * 0.44)
		_wicon.visible = true
		_wicon.queue_redraw()
		draw_circle(center, r - 2.0, SkillDB.color(skill_id).darkened(0.35))
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 0.9, 0.5), 3.0)
	elif _wicon:
		_wicon.visible = false
	if sig_silhouette:
		pass
	elif tex and SkillDB.is_signature(skill_id):
		# 武器專屬卡借用武器圖示：墊一顆金色圓底，武器圖縮小放中間
		draw_circle(center, r - 2.0, SkillDB.color(skill_id).darkened(0.35))
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 0.9, 0.5), 3.0)
		draw_texture_rect(tex, rect.grow(-r * 0.22), false)
	elif tex:
		draw_texture_rect(tex, rect, false)
	else:
		draw_circle(center, r - 2.0, SkillDB.color(skill_id))
		draw_arc(center, r - 2.0, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 3.0)
		var i18n := UiKit.i18n()
		var skill_name: String = i18n.t(SkillDB.name_key(skill_id)) if i18n else skill_id
		var fs := int(r * 0.9)
		draw_string(font, Vector2(0, center.y + fs * 0.35), skill_name.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE)
	if show_level and level > 0:
		var fs := int(maxf(16.0, r * 0.45))
		var pos := Vector2(0, size.y - 2)
		var text := "Lv%d" % level
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs, 6, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs, Color(1, 0.95, 0.5))
