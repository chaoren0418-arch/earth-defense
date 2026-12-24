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
	_count_label = UiKit.label(self, "", Rect2(40, TABS_Y + 94, 1000, 46), 36, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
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
	UiKit.label(box, I18n.t("weapons.battle_title"), Rect2(28, 18, 420, 60), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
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
	UiKit.icon(box, "elem_" + Balance.weapon_element(w), Rect2(32, 80, 84, 84), Color.WHITE)
	InfoKit.tag(box, I18n.t("weapons.slot_main"), Rect2(126, 396, 200, 60), 40, Color(0.1, 0.55, 0.25))
	var x := 440.0
	var level := PlayerData.weapon_level(w)
	UiKit.label(box, I18n.t(WeaponDB.name_key(w)), Rect2(x, 14, 570, 72), 54, HORIZONTAL_ALIGNMENT_LEFT, col)
	InfoKit.chips(box, _stat_chips(w, level), Rect2(x, 88, 570, 60), 40, "left", 26.0)
	UiKit.icon(box, "icon_shard", Rect2(x, 152, 60, 60))
	_shard_bar(box, w, Rect2(x + 66, 160, 260, 46), 34)
	var b := UiKit.button(box, I18n.t("weapons.details"), Rect2(x + 340, 150, 226, 72), 42, "primary")
	b.pressed.connect(_on_view.bind(w))
	# 兩格副武器
	var subs := PlayerData.loadout()
	var open := Meta.weapon_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["weapon_slots"]["stages"])
	for i in 2:
		_sub_slot(box, i, String(subs[i]) if i < open else "", i < open, unlocks[i], Rect2(x + i * 288, 234, 278, 216))


func _sub_slot(parent: Control, i: int, wid: String, is_open: bool, unlock: int, rect: Rect2) -> void:
	var b := UiKit.button(parent, "", rect, 22, "secondary")
	b.flat = true
	b.name = "SubSlot%d" % i
	var r := WeaponDB.rarity(wid) if wid != "" else "green"
	var box := UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), r, false)
	box.show_behind_parent = true
	if wid == "":
		box.modulate = Color(0.6, 0.65, 0.75, 0.8)
	# 字都放在外框裡面：上緣中間有菱形飾，下緣有粗邊
	if wid == "":
		UiKit.label(b, I18n.t("weapons.slot_sub", {"n": i + 1}), Rect2(0, 20, rect.size.x, 46), 36, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	if not is_open:
		UiKit.lock_icon(b, Rect2(rect.size.x * 0.5 - 38, 68, 76, 76))
		UiKit.label(b, InfoKit.unlock_text(unlock), Rect2(14, 144, rect.size.x - 28, 50), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.86, 0.5))
		b.pressed.connect(func() -> void: lobby.show_note(InfoKit.unlock_text(unlock), UiKit.COLOR_YELLOW))
		return
	if wid == "":
		UiKit.icon(b, "ui_plus", Rect2(rect.size.x * 0.5 - 38, 68, 76, 76))
		UiKit.label(b, I18n.t("weapons.slot_empty"), Rect2(14, 144, rect.size.x - 28, 50), 38, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		b.pressed.connect(func() -> void:
			Sfx.play("ui_click")
			lobby.show_note(I18n.t("weapons.pick_hint", {"n": i + 1}), UiKit.COLOR_YELLOW))
		return
	var badge := WeaponBadge.new()
	badge.position = Vector2(16, 40)
	badge.size = Vector2(104, 104)
	b.add_child(badge)
	badge.set_weapon(wid)
	UiKit.label(b, I18n.t("weapons.slot_sub", {"n": i + 1}), Rect2(124, 42, rect.size.x - 138, 46), 36, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	UiKit.label(b, I18n.t("lobby.weapon_level", {"level": PlayerData.weapon_level(wid)}), Rect2(124, 86, rect.size.x - 138, 52), 42, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	UiKit.label(b, I18n.t(WeaponDB.name_key(wid)), Rect2(14, 146, rect.size.x - 28, 48), 38, HORIZONTAL_ALIGNMENT_CENTER, WeaponDB.rarity_color(wid))
	b.pressed.connect(_on_view.bind(wid))


## 等級、傷害、每秒幾下：一排圖＋短字。
func _stat_chips(w: String, level: int) -> Array:
	var info := WeaponDB.info(w)
	var dmg := float(info["damage"]) * Balance.weapon_multiplier(maxi(1, level))
	return [["", I18n.t("lobby.weapon_level", {"level": level}), UiKit.COLOR_YELLOW], ["icon_power", I18n.t("weapons.dmg", {"n": "%.0f" % dmg})], ["icon_rapid", I18n.t("weapons.rate", {"n": "%.1f" % (1.0 / float(info["interval"]))})]]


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
	UiKit.set_text(_count_label, I18n.t("weaponcat." + category) + "  " + I18n.t("weapons.owned_count", {"have": have, "total": ids.size()}))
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
			g.position = Vector2(35, 0)
			g.size = Vector2(180, 170)
			b.add_child(g)
		var ic := WeaponIcon.new()
		ic.weapon_id = id
		ic.dim = level <= 0
		ic.position = Vector2(40, 4)
		ic.size = Vector2(170, 166)
		b.add_child(ic)
		# 0.13：左上角屬性徽章
		UiKit.icon(b, "elem_" + Balance.weapon_element(id), Rect2(8, 8, 58, 58), Color.WHITE).modulate = Color.WHITE if level > 0 else Color(1, 1, 1, 0.5)
		var slot_tag := ""
		if id == PlayerData.selected_weapon():
			slot_tag = I18n.t("weapons.slot_main")
		elif PlayerData.loadout().has(id):
			slot_tag = I18n.t("weapons.sub_tag")
		if slot_tag != "":
			InfoKit.tag(b, slot_tag, Rect2(CARD_W - 148, 6, 142, 48), 34, Color(0.1, 0.55, 0.25))
		UiKit.label(b, I18n.t(WeaponDB.name_key(id)), Rect2(4, 168, 242, 48), 38, HORIZONTAL_ALIGNMENT_CENTER, WeaponDB.rarity_color(id))
		if level > 0:
			UiKit.label(b, I18n.t("lobby.weapon_level", {"level": level}), Rect2(6, 212, 238, 42), 34, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
		else:
			# 鎖頭放在圖上，字自己一行才夠大
			UiKit.icon(b, "ui_lock", Rect2(170, 98, 66, 66))
			UiKit.label(b, InfoKit.unlock_text(Balance.weapon_unlock_stage(id)), Rect2(2, 210, 246, 46), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.86, 0.5))
		_shard_bar(b, id, Rect2(18, 256, 214, 36), 30)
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
	var text := I18n.t("weapons.max_short") if need <= 0 else "%d / %d" % [have, need]
	var l := UiKit.label(bg, text, Rect2(0, 0, rect.size.x, rect.size.y), font, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 8)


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
	glow.position = Vector2(80, 250)
	glow.size = Vector2(620, 600)
	sheet.add_child(glow)
	var ic := WeaponIcon.new()
	ic.weapon_id = w
	ic.dim = level <= 0
	ic.position = Vector2(150, 300)
	ic.size = Vector2(480, 480)
	sheet.add_child(ic)
	# 右邊：剋什麼屬性、類型、稀有度；「i」裡是完整說明
	var we := Balance.weapon_element(w)
	var beats := String(Balance.config()["elements"]["beats"][we])
	# 這把武器的屬性，和它剋制的屬性（REN 12/24：寫成「剋制 [地圖示] 地屬性」，不用箭頭）
	UiKit.icon(sheet, "elem_" + we, Rect2(800, 292, 120, 120))
	InfoKit.big(sheet, I18n.t("stage.beats"), Rect2(700, 412, 320, 54), 42, InfoKit.GREEN)
	InfoKit.chips(sheet, [["elem_" + beats, InfoKit.element_attr(beats), InfoKit.GREEN]], Rect2(700, 466, 320, 64), 42, "center", 8.0)
	InfoKit.big(sheet, I18n.t("stage.fears_dmg", {"pct": roundi((float(Balance.config()["elements"]["counter_x"]) - 1.0) * 100.0)}), Rect2(700, 528, 320, 46), 34, InfoKit.GREEN)
	var wcat := String(Balance.config()["weapons"][w].get("category", ""))
	var melee: bool = (Balance.config()["melee"]["categories"] as Array).has(wcat)
	UiKit.label(sheet, I18n.t("weaponcat." + wcat), Rect2(700, 570, 320, 60), 46, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.label(sheet, I18n.t("rarity." + WeaponDB.rarity(w)), Rect2(700, 630, 320, 60), 46, HORIZONTAL_ALIGNMENT_CENTER, col)
	if melee:
		InfoKit.tag(sheet, I18n.t("weapons.melee_short"), Rect2(770, 700, 180, 64), 40, Color(0.75, 0.35, 0.1))
	var more: Array = (I18n.t(WeaponDB.special_key(w)) as String).replace("；", "\n").replace("：", "\n").replace("，", "\n").replace("（", "\n").replace("）", "").split("\n")
	if melee:
		more.append(I18n.t("weapons.melee_info"))
	elif wcat == "staff":
		more.append(I18n.t("weapons.magic_info"))
	InfoKit.info_button(sheet, Rect2(950, 170, 80, 80), I18n.t(WeaponDB.name_key(w)), more)
	var t := ic.create_tween().set_loops()
	t.tween_property(ic, "position:y", 286.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(ic, "position:y", 300.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 兩個特色（圖＋短句）、覺醒一句
	var pts := WeaponPoints.icons(w)
	for i in 2:
		var c := InfoKit.pill(sheet, Rect2(60 + i * 488, 858, 472, 130), InfoKit.CARD_BG, InfoKit.CARD_BORDER, 24)
		InfoKit.chips(c, [[pts[i], I18n.t("weapon.%s.p%d" % [w, i + 1])]], Rect2(18, 22, 436, 86), 46, "center", 10.0)
	var aw := InfoKit.pill(sheet, Rect2(60, 1002, 960, 92), Color(0.4, 0.29, 0.04, 0.95), UiKit.COLOR_YELLOW, 24)
	InfoKit.chips(aw, [["", "★★★ " + I18n.t("weapons.awaken") if pts[2] == "A" else I18n.t("weapons.per_level"), UiKit.COLOR_YELLOW], ["", I18n.t("weapon.%s.top" % w)]], Rect2(20, 14, 920, 64), 44, "center", 40.0)
	UiKit.icon(sheet, "icon_shard", Rect2(110, 1206, 84, 84))
	_shard_bar(sheet, w, Rect2(204, 1220, 766, 56), 42)
	if level <= 0:
		InfoKit.lock(sheet, InfoKit.unlock_text(Balance.weapon_unlock_stage(w)), Rect2(80, 1112, 920, 84), 56)
		return
	InfoKit.chips(sheet, _stat_chips(w, level), Rect2(40, 1118, 1000, 74), 50, "center", 44.0)
	# 上陣：設為主武器、放副武器 1、放副武器 2（0.12）
	var equipped := w == PlayerData.selected_weapon()
	var equip := UiKit.button(sheet, I18n.t("weapons.is_main") if equipped else I18n.t("weapons.equip"), Rect2(60, 1300, 310, 124), 46, "selected" if equipped else "confirm")
	equip.disabled = equipped or lobby.busy
	equip.pressed.connect(_on_equip.bind(w))
	var subs := PlayerData.loadout()
	var open := Meta.weapon_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["weapon_slots"]["stages"])
	for i in 2:
		var rect := Rect2(385 + i * 325, 1300, 310, 124)
		var in_slot := String(subs[i]) == w and i < open
		var text := I18n.t("weapons.set_sub", {"n": i + 1})
		if i >= open:
			text = InfoKit.unlock_text(unlocks[i])
		elif in_slot:
			text = I18n.t("weapons.unequip_sub")
		var sb := UiKit.button(sheet, text, rect, 44, "secondary" if in_slot or i >= open else "primary")
		sb.name = "SetSub%d" % i
		if i >= open:
			InfoKit.face(sb, [["ui_lock", text, Color(1.0, 0.86, 0.5)]], text, 40, 56.0)
		sb.disabled = lobby.busy or i >= open or equipped
		sb.pressed.connect(_on_set_sub.bind(i, "" if in_slot else w, w))
	if level < Balance.weapon_level_max():
		var price := Rules.weapon_upgrade_price(PlayerData.profile, w)
		var short := int(price["missing"]) > 0  # 碎片不夠：旁邊多一顆用金幣補的按鈕
		var up := UiKit.button(sheet, "", Rect2(60 if short else 305, 1440, 470, 140), 34, "primary")
		InfoKit.face(up, [["", I18n.t("lobby.upgrade")], ["icon_shard", Art.format_price(int(price["shards"]))]], I18n.t("lobby.weapon_upgrade", {"need": int(price["shards"])}), 50, 76.0)
		up.disabled = lobby.busy or int(price["missing"]) > 0 or not AccountService.can_progress()
		up.pressed.connect(_on_upgrade.bind(w, false))
		if short:
			var gold := UiKit.button(sheet, "", Rect2(550, 1440, 470, 140), 28, "yellow")
			var gold_text := Art.format_price(int(price["gold"]))
			InfoKit.face(gold, [["", I18n.t("lobby.upgrade")], ["icon_gold", gold_text]], I18n.t("lobby.weapon_upgrade_gold", {"gold": gold_text, "n": int(price["missing"])}), 48, 72.0)
			gold.disabled = lobby.busy or PlayerData.gold() < int(price["gold"]) or not AccountService.can_progress()
			gold.pressed.connect(_on_upgrade.bind(w, true))
	else:
		UiKit.label(sheet, I18n.t("lobby.weapon_max"), Rect2(80, 1460, 920, 90), 54, HORIZONTAL_ALIGNMENT_CENTER)
	var sig := int(Balance.config()["weapon_levels"]["sig_start_level"])
	var ready := level >= sig
	InfoKit.chips(sheet, [["cards", I18n.t("weapons.sig_card"), UiKit.COLOR_YELLOW], ["ui_check" if ready else "ui_lock", I18n.t("weapons.sig_open") if ready else I18n.t("weapons.sig_at", {"n": sig}), InfoKit.GREEN if ready else Color(1.0, 0.86, 0.5)]], Rect2(40, 1602, 1000, 80), 46, "center", 34.0)


func _on_category(c: String) -> void:
	category = c
	refresh()


func _on_view(id: String) -> void:
	Sfx.play("ui_click")
	Settings.mark_tutorial("lobby_weapons")
	_open_detail(id)


func _on_equip(w: String) -> void:
	var err: String = await lobby.act(func() -> String: return "" if await AccountService.select_weapon(w) else "weapon_locked", "ui_click")
	if lobby.has_sheet():
		_open_detail(w)
		if err == "":
			_detail_fx(w)


func _on_set_sub(slot: int, weapon: String, view_id: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("weapon_slot", {"slot": slot, "weapon": weapon}), "ui_click")
	if lobby.has_sheet():
		_open_detail(view_id)
		if err == "" and weapon != "":
			_detail_fx(view_id)


func _on_upgrade(w: String, use_gold: bool) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.upgrade_weapon(w, use_gold))
	if lobby.has_sheet():
		_open_detail(w)
		if err == "":
			_detail_fx(w, "Lv +1")


## 詳情頁大圖上的成功特效（上陣、升級）。
func _detail_fx(w: String, text := "") -> void:
	lobby.celebrate(Rect2(150, 300, 480, 480), text, WeaponDB.rarity_color(w).lightened(0.2))
