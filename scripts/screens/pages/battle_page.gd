extends LobbyPage
## 首頁（戰鬥分頁，0.11.1 照 REN 的參考版重排；只參考版面，名稱與美術都是原創）：
##   最上方：難度小標籤 + 關卡橫幅（「第 N 關．章節名」、推薦戰力）+ 一排本關怪物小圖（點「詳情」看全部資料）。
##   中間：這一關的主角怪物大圖（關主關是關主），站在發光的舞台上。
##   下面：指揮官在中間、兩隻出戰寵物在左右，同一排；兩側箭頭換關。
##   再下面：最高生存進度條和橫排 4 個進度寶箱（25／50／75／100%）。
##   最下面：大的「開始戰鬥」，下方標體力；左右是挑戰大廳、副本。
##   兩側直排：左邊選關、任務、信箱、排行榜、社交；右邊每日挑戰、團隊討伐、商城。

var stage := 1
var difficulty := "normal"

var _diff_buttons: Dictionary = {}
var _diff_pill: Button
var _diff_menu: Panel
var _diff_catch: Button
var _title: Label
var _prev: Button
var _next: Button
var _monsters: Control
var _power: Label
var _bar_fill: Panel
var _bar_bg: Panel
var _best_label: Label
var _chest_buttons: Dictionary = {}
var _start: Button
var _cost: Label
var _stage_view: StageView
var _slot_labels: Array[Label] = []
var _list_page := 0
var _side_badges: Dictionary = {}
var _details_btn: Button
var _big: Control
var _glow: ShowcaseGlow
var _big_key := ""
var _big_name: Label

const BANNER := Rect2(170, 62, 740, 128)
const ICON_ROW_Y := 200.0
const BIG_SIZE := 600.0
const BIG_ART := 720.0
const BIG_X := 240.0
const BIG_Y := 292.0
const ROW_Y := 948.0
const ROW_H := 236.0
const BAR_Y := 1180.0
const TRACK_X := 210.0
const TRACK_W := 680.0
const TRACK_Y := 1292.0
const START_Y := 1350.0
const SIDE_W := 140.0
const SIDE_H := 116.0
const SIDE_TOP := 236.0
const SIDE_STEP := 124.0


