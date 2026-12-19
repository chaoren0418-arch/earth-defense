extends LobbyPage
## 寵物分頁：上面兩個出戰位置（第 2 格在普通第 30 關開放）、孵蛋；下面 16 隻圖鑑（8 個動物家族 × 2 種屬性）。
## 點一隻寵物看詳情：能力、升級（金幣）、升星（重複的寵物）、放進出戰位置。

var view := ""

var _slots_box: Control
var _hatch_box: Control
var _grid: Control
var _detail: Control


func build() -> void:
	UiKit.panel(self, Rect2(24, 10, 1032, 420))
	UiKit.label(self, I18n.t("pets.battle_slots"), Rect2(48, 18, 600, 50), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	_slots_box = Control.new()
	_slots_box.position = Vector2(24, 70)
	_slots_box.size = Vector2(1032, 360)
	add_child(_slots_box)
	_hatch_box = Control.new()
	_hatch_box.position = Vector2(0, 440)
	_hatch_box.size = Vector2(1080, 130)
	add_child(_hatch_box)
	_grid = Control.new()
	_grid.position = Vector2(0, 580)
	_grid.size = Vector2(1080, 980)
	add_child(_grid)


func refresh() -> void:
	Meta.ensure(PlayerData.profile)
	var pets: Dictionary = PlayerData.profile["pets"]
	clear(_slots_box)
	var open := Meta.pet_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["pets"]["slots"])
	for i in 2:
		var rect := Rect2(20 + i * 506, 0, 486, 340)
		var b := UiKit.button(_slots_box, "", rect, 24, "secondary")
		var id := String(pets["slots"][i]) if i < (pets["slots"] as Array).size() else ""
		if i >= open:
			UiKit.label(b, I18n.t("pets.slot_locked", {"n": unlocks[i]}), Rect2(20, 120, 446, 100), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
			b.disabled = true
			continue
		if id == "":
			UiKit.label(b, I18n.t("pets.slot_empty"), Rect2(20, 120, 446, 100), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
			continue
		var pv := PetView.new()
		pv.pet = id
		pv.animate = true
		pv.position = Vector2(20, 6)
		pv.size = Vector2(230, 230)
		b.add_child(pv)
		var p: Dictionary = pets["owned"][id]
		UiKit.label(b, I18n.t("pet.%s.name" % id), Rect2(250, 30, 226, 56), 36, HORIZONTAL_ALIGNMENT_LEFT, SkillDB.rarity_color(String(Meta.pet_info(id)["rarity"])))
		UiKit.label(b, I18n.t("pets.level_star", {"level": int(p["level"]), "star": _stars(int(p["star"]))}), Rect2(250, 90, 226, 50), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
		UiKit.label(b, I18n.t("pet.%s.skill" % id), Rect2(20, 240, 446, 92), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM, true)
		b.pressed.connect(_open_detail.bind(id))
	# 孵蛋
	clear(_hatch_box)
	var items := PlayerData.items()
	var eggs := ["egg_common", "egg_rare"]
	for i in eggs.size():
		var egg := String(eggs[i])
		var n := int(items.get(egg, 0))
		var row := UiKit.panel(_hatch_box, Rect2(24 + i * 520, 0, 512, 124))
		UiKit.icon(row, "item_" + egg, Rect2(10, 10, 104, 104), Color(0.55, 0.85, 0.5) if i == 0 else Color(0.5, 0.7, 1.0))
		UiKit.label(row, I18n.t("item.%s.name" % egg) + "  ×" + str(n), Rect2(120, 8, 380, 50), 28)
		var b := UiKit.button(row, I18n.t("pets.hatch"), Rect2(260, 56, 236, 60), 28, "confirm")
		b.disabled = n <= 0 or lobby.busy or not AccountService.can_progress()
		b.pressed.connect(_on_hatch.bind(egg))
	# 圖鑑
	clear(_grid)
	var ids: Array = Meta.pet_ids()
	var families: Array = Balance.config()["pets"]["families"]
	ids.sort_custom(func(a, b):
		var fa := families.find(String(Meta.pet_info(a)["family"]))
		var fb := families.find(String(Meta.pet_info(b)["family"]))
		return fa < fb or (fa == fb and Balance.rarity_index(String(Meta.pet_info(a)["rarity"])) < Balance.rarity_index(String(Meta.pet_info(b)["rarity"]))))
	UiKit.label(_grid, I18n.t("pets.collection", {"have": (pets["owned"] as Dictionary).size(), "total": ids.size()}), Rect2(40, 0, 1000, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	for i in ids.size():
		var id := String(ids[i])
		var col := i % 8
		var r := i / 8
		var rect := Rect2(14 + col * 132, 50 + r * 230, 124, 220)
		var owned := (pets["owned"] as Dictionary).has(id)
		var b := UiKit.button(_grid, "", rect, 20, "secondary")
		b.flat = true
		UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), String(Meta.pet_info(id)["rarity"]), id == view)
		var pv := PetView.new()
		pv.pet = id
		pv.locked = not owned
		pv.position = Vector2(6, 10)
		pv.size = Vector2(112, 112)
		b.add_child(pv)
		UiKit.label(b, I18n.t("pet.%s.name" % id), Rect2(2, 124, 120, 40), 22, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.label(b, I18n.t("family." + String(Meta.pet_info(id)["family"])) + "·" + I18n.t("element." + String(Meta.pet_info(id)["element"])), Rect2(2, 160, 120, 30), 18, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		if owned:
			UiKit.label(b, "Lv" + str(int(pets["owned"][id]["level"])), Rect2(2, 186, 120, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
		b.pressed.connect(_open_detail.bind(id))


static func _stars(n: int) -> String:
	return "★".repeat(n)


func _on_hatch(egg: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("hatch", {"item": egg}), "weapon_get")
	if err == "":
		var r := AccountService.last_meta
		var pet := String(r.get("pet", ""))
		lobby.show_note(I18n.t("pets.hatched_new" if bool(r.get("new", false)) else "pets.hatched_dup", {"pet": I18n.t("pet.%s.name" % pet)}), UiKit.COLOR_GOLD)
		_open_detail(pet)


## 寵物詳情（整頁視窗）。
func _open_detail(id: String) -> void:
	view = id
	var info := Meta.pet_info(id)
	var sheet: Control = lobby.make_sheet(I18n.t("pet.%s.name" % id))
	var pets: Dictionary = PlayerData.profile["pets"]
	var owned := (pets["owned"] as Dictionary).has(id)
	var pv := PetView.new()
	pv.pet = id
	pv.locked = not owned
	pv.animate = true
	pv.position = Vector2(290, 270)
	pv.size = Vector2(500, 500)
	sheet.add_child(pv)
	var tags := [I18n.t("rarity." + String(info["rarity"])), I18n.t("family." + String(info["family"])), I18n.t("element." + String(info["element"]))]
	UiKit.label(sheet, " · ".join(tags), Rect2(40, 780, 1000, 50), 30, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(String(info["rarity"])))
	UiKit.label(sheet, I18n.t("pet.%s.skill" % id), Rect2(80, 840, 920, 120), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM, true)
	if not owned:
		UiKit.label(sheet, I18n.t("pets.not_owned"), Rect2(80, 980, 920, 100), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
		return
	var p: Dictionary = pets["owned"][id]
	var lv := int(p["level"])
	var star := int(p["star"])
	UiKit.label(sheet, I18n.t("pets.level_star", {"level": lv, "star": _stars(star)}) + "   " + I18n.t("pets.power", {"x": "%.2f" % Meta.pet_power(id, lv, star)}), Rect2(80, 980, 920, 56), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	var pc: Dictionary = Balance.config()["pets"]
	# 升級
	if lv < int(pc["level_max"]):
		var cost := Meta.pet_level_cost(lv)
		var up := UiKit.button(sheet, I18n.t("pets.level_up", {"cost": Art.format_number(cost)}), Rect2(80, 1060, 440, 120), 30, "primary")
		up.disabled = lobby.busy or PlayerData.gold() < cost or not AccountService.can_progress()
		up.pressed.connect(func() -> void:
			await lobby.act(func() -> String: return await AccountService.meta("upgrade_pet", {"pet": id}))
			_open_detail(id))
	# 升星
	if star < int(pc["star_max"]):
		var need := int(pc["star_copies"][star - 1])
		var st := UiKit.button(sheet, I18n.t("pets.star_up", {"have": int(p.get("copies", 0)), "need": need}), Rect2(560, 1060, 440, 120), 30, "yellow")
		st.disabled = lobby.busy or int(p.get("copies", 0)) < need or not AccountService.can_progress()
		st.pressed.connect(func() -> void:
			await lobby.act(func() -> String: return await AccountService.meta("star_pet", {"pet": id}), "weapon_get")
			_open_detail(id))
	# 出戰位置
	var open := Meta.pet_slots_open(PlayerData.profile)
	for i in 2:
		var in_slot := i < (pets["slots"] as Array).size() and String(pets["slots"][i]) == id
		var b := UiKit.button(sheet, I18n.t("pets.in_slot", {"n": i + 1}) if in_slot else I18n.t("pets.to_slot", {"n": i + 1}), Rect2(80 + i * 480, 1210, 440, 110), 30, "selected" if in_slot else "confirm")
		b.disabled = in_slot or i >= open or lobby.busy or not AccountService.can_progress()
		b.pressed.connect(func() -> void:
			await lobby.act(func() -> String: return await AccountService.meta("pet_slot", {"slot": i, "pet": id}), "ui_click")
			_open_detail(id))
