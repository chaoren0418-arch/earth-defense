class_name CardPicker
extends CanvasLayer
## 打倒寶箱怪時跳出的三選一卡牌畫面。開著的時候遊戲暫停。
## 0.12（REN）：每張卡綁定一把這場帶上陣的武器，卡中間的圓形是那把武器的圖，右下小圖是強化的項目，只強化那把武器。
## 每張卡有稀有度（綠／藍／紫／紅／金），卡框顏色和上方的稀有度名稱表示。
## 0.13.10：拿掉星號、「新」、「專屬」標籤，每張都寫「做什麼」和「現在 ▶ 選了之後」。
## 卡框和圖示都不含文字，文字由程式疊上去（多語系規則）。

signal card_chosen(skill_id: String, rarity: String, weapon: String)

const CARD_SIZE := Vector2(330, 580)

var _root: ColorRect
var _held: LoadoutCards
var _cards_box: Control
var _options: Array = []
var _values: Dictionary = {}
var _levels: Dictionary = {}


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
	_held.icon_size = 54.0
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
	_levels = levels
	if weapons.is_empty():
		for o in options:
			if not weapons.has(String(o.get("weapon", ""))):
				weapons.append(String(o.get("weapon", "")))
	_held.show_cards(weapons, levels)

	for child in _cards_box.get_children():
		child.queue_free()
	var gap := 20.0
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
	# 0.13.10（REN 2027-01-01：星號、「新」看不懂）：每張卡都是同一種排法，從上到下
	# 稀有度（文字）→ 圖（中間是效果，右下是哪把武器）→ 武器名 → 白話標題 → 一句說明 → 現在 ▶ 選了之後
	UiKit.label(card, I18n.t("rarity." + rarity), Rect2(10, 8, w, 46), 34, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	var info := face_info(id, rarity, weapon, current_level, float((_values.get(weapon, {}) as Dictionary).get(id, 0.0)), int((_levels.get(weapon, {}) as Dictionary).get(SkillDB.signature_for(weapon), 0)))
	if SkillDB.is_signature(id):
		InfoKit.pic(card, WeaponPoints.card_icon(weapon), Rect2((CARD_SIZE.x - 150) * 0.5, 60, 150, 150))
	else:
		var icon := SkillIcon.new()
		icon.show_level = false
		icon.position = Vector2((CARD_SIZE.x - 150) * 0.5, 60)
		icon.size = Vector2(150, 150)
		icon.set_skill(id, current_level)
		card.add_child(icon)
	var badge := WeaponBadge.new()
	badge.position = Vector2(CARD_SIZE.x * 0.5 + 30, 132)
	badge.size = Vector2(92, 92)
	badge.set_weapon(weapon)
	card.add_child(badge)
	var wname := UiKit.label(card, I18n.t(WeaponDB.name_key(weapon)), Rect2(10, 222, w, 46), 36, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(WeaponDB.rarity(weapon)).lightened(0.25))
	wname.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06))
	wname.add_theme_constant_override("outline_size", 8)
	InfoKit.big(card, String(info["title"]), Rect2(10, 270, w, 64), 52)
	var say := UiKit.label(card, String(info["say"]), Rect2(16, 346, CARD_SIZE.x - 32, 104), 38, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW if bool(info["max"]) else Color.WHITE, true)
	say.add_theme_constant_override("line_spacing", -4)
	_change_row(card, String(info["from"]), String(info["to"]), Rect2(26, 450, CARD_SIZE.x - 52, 84))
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


## 卡片標題（白話）：多重攻擊依武器類別寫「箭變多、刀光變多…」，專屬卡寫那把武器會怎樣（越射越痛…）。
static func card_name(id: String, weapon := "") -> String:
	if SkillDB.is_signature(id):
		return I18n.t("card.sig.%s.t" % SkillDB.weapon_of(id))
	if id == "spread" and weapon != "":
		return I18n.t("card.spread." + _category(weapon))
	return I18n.t("card.%s.name" % id)


