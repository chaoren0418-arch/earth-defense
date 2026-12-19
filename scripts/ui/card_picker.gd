class_name CardPicker
extends CanvasLayer
## 打倒寶箱怪時跳出的三選一卡牌畫面。開著的時候遊戲暫停。

signal card_chosen(skill_id: String)

const CARD_SIZE := Vector2(310, 560)

var _root: ColorRect
var _held: Array[SkillIcon] = []
var _cards_box: Control
var _options: Array[String] = []


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	_root.color = Color(0.02, 0.03, 0.1, 0.85)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var title := Label.new()
	title.text = "寶箱開啟！選一張卡"
	title.position = Vector2(0, 330)
	title.size = Vector2(1080, 120)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	_root.add_child(title)

	var held_caption := Label.new()
	held_caption.text = "已持有技能"
	held_caption.position = Vector2(0, 460)
	held_caption.size = Vector2(1080, 50)
	held_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	held_caption.add_theme_font_size_override("font_size", 30)
	held_caption.modulate = Color(1, 1, 1, 0.7)
	_root.add_child(held_caption)

	var slot := 96.0
	var gap := 24.0
	var total := GameConfig.MAX_SKILLS * slot + (GameConfig.MAX_SKILLS - 1) * gap
	for i in GameConfig.MAX_SKILLS:
		var icon := SkillIcon.new()
		icon.position = Vector2((1080 - total) * 0.5 + i * (slot + gap), 520)
		icon.size = Vector2(slot, slot)
		_root.add_child(icon)
		_held.append(icon)

	_cards_box = Control.new()
	_cards_box.position = Vector2(0, 720)
	_cards_box.size = Vector2(1080, CARD_SIZE.y)
	_cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cards_box)

	visible = false


func open(options: Array[String], levels: Dictionary) -> void:
	_options = options
	var ids: Array = []
	for id in levels:
		if int(levels[id]) > 0:
			ids.append(id)
	for i in _held.size():
		if i < ids.size():
			_held[i].set_skill(ids[i], int(levels[ids[i]]))
		else:
			_held[i].set_skill("", 0)

	for child in _cards_box.get_children():
		child.queue_free()
	var gap := 30.0
	var total := options.size() * CARD_SIZE.x + (options.size() - 1) * gap
	for i in options.size():
		var card := _make_card(options[i], int(levels.get(options[i], 0)))
		card.position = Vector2((1080 - total) * 0.5 + i * (CARD_SIZE.x + gap), 0)
		_cards_box.add_child(card)
	visible = true


## 選第 index 張卡（自動測試也會呼叫）。
func choose(index: int) -> void:
	if not visible or index < 0 or index >= _options.size():
		return
	var id := _options[index]
	visible = false
	card_chosen.emit(id)


func _make_card(id: String, current_level: int) -> Button:
	var info := SkillDB.info(id)
	var color: Color = info.get("color", Color.GRAY)
	var card := Button.new()
	card.size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	var frame_tex := Art.texture("card_frame")
	var normal: StyleBox
	if frame_tex:
		var tex_box := StyleBoxTexture.new()
		tex_box.texture = frame_tex
		normal = tex_box
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = color.darkened(0.55)
		flat.border_color = color
		flat.set_border_width_all(6)
		flat.set_corner_radius_all(24)
		normal = flat
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", normal)
	card.add_theme_stylebox_override("pressed", normal)
	card.pressed.connect(choose.bind(_options.find(id)))

	var icon := SkillIcon.new()
	icon.show_level = false
	icon.position = Vector2((CARD_SIZE.x - 170) * 0.5, 40)
	icon.size = Vector2(170, 170)
	icon.set_skill(id, current_level)
	card.add_child(icon)

	_add_card_label(card, String(info.get("name", id)), Rect2(10, 230, CARD_SIZE.x - 20, 70), 46, Color.WHITE)
	var level_text := "新技能" if current_level == 0 else "Lv %d → %d" % [current_level, current_level + 1]
	_add_card_label(card, level_text, Rect2(10, 300, CARD_SIZE.x - 20, 50), 32, Color(1, 0.92, 0.5))
	var desc := _add_card_label(card, String(info.get("desc", "")), Rect2(24, 360, CARD_SIZE.x - 48, 180), 30, Color(1, 1, 1, 0.9), true)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return card


func _add_card_label(parent: Control, text: String, rect: Rect2, font_size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	if wrap:
		# 先設定自動換行再給尺寸，否則 Label 會被文字撐寬。
		label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		label.custom_minimum_size = Vector2(rect.size.x, 0)
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
