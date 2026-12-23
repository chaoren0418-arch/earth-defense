extends LobbyPage
## 角色分頁：指揮官（目前造型）和三項能力（攻擊＝砲台等級、暴擊、急速，花金幣升級），
## 下面三個子分頁：造型（10 套，地球歷史戰士風）、裝備（4 個部位、升級、合成）、背包（寶箱、寵物蛋）。

var tab := "skins"
var view_skin := ""
var _skin_page := -1

var _figure: CommanderView
var _stat_rows: Dictionary = {}
var _tabs: Dictionary = {}
var _body: Control
var _bag_page := 0


func build() -> void:
	view_skin = String(PlayerData.character().get("skin", "commander"))
	UiKit.panel(self, Rect2(24, 10, 420, 560))
	_figure = CommanderView.new()
	_figure.position = Vector2(34, 20)
	_figure.size = Vector2(400, 480)
	add_child(_figure)
	UiKit.panel(self, Rect2(456, 10, 600, 560))
	UiKit.label(self, I18n.t("character.stats"), Rect2(480, 20, 560, 56), 38, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	var y := 86.0
	for stat in ["attack", "crit", "haste"]:
		var name_l := UiKit.label(self, "", Rect2(480, y, 320, 48), 32)
		var val_l := UiKit.label(self, "", Rect2(480, y + 48, 320, 80), 24, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)
		var b := UiKit.button(self, "", Rect2(800, y + 10, 236, 120), 26, "primary")
		b.pressed.connect(_on_stat.bind(stat))
		_stat_rows[stat] = [name_l, val_l, b]
		y += 156.0
	_tabs = sub_tabs(["skins", "gear", "bag"], 590, _on_tab, "character.tab_")
	_body = Control.new()
	_body.position = Vector2(0, 690)
	_body.size = Vector2(1080, 870)
	add_child(_body)


func refresh() -> void:
	_figure.skin = view_skin
	_figure.queue_redraw()
	var ch := PlayerData.character()
	var st: Dictionary = Balance.config()["character"]["stats"]
	var bonus := Meta.battle_bonus(PlayerData.profile)
	# 攻擊：砲台等級
	var lv := PlayerData.turret_level()
	var row: Array = _stat_rows["attack"]
	row[0].text = I18n.t("character.attack", {"n": lv})
	row[1].text = I18n.t("character.attack_desc", {"x": LobbyScreenFmt.mult(Balance.turret_multiplier(lv) * float(bonus["attack_x"]))})
	if lv >= Balance.turret_level_max():
		UiKit.set_text(row[2], I18n.t("lobby.upgrade_max"))
		row[2].disabled = true
	else:
		UiKit.set_text(row[2], I18n.t("character.upgrade_cost", {"cost": Art.format_number(Balance.upgrade_cost(lv))}))
		row[2].disabled = lobby.busy or PlayerData.gold() < Balance.upgrade_cost(lv) or not AccountService.can_progress()
	for stat in ["crit", "haste"]:
		row = _stat_rows[stat]
		var slv := int(ch.get(stat, 0))
		row[0].text = I18n.t("character." + stat, {"n": slv})
		var total := float(bonus["crit"]) * 100.0 if stat == "crit" else (float(bonus["rate_x"]) - 1.0) * 100.0
		row[1].text = I18n.t("character.%s_desc" % stat, {"v": "%.1f" % total, "per": "%.1f" % (float(st[stat]["per_level"]) * 100.0)})
		if slv >= int(st[stat]["max"]):
			UiKit.set_text(row[2], I18n.t("lobby.upgrade_max"))
			row[2].disabled = true
		else:
			var cost := Meta.stat_cost(stat, slv)
			UiKit.set_text(row[2], I18n.t("character.upgrade_cost", {"cost": Art.format_number(cost)}))
			row[2].disabled = lobby.busy or PlayerData.gold() < cost or not AccountService.can_progress()
	mark_tabs(_tabs, tab)
	clear(_body)
	match tab:
		"skins":
			_draw_skins()
		"gear":
			_draw_gear()
		"bag":
			_draw_bag()


func _on_tab(t: String) -> void:
	tab = t
	refresh()


func _on_stat(stat: String) -> void:
	if stat == "attack":
		var err: String = await lobby.act(func() -> String: return await AccountService.upgrade_turret())
		if err == "":
			Settings.mark_tutorial("lobby_upgrade")
	else:
		await lobby.act(func() -> String: return await AccountService.meta("upgrade_stat", {"stat": stat}))


# --- 造型 -------------------------------------------------------------------

func _draw_skins() -> void:
	var skins: Dictionary = Balance.config()["skins"]
	var ch := PlayerData.character()
	var ids := skins.keys()
	# 第九階段：造型增加到 20 套，一頁 10 套，用左右箭頭換頁
	var per_page := 10
	var pages := maxi(1, ceili(ids.size() / float(per_page)))
	if _skin_page < 0:
		_skin_page = maxi(0, ids.find(view_skin)) / per_page
	_skin_page = clampi(_skin_page, 0, pages - 1)
	for i in range(_skin_page * per_page, mini(ids.size(), (_skin_page + 1) * per_page)):
		var id := String(ids[i])
		var col := (i % per_page) % 5
		var r := (i % per_page) / 5
		var rect := Rect2(24 + col * 208, 4 + r * 250, 196, 242)
		var b := UiKit.button(_body, "", rect, 22, "selected" if id == view_skin else "secondary")
		var fig := CommanderView.new()
		fig.skin = id
		fig.position = Vector2(8, 4)
		b.add_child(fig)
		fig.size = Vector2(180, 176)
		UiKit.label(b, I18n.t("skin.%s.name" % id), Rect2(6, 176, 184, 36), 24, HORIZONTAL_ALIGNMENT_CENTER)
		var state := ""
		var state_color := UiKit.COLOR_TEXT_DIM
		if String(ch["skin"]) == id:
			state = I18n.t("character.wearing")
			state_color = UiKit.COLOR_CONFIRM
		elif (ch["skins"] as Array).has(id):
			state = I18n.t("character.owned")
		else:
			state = _price_text(skins[id]["price"])
		UiKit.label(b, state, Rect2(6, 208, 184, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, state_color)
		b.pressed.connect(func() -> void:
			view_skin = id
			refresh())
	if pages > 1:
		var prev := UiKit.button(_body, I18n.t("common.prev_page"), Rect2(260, 500, 180, 56), 28, "secondary")
		prev.disabled = _skin_page == 0
		prev.pressed.connect(func() -> void:
			_skin_page -= 1
			refresh())
		UiKit.label(_body, "%d / %d" % [_skin_page + 1, pages], Rect2(440, 500, 200, 56), 28, HORIZONTAL_ALIGNMENT_CENTER)
		var next := UiKit.button(_body, I18n.t("common.next_page"), Rect2(640, 500, 180, 56), 28, "secondary")
		next.disabled = _skin_page >= pages - 1
		next.pressed.connect(func() -> void:
			_skin_page += 1
			refresh())
	# 選中的造型：說明、加成、買／穿
	var s: Dictionary = skins[view_skin]
	UiKit.label(_body, I18n.t("skin.%s.desc" % view_skin), Rect2(40, 560, 1000, 70), 26, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	UiKit.label(_body, _bonus_text(s.get("bonus", {})), Rect2(40, 630, 1000, 50), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
	var owned := (ch["skins"] as Array).has(view_skin)
	if String(ch["skin"]) == view_skin:
		var b := UiKit.button(_body, I18n.t("character.wearing"), Rect2(240, 700, 600, 110), 36, "selected")
		b.disabled = true
	elif owned:
		var b := UiKit.button(_body, I18n.t("character.wear"), Rect2(240, 700, 600, 110), 36, "confirm")
		b.disabled = lobby.busy
		b.pressed.connect(func() -> void:
			var sk := view_skin
			await lobby.act(func() -> String: return await AccountService.meta("equip_skin", {"skin": sk}), "ui_click"))
	elif s["price"].has("tickets"):
		var b := UiKit.button(_body, I18n.t("character.exchange_only", {"n": int(s["price"]["tickets"])}), Rect2(240, 700, 600, 110), 30, "secondary")
		b.disabled = true
	else:
		var gems := int(s["price"].get("gems", 0))
		var b := UiKit.button(_body, I18n.t("character.buy_gems", {"n": gems}), Rect2(240, 700, 600, 110), 36, "yellow")
		b.disabled = lobby.busy or PlayerData.gems() < gems or not AccountService.can_progress()
		b.pressed.connect(func() -> void:
			var sk := view_skin
			await lobby.act(func() -> String: return await AccountService.meta("buy_skin", {"skin": sk})))


func _price_text(price: Dictionary) -> String:
	if price.has("tickets"):
		return I18n.t("character.price_tickets", {"n": int(price["tickets"])})
	if price.has("gems"):
		return I18n.t("character.price_gems", {"n": int(price["gems"])})
	return I18n.t("character.free")


func _bonus_text(b: Dictionary) -> String:
	if b.is_empty():
		return I18n.t("character.bonus_none")
	var parts: Array[String] = []
	for k in b:
		parts.append(I18n.t("bonus." + String(k), {"v": "%d" % roundi(float(b[k]) * 100.0)}))
	return I18n.t("character.bonus", {"list": I18n.t("common.list_separator").join(parts)})


# --- 裝備 -------------------------------------------------------------------

func _draw_gear() -> void:
	Meta.ensure(PlayerData.profile)
	var g: Dictionary = PlayerData.profile["gear"]
	var slots: Array = Balance.config()["equipment"]["slots"]
	# 穿著的 4 件
	for i in slots.size():
		var slot := String(slots[i])
		var uid := int(g["equipped"].get(slot, 0))
		var it := Meta._gear_find(PlayerData.profile, uid)
		var rect := Rect2(24 + i * 260, 0, 248, 200)
		var box := UiKit.rarity_box(_body, rect, String(it.get("rarity", "green")) if not it.is_empty() else "green")
		box.modulate = Color.WHITE if not it.is_empty() else Color(1, 1, 1, 0.4)
		UiKit.icon(box, _gear_icon(slot, String(it.get("rarity", "")) if not it.is_empty() else ""), Rect2(74, 10, 100, 100), Color(0.7, 0.75, 0.85))
		UiKit.label(box, I18n.t("equip." + slot), Rect2(8, 110, 232, 36), 24, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.label(box, _gear_line(it) if not it.is_empty() else I18n.t("gear.empty"), Rect2(8, 146, 232, 48), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM, true)
	# 背包裡的裝備（每頁 6 件）
	var bag: Array = (g["bag"] as Array).duplicate()
	bag.sort_custom(func(a, b): return Balance.rarity_index(String(a["rarity"])) > Balance.rarity_index(String(b["rarity"])) or (a["rarity"] == b["rarity"] and int(a["level"]) > int(b["level"])))
	if bag.is_empty():
		UiKit.label(_body, I18n.t("gear.none"), Rect2(40, 260, 1000, 120), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
		return
	var per := 5
	var pages := int(ceil(bag.size() / float(per)))
	_bag_page = clampi(_bag_page, 0, pages - 1)
	var y := 220.0
	for k in range(_bag_page * per, mini(bag.size(), _bag_page * per + per)):
		var it: Dictionary = bag[k]
		var row := UiKit.panel(_body, Rect2(24, y, 1032, 100))
		var worn := int(g["equipped"].get(String(it["slot"]), 0)) == int(it["uid"])
		# 0.12.5：Muse 第十批的裝備圖依稀有度各一張（equip_<部位>_<稀有度>）
		UiKit.icon(row, _gear_icon(String(it["slot"]), String(it["rarity"])), Rect2(12, 10, 80, 80), Color(0.7, 0.75, 0.85))
		UiKit.label(row, I18n.t("rarity." + String(it["rarity"])) + " " + I18n.t("equip." + String(it["slot"])) + "  Lv " + str(int(it["level"])),
			Rect2(104, 4, 440, 50), 28, HORIZONTAL_ALIGNMENT_LEFT, SkillDB.rarity_color(String(it["rarity"])))
		UiKit.label(row, _gear_line(it), Rect2(104, 52, 440, 40), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
		var uid := int(it["uid"])
		var wear := UiKit.button(row, I18n.t("character.wearing") if worn else I18n.t("gear.equip"), Rect2(550, 12, 200, 76), 26, "selected" if worn else "confirm")
		wear.disabled = worn or lobby.busy
		wear.pressed.connect(func() -> void: await lobby.act(func() -> String: return await AccountService.meta("equip_gear", {"uid": uid}), "ui_click"))
		var maxed := int(it["level"]) >= Meta.gear_level_max(String(it["rarity"]))
		var cost := Meta.gear_level_cost(String(it["rarity"]), int(it["level"]))
		var up := UiKit.button(row, I18n.t("lobby.upgrade_max") if maxed else I18n.t("character.upgrade_cost", {"cost": Art.format_number(cost)}), Rect2(760, 12, 256, 76), 24, "primary")
		up.disabled = maxed or lobby.busy or PlayerData.gold() < cost or not AccountService.can_progress()
		up.pressed.connect(func() -> void: await lobby.act(func() -> String: return await AccountService.meta("upgrade_gear", {"uid": uid})))
		y += 108.0
	# 合成：同部位同稀有度 3 件 → 高一階
	var groups := {}
	for it in bag:
		var key := String(it["slot"]) + "|" + String(it["rarity"])
		if not groups.has(key):
			groups[key] = []
		groups[key].append(int(it["uid"]))
	var merge_uids: Array = []
	for key in groups:
		if (groups[key] as Array).size() >= 3 and not String(key).ends_with("|gold"):
			merge_uids = (groups[key] as Array).slice(0, 3)
			break
	var merge := UiKit.button(_body, I18n.t("gear.merge"), Rect2(24, 770, 340, 90), 28, "yellow")
	merge.disabled = merge_uids.is_empty() or lobby.busy or not AccountService.can_progress()
	merge.pressed.connect(func() -> void: await lobby.act(func() -> String: return await AccountService.meta("merge_gear", {"uids": merge_uids}), "kill_chest"))
	var prev := UiKit.button(_body, "<", Rect2(600, 770, 140, 90), 40, "secondary")
	var next := UiKit.button(_body, ">", Rect2(916, 770, 140, 90), 40, "secondary")
	UiKit.label(_body, "%d / %d" % [_bag_page + 1, pages], Rect2(740, 770, 176, 90), 28, HORIZONTAL_ALIGNMENT_CENTER)
	prev.disabled = _bag_page <= 0
	next.disabled = _bag_page >= pages - 1
	prev.pressed.connect(func() -> void:
		_bag_page -= 1
		refresh())
	next.pressed.connect(func() -> void:
		_bag_page += 1
		refresh())


func _gear_line(it: Dictionary) -> String:
	var stat := String(Balance.config()["equipment"]["stat"][String(it["slot"])])
	var v := Meta.gear_stat_value(String(it["slot"]), String(it["rarity"]), int(it["level"]))
	return I18n.t("bonus." + stat, {"v": "%.1f" % (v * 100.0)})


# --- 背包 -------------------------------------------------------------------

func _draw_bag() -> void:
	var items := PlayerData.items()
	if items.is_empty():
		UiKit.label(_body, I18n.t("backpack.empty"), Rect2(40, 60, 1000, 80), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		return
	var y := 0.0
	for item in items:
		var id := String(item)
		var row := UiKit.panel(_body, Rect2(24, y, 1032, 124))
		var info := Balance.item_info(id)
		var c := SkillDB.rarity_color(String(info.get("rarity", "green")))
		UiKit.icon(row, "item_" + id, Rect2(14, 10, 104, 104), c)
		UiKit.label(row, I18n.t("item.%s.name" % id) + "  ×" + str(int(items[item])), Rect2(130, 6, 560, 56), 32, HORIZONTAL_ALIGNMENT_LEFT, c)
		UiKit.label(row, I18n.t("item.%s.desc" % id), Rect2(130, 62, 560, 56), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)
		var is_egg := String(info.get("kind", "")) == "egg"
		var b := UiKit.button(row, I18n.t("pets.hatch") if is_egg else I18n.t("backpack.open"), Rect2(720, 18, 290, 88), 32, "confirm")
		b.disabled = lobby.busy or not AccountService.can_progress()
		b.pressed.connect(_on_open.bind(id, is_egg))
		y += 134.0
		if y > 760:
			break


func _on_open(id: String, is_egg: bool) -> void:
	if is_egg:
		var err: String = await lobby.act(func() -> String: return await AccountService.meta("hatch", {"item": id}), "weapon_get")
		if err == "":
			var r := AccountService.last_meta
			lobby.show_note(I18n.t("pets.hatched_new" if bool(r.get("new", false)) else "pets.hatched_dup", {"pet": I18n.t("pet.%s.name" % String(r.get("pet", "")))}), UiKit.COLOR_GOLD)
		return
	var err2: String = await lobby.act(func() -> String: return await AccountService.open_item(id), "kill_chest")
	if err2 == "":
		var r := AccountService.last_open
		var text := reward_text({"gold": r.get("gold", 0), "shards": r.get("shards", {})})
		for w in r.get("new_weapons", []):
			text += "  " + I18n.t("battle.weapon_obtained", {"weapon": I18n.t(WeaponDB.name_key(String(w)))})
		lobby.show_note(I18n.t("backpack.opened", {"list": text}), UiKit.COLOR_GOLD)


## 裝備圖：有該稀有度的圖（Muse 第十批 equip_<部位>_<稀有度>）就用，沒有就用部位的通用圖。
func _gear_icon(slot: String, rarity: String) -> String:
	if rarity != "" and Art.texture("equip_%s_%s" % [slot, rarity]):
		return "equip_%s_%s" % [slot, rarity]
	return "equip_" + slot