func build() -> void:
	stage = PlayerData.max_playable_stage("normal")
	# 難度：一個下拉選單（0.11.3：REN 要點開才選，不要三個並排），在橫幅上方
	_diff_pill = UiKit.button(self, "", Rect2(400, 0, 280, 60), 30, "secondary")
	_diff_pill.pressed.connect(_toggle_diff_menu)
	# 關卡橫幅
	var banner := Panel.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.08, 0.12, 0.88)
	sb.border_color = Color(1.0, 0.8, 0.35)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(40)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	banner.add_theme_stylebox_override("panel", sb)
	add_child(banner)
	UiKit.place(banner, self, BANNER)
	_title = UiKit.label(self, "", Rect2(BANNER.position.x + 20, BANNER.position.y + 8, BANNER.size.x - 40, 66), 50, HORIZONTAL_ALIGNMENT_CENTER)
	var pill := Panel.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.05, 0.04, 0.08, 0.85)
	ps.set_corner_radius_all(20)
	pill.add_theme_stylebox_override("panel", ps)
	add_child(pill)
	UiKit.place(pill, self, Rect2(BANNER.position.x + 150, BANNER.position.y + 76, BANNER.size.x - 300, 42))
	_power = UiKit.label(self, "", Rect2(BANNER.position.x + 150, BANNER.position.y + 76, BANNER.size.x - 300, 42), 24, HORIZONTAL_ALIGNMENT_CENTER)
	# 本關怪物小圖一排 + 詳情
	_monsters = Control.new()
	_monsters.position = Vector2(150, ICON_ROW_Y)
	_monsters.size = Vector2(650, 72)
	_monsters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_monsters)
	_details_btn = UiKit.button(self, I18n.t("home.details"), Rect2(806, ICON_ROW_Y + 8, 124, 56), 24, "secondary")
	_details_btn.pressed.connect(_open_details)
	# 中間：舞台光效 + 主角怪物大圖
	_glow = ShowcaseGlow.new()
	_glow.position = Vector2(BIG_X - 40, BIG_Y + 20)
	_glow.size = Vector2(BIG_SIZE + 80, BIG_SIZE)
	_glow.rays = false
	add_child(_glow)
	_big = Control.new()
	_big.position = Vector2(BIG_X, BIG_Y)
	_big.size = Vector2(BIG_SIZE, BIG_SIZE)
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_big)
	var bob := create_tween().set_loops()
	bob.tween_property(_big, "position:y", BIG_Y - 14.0, 1.1).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_big, "position:y", BIG_Y, 1.1).set_trans(Tween.TRANS_SINE)
	_big_name = UiKit.label(self, "", Rect2(190, BIG_Y + BIG_SIZE - 14, 700, 48), 36, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.style_title(_big_name, 40)
	# 指揮官（中）和兩隻寵物（左右）同一排；兩側箭頭換關
	_stage_view = StageView.new()
	_stage_view.position = Vector2(250, ROW_Y)
	_stage_view.size = Vector2(580, ROW_H)
	_stage_view.compact = true
	add_child(_stage_view)
	for k in 2:
		var sl := UiKit.label(self, "", Rect2(250 + _stage_view.slot_x(k) - 90, ROW_Y + ROW_H - 64, 180, 56), 20, HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.9, 1.0), true)
		_slot_labels.append(sl)
	_prev = UiKit.button(self, "<", Rect2(150, ROW_Y + 80, 86, 100), 52, "secondary")
	_next = UiKit.button(self, ">", Rect2(844, ROW_Y + 80, 86, 100), 52, "secondary")
	_prev.pressed.connect(func() -> void: _change(-1))
	_next.pressed.connect(func() -> void: _change(1))
	# 最高生存進度 + 橫排進度寶箱（只有普通難度）
	_best_label = UiKit.label(self, "", Rect2(300, BAR_Y, 480, 42), 26, HORIZONTAL_ALIGNMENT_CENTER)
	_bar_bg = _round_bar(Rect2(TRACK_X, TRACK_Y - 11, TRACK_W, 22), Color(0.04, 0.05, 0.12, 0.9))
	_bar_fill = _round_bar(Rect2(TRACK_X, TRACK_Y - 11, 0, 22), UiKit.COLOR_CONFIRM)
	for m in Meta.ints(Balance.config()["stage_chests"]["milestones"]):
		var x := TRACK_X + TRACK_W * float(m) / 100.0 - 56.0
		var b := UiKit.button(self, "%d%%" % m, Rect2(x, TRACK_Y - 62, 112, 108), 22, "secondary")
		var text := b.get_node("Text") as Label
		UiKit.place(text, b, Rect2(0, 74, 112, 32))
		UiKit.icon(b, "item_progress_chest", Rect2(22, 6, 68, 66), Color(1.0, 0.7, 0.3))
		b.pressed.connect(_on_chest.bind(m))
		_chest_buttons[m] = b
	# 開始戰鬥（下面標體力），兩側挑戰大廳、副本
	_start = UiKit.button(self, I18n.t("lobby.start"), Rect2(290, START_Y, 500, 124), 56, "confirm")
	_start.pressed.connect(_on_start)
	_cost = UiKit.label(self, "", Rect2(390, START_Y + 126, 300, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	var hall := _icon_button("hall", I18n.t("events.tab_hall"), Rect2(40, START_Y - 4, SIDE_W, SIDE_H))
	hall.pressed.connect(_open_events.bind("hall"))
	var dun := _icon_button("dungeons", I18n.t("events.tab_dungeons"), Rect2(1080 - 40 - SIDE_W, START_Y - 4, SIDE_W, SIDE_H))
	dun.pressed.connect(_open_events.bind("dungeons"))
	# 左邊直排（圖示＋短字）：選關、任務、信箱、排行榜、社交
	var pick := _icon_button("stage_list", I18n.t("home.stage_list"), Rect2(6, SIDE_TOP, SIDE_W, SIDE_H))
	pick.pressed.connect(_open_stage_list)
	var side := [["missions", "lobby.missions", "open_missions"], ["mail", "lobby.mail", "open_mail"], ["ranking", "lobby.ranking", "open_ranking"], ["social", "lobby.social", "open_social"]]
	for k in side.size():
		var sb2 := _icon_button(String(side[k][0]), I18n.t(String(side[k][1])), Rect2(6, SIDE_TOP + SIDE_STEP * (k + 1), SIDE_W, SIDE_H))
		sb2.pressed.connect(Callable(lobby, String(side[k][2])))
		var badge := UiKit.badge(sb2, Rect2(SIDE_W - 44, -8, 46, 46))
		_side_badges[String(side[k][2])] = badge
	# 右邊直排：設定（0.12.2 從頂部移過來，放最上面）、每日挑戰、團隊討伐、商城
	var gear := _icon_button("settings", I18n.t("lobby.settings"), Rect2(1080 - 6 - SIDE_W, SIDE_TOP, SIDE_W, SIDE_H))
	gear.name = "SettingsButton"
	gear.pressed.connect(lobby.open_settings)
	var right := [["daily", "events.tab_daily", "daily"], ["raid", "events.tab_raid", "raid"]]
	for k in right.size():
		var rb := _icon_button(String(right[k][0]), I18n.t(String(right[k][1])), Rect2(1080 - 6 - SIDE_W, SIDE_TOP + SIDE_STEP * (k + 1), SIDE_W, SIDE_H))
		rb.pressed.connect(_open_events.bind(String(right[k][2])))
	var shop := _icon_button("shop", I18n.t("tab.shop"), Rect2(1080 - 6 - SIDE_W, SIDE_TOP + SIDE_STEP * 3, SIDE_W, SIDE_H))
	shop.pressed.connect(func() -> void: lobby.show_tab("shop"))
	# 難度選單（點上方的難度才打開，放最上層）
	# 點選單外面任何地方就收起來
	_diff_catch = Button.new()
	_diff_catch.flat = true
	_diff_catch.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		_diff_catch.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	add_child(_diff_catch)
	UiKit.place(_diff_catch, self, Rect2(-200, -400, 1480, 2800))
	_diff_catch.pressed.connect(_set_diff_menu.bind(false))
	_diff_catch.visible = false
	_diff_menu = Panel.new()
	var ms := StyleBoxFlat.new()
	ms.bg_color = Color(0.06, 0.07, 0.15, 0.97)
	ms.border_color = Color(1.0, 0.8, 0.35)
	ms.set_border_width_all(4)
	ms.set_corner_radius_all(24)
	_diff_menu.add_theme_stylebox_override("panel", ms)
	add_child(_diff_menu)
	var diffs: Array = Balance.difficulties()
	UiKit.place(_diff_menu, self, Rect2(400, 66, 280, 24 + diffs.size() * 84))
	for k in diffs.size():
		var d := String(diffs[k])
		var b := UiKit.button(_diff_menu, I18n.t("difficulty." + d), Rect2(16, 12 + k * 84, 248, 74), 30, "secondary")
		b.pressed.connect(_pick_difficulty.bind(d))
		_diff_buttons[d] = b
	_diff_menu.visible = false
	_diff_pill.move_to_front()


## 首頁兩側的功能按鈕：上面圖示（HomeIcon，有 Muse 的圖就用圖）、下面短字，沒有框。
func _icon_button(icon_id: String, text: String, rect: Rect2) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(b)
	UiKit.place(b, self, rect)
	var ic := HomeIcon.new()
	ic.icon_id = icon_id
	ic.position = Vector2((rect.size.x - 86.0) * 0.5, 0)
	ic.size = Vector2(86, 86)
	b.add_child(ic)
	var l := UiKit.label(b, text, Rect2(0, 80, rect.size.x, 34), 24, HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "Text"
	UiKit.style_title(l, 24)
	b.button_down.connect(func() -> void: b.scale = Vector2(0.94, 0.94))
	b.button_up.connect(func() -> void: b.scale = Vector2.ONE)
	b.pivot_offset = rect.size * 0.5
	return b


func _toggle_diff_menu() -> void:
	_set_diff_menu(not _diff_menu.visible)


func _set_diff_menu(on: bool) -> void:
	_diff_menu.visible = on
	_diff_catch.visible = on


func _pick_difficulty(d: String) -> void:
	_set_diff_menu(false)
	_on_difficulty(d)


func _round_bar(rect: Rect2, color: Color) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(11)
	p.add_theme_stylebox_override("panel", st)
	add_child(p)
	UiKit.place(p, self, rect)
	return p


func _open_events(sub: String) -> void:
	lobby.show_tab("events")
	var page = lobby.get("_page")
	if page and page.get("sub") != null:
		page.sub = sub
		page.refresh()


func refresh() -> void:
	stage = clampi(stage, 1, maxi(1, PlayerData.max_playable_stage(difficulty)))
	UiKit.set_text(_diff_pill, I18n.t("difficulty." + difficulty) + " ▼")
	(_diff_pill.get_node("Text") as Label).add_theme_color_override("font_color", UiKit.difficulty_color(difficulty))
	for d in _diff_buttons:
		var b: Button = _diff_buttons[d]
		UiKit.set_button_style(b, "selected" if d == difficulty else "secondary")
		(b.get_node("Text") as Label).add_theme_color_override("font_color", UiKit.difficulty_color(d))
		b.modulate.a = 0.5 if d != "normal" and PlayerData.max_playable_stage(d) < 1 else 1.0
	var p := Balance.stage_params(stage, difficulty)
	var boss_name := I18n.t("monster.%s.name" % String(Balance.chapter_boss(stage)["id"]))
	_title.text = I18n.t("home.banner", {"n": stage, "boss": boss_name})
	_draw_monsters(p)
	# 最高生存進度、進度寶箱（只有普通難度）
	var best := int(PlayerData.profile.get("stage_best", {}).get(str(stage), 0))
	var claimed: Array = Meta.ints(PlayerData.profile.get("stage_claims", {}).get(str(stage), []))
	_best_label.text = I18n.t("home.best_progress", {"n": best})
	_bar_fill.size.x = TRACK_W * clampf(best / 100.0, 0.0, 1.0)
	_bar_fill.visible = best > 0
	for m in _chest_buttons:
		var b: Button = _chest_buttons[m]
		b.visible = difficulty == "normal"
		var done := claimed.has(m)
		var ready := best >= int(m) and not done
		UiKit.set_button_style(b, "yellow" if ready else ("selected" if done else "secondary"))
		b.disabled = not ready or lobby.busy or not AccountService.can_progress()
		b.modulate = Color(1, 1, 1, 0.55) if done else Color.WHITE
		UiKit.set_claimable(b, ready and b.visible)
	_bar_bg.visible = difficulty == "normal"
	_best_label.visible = difficulty == "normal"
	_bar_fill.visible = best > 0 and difficulty == "normal"
	_draw_big(p)
	var need := Balance.recommended_power(stage, difficulty)
	var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
	_power.text = I18n.t("lobby.power", {"need": roundi(need), "mine": roundi(mine)})
	_power.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if mine >= need - 0.5 else Color(1.0, 0.6, 0.5))
	var cost := Meta.stage_energy_cost(stage, difficulty)
	_cost.text = I18n.t("home.cost_energy", {"n": cost}) if cost > 0 else I18n.t("home.cost_free")
	var offline_locked := not AccountService.can_progress() and not PlayerData.is_cleared(stage, difficulty)
	_start.disabled = lobby.busy or offline_locked
	_prev.disabled = stage <= 1
	_next.disabled = stage >= PlayerData.max_playable_stage(difficulty)
	_stage_view.queue_redraw()
	# 寵物位：沒開放的寫「第 N 關開放」，開放但沒放寵物的寫「到寵物頁放入」
	var slots: Array = PlayerData.profile.get("pets", {}).get("slots", ["", ""])
	var open := Meta.pet_slots_open(PlayerData.profile)
	var unlocks := Meta.ints(Balance.config()["pets"]["slots"])
	for k in 2:
		var id := String(slots[k]) if k < slots.size() else ""
		if k >= open:
			_slot_labels[k].text = I18n.t("pets.slot_locked", {"n": unlocks[k]})
		elif id == "":
			_slot_labels[k].text = I18n.t("home.slot_empty")
		else:
			_slot_labels[k].text = ""
	(_side_badges["open_missions"] as BadgeDot).count = AccountService.missions_badge()
	(_side_badges["open_mail"] as BadgeDot).count = AccountService.mail_unread
	if offline_locked:
		lobby.show_note(I18n.t("lobby.offline_practice_only"), Color(1.0, 0.7, 0.5))


## 中間的大怪物：關主關放章節關主，其他放這一區的小妖怪。換關時才重建。
func _draw_big(p: Dictionary) -> void:
	var kind := "boss" if (p["kinds"] as Array).has("boss") else "normal"
	var th := Balance.monster_theme(stage, kind)
	var key := "%s:%s:%d" % [kind, th["id"], stage if kind == "normal" else 0]
	# 0.11.2：REN 不要「本關主角」字樣，只寫名字（關主用金色）
	_big_name.text = I18n.t(Balance.monster_name_key(stage, kind))
	_big_name.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3) if kind == "boss" else Color.WHITE)
	_glow.color = Color(1.0, 0.75, 0.3) if kind == "boss" else Color(0.55, 0.85, 1.0)
	_glow.rays = kind == "boss"
	_glow.strength = 0.8 if kind == "boss" else 0.5
	if key == _big_key:
		return
	_big_key = key
	clear(_big)
	# 怪物圖只佔元件的約 77%，放大到 BIG_ART 讓畫面上的怪物盡量大（REN：越大越好）
	var icon := MonsterIcon.new()
	icon.kind = kind
	icon.stage = stage
	icon.position = Vector2((BIG_SIZE - BIG_ART) * 0.5, (BIG_SIZE - BIG_ART) * 0.5 - 10.0)
	icon.size = Vector2(BIG_ART, BIG_ART)
	_big.add_child(icon)


