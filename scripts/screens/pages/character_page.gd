extends LobbyPage
## 角色分頁：指揮官（目前造型）和三項修煉（攻擊＝砲台等級、暴擊、攻速，花金幣升級，三項同一個上限），
## 下面四個子分頁：造型（20 套，地球歷史戰士風，有穿戴和收藏加成）、技能、裝備（4 個部位、升級、合成）、背包（寶箱、寵物蛋）。

var tab := "skins"
var view_skin := ""
var _skin_page := -1

var _figure: CommanderView
var _stat_rows: Dictionary = {}
var _tabs: Dictionary = {}
var _body: Control
var _bag_page := 0
var _confirm_uid := 0
var _amount_btns: Dictionary = {}

## 三項修煉一次升幾級：1、10、能升多少升多少。離開角色頁再回來也記得（這次開遊戲之間）
const AMOUNTS := [1, 10, 999]
static var amount := 1


func build() -> void:
	view_skin = String(PlayerData.character().get("skin", "commander"))
	UiKit.panel(self, Rect2(24, 10, 420, 560))
	_figure = CommanderView.new()
	_figure.position = Vector2(34, 20)
	_figure.size = Vector2(400, 480)
	add_child(_figure)
	UiKit.panel(self, Rect2(456, 10, 600, 560))
	var y := 22.0
	for stat in ["attack", "crit", "haste"]:
		UiKit.icon(self, {"attack": "icon_power", "crit": "icon_crit", "haste": "icon_rapid"}[stat], Rect2(468, y + 18, 92, 92))
		var name_l := UiKit.label(self, "", Rect2(568, y + 8, 258, 58), 40)
		var val_l := UiKit.label(self, "", Rect2(568, y + 64, 258, 54), 36, HORIZONTAL_ALIGNMENT_LEFT, InfoKit.GREEN)
		var b := UiKit.button(self, "", Rect2(828, y + 4, 218, 124), 40, "primary")
		b.pressed.connect(_on_stat.bind(stat))
		_stat_rows[stat] = [name_l, val_l, b]
		y += 148.0
	for i in AMOUNTS.size():
		var n: int = AMOUNTS[i]
		var b := UiKit.button(self, I18n.t("character.amount_max") if n > 10 else I18n.t("character.amount", {"n": n}), Rect2(468 + i * 194, 474, 188, 82), 36, "secondary")
		b.pressed.connect(func() -> void:
			amount = n
			refresh())
		_amount_btns[n] = b
	_tabs = sub_tabs(["skins", "skills", "gear", "bag"], 590, _on_tab, "character.tab_")
	_body = Control.new()
	_body.position = Vector2(0, 690)
	_body.size = Vector2(1080, 870)
	add_child(_body)


func refresh() -> void:
	_figure.skin = view_skin
	_figure.queue_redraw()
	var bonus := Meta.battle_bonus(PlayerData.profile)
	for n in _amount_btns:
		UiKit.set_button_style(_amount_btns[n], "selected" if n == amount else "secondary")
	for stat in ["attack", "crit", "haste"]:
		_refresh_stat(stat, bonus)
	mark_tabs(_tabs, tab)
	clear(_body)
	match tab:
		"skins":
			_draw_skins()
		"skills":
			_draw_skills()
		"gear":
			_draw_gear()
		"bag":
			_draw_bag()


