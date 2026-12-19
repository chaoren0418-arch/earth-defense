class_name CardPicker
extends CanvasLayer
## 打倒寶箱怪時跳出的三選一卡牌畫面。開著的時候遊戲暫停。
## 每張卡有稀有度（綠／藍／紫／紅／金），卡框顏色和上方的稀有度名稱表示，數值直接寫百分比。
## 卡框和圖示都不含文字，文字由程式疊上去（多語系規則）。

signal card_chosen(skill_id: String, rarity: String)

const CARD_SIZE := Vector2(310, 560)

var _root: ColorRect
var _held: Array[SkillIcon] = []
var _cards_box: Control
var _options: Array = []
var _values: Dictionary = {}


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


func open(options: Array, levels: Dictionary, values: Dictionary = {}) -> void:
	_options = options
	_values = values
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
		var opt: Dictionary = options[i]
		var card := _make_card(String(opt["id"]), String(opt["rarity"]), int(levels.get(opt["id"], 0)), i)
		_cards_box.add_child(card)
		UiKit.place(card, _cards_box, Rect2(Vector2((1080 - total) * 0.5 + i * (CARD_SIZE.x + gap), 0), CARD_SIZE))
	visible = true


## 選第 index 張卡（自動測試也會呼叫）。
func choose(index: int) -> void:
	if not visible or index < 0 or index >= _options.size():
		return
	var opt: Dictionary = _options[index]
	visible = false
	card_chosen.emit(String(opt["id"]), String(opt["rarity"]))


func _make_card(id: String, rarity: String, current_level: int, index: int) -> Button:
	var color := SkillDB.rarity_color(rarity)
	var card := Button.new()
	card.focus_mode = Control.FOCUS_NONE
	card.size = CARD_SIZE
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]:
		card.add_theme_stylebox_override(st, empty)
	card.pressed.connect(choose.bind(index))
	# 第九階段卡面：程式畫的卡身與光效（CardFace），Muse 的卡框圖到了會自動疊上
	var face := CardFace.new()
	face.rarity = rarity
	face.size = CARD_SIZE
	card.add_child(face)

	var w := CARD_SIZE.x - 20
	UiKit.label(card, I18n.t("rarity." + rarity), Rect2(10, 12, w, 40), 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	var icon := SkillIcon.new()
	icon.show_level = false
	icon.position = Vector2((CARD_SIZE.x - 150) * 0.5, 56)
	icon.size = Vector2(150, 150)
	icon.set_skill(id, current_level)
	card.add_child(icon)

	UiKit.label(card, I18n.t(SkillDB.category_key(id)), Rect2(10, 214, w, 32), 24, HORIZONTAL_ALIGNMENT_CENTER, color.lightened(0.35))
	UiKit.label(card, I18n.t(SkillDB.name_key(id)), Rect2(10, 244, w, 58), 42, HORIZONTAL_ALIGNMENT_CENTER)
	var level_text := I18n.t("picker.new") if current_level == 0 else I18n.t("picker.level_up", {"from": current_level, "to": current_level + 1})
	UiKit.label(card, level_text, Rect2(10, 298, w, 40), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 0.92, 0.5))
	var desc := UiKit.label(card, describe(id, rarity, current_level), Rect2(26, 348, CARD_SIZE.x - 52, 196), 27, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.95), true)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# 出場動畫：依序彈出（暫停中也要動，所以用 ALWAYS 的 tween）
	card.pivot_offset = CARD_SIZE * 0.5
	card.scale = Vector2(0.6, 0.6)
	card.modulate.a = 0.0
	var tw := card.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.07 * index)
	tw.tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "modulate:a", 1.0, 0.15)
	return card


## 卡片說明：把這張卡這個稀有度的數值（和目前累積的總數）填進說明文字。
func describe(id: String, rarity: String, current_level: int) -> String:
	if SkillDB.is_signature(id):
		var weapon := SkillDB.weapon_of(id)
		var key := "skill.sig.awaken" if current_level + 1 >= SkillDB.SIGNATURE_MAX else "skill.sig.desc"
		return I18n.t(key, {"weapon": I18n.t(WeaponDB.name_key(weapon)), "special": I18n.t(WeaponDB.special_key(weapon))})
	var value := SkillDB.value_of(id, rarity)
	var total := float(_values.get(id, 0.0)) + value
	return I18n.t(SkillDB.desc_key(id), {"value": _fmt(value), "total": _fmt(total)})


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