static func _kind_counts(p: Dictionary) -> Array:
	var counts := {}
	for k in p["kinds"]:
		counts[k] = int(counts.get(k, 0)) + 1
	var out: Array = []
	for k in ["boss", "normal", "armored", "shielded", "splitter", "chest"]:
		if counts.has(k):
			out.append([k, int(counts[k])])
	return out


## 橫幅下面一排：本關每種怪物一個小圖和數量，有特殊機制就加紅色小標；全部資料在「詳情」。
func _draw_monsters(p: Dictionary) -> void:
	clear(_monsters)
	var x := 0.0
	# 0.13：這關每條長龍的屬性
	for e in _stage_elements(p):
		UiKit.icon(_monsters, "elem_" + String(e), Rect2(x, 8, 56, 56), Color.WHITE)
		x += 62.0
	if x > 0.0:
		x += 10.0
	for kc in _kind_counts(p):
		var k := String(kc[0])
		var bg := Panel.new()
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.04, 0.05, 0.12, 0.72)
		st.border_color = Color(1.0, 0.8, 0.35) if k == "boss" or k == "chest" else Color(1, 1, 1, 0.35)
		st.set_border_width_all(3)
		st.set_corner_radius_all(36)
		bg.add_theme_stylebox_override("panel", st)
		_monsters.add_child(bg)
		bg.position = Vector2(x, 0)
		bg.size = Vector2(72, 72)
		var icon := MonsterIcon.new()
		icon.kind = k
		icon.stage = stage
		icon.position = Vector2(x + 4, 2)
		icon.size = Vector2(64, 64)
		_monsters.add_child(icon)
		x += 82.0
	for m in p["mechanics"]:
		var t := I18n.t("mechanic.%s.name" % m)
		var w := 30.0 + t.length() * 24.0
		var chip := Panel.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.55, 0.1, 0.1, 0.85)
		cs.set_corner_radius_all(20)
		chip.add_theme_stylebox_override("panel", cs)
		_monsters.add_child(chip)
		chip.position = Vector2(x, 14)
		chip.size = Vector2(w, 44)
		UiKit.label(chip, t, Rect2(0, 0, w, 44), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.85, 0.8))
		x += w + 8.0
	# 置中
	_monsters.position.x = 150.0 + maxf(0.0, (650.0 - (x - 8.0)) * 0.5)