## 一項修煉：名字和等級（85/100）、目前的能力、升級按鈕（價格／滿級／通過第幾關才開放）。
func _refresh_stat(stat: String, bonus: Dictionary) -> void:
	var row: Array = _stat_rows[stat]
	var lv := Meta.train_level(PlayerData.profile, stat)
	var cleared := PlayerData.highest()
	var next := Balance.training_next(cleared, lv)
	# 舊存檔可能已經超過目前開放的上限：分母用它所在的那一段
	var cap := Balance.training_cap(cleared)
	if lv > cap:
		cap = int(next["level"]) if not next.is_empty() else lv
	row[0].text = I18n.t("character." + stat, {"n": lv, "max": cap})
	match stat:
		"attack":
			row[1].text = I18n.t("character.attack_val", {"x": LobbyScreenFmt.mult(Balance.turret_multiplier(lv) * float(bonus["attack_x"]))})
		"crit":
			row[1].text = I18n.t("character.crit_val", {"v": "%.2f" % (float(bonus["crit"]) * 100.0)})
		"haste":
			row[1].text = I18n.t("character.haste_val", {"v": "%.2f" % ((float(bonus["rate_x"]) - 1.0) * 100.0)})
	var b: Button = row[2]
	var plan := Meta.train_plan(PlayerData.profile, stat, amount)
	match String(plan["error"]):
		"max_level":
			InfoKit.plain(b, I18n.t("weapons.max_short"))
			b.disabled = true
		"level_locked":
			var a := I18n.t("character.gate_stage", {"n": int(next["stage"])})
			var c := I18n.t("character.gate_level", {"n": int(next["level"])})
			# 按鈕窄，鎖頭放在左邊那個能力圖示的右下角，兩行字才能跟旁邊的說明一樣大
			InfoKit.face(b, [[["", a]], [["", c]]], a + " " + c, 38, 50.0)
			UiKit.lock_icon(b.get_node("Face"), Rect2(-316, 64, 50, 50))
			b.disabled = true
		_:
			# 金幣不夠升 1 級時照樣寫 1 級的價格，按鈕變灰
			var n := maxi(1, int(plan["n"]))
			var cost := Art.format_price(int(plan["cost"]))
			var up := I18n.t("lobby.upgrade") if amount == 1 else I18n.t("character.amount", {"n": n})
			InfoKit.face(b, [[["", up]], [["icon_gold", cost]]], I18n.t("character.upgrade_cost", {"cost": cost}), 40, 50.0)
			b.disabled = lobby.busy or String(plan["error"]) != "" or not AccountService.can_progress()


func _on_tab(t: String) -> void:
	tab = t
	refresh()


func _on_stat(stat: String) -> void:
	var before := Meta.train_level(PlayerData.profile, stat)
	var n := amount
	var err := ""
	if stat == "attack":
		err = await lobby.act(func() -> String: return await AccountService.upgrade_turret(n), "upgrade_ok")
		if err == "":
			Settings.mark_tutorial("lobby_upgrade")
	else:
		err = await lobby.act(func() -> String: return await AccountService.meta("upgrade_stat", {"stat": stat, "count": n}), "upgrade_ok")
	if err == "":
		_stat_fx(stat, Meta.train_level(PlayerData.profile, stat) - before)


## 升級成功：那一項的圖示上放光，飄「Lv +升了幾級」。
func _stat_fx(stat: String, n: int) -> void:
	if is_inside_tree():
		var i := ["attack", "crit", "haste"].find(stat)
		lobby.celebrate(Rect2(global_position + Vector2(464, 36.0 + 148.0 * i), Vector2(100, 100)), "Lv +%d" % maxi(1, n))


