class_name SkillButton
extends Control
## 0.13 戰鬥畫面右下的指揮官技能按鈕：外框＋技能圖示，冷卻中蓋一層暗色扇形和剩餘秒數；
## 旁邊的小開關是「自動施放」。

signal pressed_skill
signal auto_toggled(on: bool)

var skill: CommanderSkill
var _auto_btn: Button
var _ready_pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_auto_btn = Button.new()
	Sfx.tag(_auto_btn, "ui_toggle")
	_auto_btn.flat = true
	_auto_btn.focus_mode = Control.FOCUS_NONE
	_auto_btn.position = Vector2(-92, size.y * 0.5 - 44)
	_auto_btn.size = Vector2(88, 88)
	_auto_btn.pressed.connect(func() -> void:
		Settings.set_value("skill_auto", not Settings.skill_auto)
		if skill:
			skill.auto = Settings.skill_auto
		auto_toggled.emit(Settings.skill_auto)
		queue_redraw())
	add_child(_auto_btn)
	_auto_btn.draw.connect(_draw_auto)


func _gui_input(event: InputEvent) -> void:
	var tap := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tap = true
	elif event is InputEventScreenTouch and event.pressed:
		tap = true
	if tap:
		accept_event()
		pressed_skill.emit()


func _process(delta: float) -> void:
	_ready_pulse += delta
	queue_redraw()
	if _auto_btn:
		_auto_btn.queue_redraw()


func _draw() -> void:
	if skill == null or not skill.active():
		return
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var ready := skill.is_ready()
	if ready:
		var glow := 0.55 + 0.35 * sin(_ready_pulse * 5.0)
		draw_circle(c, r * 1.04, Color(1.0, 0.85, 0.35, 0.35 * glow))
	Art.draw_centered(self, "skill_" + skill.element, Vector2(r * 1.44, r * 1.44), Color.WHITE if ready else Color(0.6, 0.6, 0.65), c)
	if not ready:
		var ratio := skill.ratio()
		var pts := PackedVector2Array([c])
		var steps := 40
		for i in steps + 1:
			var a := -PI * 0.5 + TAU * ratio * float(i) / steps
			pts.append(c + Vector2(cos(a), sin(a)) * r * 0.72)
		if pts.size() >= 3:
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		var font := get_theme_default_font()
		var txt := "%d" % ceili(skill.remaining())
		var fs := int(r * 0.6)
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string_outline(font, c + Vector2(-w * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.9))
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	if not Art.draw_centered(self, "skill_button_frame", Vector2(r * 2.0, r * 2.0), Color.WHITE, c):
		draw_arc(c, r * 0.95, 0, TAU, 48, Color(1.0, 0.8, 0.3), 6.0)


func _draw_auto() -> void:
	if skill == null or not skill.active():
		return
	var on := Settings.skill_auto
	var s := _auto_btn.size
	_auto_btn.draw_circle(s * 0.5, s.x * 0.46, Color(0.1, 0.16, 0.3, 0.85) if not on else Color(0.2, 0.45, 0.8, 0.95))
	if not Art.draw_centered(_auto_btn, "skill_auto", s * 0.8, Color.WHITE if on else Color(1, 1, 1, 0.4), s * 0.5):
		_auto_btn.draw_arc(s * 0.5, s.x * 0.3, 0, TAU * 0.8, 24, Color.WHITE, 5.0)