## 這關實際上場的長龍屬性（照路線的長龍數，重複的只列一次）。
static func _stage_elements(p: Dictionary) -> Array:
	var tracks: int = (Balance.layouts()[p["layout"]]["tracks"] as Array).size()
	var out: Array = []
	var els: Array = p.get("elements", [])
	for i in mini(tracks, els.size()):
		if not out.has(els[i]):
			out.append(els[i])
	return out


## 關卡詳情（整頁）：每種怪物的名字、數量、特色，長鏈數、機制、獎勵。
func _open_details() -> void:
	var p := Balance.stage_params(stage, difficulty)
	var sheet: Control = lobby.make_sheet(I18n.t("stage.title", {"n": stage}))
	var boss_name := I18n.t("monster.%s.name" % String(Balance.chapter_boss(stage)["id"]))
	UiKit.label(sheet, I18n.t("stage.chapter", {"n": Balance.chapter(stage), "boss": boss_name}), Rect2(40, 262, 1000, 44), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.85, 0.6))
	var y := 330.0
	for kc in _kind_counts(p):
		var k := String(kc[0])
		var row := UiKit.panel(sheet, Rect2(60, y, 960, 130))
		var icon := MonsterIcon.new()
		icon.kind = k
		icon.stage = stage
		icon.position = Vector2(14, 6)
		icon.size = Vector2(118, 118)
		row.add_child(icon)
		var gold: bool = k == "chest" or k == "boss"
		UiKit.label(row, I18n.t(Balance.monster_name_key(stage, k)), Rect2(150, 12, 790, 50), 34, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.85, 0.35) if gold else Color.WHITE)
		var th := Balance.monster_theme(stage, k)
		var desc := I18n.t("monster.trait." + k)
		if k in ["normal", "boss"] and String(th["id"]) != "":
			desc += "　" + I18n.t("monster.%s.desc" % th["id"])
		UiKit.label(row, desc, Rect2(150, 64, 790, 56), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)
		y += 142.0
	var tracks: int = (Balance.layouts()[p["layout"]]["tracks"] as Array).size()
	var parts: Array[String] = [I18n.tn("lobby.stage_chains", tracks), I18n.tn("lobby.stage_cells", int(p["cells"])), I18n.tn("lobby.stage_chests", (p["chests"] as Array).size())]
	if not (Balance.layouts()[p["layout"]]["rocks"] as Array).is_empty():
		parts.append(I18n.t("lobby.stage_rocks"))
	y += 10.0
	var els: Array[String] = []
	var counters: Array[String] = []
	for e in _stage_elements(p):
		els.append(I18n.t("element." + String(e)))
		counters.append(I18n.t("element." + Balance.element_counter_of(String(e))))
	if not els.is_empty():
		parts.append(I18n.t("lobby.stage_elements", {"list": I18n.t("common.list_separator").join(els), "counter": I18n.t("common.list_separator").join(counters)}))
	UiKit.label(sheet, I18n.t("common.list_separator").join(parts), Rect2(60, y, 960, 90), 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	y += 46.0
	var mechs: Array[String] = []
	for m in p["mechanics"]:
		mechs.append(I18n.t("mechanic.%s.name" % m))
	UiKit.label(sheet, I18n.t("lobby.stage_mechanics", {"list": I18n.t("common.list_separator").join(mechs)}) if not mechs.is_empty() else I18n.t("home.no_mechanics"),
		Rect2(60, y + 50, 960, 44), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.65, 0.55))
	var first := not PlayerData.is_cleared(stage, difficulty)
	var r := Balance.stage_rewards(stage, difficulty, true, first, PlayerData.selected_weapon())
	UiKit.label(sheet, I18n.t("lobby.reward_first" if first else "lobby.reward_replay", {"list": reward_text(r)}), Rect2(60, y + 100, 960, 100), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)


