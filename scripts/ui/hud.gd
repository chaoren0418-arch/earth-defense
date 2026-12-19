class_name Hud
extends CanvasLayer
## 戰鬥畫面上的資訊：關卡、剩餘怪物數、防線危險度、持有技能，
## 以及過關／失敗的結算畫面。介面先用程式產生，之後可換成美術圖。

signal next_stage_requested
signal restart_requested

var _stage_label: Label
var _remain_label: Label
var _danger_bar: ProgressBar
var _danger_fill: StyleBoxFlat
var _banner: Label
var _slots: Array[SkillIcon] = []
var _overlay: ColorRect
var _overlay_title: Label
var _overlay_sub: Label
var _overlay_button: Button
var _overlay_is_clear := false
var _banner_tween: Tween


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_stage_label = _make_label(root, Rect2(40, 30, 500, 80), 52, HORIZONTAL_ALIGNMENT_LEFT)
	_remain_label = _make_label(root, Rect2(540, 30, 500, 80), 44, HORIZONTAL_ALIGNMENT_RIGHT)

	var danger_caption := _make_label(root, Rect2(40, 112, 300, 40), 28, HORIZONTAL_ALIGNMENT_LEFT)
	danger_caption.text = "防線危險度"
	_danger_bar = ProgressBar.new()
	_danger_bar.position = Vector2(220, 118)
	_danger_bar.size = Vector2(820, 30)
	_danger_bar.max_value = 1.0
	_danger_bar.step = 0.001
	_danger_bar.show_percentage = false
	_danger_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(12)
	_danger_fill = StyleBoxFlat.new()
	_danger_fill.bg_color = Color(0.4, 0.85, 1.0)
	_danger_fill.set_corner_radius_all(12)
	_danger_bar.add_theme_stylebox_override("background", bg)
	_danger_bar.add_theme_stylebox_override("fill", _danger_fill)
	root.add_child(_danger_bar)

	# 下方的技能格（最多 6 種）
	var slot_size := 120.0
	var gap := 40.0
	var total := GameConfig.MAX_SKILLS * slot_size + (GameConfig.MAX_SKILLS - 1) * gap
	var x0 := (GameConfig.SCREEN_SIZE.x - total) * 0.5
	for i in GameConfig.MAX_SKILLS:
		var icon := SkillIcon.new()
		icon.position = Vector2(x0 + i * (slot_size + gap), 1790)
		icon.size = Vector2(slot_size, slot_size)
		root.add_child(icon)
		_slots.append(icon)

	_banner = _make_label(root, Rect2(0, 820, 1080, 160), 96, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.visible = false

	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.72)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	root.add_child(_overlay)
	_overlay_title = _make_label(_overlay, Rect2(0, 640, 1080, 140), 96, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay_sub = _make_label(_overlay, Rect2(0, 800, 1080, 120), 44, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay_button = Button.new()
	_overlay_button.position = Vector2(290, 1000)
	_overlay_button.size = Vector2(500, 150)
	_overlay_button.add_theme_font_size_override("font_size", 56)
	_overlay_button.pressed.connect(_on_overlay_button)
	_overlay.add_child(_overlay_button)


func _make_label(parent: Control, rect: Rect2, font_size: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func set_stage(number: int) -> void:
	_stage_label.text = "第 %d 關" % number


func update_status(remaining: int, total: int, danger: float) -> void:
	_remain_label.text = "剩餘 %d / %d" % [remaining, total]
	_danger_bar.value = danger
	_danger_fill.bg_color = Color(0.4, 0.85, 1.0).lerp(Color(1.0, 0.25, 0.25), clampf((danger - 0.5) * 2.0, 0.0, 1.0))


func set_skills(levels: Dictionary) -> void:
	var ids: Array = []
	for id in levels:
		if int(levels[id]) > 0:
			ids.append(id)
	for i in _slots.size():
		if i < ids.size():
			_slots[i].set_skill(ids[i], int(levels[ids[i]]))
		else:
			_slots[i].set_skill("", 0)


func show_banner(text: String) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(1.0)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func() -> void: _banner.visible = false)


func show_stage_clear(number: int) -> void:
	_overlay_is_clear = true
	_overlay_title.text = "第 %d 關 通過！" % number
	_overlay_sub.text = "技能會保留到下一關"
	_overlay_button.text = "下一關"
	_overlay.visible = true


func show_game_over(number: int) -> void:
	_overlay_is_clear = false
	_overlay_title.text = "防線失守"
	_overlay_sub.text = "撐到第 %d 關" % number
	_overlay_button.text = "再來一局"
	_overlay.visible = true


func hide_overlay() -> void:
	_overlay.visible = false


func is_overlay_visible() -> bool:
	return _overlay.visible


## 按下結算畫面的按鈕（自動測試也會呼叫）。
func press_overlay_button() -> void:
	_on_overlay_button()


func _on_overlay_button() -> void:
	_overlay.visible = false
	if _overlay_is_clear:
		next_stage_requested.emit()
	else:
		restart_requested.emit()
