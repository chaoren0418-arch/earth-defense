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

	UiKit.label(_root, I18n.t("picker.title"), Rect2(40, 340, 1000, 130), 88, HORIZONTAL_ALIGNMENT_CENTER)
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
	Sfx.tag(card, "")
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
	# 稀有度用星星：綠 1 顆到金 5 顆
	UiKit.label(card, "★".repeat(Balance.rarity_index(rarity) + 1), Rect2(10, 8, w, 44), 32, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	# 中間的大圓：這張卡強化的武器
	var badge := WeaponBadge.new()
	badge.position = Vector2((CARD_SIZE.x - 168) * 0.5, 48)
	badge.size = Vector2(168, 168)
	badge.set_weapon(weapon)
	# 專屬卡：中間是武器，右下角「專屬」。一般卡：中間是強化什麼，武器縮到右下角
	# （以前三張卡中間都是同一把武器，只能讀小字分辨）
	if SkillDB.is_signature(id):
		card.add_child(badge)
		var pill := UiKit.label(card, I18n.t("card.sig_tag"), Rect2(CARD_SIZE.x * 0.5 + 14, 164, 112, 50), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(0.25, 0.12, 0.0))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.82, 0.3)
		sb.border_color = Color(0.45, 0.25, 0.0)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(20)
		pill.add_theme_stylebox_override("normal", sb)
		# 深色字不能再加深色描邊，會糊成一團
		pill.add_theme_constant_override("outline_size", 0)
	else:
		var icon := SkillIcon.new()
		icon.show_level = false
		icon.position = Vector2((CARD_SIZE.x - 150) * 0.5, 58)
		icon.size = Vector2(150, 150)
		icon.set_skill(id, current_level)
		card.add_child(icon)
		badge.position = Vector2(CARD_SIZE.x * 0.5 + 28, 132)
		badge.size = Vector2(88, 88)
		card.add_child(badge)
	var wname := UiKit.label(card, I18n.t(WeaponDB.name_key(weapon)), Rect2(10, 218, w, 44), 34, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(WeaponDB.rarity(weapon)).lightened(0.25))
	wname.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06))
	wname.add_theme_constant_override("outline_size", 8)
	# 一張卡只有四行：名字、大大的數字、累積多少（第一次拿寫「新」）
	if SkillDB.is_signature(id):
		_signature_face(card, SkillDB.weapon_of(id), current_level, w)
	else:
		var v := SkillDB.value_of(id, rarity)
		var total := float((_values.get(weapon, {}) as Dictionary).get(id, 0.0)) + v
		InfoKit.big(card, card_name(id), Rect2(10, 264, w, 60), 46)
		InfoKit.big(card, _value_text(id, v), Rect2(14, 346, w - 8, 100), 58 if id == "spread" or id == "pierce" else 76, InfoKit.GREEN)
		if current_level > 0:
			InfoKit.big(card, I18n.t("card.total", {"v": _value_text(id, total)}), Rect2(10, 462, w, 56), 42)
		else:
			InfoKit.big(card, I18n.t("picker.new"), Rect2(10, 462, w, 56), 42, UiKit.COLOR_YELLOW)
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


## 專屬卡：這把武器的特色（圖＋短句）；第三張是覺醒。
func _signature_face(card: Control, wpn: String, current_level: int, w: float) -> void:
	var pts := WeaponPoints.icons(wpn)
	if current_level + 1 >= SkillDB.SIGNATURE_MAX:
		InfoKit.big(card, I18n.t("card.awaken"), Rect2(10, 264, w, 80), 60, UiKit.COLOR_YELLOW)
		InfoKit.pic(card, "s:" + wpn, Rect2(w * 0.5 - 30, 350, 80, 80))
		InfoKit.big(card, I18n.t("weapon.%s.top" % wpn), Rect2(16, 440, w - 12, 60), 42, InfoKit.GREEN)
		return
	InfoKit.big(card, I18n.t(SkillDB.name_key(SkillDB.signature_for(wpn))), Rect2(10, 264, w, 60), 44)
	InfoKit.pic(card, String(pts[1]), Rect2(w * 0.5 - 35, 334, 90, 90))
	InfoKit.big(card, I18n.t("weapon.%s.p2" % wpn), Rect2(16, 430, w - 12, 56), 42, InfoKit.GREEN)
	InfoKit.big(card, "★".repeat(current_level + 1) + "☆".repeat(maxi(0, SkillDB.SIGNATURE_MAX - current_level - 1)), Rect2(10, 488, w, 50), 40, UiKit.COLOR_YELLOW)


## 卡片的數字：多重攻擊寫「多 1 道」、穿透寫「多穿 1 隻」，其他都是「+32%」。
static func _value_text(id: String, v: float) -> String:
	if id == "spread" or id == "pierce":
		return InfoKit.t("card.%s.short" % id, {"n": _fmt(v)})
	return "+%s%%" % _fmt(v)


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