func _on_difficulty(d: String) -> void:
	if d != "normal" and PlayerData.max_playable_stage(d) < 1:
		lobby.show_note(I18n.t("lobby.difficulty_locked", {"prev": I18n.t("difficulty." + Rules.previous_difficulty(d))}), Color(1.0, 0.7, 0.5))
		return
	difficulty = d
	stage = PlayerData.max_playable_stage(d)
	lobby.show_error("")
	refresh()


func _change(delta: int) -> void:
	stage = clampi(stage + delta, 1, maxi(1, PlayerData.max_playable_stage(difficulty)))
	refresh()


func _on_chest(m: int) -> void:
	var s := stage
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("stage_chest", {"stage": s, "milestone": m}), "ui_click")
	if err == "":
		RewardPopup.open(self, AccountService.last_meta.get("reward", {}), "chest_progress")


func _on_start() -> void:
	if lobby.busy:
		return
	Settings.mark_tutorial("lobby_start")
	lobby.busy = true
	refresh()
	var err: String = await GameFlow.request_battle(stage, difficulty)
	lobby.busy = false
	if err != "" and is_inside_tree():
		refresh()
		if err == "not_enough_energy":
			lobby.open_energy()
		lobby.show_error(err)


# --- 選關列表 ---------------------------------------------------------------

