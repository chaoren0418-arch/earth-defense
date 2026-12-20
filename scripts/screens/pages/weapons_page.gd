extends LobbyPage
## 武器分頁：5 類（槍械、穿透散射、爆破投擲、冷兵器、元素）× 5 稀有度（綠、藍、紅、紫、金）。
## 上面選類別，中間是那一類的 10 把（一欄一個稀有度），下面是選中武器的說明、專長、升級和裝備。

var category := ""
var view := ""

var _cat_tabs: Dictionary = {}
var _grid: Control
var _detail: Control


func build() -> void:
	view = PlayerData.selected_weapon()
	category = String(Balance.config()["weapons"].get(view, {}).get("category", "bow"))
	_cat_tabs = sub_tabs(WeaponDB.CATEGORIES, 10, _on_category, "weaponcat.")
	var owned := PlayerData.owned_weapons().size()
	UiKit.label(self, I18n.t("weapons.collection", {"have": owned, "total": WeaponDB.ORDER.size()}), Rect2(40, 100, 1000, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	_grid = Control.new()
	_grid.position = Vector2(0, 150)
	_grid.size = Vector2(1080, 420)
	add_child(_grid)
	_detail = Control.new()
	_detail.position = Vector2(0, 580)
	_detail.size = Vector2(1080, 1080)
	add_child(_detail)


func refresh() -> void:
	mark_tabs(_cat_tabs, category)
	clear(_grid)
	var ids: Array = []
	for id in WeaponDB.ORDER:
		if String(Balance.config()["weapons"][id].get("category", "")) == category:
			ids.append(id)
	ids.sort_custom(func(a, b): return Balance.rarity_index(WeaponDB.rarity(a)) < Balance.rarity_index(WeaponDB.rarity(b)))
	for i in ids.size():
		var id := String(ids[i])
		var level := PlayerData.weapon_level(id)
		# 第九階段：每類 10 把，一欄一個稀有度（綠藍紅紫金），每欄上下兩把
		var rect := Rect2(24 + (i / 2) * 208, (i % 2) * 212, 196, 204)
		var b := UiKit.button(_grid, "", rect, 24, "secondary")
		b.flat = true
		var box := UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), WeaponDB.rarity(id), id == view)
		box.show_behind_parent = true
		var ic := WeaponIcon.new()
		ic.weapon_id = id
		ic.dim = level <= 0
		ic.position = Vector2(46, 6)
		ic.size = Vector2(104, 104)
		b.add_child(ic)
		UiKit.label(b, I18n.t(WeaponDB.name_key(id)), Rect2(4, 108, 188, 40), 25, HORIZONTAL_ALIGNMENT_CENTER, WeaponDB.rarity_color(id))
		var sub := I18n.t("lobby.weapon_level", {"level": level}) if level > 0 else I18n.t("weapons.locked_at", {"n": Balance.weapon_unlock_stage(id)})
		UiKit.label(b, sub, Rect2(4, 144, 188, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW if level > 0 else UiKit.COLOR_TEXT_DIM)
		if id == PlayerData.selected_weapon():
			UiKit.label(b, I18n.t("weapons.equipped"), Rect2(4, 172, 188, 28), 18, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_CONFIRM)
		b.pressed.connect(_on_view.bind(id))
	_draw_detail()


func _draw_detail() -> void:
	clear(_detail)
	var w := view
	var info := WeaponDB.info(w)
	UiKit.panel(_detail, Rect2(24, 0, 1032, 930))
	var ic := WeaponIcon.new()
	ic.weapon_id = w
	ic.dim = PlayerData.weapon_level(w) <= 0
	ic.position = Vector2(50, 30)
	ic.size = Vector2(220, 220)
	_detail.add_child(ic)
	UiKit.label(_detail, I18n.t(WeaponDB.name_key(w)), Rect2(290, 24, 740, 70), 52, HORIZONTAL_ALIGNMENT_LEFT, WeaponDB.rarity_color(w))
	var tags := [I18n.t("rarity." + WeaponDB.rarity(w)), I18n.t("weaponcat." + String(Balance.config()["weapons"][w].get("category", ""))),
		I18n.t("damage." + String(info["damage_type"])), I18n.t("pattern." + String(info["pattern"]))]
	UiKit.label(_detail, " · ".join(tags), Rect2(290, 96, 740, 44), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
	UiKit.label(_detail, I18n.t(WeaponDB.desc_key(w)), Rect2(290, 142, 740, 100), 28, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	var sp := UiKit.label(_detail, I18n.t("lobby.weapon_special", {"special": I18n.t(WeaponDB.special_key(w))}), Rect2(50, 270, 980, 150), 27, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM, true)
	var wcat := String(Balance.config()["weapons"][w].get("category", ""))
	if (Balance.config()["melee"]["categories"] as Array).has(wcat):
		UiKit.label(_detail, I18n.t("weapons.melee_note"), Rect2(50, 236, 980, 34), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.7, 0.5))
	elif wcat == "staff":
		UiKit.label(_detail, I18n.t("weapons.magic_note"), Rect2(50, 236, 980, 34), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(0.7, 0.8, 1.0))
	sp.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var level := PlayerData.weapon_level(w)
	var shards := PlayerData.weapon_shards(w)
	var y := 440.0
	if level <= 0:
		UiKit.label(_detail, I18n.t("lobby.weapon_collect", {"have": shards, "need": Balance.weapon_unlock_shards(w)}), Rect2(50, y, 980, 60), 32, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.label(_detail, I18n.t("lobby.weapon_get_at", {"n": Balance.weapon_unlock_stage(w)}), Rect2(50, y + 70, 980, 60), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		return
	var dmg := float(info["damage"]) * Balance.weapon_multiplier(level)
	UiKit.label(_detail, I18n.t("weapons.stats", {"level": level, "max": Balance.weapon_level_max(), "damage": "%.1f" % dmg, "rate": "%.2f" % (1.0 / float(info["interval"]))}),
		Rect2(50, y, 980, 50), 30, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	if level >= Balance.weapon_level_max():
		UiKit.label(_detail, I18n.t("lobby.weapon_max"), Rect2(50, y + 60, 980, 50), 30)
	else:
		UiKit.label(_detail, I18n.t("lobby.weapon_shards", {"have": shards, "need": Balance.weapon_upgrade_shards(w, level)}), Rect2(50, y + 60, 980, 50), 28)
	var equip := UiKit.button(_detail, I18n.t("weapons.equip") if w != PlayerData.selected_weapon() else I18n.t("weapons.equipped"), Rect2(50, 580, 460, 120), 40, "confirm" if w != PlayerData.selected_weapon() else "selected")
	equip.disabled = w == PlayerData.selected_weapon() or lobby.busy
	equip.pressed.connect(_on_equip)
	if level < Balance.weapon_level_max():
		var price := Rules.weapon_upgrade_price(PlayerData.profile, w)
		var up := UiKit.button(_detail, I18n.t("lobby.weapon_upgrade", {"need": int(price["shards"])}), Rect2(530, 580, 480, 120), 34, "primary")
		up.disabled = lobby.busy or int(price["missing"]) > 0 or not AccountService.can_progress()
		up.pressed.connect(_on_upgrade.bind(false))
		if int(price["missing"]) > 0:
			var gold := UiKit.button(_detail, I18n.t("lobby.weapon_upgrade_gold", {"gold": Art.format_number(int(price["gold"])), "n": int(price["missing"])}), Rect2(530, 712, 480, 100), 28, "yellow")
			gold.disabled = lobby.busy or PlayerData.gold() < int(price["gold"]) or not AccountService.can_progress()
			gold.pressed.connect(_on_upgrade.bind(true))
	if level >= int(Balance.config()["weapon_levels"]["sig_start_level"]):
		UiKit.label(_detail, I18n.t("weapons.sig_ready"), Rect2(50, 840, 980, 60), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_CONFIRM, true)
	else:
		UiKit.label(_detail, I18n.t("weapons.sig_hint", {"n": int(Balance.config()["weapon_levels"]["sig_start_level"])}), Rect2(50, 840, 980, 60), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)


func _on_category(c: String) -> void:
	category = c
	refresh()


func _on_view(id: String) -> void:
	Sfx.play("ui_click")
	view = id
	Settings.mark_tutorial("lobby_weapons")
	refresh()


func _on_equip() -> void:
	var w := view
	await lobby.act(func() -> String: return "" if await AccountService.select_weapon(w) else "weapon_locked", "ui_click")


func _on_upgrade(use_gold: bool) -> void:
	var w := view
	await lobby.act(func() -> String: return await AccountService.upgrade_weapon(w, use_gold))