## 一張卡上的字：{title 標題, say 說明, from 現在, to 選了之後, max 是不是專屬卡最後一級}。
## level：這張卡已經抽了幾次；total：這把武器目前累積的數值；sig：這把武器的專屬卡等級。測試也用這個檢查每一張卡。
static func face_info(id: String, rarity: String, weapon: String, level: int, total: float, sig := 0) -> Dictionary:
	var title := card_name(id, weapon)
	if SkillDB.is_signature(id):
		var last: bool = level + 1 >= SkillDB.SIGNATURE_MAX and String(WeaponPoints.icons(weapon)[2]) == "A"
		var u := WeaponPoints.card_unit(weapon)
		return {"title": title, "max": last,
			"say": I18n.t("card.sig.max", {"text": I18n.t("card.sig.%s.m" % weapon)}) if last else I18n.t("card.sig.%s.s" % weapon),
			"from": _unit(u, WeaponPoints.card_value(weapon, level)), "to": _unit(u, WeaponPoints.card_value(weapon, level + 1))}
	var v := SkillDB.value_of(id, rarity)
	var w := WeaponDB.info(weapon)
	var unit := "pct"
	var base := 0.0
	var say := "card.%s.say" % id
	match id:
		"critdmg":
			base = 200.0
		"spread":
			unit = {"bow": "arrow", "thrown": "ba"}.get(_category(weapon), "dao")
			base = float(w["shots"]) + (1.0 if weapon == "twin" and sig >= SkillDB.SIGNATURE_MAX else 0.0)
		"pierce":
			# 一次打得到幾隻＝第一隻＋貫穿幾隻；近戰本來就多穿（balance.json melee.pierce_add）
			unit = "zhi"
			base = 1.0 + float(w["pierce"]) + (float(Balance.config()["melee"]["pierce_add"]) if _melee(weapon) else 0.0)
			base += float(WeaponDB.special(weapon).get("pierce_lv", 0.0)) * sig
		"range":
			say = "card.range.reach" if _melee(weapon) or SkillDB.RANGE.has(String(WeaponDB.special(weapon).get("id", ""))) else "card.range.far"
	return {"title": title, "say": I18n.t(say), "max": false, "from": _unit(unit, base + total), "to": _unit(unit, base + total + v)}


static func _category(weapon: String) -> String:
	return String(Balance.config()["weapons"].get(weapon, {}).get("category", "bow"))


static func _melee(weapon: String) -> bool:
	return (Balance.config()["melee"]["categories"] as Array).has(_category(weapon))


static func _unit(u: String, v: float) -> String:
	return I18n.t("card.unit." + u, {"n": _fmt(v)})


## 「10% ▶ 25%」：左邊現在（小、灰），右邊選了之後（大、綠）。太長就一起縮小，不切字。
static func _change_row(card: Control, from: String, to: String, rect: Rect2) -> void:
	var fa := 42
	var fb := 60
	var arrow_w := 42.0
	var wa := 0.0
	var wb := 0.0
	while true:
		wa = _text_w(from, fa)
		wb = _text_w(to, fb)
		if wa + wb + arrow_w <= rect.size.x or fb <= 36:
			break
		fa -= 2
		fb -= 3
	var x := rect.position.x + (rect.size.x - wa - wb - arrow_w) * 0.5
	# 字級小於 40 時 UiKit.label 不會套標題字，這裡一律用粗體，整排才一致
	UiKit.style_title(InfoKit.big(card, from, Rect2(x, rect.position.y + 4, wa, rect.size.y), fa, Color(0.82, 0.86, 0.95)), fa)
	InfoKit.arrow(card, Vector2(x + wa + arrow_w * 0.5, rect.position.y + rect.size.y * 0.5 + 2), 15.0, UiKit.COLOR_YELLOW)
	UiKit.style_title(InfoKit.big(card, to, Rect2(x + wa + arrow_w, rect.position.y, wb, rect.size.y), fb, InfoKit.GREEN), fb)


static func _text_w(s: String, fs: int) -> float:
	return I18n.title_font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0


static func _fmt(v: float) -> String:
	return str(int(roundf(v))) if absf(v - roundf(v)) < 0.005 or v >= 100.0 else ("%.1f" % v if is_equal_approx(v * 10.0, roundf(v * 10.0)) else "%.2f" % v)