func _open_stage_list() -> void:
	var sheet: Control = lobby.make_sheet(I18n.t("home.stage_list"))
	var top := maxi(1, PlayerData.max_playable_stage(difficulty))
	var per := 10
	var pages := int(ceil(top / float(per)))
	_list_page = clampi(_list_page if _list_page > 0 else (pages - 1), 0, pages - 1)
	_fill_stage_list(sheet, top, per, pages)


func _fill_stage_list(sheet: Control, top: int, per: int, pages: int) -> void:
	var box := Control.new()
	box.name = "List"
	box.position = Vector2(0, 270)
	box.size = Vector2(1080, 1400)
	sheet.add_child(box)
	var from := _list_page * per + 1
	var to := mini(top, from + per - 1)
	var y := 0.0
	for s in range(to, from - 1, -1):
		var p := Balance.stage_params(s, difficulty)
		var cleared := PlayerData.is_cleared(s, difficulty)
		var b := UiKit.button(box, "", Rect2(40, y, 1000, 120), 30, "selected" if s == stage else "secondary")
		UiKit.label(b, I18n.t("stage.title", {"n": s}), Rect2(24, 8, 300, 60), 40, HORIZONTAL_ALIGNMENT_LEFT, UiKit.difficulty_color(difficulty))
		var tag := I18n.t("stage.boss") if bool(p["boss"]) else ""
		UiKit.label(b, tag, Rect2(24, 66, 400, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
		var best := int(PlayerData.profile.get("stage_best", {}).get(str(s), 0))
		var state := I18n.t("lobby.stage_cleared") if cleared else (I18n.t("home.best", {"n": best}) if best > 0 else I18n.t("lobby.stage_new"))
		UiKit.label(b, state, Rect2(560, 30, 400, 60), 30, HORIZONTAL_ALIGNMENT_RIGHT, Color(0.6, 1.0, 0.6) if cleared else Color.WHITE)
		b.pressed.connect(func() -> void:
			stage = s
			lobby.close_sheet())
		y += 130.0
	var prev := UiKit.button(sheet, I18n.t("home.newer"), Rect2(40, 1600, 300, 100), 30, "secondary")
	var next := UiKit.button(sheet, I18n.t("home.older"), Rect2(740, 1600, 300, 100), 30, "secondary")
	UiKit.label(sheet, "%d / %d" % [pages - _list_page, pages], Rect2(360, 1600, 360, 100), 32, HORIZONTAL_ALIGNMENT_CENTER)
	prev.disabled = _list_page >= pages - 1
	next.disabled = _list_page <= 0
	prev.pressed.connect(func() -> void:
		_list_page += 1
		box.queue_free()
		_fill_stage_list(sheet, top, per, pages))
	next.pressed.connect(func() -> void:
		_list_page -= 1
		box.queue_free()
		_fill_stage_list(sheet, top, per, pages))
