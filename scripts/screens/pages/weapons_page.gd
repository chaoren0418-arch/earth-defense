extends LobbyPage
## 武器分頁（第十一階段改版）：
##   上面「出戰武器」展示台：出戰中的那把放大（光芒、地面光盤、上下浮動），旁邊是名字、等級、傷害、碎片進度條。
##   中間 5 個類別（弓弩、暗器、刀劍、長兵、法杖）。
##   下面「已擁有」大卡片：一類 10 把，一排 4 張，已擁有的排前面；每張有大圖、名字、等級、碎片進度條。
##   點卡片（或展示台的「詳情・升級」）打開整頁詳情：大圖、介紹、專長、數值、裝上、升級。

const HERO_H := 470.0
const TABS_Y := 486.0
const GRID_Y := 630.0
const CARD_W := 250.0
const CARD_H := 300.0
const CARD_GAP := 10.0

var category := ""
var view := ""

var _cat_tabs: Dictionary = {}
var _hero: Control
var _count_label: Label
var _grid: Control
var _tweens: Array[Tween] = []


func build() -> void:
	view = PlayerData.selected_weapon()
	category = String(Balance.config()["weapons"].get(view, {}).get("category", "bow"))
	_hero = Control.new()
	_hero.position = Vector2.ZERO
	_hero.size = Vector2(1080, HERO_H)
	add_child(_hero)
	_cat_tabs = sub_tabs(WeaponDB.CATEGORIES, TABS_Y, _on_category, "weaponcat.")
	_count_label = UiKit.label(self, "", Rect2(40, TABS_Y + 92, 1000, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	_grid = Control.new()
	_grid.position = Vector2(0, GRID_Y)
	_grid.size = Vector2(1080, 1562 - GRID_Y)
	add_child(_grid)


func refresh() -> void:
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	mark_tabs(_cat_tabs, category)
	_draw_hero()
	_draw_grid()


## 上陣武器展示台（0.12）：左邊主武器放大；右邊名字、等級、碎片、詳情，下面兩格副武器。
func _draw_hero() -> void:
	clear(_hero)
	var w := PlayerData.selected_weapon()
	var rarity := WeaponDB.rarity(w)
	var col := WeaponDB.rarity_color(w)
	var box := UiKit.panel(_hero, Rect2(24, 0, 1032, HERO_H))
	UiKit.label(box, I18n.t("weapons.battle_title"), Rect2(28, 12, 500, 48), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	var glow := ShowcaseGlow.new()
	glow.color = col
	glow.strength = _glow_strength(rarity)
	glow.position = Vector2(20, 50)
	glow.size = Vector2(420, 410)
	box.add_child(glow)
	var ic := WeaponIcon.new()
	ic.weapon_id = w
	ic.position = Vector2(70, 80)
	ic.size = Vector2(320, 320)
	box.add_child(ic)
	_bob(ic, 10.0)
	UiKit.icon(box, "elem_" + Balance.weapon_element(w), Rect2(350, 64, 72, 72), Color.WHITE)
	var badge := UiKit.label(box, I18n.t("weapons.slot_main"), Rect2(36, 400, 180, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_CONFIRM)
	badge.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	badge.add_theme_constant_override("outline_size", 6)
	var x := 460.0
	var level := PlayerData.weapon_level(w)
	UiKit.label(box, I18n.t(WeaponDB.name_key(w)), Rect2(x, 50, 560, 62), 48, HORIZONTAL_ALIGNMENT_LEFT, col)
	var info := WeaponDB.info(w)
	var dmg := float(info["damage"]) * Balance.weapon_multiplier(maxi(1, level))
	UiKit.label(box, I18n.t("weapons.stats", {"level": level, "max": Balance.weapon_level_max(), "damage": "%.1f" % dmg, "rate": "%.2f" % (1.0 / float(info["interval"]))}),
		Rect2(x, 112, 560, 40), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	_shard_bar(box, w, Rect2(x, 158, 540, 36), 22)
	var b := UiKit.button(box, I18n.t("weapons.details"), Rect2(x, 204, 540, 70), 28, "primary")
	b.pressed.connect(_on_view.bind(w))
	# 兩格副武器
	var subs := PlayerData.loadout()
	var open := Meta.weapon_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["weapon_slots"]["stages"])
	for i in 2:
		_sub_slot(box, i, String(subs[i]) if i < open else "", i < open, unlocks[i], Rect2(x + i * 276, 290, 264, 160))


func _sub_slot(parent: Control, i: int, wid: String, is_open: bool, unlock: int, rect: Rect2) -> void:
	var b := UiKit.button(parent, "", rect, 22, "secondary")
	b.flat = true
	b.name = "SubSlot%d" % i
	var r := WeaponDB.rarity(wid) if wid != "" else "green"
	var box := UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), r, false)
	box.show_behind_parent = true
	if wid == "":
		box.modulate = Color(0.6, 0.65, 0.75, 0.8)
	UiKit.label(b, I18n.t("weapons.slot_sub", {"n": i + 1}), Rect2(0, 8, rect.size.x, 32), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	if not is_open:
		UiKit.label(b, I18n.t("weapons.slot_locked", {"n": unlock}), Rect2(8, 60, rect.size.x - 16, 70), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
		b.pressed.connect(func() -> void: lobby.show_note(I18n.t("weapons.slot_locked", {"n": unlock}), UiKit.COLOR_TEXT_DIM))
		return
	if wid == "":
		UiKit.label(b, "+", Rect2(0, 34, rect.size.x, 70), 64, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75))
		UiKit.label(b, I18n.t("weapons.slot_empty"), Rect2(6, 108, rect.size.x - 12, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		b.pressed.connect(func() -> void:
			Sfx.play("ui_click")
			lobby.show_note(I18n.t("weapons.pick_hint", {"n": i + 1}), UiKit.COLOR_YELLOW))
		return
	var badge := WeaponBadge.new()
	badge.position = Vector2(12, 44)
	badge.size = Vector2(100, 100)
	b.add_child(badge)
	badge.set_weapon(wid)
	UiKit.label(b, I18n.t(WeaponDB.name_key(wid)), Rect2(116, 54, rect.size.x - 124, 56), 26, HORIZONTAL_ALIGNMENT_LEFT, WeaponDB.rarity_color(wid), true)
	UiKit.label(b, I18n.t("lobby.weapon_level", {"level": PlayerData.weapon_level(wid)}), Rect2(116, 110, rect.size.x - 124, 32), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	b.pressed.connect(_on_view.bind(wid))


## 一類 10 把的大卡片。
func _draw_grid() -> void:
	clear(_grid)
	var ids: Array = []
	var have := 0
	for id in WeaponDB.ORDER:
		if String(Balance.config()["weapons"][id].get("category", "")) == category:
			ids.append(id)
			if PlayerData.weapon_level(id) > 0:
				have += 1
	ids.sort_custom(func(a, b):
		var oa := PlayerData.weapon_level(a) > 0
		var ob := PlayerData.weapon_level(b) > 0
		if oa != ob:
			return oa
		return Balance.rarity_index(WeaponDB.rarity(a)) < Balance.rarity_index(WeaponDB.rarity(b)))
	UiKit.set_text(_count_label, I18n.t("weapons.owned_count", {"have": have, "total": ids.size()}) + "　" +
		I18n.t("weapons.collection", {"have": PlayerData.owned_weapons().size(), "total": WeaponDB.ORDER.size()}))
	for i in ids.size():
		var id := String(ids[i])
		var level := PlayerData.weapon_level(id)
		var rect := Rect2(25 + (i % 4) * (CARD_W + CARD_GAP), (i / 4) * (CARD_H + CARD_GAP), CARD_W, CARD_H)
		var b := UiKit.button(_grid, "", rect, 24, "secondary")
		b.flat = true
		var box := UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), WeaponDB.rarity(id), id == PlayerData.selected_weapon())
		box.show_behind_parent = true
		if level > 0 and Balance.rarity_index(WeaponDB.rarity(id)) >= 3:
			var g := ShowcaseGlow.new()
			g.color = WeaponDB.rarity_color(id)
			g.strength = 0.45
			g.floor_disc = false
			g.position = Vector2(25, 8)
			g.size = Vector2(200, 190)
			b.add_child(g)
		var ic := WeaponIcon.new()
		ic.weapon_id = id
		ic.dim = level <= 0
		ic.position = Vector2(30, 14)
		ic.size = Vector2(190, 180)
		b.add_child(ic)
		# 0.13：左上角屬性徽章
		UiKit.icon(b, "elem_" + Balance.weapon_element(id), Rect2(10, 10, 48, 48), Color.WHITE).modulate = Color.WHITE if level > 0 else Color(1, 1, 1, 0.5)
		var slot_tag := ""
		if id == PlayerData.selected_weapon():
			slot_tag = I18n.t("weapons.slot_main")
		elif PlayerData.loadout().has(id):
			slot_tag = I18n.t("weapons.sub_tag")
		if slot_tag != "":
			var tag := UiKit.label(b, slot_tag, Rect2(55, 160, 140, 34), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_CONFIRM)
			tag.add_theme_color_override("font_outline_color", Color(0, 0, 0))
			tag.add_theme_constant_override("outline_size", 5)
		UiKit.label(b, I18n.t(WeaponDB.name_key(id)), Rect2(6, 194, 238, 40), 27, HORIZONTAL_ALIGNMENT_CENTER, WeaponDB.rarity_color(id))
		var sub := I18n.t("lobby.weapon_level", {"level": level}) if level > 0 else I18n.t("weapons.locked_at", {"n": Balance.weapon_unlock_stage(id)})
		UiKit.label(b, sub, Rect2(6, 230, 238, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW if level > 0 else UiKit.COLOR_TEXT_DIM)
		_shard_bar(b, id, Rect2(18, 262, 214, 26), 18)
		b.pressed.connect(_on_view.bind(id))


## 碎片進度條：還沒擁有時是「集滿解鎖」，擁有後是「下一級要的碎片」；滿級顯示「已滿級」。
func _shard_bar(parent: Control, w: String, rect: Rect2, font: int) -> void:
	var level := PlayerData.weapon_level(w)
	var have := PlayerData.weapon_shards(w)
	var need := Balance.weapon_unlock_shards(w) if level <= 0 else (Balance.weapon_upgrade_shards(w, level) if level < Balance.weapon_level_max() else 0)
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.08, 0.9)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(rect.size.y * 0.5))
	bg.add_theme_stylebox_override("panel", sb)
	parent.add_child(bg)
	UiKit.place(bg, parent, rect)
	var ratio := 1.0 if need <= 0 else clampf(float(have) / float(need), 0.0, 1.0)
	if ratio > 0.0:
		var fill := Panel.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fs := StyleBoxFlat.new()
		fs.bg_color = UiKit.COLOR_CONFIRM if ratio >= 1.0 else Color(0.35, 0.65, 1.0)
		fs.set_corner_radius_all(int(rect.size.y * 0.5))
		fill.add_theme_stylebox_override("panel", fs)
		bg.add_child(fill)
		fill.position = Vector2(3, 3)
		fill.size = Vector2(maxf(rect.size.y - 6, (rect.size.x - 6) * ratio), rect.size.y - 6)
	var text := I18n.t("weapons.max_short") if need <= 0 else I18n.t("weapons.shard_bar", {"have": have, "need": need})
	var l := UiKit.label(bg, text, Rect2(0, 0, rect.size.x, rect.size.y), font, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 4)


func _tags(w: String) -> String:
	var info := WeaponDB.info(w)
	return " · ".join([I18n.t("rarity." + WeaponDB.rarity(w)), I18n.t("element." + Balance.weapon_element(w)), I18n.t("weaponcat." + String(Balance.config()["weapons"][w].get("category", ""))),
		I18n.t("damage." + String(info["damage_type"])), I18n.t("pattern." + String(info["pattern"]))])


static func _glow_strength(rarity: String) -> float:
	return [0.45, 0.55, 0.7, 0.85, 1.0][clampi(Balance.rarity_index(rarity), 0, 4)]


func _bob(node: Control, amount: float) -> void:
	var y0 := node.position.y
	var t := node.create_tween().set_loops()
	t.tween_property(node, "position:y", y0 - amount, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(node, "position:y", y0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tweens.append(t)


## 整頁詳情。
func _open_detail(w: String) -> void:
	view = w
	var info := WeaponDB.info(w)
	var col := WeaponDB.rarity_color(w)
	var sheet: Control = lobby.make_sheet(I18n.t(WeaponDB.name_key(w)))
	sheet.get_child(0).add_theme_color_override("font_color", col)
	var level := PlayerData.weapon_level(w)
	var glow := ShowcaseGlow.new()
	glow.color = col
	glow.strength = _glow_strength(WeaponDB.rarity(w))
	glow.position = Vector2(230, 250)
	glow.size = Vector2(620, 600)
	sheet.add_child(glow)
	var ic := WeaponIcon.new()
	ic.weapon_id = w
	ic.dim = level <= 0
	ic.position = Vector2(300, 300)
	ic.size = Vector2(480, 480)
	sheet.add_child(ic)
	# 0.13：屬性徽章（右上）→ 剋的屬性 +25%（圖示加數字）
	var we := Balance.weapon_element(w)
	var tgt := String(Balance.config()["elements"]["beats"][we])
	UiKit.icon(sheet, "elem_" + we, Rect2(716, 280, 84, 84), Color.WHITE)
	UiKit.label(sheet, "→", Rect2(800, 280, 44, 84), 48, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	UiKit.icon(sheet, "elem_" + tgt, Rect2(846, 280, 84, 84), Color.WHITE)
	UiKit.label(sheet, "+%d%%" % roundi((float(Balance.config()["elements"]["counter_x"]) - 1.0) * 100.0), Rect2(716, 366, 214, 56), 44, HORIZONTAL_ALIGNMENT_CENTER, Color(0.45, 1.0, 0.55))
	var t := ic.create_tween().set_loops()
	t.tween_property(ic, "position:y", 286.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(ic, "position:y", 300.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	UiKit.label(sheet, _tags(w), Rect2(40, 860, 1000, 44), 28, HORIZONTAL_ALIGNMENT_CENTER, col)
	UiKit.label(sheet, I18n.t(WeaponDB.desc_key(w)), Rect2(80, 908, 920, 84), 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	var wcat := String(Balance.config()["weapons"][w].get("category", ""))
	var note := ""
	if (Balance.config()["melee"]["categories"] as Array).has(wcat):
		note = I18n.t("weapons.melee_note")
	elif wcat == "staff":
		note = I18n.t("weapons.magic_note")
	if note != "":
		UiKit.label(sheet, note, Rect2(80, 994, 920, 64), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.75, 0.55) if wcat != "staff" else Color(0.7, 0.8, 1.0), true)
	var sp := UiKit.label(sheet, I18n.t("lobby.weapon_special", {"special": I18n.t(WeaponDB.special_key(w))}), Rect2(80, 1062, 920, 110), 25, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM, true)
	sp.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_shard_bar(sheet, w, Rect2(190, 1236, 700, 44), 26)
	if level <= 0:
		UiKit.label(sheet, I18n.t("lobby.weapon_get_at", {"n": Balance.weapon_unlock_stage(w)}), Rect2(80, 1180, 920, 50), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		return
	var dmg := float(info["damage"]) * Balance.weapon_multiplier(level)
	UiKit.label(sheet, I18n.t("weapons.stats", {"level": level, "max": Balance.weapon_level_max(), "damage": "%.1f" % dmg, "rate": "%.2f" % (1.0 / float(info["interval"]))}),
		Rect2(80, 1180, 920, 50), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	# 上陣：設為主武器、放副武器 1、放副武器 2（0.12）
	var equipped := w == PlayerData.selected_weapon()
	var equip := UiKit.button(sheet, I18n.t("weapons.is_main") if equipped else I18n.t("weapons.equip"), Rect2(60, 1296, 310, 110), 32, "selected" if equipped else "confirm")
	equip.disabled = equipped or lobby.busy
	equip.pressed.connect(_on_equip.bind(w))
	var subs := PlayerData.loadout()
	var open := Meta.weapon_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["weapon_slots"]["stages"])
	for i in 2:
		var rect := Rect2(385 + i * 325, 1296, 310, 110)
		var in_slot := String(subs[i]) == w and i < open
		var text := I18n.t("weapons.set_sub", {"n": i + 1})
		if i >= open:
			text = I18n.t("weapons.slot_locked", {"n": unlocks[i]})
		elif in_slot:
			text = I18n.t("weapons.unequip_sub")
		var sb := UiKit.button(sheet, text, rect, 28 if i < open else 22, "secondary" if in_slot or i >= open else "primary")
		sb.name = "SetSub%d" % i
		sb.disabled = lobby.busy or i >= open or equipped
		sb.pressed.connect(_on_set_sub.bind(i, "" if in_slot else w, w))
	if level < Balance.weapon_level_max():
		var price := Rules.weapon_upgrade_price(PlayerData.profile, w)
		var up := UiKit.button(sheet, I18n.t("lobby.weapon_upgrade", {"need": int(price["shards"])}), Rect2(80, 1426, 440, 110), 34, "primary")
		up.disabled = lobby.busy or int(price["missing"]) > 0 or not AccountService.can_progress()
		up.pressed.connect(_on_upgrade.bind(w, false))
		if int(price["missing"]) > 0:
			var gold := UiKit.button(sheet, I18n.t("lobby.weapon_upgrade_gold", {"gold": Art.format_number(int(price["gold"])), "n": int(price["missing"])}), Rect2(560, 1426, 440, 110), 28, "yellow")
			gold.disabled = lobby.busy or PlayerData.gold() < int(price["gold"]) or not AccountService.can_progress()
			gold.pressed.connect(_on_upgrade.bind(w, true))
	else:
		UiKit.label(sheet, I18n.t("lobby.weapon_max"), Rect2(80, 1450, 920, 60), 30, HORIZONTAL_ALIGNMENT_CENTER)
	var sig := int(Balance.config()["weapon_levels"]["sig_start_level"])
	UiKit.label(sheet, I18n.t("weapons.sig_ready") if level >= sig else I18n.t("weapons.sig_hint", {"n": sig}), Rect2(80, 1550, 920, 60), 24, HORIZONTAL_ALIGNMENT_CENTER,
		UiKit.COLOR_CONFIRM if level >= sig else UiKit.COLOR_TEXT_DIM, true)


func _on_category(c: String) -> void:
	category = c
	refresh()


func _on_view(id: String) -> void:
	Sfx.play("ui_click")
	Settings.mark_tutorial("lobby_weapons")
	_open_detail(id)


func _on_equip(w: String) -> void:
	await lobby.act(func() -> String: return "" if await AccountService.select_weapon(w) else "weapon_locked", "ui_click")
	if lobby.has_sheet():
		_open_detail(w)


func _on_set_sub(slot: int, weapon: String, view_id: String) -> void:
	await lobby.act(func() -> String: return await AccountService.meta("weapon_slot", {"slot": slot, "weapon": weapon}), "ui_click")
	if lobby.has_sheet():
		_open_detail(view_id)


func _on_upgrade(w: String, use_gold: bool) -> void:
	await lobby.act(func() -> String: return await AccountService.upgrade_weapon(w, use_gold))
	if lobby.has_sheet():
		_open_detail(w)