func _figure_fx(text := "") -> void:
	if is_inside_tree():
		lobby.celebrate(_figure.get_global_rect(), text)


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
		var rect := Rect2(24 + col * 208, 2 + r * 222, 196, 214)
		var b := UiKit.button(_body, "", rect, 22, "selected" if id == view_skin else "secondary")
		var fig := CommanderView.new()
		fig.skin = id
		fig.position = Vector2(8, 0)
		b.add_child(fig)
		fig.size = Vector2(180, 128)
		UiKit.label(b, I18n.t("skin.%s.name" % id), Rect2(4, 124, 188, 40), 32, HORIZONTAL_ALIGNMENT_CENTER)
		if String(ch["skin"]) == id:
			UiKit.label(b, I18n.t("character.wearing"), Rect2(4, 160, 188, 40), 32, HORIZONTAL_ALIGNMENT_CENTER, InfoKit.GREEN)
		elif (ch["skins"] as Array).has(id):
			UiKit.label(b, I18n.t("character.owned"), Rect2(4, 160, 188, 40), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		else:
			InfoKit.chips(b, [_price_chip(skins[id]["price"])], Rect2(4, 158, 188, 44), 34, "center")
		b.pressed.connect(func() -> void:
			view_skin = id
			refresh())
	if pages > 1:
		var prev := UiKit.button(_body, "<", Rect2(24, 448, 130, 80), 48, "secondary")
		Sfx.tag(prev, "ui_page")
		prev.disabled = _skin_page == 0
		prev.pressed.connect(func() -> void:
			_skin_page -= 1
			refresh())
		UiKit.label(_body, "%d / %d" % [_skin_page + 1, pages], Rect2(154, 448, 160, 80), 42, HORIZONTAL_ALIGNMENT_CENTER)
		var next := UiKit.button(_body, ">", Rect2(314, 448, 130, 80), 48, "secondary")
		Sfx.tag(next, "ui_page")
		next.disabled = _skin_page >= pages - 1
		next.pressed.connect(func() -> void:
			_skin_page += 1
			refresh())
	# 收藏加成的總表
	var all := UiKit.button(_body, "", Rect2(560, 448, 496, 80), 40, "secondary")
	var got := I18n.t("character.collect_count", {"n": (ch["skins"] as Array).size(), "max": ids.size()})
	InfoKit.face(all, [["icon_collection", got]], got, 40, 60.0)
	all.pressed.connect(_open_collection)
	# 選中的造型：名字、穿戴和收藏加成、買／穿
	var s: Dictionary = skins[view_skin]
	InfoKit.big(_body, I18n.t("skin.%s.name" % view_skin), Rect2(40, 532, 1000, 62), 50)
	var owned := (ch["skins"] as Array).has(view_skin)
	_bonus_row(I18n.t("character.wear_bonus"), s["wear"], 594, String(ch["skin"]) == view_skin)
	_bonus_row(I18n.t("character.own_bonus"), s["own"], 660, owned)
	if String(ch["skin"]) == view_skin:
		var b := UiKit.button(_body, I18n.t("character.wearing"), Rect2(240, 726, 600, 124), 48, "selected")
		b.disabled = true
	elif owned:
		var b := UiKit.button(_body, I18n.t("character.wear"), Rect2(240, 726, 600, 124), 48, "confirm")
		b.disabled = lobby.busy
		b.pressed.connect(func() -> void:
			var sk := view_skin
			if await lobby.act(func() -> String: return await AccountService.meta("equip_skin", {"skin": sk}), "ui_equip") == "":
				_figure_fx())
	elif s["price"].has("tickets"):
		# 挑戰券換的造型：帶玩家去商城「兌換」
		var n := int(s["price"]["tickets"])
		var b := UiKit.button(_body, "", Rect2(240, 726, 600, 124), 44, "primary")
		InfoKit.face(b, [["", I18n.t("character.to_exchange")], ["icon_ticket", str(n)]], I18n.t("character.exchange_only", {"n": n}), 48, 76.0)
		b.pressed.connect(func() -> void: lobby.open_shop("exchange"))
	else:
		var gems := int(s["price"].get("gems", 0))
		var b := UiKit.button(_body, "", Rect2(240, 726, 600, 124), 36, "yellow")
		InfoKit.face(b, [["", I18n.t("character.buy")], ["icon_gem", str(gems)]], I18n.t("character.buy_gems", {"n": gems}), 50, 76.0)
		b.disabled = lobby.busy or PlayerData.gems() < gems or not AccountService.can_progress()
		b.pressed.connect(func() -> void:
			var sk := view_skin
			if await lobby.act(func() -> String: return await AccountService.meta("buy_skin", {"skin": sk}), "buy") == "":
				_figure_fx(SkinText.line(skins[sk]["own"])))


func _price_chip(price: Dictionary) -> Array:
	if price.has("tickets"):
		return ["icon_ticket", Art.format_price(int(price["tickets"]))]
	if price.has("gems"):
		return ["icon_gem", Art.format_price(int(price["gems"]))]
	return ["", I18n.t("character.free")]


## 一行加成：左邊「穿戴」或「收藏」，右邊一種一個「圖＋短字＋數字」。現在有生效的是綠字，還沒的是灰字。
func _bonus_row(title: String, stats: Dictionary, y: float, on: bool) -> void:
	InfoKit.pill(_body, Rect2(100, y, 880, 60))
	UiKit.label(_body, title, Rect2(130, y + 2, 120, 56), 40, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	InfoKit.chips(_body, SkinText.chips(stats, InfoKit.GREEN if on else UiKit.COLOR_TEXT_DIM), Rect2(270, y + 4, 690, 52), 42)


## 收藏加成總表：上面是 12 種能力現在各加多少，下面 20 套各給什麼（還沒有的變暗），點一套就去看它。
func _open_collection() -> void:
	var sheet: Control = lobby.make_sheet(I18n.t("character.collect_title"))
	var skins: Dictionary = Balance.config()["skins"]
	var mine: Array = PlayerData.character()["skins"]
	var total := Meta.skin_own_total(PlayerData.profile)
	UiKit.panel(sheet, Rect2(24, 262, 1032, 336))
	for i in SkinText.COLLECT.size():
		var k := String(SkinText.COLLECT[i])
		var v := float(total.get(k, 0.0))
		var chip := SkinText.chips({k: v}, InfoKit.GREEN if v > 0.0 else UiKit.COLOR_TEXT_DIM)
		InfoKit.chips(sheet, chip, Rect2(60 + (i % 3) * 332, 284 + (i / 3) * 74, 310, 62), 40)
	var ids := skins.keys()
	for i in ids.size():
		var id := String(ids[i])
		var owned := mine.has(id)
		var b := UiKit.button(sheet, "", Rect2(24 + (i % 5) * 208, 616 + (i / 5) * 276, 196, 266), 30, "secondary")
		b.accessibility_name = I18n.t("skin.%s.name" % id)
		var fig := CommanderView.new()
		fig.skin = id
		fig.position = Vector2(8, 4)
		b.add_child(fig)
		fig.size = Vector2(180, 160)
		fig.modulate = Color.WHITE if owned else Color(0.35, 0.38, 0.5)
		UiKit.label(b, I18n.t("skin.%s.name" % id), Rect2(4, 162, 188, 40), 32, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE if owned else UiKit.COLOR_TEXT_DIM)
		InfoKit.chips(b, SkinText.chips(skins[id]["own"], InfoKit.GREEN if owned else UiKit.COLOR_TEXT_DIM, false), Rect2(8, 202, 180, 46), 34, "center", 12.0)
		if not owned:
			UiKit.lock_icon(b, Rect2(140, 10, 46, 46))
		b.pressed.connect(func() -> void:
			view_skin = id
			_skin_page = -1
			lobby.close_sheet())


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
		box.modulate = Color.WHITE if not it.is_empty() else Color(1, 1, 1, 0.65)
		UiKit.icon(box, _gear_icon(slot, String(it.get("rarity", "")) if not it.is_empty() else ""), Rect2(74, 10, 100, 100), Color(0.7, 0.75, 0.85))
		if not it.is_empty():
			UiKit.icon(box, "elem_" + Meta.gear_element(it), Rect2(176, 8, 52, 52), Color.WHITE)
		UiKit.label(box, GearText.name_of(it) if not it.is_empty() else I18n.t("equip." + slot), Rect2(8, 106, 232, 42), 32, HORIZONTAL_ALIGNMENT_CENTER)
		if not it.is_empty():
			var st := String(Balance.config()["equipment"]["stat"][slot])
			var mv := Meta.gear_stat_value(slot, String(it["rarity"]), int(it["level"]))
			gear_chip(box, Rect2(10, 148, 228, 46), GearText.stat_icon(st, it), GearText.chip_text(st, mv, it), UiKit.COLOR_YELLOW, 24)
	# 背包裡的裝備（每頁 6 件）
	var bag: Array = (g["bag"] as Array).duplicate()
	bag.sort_custom(func(a, b): return Balance.rarity_index(String(a["rarity"])) > Balance.rarity_index(String(b["rarity"])) or (a["rarity"] == b["rarity"] and int(a["level"]) > int(b["level"])))
	if bag.is_empty():
		UiKit.icon(_body, _gear_icon("armor", "green"), Rect2(430, 250, 220, 220)).modulate = Color(1, 1, 1, 0.55)
		InfoKit.big(_body, I18n.t("gear.none"), Rect2(40, 480, 1000, 80), 52, UiKit.COLOR_TEXT_DIM)
		InfoKit.big(_body, I18n.t("gear.none_hint"), Rect2(40, 560, 1000, 60), 40, UiKit.COLOR_TEXT_DIM)
		return
	var per := 3
	var pages := int(ceil(bag.size() / float(per)))
	_bag_page = clampi(_bag_page, 0, pages - 1)
	var y := 214.0
	for k in range(_bag_page * per, mini(bag.size(), _bag_page * per + per)):
		var it: Dictionary = bag[k]
		var row := UiKit.panel(_body, Rect2(24, y, 1032, 176))
		var worn := int(g["equipped"].get(String(it["slot"]), 0)) == int(it["uid"])
		# 0.12.5：Muse 第十批的裝備圖依稀有度各一張（equip_<部位>_<稀有度>）
		UiKit.icon(row, _gear_icon(String(it["slot"]), String(it["rarity"])), Rect2(12, 40, 104, 104), Color(0.7, 0.75, 0.85))
		UiKit.icon(row, "elem_" + Meta.gear_element(it), Rect2(74, 28, 48, 48), Color.WHITE)
		UiKit.label(row, I18n.t("gear.row_title", {"name": GearText.name_of(it), "n": int(it["level"])}),
			Rect2(124, 6, 350, 58), 30, HORIZONTAL_ALIGNMENT_LEFT, SkillDB.rarity_color(String(it["rarity"])))
		# 0.13（REN：能用圖就用圖）：主屬性（黃框）＋隨機增益（條數＝稀有度），每條是「圖示＋數字」的小標籤，一排 3 個
		var chips: Array = []
		var st := String(Balance.config()["equipment"]["stat"][String(it["slot"])])
		chips.append([GearText.stat_icon(st, it), GearText.chip_text(st, Meta.gear_stat_value(String(it["slot"]), String(it["rarity"]), int(it["level"])), it), UiKit.COLOR_YELLOW])
		for bonus in Meta.gear_bonuses(it):
			chips.append([GearText.stat_icon(String(bonus["stat"]), it), GearText.chip_text(String(bonus["stat"]), float(bonus["value"]), it), Color(0.55, 0.85, 1.0)])
		# 標籤：圖示＋兩到四個字＋數字，一排 3 個、最多兩排（主屬性黃框在第一個）
		for ci in chips.size():
			var c: Array = chips[ci]
			gear_chip(row, Rect2(124 + (ci % 3) * 300, 66 + (ci / 3) * 54, 292, 48), String(c[0]), String(c[1]), c[2], 26)
		var uid := int(it["uid"])
		var wear := UiKit.button(row, I18n.t("character.wearing") if worn else I18n.t("gear.equip"), Rect2(480, 8, 110, 56), 28, "selected" if worn else "confirm")
		wear.disabled = worn or lobby.busy
		var slot_i := slots.find(String(it["slot"]))
		wear.pressed.connect(func() -> void:
			if await lobby.act(func() -> String: return await AccountService.meta("equip_gear", {"uid": uid}), "ui_equip") == "" and is_inside_tree():
				lobby.celebrate(Rect2(_body.global_position + Vector2(24 + slot_i * 260, 0), Vector2(248, 200))))
		var maxed := int(it["level"]) >= Meta.gear_level_max(String(it["rarity"]))
		var cost := Meta.gear_level_cost(String(it["rarity"]), int(it["level"]))
		var up := UiKit.button(row, I18n.t("lobby.upgrade_max") if maxed else "", Rect2(598, 8, 230, 56), 28, "primary")
		if not maxed:
			_cost_content(up, I18n.t("gear.level_up"), cost)
		up.disabled = maxed or lobby.busy or PlayerData.gold() < cost or not AccountService.can_progress()
		var icon_at := Rect2(Vector2(36, y + 40), Vector2(104, 104))
		up.pressed.connect(func() -> void:
			if await lobby.act(func() -> String: return await AccountService.meta("upgrade_gear", {"uid": uid}), "upgrade_ok") == "" and is_inside_tree():
				lobby.celebrate(Rect2(_body.global_position + icon_at.position, icon_at.size), "Lv +1"))
		# 0.13 分解：按一下變「確定分解」，再按一次才分解（穿著的不能分解）
		var confirming := _confirm_uid == uid
		var sv := UiKit.button(row, "" if confirming else I18n.t("gear.salvage"), Rect2(836, 8, 180, 56), 28, "danger" if confirming else "secondary")
		if confirming:
			_cost_content(sv, I18n.t("gear.salvage_confirm"), Meta.gear_salvage_gold(it), true)
		sv.disabled = worn or lobby.busy or not AccountService.can_progress()
		sv.pressed.connect(func() -> void:
			if _confirm_uid != uid:
				_confirm_uid = uid
				refresh()
				return
			_confirm_uid = 0
			var back := Meta.gear_salvage_gold(it)
			if await lobby.act(func() -> String: return await AccountService.meta("salvage_gear", {"uids": [uid]}), "salvage") == "":
				RewardPopup.open(self, {"gold": back}))
		y += 182.0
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
	var merge := UiKit.button(_body, I18n.t("gear.merge"), Rect2(24, 770, 400, 90), 42, "yellow")
	merge.disabled = merge_uids.is_empty() or lobby.busy or not AccountService.can_progress()
	merge.pressed.connect(func() -> void:
		if await lobby.act(func() -> String: return await AccountService.meta("merge_gear", {"uids": merge_uids}), "merge_ok") == "":
			RewardPopup.open(self, {"gear": [AccountService.last_meta.get("item", {})]}))
	var prev := UiKit.button(_body, "<", Rect2(600, 770, 140, 90), 40, "secondary")
	Sfx.tag(prev, "ui_page")
	var next := UiKit.button(_body, ">", Rect2(916, 770, 140, 90), 40, "secondary")
	Sfx.tag(next, "ui_page")
	UiKit.label(_body, "%d / %d" % [_bag_page + 1, pages], Rect2(740, 770, 176, 90), 28, HORIZONTAL_ALIGNMENT_CENTER)
	prev.disabled = _bag_page <= 0
	next.disabled = _bag_page >= pages - 1
	prev.pressed.connect(func() -> void:
		_bag_page -= 1
		refresh())
	next.pressed.connect(func() -> void:
		_bag_page += 1
		refresh())


## 0.13：圖示＋數字的小標籤（裝備主屬性、隨機增益）。
static func gear_chip(parent: Control, rect: Rect2, icon_id: String, text: String, border: Color, font := 30) -> Panel:
	var chip := Panel.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.12, 0.85)
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(rect.size.y * 0.5))
	chip.add_theme_stylebox_override("panel", sb)
	parent.add_child(chip)
	UiKit.place(chip, parent, rect)
	var h := rect.size.y
	UiKit.icon(chip, icon_id, Rect2(6, 4, h - 8, h - 8), border)
	UiKit.label(chip, text, Rect2(h, 0, rect.size.x - h - 8, h), font, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	return chip


## 按鈕裡放「字＋金幣圖示＋數字」（升級花費、分解拿回的金幣）。
func _cost_content(b: Button, word: String, gold: int, plus := false) -> void:
	var w := b.size.x
	UiKit.label(b, word, Rect2(4, 0, w * 0.36, b.size.y), 24, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.icon(b, "icon_gold", Rect2(w * 0.36 + 6, b.size.y * 0.5 - 18, 36, 36), UiKit.COLOR_GOLD)
	UiKit.label(b, ("+" if plus else "") + Art.format_number(gold), Rect2(w * 0.36 + 44, 0, w * 0.64 - 50, b.size.y), 28, HORIZONTAL_ALIGNMENT_LEFT)


func _gear_line(it: Dictionary) -> String:
	var stat := String(Balance.config()["equipment"]["stat"][String(it["slot"])])
	var v := Meta.gear_stat_value(String(it["slot"]), String(it["rarity"]), int(it["level"]))
	return I18n.t("bonus." + stat, {"v": "%.1f" % (v * 100.0)})


# --- 背包 -------------------------------------------------------------------

func _draw_bag() -> void:
	var items := PlayerData.items()
	if items.is_empty():
		UiKit.icon(_body, "item_chest_common", Rect2(400, 60, 280, 280)).modulate = Color(1, 1, 1, 0.5)
		InfoKit.big(_body, I18n.t("backpack.empty"), Rect2(40, 360, 1000, 80), 52, UiKit.COLOR_TEXT_DIM)
		InfoKit.big(_body, I18n.t("backpack.empty_hint"), Rect2(40, 440, 1000, 60), 40, UiKit.COLOR_TEXT_DIM)
		return
	var y := 0.0
	for item in items:
		var id := String(item)
		var row := UiKit.panel(_body, Rect2(24, y, 1032, 138))
		var info := Balance.item_info(id)
		var c := SkillDB.rarity_color(String(info.get("rarity", "green")))
		UiKit.icon(row, "item_" + id, Rect2(14, 9, 120, 120), c)
		InfoKit.big(row, "×%d" % int(items[item]), Rect2(60, 84, 90, 50), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		UiKit.label(row, I18n.t("item.%s.name" % id), Rect2(168, 10, 540, 62), 42, HORIZONTAL_ALIGNMENT_LEFT, c)
		var inside: Array = [["", I18n.t("item.%s.desc" % id), UiKit.COLOR_TEXT_DIM]]
		if id.begins_with("chest"):
			inside = [["icon_shard", ""], ["icon_gold", ""]] + inside
		InfoKit.chips(row, inside, Rect2(168, 74, 540, 54), 36, "left", 12.0)
		var is_egg := String(info.get("kind", "")) == "egg"
		var is_gear := String(info.get("kind", "")) == "gear"
		var b := UiKit.button(row, I18n.t("pets.hatch") if is_egg else I18n.t("backpack.open"), Rect2(744, 16, 268, 106), 48, "confirm")
		b.disabled = lobby.busy or not AccountService.can_progress()
		if is_gear:
			b.pressed.connect(_on_open_gear.bind(id))
		else:
			b.pressed.connect(_on_open.bind(id, is_egg))
		y += 146.0
		if y > 740:
			break


func _on_open(id: String, is_egg: bool) -> void:
	if is_egg:
		var err: String = await lobby.act(func() -> String: return await AccountService.meta("hatch", {"item": id}), "")
		if err == "":
			var r := AccountService.last_meta
			var pet := String(r.get("pet", ""))
			RewardPopup.open(self, {"pet": pet, "pet_rarity": String(r.get("rarity", ""))}, id,
				I18n.t("pets.hatched_new" if bool(r.get("new", false)) else "pets.hatched_dup", {"pet": I18n.t("pet.%s.name" % pet)}))
		return
	var err2: String = await lobby.act(func() -> String: return await AccountService.open_item(id), "")
	if err2 == "":
		var r := AccountService.last_open
		RewardPopup.open(self, {"gold": r.get("gold", 0), "shards": r.get("shards", {}), "new_weapons": r.get("new_weapons", [])}, id)


## 0.13：開裝備箱 → 獲得彈窗。
func _on_open_gear(id: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("open_gear", {"item": id}), "")
	if err == "":
		RewardPopup.open(self, {"gear": AccountService.last_meta.get("gear", [])}, "chest_epic" if id == "gear_box_epic" else "chest_rare")


# --- 0.13 技能 --------------------------------------------------------------

func _draw_skills() -> void:
	var p := PlayerData.profile
	Meta.ensure(p)
	var act := String(p["skills"].get("active", ""))
	var top := UiKit.panel(_body, Rect2(24, 0, 1032, 240))
	if act == "":
		UiKit.lock_icon(top, Rect2(40, 70, 100, 100))
		UiKit.label(top, I18n.t("skilltree.no_active"), Rect2(170, 20, 840, 200), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)
	else:
		var col := CommanderSkill.color_of(act)
		var bonus := Meta.battle_bonus(p)
		UiKit.icon(top, "skill_" + act, Rect2(24, 30, 180, 180), col)
		UiKit.label(top, I18n.t("cskill.%s.name" % act), Rect2(228, 12, 520, 64), 44, HORIZONTAL_ALIGNMENT_LEFT, col)
		var cd := float(Balance.config()["skills"]["active"][act]["cooldown"]) * float(bonus["cd_x"])
		UiKit.icon(top, "skill_kind_cooldown", Rect2(780, 18, 52, 52), Color.WHITE)
		UiKit.label(top, I18n.t("skilltree.cooldown", {"n": "%d" % roundi(cd)}), Rect2(836, 12, 190, 64), 32, HORIZONTAL_ALIGNMENT_LEFT)
		UiKit.label(top, I18n.t("cskill.%s.desc" % act), Rect2(228, 80, 790, 100), 32, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
		if bool(bonus["skill_evolved"]):
			UiKit.icon(top, "skill_kind_effect", Rect2(228, 186, 44, 44), UiKit.COLOR_YELLOW)
			UiKit.label(top, I18n.t("skilltree.evolve_dmg"), Rect2(280, 180, 400, 56), 32, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	# 五種主動技能：解鎖了就能換
	for i in Balance.elements().size():
		var e := String(Balance.elements()[i])
		var unlocked := Meta.skill_level(p, e, 1) > 0
		var rect := Rect2(24 + i * 208, 260, 196, 250)
		var b := UiKit.button(_body, "", rect, 22, "selected" if e == act else "secondary")
		UiKit.icon(b, "skill_" + e, Rect2(28, 10, 140, 140), CommanderSkill.color_of(e))
		if not unlocked:
			b.modulate = Color(0.6, 0.6, 0.65)
			UiKit.lock_icon(b, Rect2(126, 96, 60, 60))
		UiKit.label(b, I18n.t("cskill.%s.name" % e), Rect2(4, 148, 188, 44), 32, HORIZONTAL_ALIGNMENT_CENTER, CommanderSkill.color_of(e))
		UiKit.label(b, I18n.t("skilltree.equipped") if e == act else (I18n.t("skilltree.equip") if unlocked else I18n.t("skilltree.locked")), Rect2(4, 190, 188, 44), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_CONFIRM if e == act else UiKit.COLOR_TEXT_DIM)
		if e == act:
			# 使用中的那招不能按，但要維持金框，不能變成「不能用」的灰色
			b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
		b.disabled = not unlocked or e == act or lobby.busy or not AccountService.can_progress()
		b.pressed.connect(func() -> void:
			if await lobby.act(func() -> String: return await AccountService.meta("active_skill", {"element": e}), "ui_equip") == "" and is_inside_tree():
				lobby.celebrate(Rect2(_body.global_position + Vector2(24, 30), Vector2(180, 180)), "", CommanderSkill.color_of(e)))
	# 點數、開啟技能樹
	var free := Meta.skill_points_free(p)
	InfoKit.chips(_body, [["skill_point", "%d" % free, UiKit.COLOR_YELLOW], ["", I18n.t("skilltree.points_hint", {"n": int(Balance.config()["skills"]["points_normal"])}), UiKit.COLOR_TEXT_DIM]], Rect2(40, 538, 1000, 92), 46, "center", 40.0)
	var open := UiKit.button(_body, I18n.t("skilltree.open"), Rect2(240, 670, 600, 130), 44, "yellow")
	open.name = "OpenSkillTree"
	UiKit.set_claimable(open, free > 0)
	open.pressed.connect(func() -> void: lobby.open_skill_tree())


## 裝備圖：有該稀有度的圖（Muse 第十批 equip_<部位>_<稀有度>）就用，沒有就用部位的通用圖。
func _gear_icon(slot: String, rarity: String) -> String:
	if rarity != "" and Art.texture("equip_%s_%s" % [slot, rarity]):
		return "equip_%s_%s" % [slot, rarity]
	return "equip_" + slot
