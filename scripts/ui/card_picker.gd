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
	_root.position = Vector2.ZERO
	_root.size = GameConfig.SCREEN_SIZE
	add_child(_root)

	UiKit.label(_root, I18n.t("picker.title"), Rect2(40, 330, 1000, 120), 68, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.label(_root, I18n.t("picker.held"), Rect2(40, 460, 1000, 50), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7))

	var slot := 96.0
	var gap := 24.0
	var total := GameConfig.MAX_SKILLS * slot + (GameConfig.MAX_SKILLS - 1) * gap
	for i in GameConfig.MAX_SKILLS:
		var icon := SkillIcon.new()
		_root.add_child(icon)
		UiKit.place(icon, _root, Rect2((1080 - total) * 0.5 + i * (slot + gap), 520, slot, slot))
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
		var card := _make_card(options[i], int(levels.get(options[i], 0)), i)
		_cards_box.add_child(card)
		UiKit.place(card, _cards_box, Rect2(Vector2((1080 - total) * 0.5 + i * (CARD_SIZE.x + gap), 0), CARD_SIZE))
	visible = true


## 選第 index 張卡（自動測試也會呼叫）。
func choose(index: int) -> void:
	if not visible or index < 0 or index >= _options.size():
		return
	var id := _options[index]
	visible = false
	card_chosen.emit(id)


func _make_card(id: String, current_level: int, index: int) -> Button:
	var color := SkillDB.color(id)
	var card := Button.new()
	card.focus_mode = Control.FOCUS_NONE
	card.size = CARD_SIZE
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
	card.pressed.connect(choose.bind(index))

	var icon := SkillIcon.new()
	icon.show_level = false
	icon.position = Vector2((CARD_SIZE.x - 150) * 0.5, 30)
	icon.size = Vector2(150, 150)
	icon.set_skill(id, current_level)
	card.add_child(icon)

	var w := CARD_SIZE.x - 20
	UiKit.label(card, I18n.t(SkillDB.category_key(id)), Rect2(10, 188, w, 34), 26, HORIZONTAL_ALIGNMENT_CENTER, color.lightened(0.3))
	UiKit.label(card, I18n.t(SkillDB.name_key(id)), Rect2(10, 222, w, 64), 44, HORIZONTAL_ALIGNMENT_CENTER)
	var level_text := I18n.t("picker.new") if current_level == 0 else I18n.t("picker.level_up", {"from": current_level, "to": current_level + 1})
	UiKit.label(card, level_text, Rect2(10, 296, w, 50), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 0.92, 0.5))
	var desc := UiKit.label(card, I18n.t(SkillDB.desc_key(id)), Rect2(20, 356, CARD_SIZE.x - 40, 190), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.9), true)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return card
