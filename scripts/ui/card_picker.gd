class_name CardPicker
extends CanvasLayer
## 打倒寶箱怪時跳出的三選一卡牌畫面。開著的時候遊戲暫停。
## 0.12（REN）：每張卡綁定一把這場帶上陣的武器，卡中間的圓形是那把武器的圖，右下小圖是強化的項目，只強化那把武器。
## 每張卡有稀有度（綠／藍／紫／紅／金），卡框顏色和上方的稀有度名稱表示，數值直接寫百分比。
## 卡框和圖示都不含文字，文字由程式疊上去（多語系規則）。

signal card_chosen(skill_id: String, rarity: String, weapon: String)

const CARD_SIZE := Vector2(310, 560)

var _root: ColorRect
var _held: LoadoutCards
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
	UiKit.label(_root, I18n.t("card.held"), Rect2(40, 456, 1000, 50), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7))
	_held = LoadoutCards.new()
	_held.badge_size = 100.0
	_held.icon_size = 44.0
	_root.add_child(_held)
	UiKit.place(_held, _root, Rect2(0, 516, 1080, 130))

	_cards_box = Control.new()
	_cards_box.position = Vector2(0, 720)
	_cards_box.size = Vector2(1080, CARD_SIZE.y)
	_cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cards_box)

	visible = false


## levels／values：{武器: {卡: 等級／累積數值}}；weapons：這場的武器（第一把是主武器）。
func open(options: Array, levels: Dictionary, values: Dictionary = {}, weapons: Array = []) -> void:
	_options = options
	_values = values
	if weapons.is_empty():
		for o in options:
			if not weapons.has(String(o.get("weapon", ""))):
				weapons.append(String(o.get("weapon", "")))
	_held.show_cards(weapons, levels)

	for child in _cards_box.get_children():
		child.queue_free()
	var gap := 30.0
	var total := options.size() * CARD_SIZE.x + (options.size() - 1) * gap
	for i in options.size():
		var opt: Dictionary = options[i]
		var wid := String(opt.get("weapon", ""))
		var card := _make_card(String(opt["id"]), String(opt["rarity"]), wid, int((levels.get(wid, {}) as Dictionary).get(opt["id"], 0)), i)
		_cards_box.add_child(card)
		UiKit.place(card, _cards_box, Rect2(Vector2((1080 - total) * 0.5 + i * (CARD_SIZE.x + gap), 0), CARD_SIZE))
	visible = true


## 選第 index 張卡（自動測試也會呼叫）。
func choose(index: int) -> void:
	if not visible or index < 0 or index >= _options.size():
		return
	var opt: Dictionary = _options[index]
	visible = false
	card_chosen.emit(String(opt["id"]), String(opt["rarity"]), String(opt.get("weapon", "")))


func _make_card(id: String, rarity: String, weapon: String, current_level: int, index: int) -> Button:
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
	# 中間的大圓：這張卡強化的武器
	var badge := WeaponBadge.new()
	badge.position = Vector2((CARD_SIZE.x - 168) * 0.5, 48)
	badge.size = Vector2(168, 168)
	card.add_child(badge)
	badge.set_weapon(weapon)
	# 右下角的小圖：強化什麼（專屬卡是「專長」字樣）
	if SkillDB.is_signature(id):
		var pill := UiKit.label(card, I18n.t("card.sig_tag"), Rect2(CARD_SIZE.x * 0.5 + 18, 168, 96, 40), 24, HORIZONTAL_ALIGNMENT_CENTER, Color(0.25, 0.12, 0.0))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.82, 0.3)
		sb.border_color = Color(0.45, 0.25, 0.0)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(20)
		pill.add_theme_stylebox_override("normal", sb)
	else:
		var icon := SkillIcon.new()
		icon.show_level = false
		icon.position = Vector2(CARD_SIZE.x * 0.5 + 34, 146)
		icon.size = Vector2(76, 76)
		icon.set_skill(id, current_level)
		card.add_child(icon)
	var wname := UiKit.label(card, I18n.t(WeaponDB.name_key(weapon)), Rect2(10, 220, w, 34), 26, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(WeaponDB.rarity(weapon)).lightened(0.25))
	wname.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06))
	wname.add_theme_constant_override("outline_size", 8)
	UiKit.label(card, card_name(id), Rect2(10, 252, w, 52), 40, HORIZONTAL_ALIGNMENT_CENTER)
	var level_text := I18n.t("picker.new") if current_level == 0 else I18n.t("picker.level_up", {"from": current_level, "to": current_level + 1})
	UiKit.label(card, level_text, Rect2(10, 300, w, 40), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 0.92, 0.5))
	var desc := UiKit.label(card, describe(id, rarity, current_level, weapon), Rect2(26, 348, CARD_SIZE.x - 52, 196), 27, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.95), true)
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


## 卡名：一般卡用直白的名稱（攻擊力、攻擊速度…），專屬卡用那把武器的專屬名稱。
static func card_name(id: String) -> String:
	if SkillDB.is_signature(id):
		return I18n.t(SkillDB.name_key(id))
	return I18n.t("card.%s.name" % id)


## 卡片說明：把這張卡這個稀有度的數值（和這把武器目前累積的總數）填進說明文字。
func describe(id: String, rarity: String, current_level: int, weapon := "") -> String:
	if SkillDB.is_signature(id):
		var wpn := SkillDB.weapon_of(id)
		var key := "card.sig.awaken" if current_level + 1 >= SkillDB.SIGNATURE_MAX else "card.sig.desc"
		return I18n.t(key, {"special": I18n.t(WeaponDB.special_key(wpn))})
	var value := SkillDB.value_of(id, rarity)
	var total := float((_values.get(weapon, {}) as Dictionary).get(id, 0.0)) + value
	var key := "card.%s.desc" % id
	if id == "spread":
		key = "card.spread.%s" % String(Balance.config()["weapons"].get(weapon, {}).get("category", "bow"))
	return I18n.t(key, {"value": _fmt(value), "total": _fmt(total)})


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
