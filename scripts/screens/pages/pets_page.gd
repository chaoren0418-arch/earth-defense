extends LobbyPage
## 寵物分頁（第十一階段改版）：
##   上面「出戰寵物」舞台：兩隻出戰寵物放大（屬性色光芒、地面光盤、會動），下面是名字、屬性、等級星級、能力倍率。
##   中間孵蛋。下面 16 隻圖鑑大卡片（一排 4 張：大圖、名字、家族·屬性、等級、星星）。
## 點一隻寵物看詳情：能力、升級（金幣）、升星（重複的寵物）、放進出戰位置。

const STAGE_H := 600.0
const EGG_Y := 612.0
const GRID_Y := 724.0
const CARD_W := 250.0
const CARD_H := 196.0

var view := ""

var _slots_box: Control
var _hatch_box: Control
var _grid: Control
var _detail: Control


func build() -> void:
	UiKit.panel(self, Rect2(24, 0, 1032, STAGE_H))
	UiKit.label(self, I18n.t("pets.battle_slots"), Rect2(52, 12, 600, 48), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	_slots_box = Control.new()
	_slots_box.position = Vector2(24, 56)
	_slots_box.size = Vector2(1032, STAGE_H - 60)
	add_child(_slots_box)
	_hatch_box = Control.new()
	_hatch_box.position = Vector2(0, EGG_Y)
	_hatch_box.size = Vector2(1080, 100)
	add_child(_hatch_box)
	_grid = Control.new()
	_grid.position = Vector2(0, GRID_Y)
	_grid.size = Vector2(1080, 1562 - GRID_Y)
	add_child(_grid)


func refresh() -> void:
	Meta.ensure(PlayerData.profile)
	var pets: Dictionary = PlayerData.profile["pets"]
	clear(_slots_box)
	var open := Meta.pet_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["pets"]["slots"])
	for i in 2:
		var rect := Rect2(10 + i * 512, 0, 500, STAGE_H - 70)
		var b := UiKit.button(_slots_box, "", rect, 24, "secondary")
		b.flat = true
		var id := String(pets["slots"][i]) if i < (pets["slots"] as Array).size() else ""
		if i >= open:
			UiKit.label(b, I18n.t("pets.slot_locked", {"n": unlocks[i]}), Rect2(20, 200, 460, 100), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
			b.disabled = true
			continue
		if id == "":
			UiKit.label(b, I18n.t("pets.slot_empty"), Rect2(20, 200, 460, 100), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
			continue
		var info := Meta.pet_info(id)
		var p: Dictionary = pets["owned"][id]
		var glow := ShowcaseGlow.new()
		glow.color = CharacterArt.element_color(id)
		glow.strength = 0.8
		glow.position = Vector2(40, 0)
		glow.size = Vector2(420, 360)
		b.add_child(glow)
		var pv := PetView.new()
		pv.pet = id
		pv.animate = true
		pv.position = Vector2(80, 10)
		pv.size = Vector2(340, 330)
		b.add_child(pv)
		UiKit.icon(b, "elem_" + Balance.norm_element(String(info["element"])), Rect2(20, 20, 72, 72), Color.WHITE)
		UiKit.label(b, I18n.t("pet.%s.name" % id), Rect2(10, 350, 480, 56), 44, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(String(info["rarity"])))
		UiKit.label(b, I18n.t("rarity." + String(info["rarity"])) + " · " + I18n.t("family." + String(info["family"])) + " · " + I18n.t("element." + String(info["element"])),
			Rect2(10, 406, 480, 36), 24, HORIZONTAL_ALIGNMENT_CENTER, CharacterArt.element_color(id))
		UiKit.label(b, I18n.t("pets.level_star", {"level": int(p["level"]), "star": _stars(int(p["star"]))}), Rect2(10, 444, 480, 40), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
		UiKit.label(b, I18n.t("pets.power", {"x": "%.2f" % Meta.pet_power(id, int(p["level"]), int(p["star"]))}), Rect2(10, 484, 480, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
		b.pressed.connect(_open_detail.bind(id))
	# 孵蛋
	clear(_hatch_box)
	var items := PlayerData.items()
	var eggs := ["egg_common", "egg_rare"]
	for i in eggs.size():
		var egg := String(eggs[i])
		var n := int(items.get(egg, 0))
		var row := UiKit.panel(_hatch_box, Rect2(24 + i * 520, 0, 512, 100))
		UiKit.icon(row, "item_" + egg, Rect2(10, 8, 84, 84), Color(0.55, 0.85, 0.5) if i == 0 else Color(0.5, 0.7, 1.0))
		UiKit.label(row, I18n.t("item.%s.name" % egg) + "  ×" + str(n), Rect2(100, 0, 220, 100), 26).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var b := UiKit.button(row, I18n.t("pets.hatch"), Rect2(316, 16, 180, 68), 28, "confirm")
		b.disabled = n <= 0 or lobby.busy or not AccountService.can_progress()
		b.pressed.connect(_on_hatch.bind(egg))
	# 圖鑑：已擁有的排前面
	clear(_grid)
	var owned_all: Dictionary = pets["owned"]
	var ids: Array = Meta.pet_ids()
	var families: Array = Balance.config()["pets"]["families"]
	ids.sort_custom(func(a, b):
		var oa := owned_all.has(a)
		var ob := owned_all.has(b)
		if oa != ob:
			return oa
		var fa := families.find(String(Meta.pet_info(a)["family"]))
		var fb := families.find(String(Meta.pet_info(b)["family"]))
		return fa < fb or (fa == fb and Balance.rarity_index(String(Meta.pet_info(a)["rarity"])) < Balance.rarity_index(String(Meta.pet_info(b)["rarity"]))))
	UiKit.label(_grid, I18n.t("pets.collection", {"have": owned_all.size(), "total": ids.size()}), Rect2(40, -4, 1000, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	for i in ids.size():
		var id := String(ids[i])
		var info := Meta.pet_info(id)
		var rect := Rect2(25 + (i % 4) * (CARD_W + 10), 40 + (i / 4) * (CARD_H + 4), CARD_W, CARD_H)
		var owned := owned_all.has(id)
		var b := UiKit.button(_grid, "", rect, 20, "secondary")
		b.flat = true
		var rb := UiKit.rarity_box(b, Rect2(0, 0, rect.size.x, rect.size.y), String(info["rarity"]), slots_have(pets, id), false)
		rb.show_behind_parent = true
		var sb := rb.get_theme_stylebox("panel") as StyleBoxFlat
		if sb:
			sb.bg_color = Color(SkillDB.rarity_color(String(info["rarity"])), 0.12).blend(Color(0.07, 0.09, 0.2, 0.92)) if owned else Color(0.05, 0.06, 0.12, 0.92)
		var pv := PetView.new()
		pv.pet = id
		pv.locked = not owned
		pv.position = Vector2(4, 22)
		pv.size = Vector2(150, 150)
		b.add_child(pv)
		UiKit.icon(b, "elem_" + Balance.norm_element(String(info["element"])), Rect2(6, 6, 40, 40), Color.WHITE).modulate = Color.WHITE if owned else Color(1, 1, 1, 0.5)
		var x := 146.0
		var pname := I18n.t("pet.%s.name" % id)
		UiKit.label(b, pname, Rect2(x - 4, 26, 104, 40), 26 if pname.length() <= 3 else 21, HORIZONTAL_ALIGNMENT_CENTER, SkillDB.rarity_color(String(info["rarity"])) if owned else UiKit.COLOR_TEXT_DIM)
		UiKit.label(b, I18n.t("family." + String(info["family"])) + "·" + I18n.t("element." + String(info["element"])), Rect2(x, 66, 98, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, CharacterArt.element_color(id) if owned else UiKit.COLOR_TEXT_DIM)
		if owned:
			var p: Dictionary = owned_all[id]
			UiKit.label(b, "Lv" + str(int(p["level"])), Rect2(x, 100, 98, 34), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
			UiKit.label(b, _stars(int(p["star"])), Rect2(x, 134, 98, 30), 18, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
			if slots_have(pets, id):
				var tag := UiKit.label(b, I18n.t("pets.battle_tag"), Rect2(12, 8, 120, 30), 20, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_CONFIRM)
				tag.add_theme_color_override("font_outline_color", Color(0, 0, 0))
				tag.add_theme_constant_override("outline_size", 5)
		else:
			UiKit.label(b, I18n.t("pets.not_owned_short"), Rect2(x, 104, 98, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		b.pressed.connect(_open_detail.bind(id))


static func slots_have(pets: Dictionary, id: String) -> bool:
	return (pets["slots"] as Array).has(id)


static func _stars(n: int) -> String:
	return "★".repeat(n)


func _on_hatch(egg: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("hatch", {"item": egg}), "ui_click")
	if err == "":
		var r := AccountService.last_meta
		var pet := String(r.get("pet", ""))
		var popup := RewardPopup.open(self, {"pet": pet, "pet_rarity": String(r.get("rarity", ""))}, egg,
			I18n.t("pets.hatched_new" if bool(r.get("new", false)) else "pets.hatched_dup", {"pet": I18n.t("pet.%s.name" % pet)}))
		if popup:
			await popup.closed
		if is_inside_tree():
			_open_detail(pet)


## 寵物詳情（整頁視窗）。
func _open_detail(id: String) -> void:
	view = id
	var info := Meta.pet_info(id)
	var sheet: Control = lobby.make_sheet(I18n.t("pet.%s.name" % id))
	var pets: Dictionary = PlayerData.profile["pets"]
	var owned := (pets["owned"] as Dictionary).has(id)
	var glow := ShowcaseGlow.new()
	glow.color = CharacterArt.element_color(id)
	glow.strength = 0.8 if owned else 0.3
	glow.position = Vector2(240, 250)
	glow.size = Vector2(600, 540)
	sheet.add_child(glow)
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
