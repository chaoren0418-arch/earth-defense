extends LobbyPage
## 首頁（戰鬥分頁）：上方半透明的關卡卡片（難度、關卡、本關怪物小圖；長鏈數、機制、獎勵點「詳情」展開）、
## 中間這一關主角怪物的大圖（關主關是關主）、右邊一直排進度寶箱、下方指揮官和兩隻出戰寵物、開始戰鬥（顯示體力消耗）；
## 左邊一排選關、任務、信箱、排行榜、社交。

var stage := 1
var difficulty := "normal"

var _diff_buttons: Dictionary = {}
var _title: Label
var _sub: Label
var _prev: Button
var _next: Button
var _monsters: Control
var _info: Label
var _mech: Label
var _reward: Label
var _power: Label
var _bar_fill: ColorRect
var _chest_buttons: Dictionary = {}
var _start: Button
var _stage_view: StageView
var _list_page := 0
var _side_badges: Dictionary = {}
var _card: Panel
var _details_btn: Button
var _details_open := false
var _big: Control
var _big_key := ""
var _big_tag: Label
var _big_name: Label
var _big_desc: Label
var _bar_bg: ColorRect
var _chest_label: Label

const CARD_H := 384.0
const CARD_H_OPEN := 530.0
const BIG_SIZE := 520.0
const BIG_X := 280.0
const BIG_Y := 350.0
const CHEST_X := 930.0
const CHEST_TOP := 450.0
const CHEST_SPAN := 380.0
const SIDE_TOP := 400.0


func build() -> void:
	stage = PlayerData.max_playable_stage("normal")
	# 關卡卡片（第十一階段：縮小、半透明，讓後面的景色和中間的大怪物露出來；長鏈數、機制、獎勵點「詳情」才展開）
	_card = UiKit.panel(self, Rect2(24, 12, 1032, CARD_H))
	_card.modulate = Color(1, 1, 1, 0.78)
	var i := 0
	for d in Balance.difficulties():
		var b := UiKit.button(self, I18n.t("difficulty." + String(d)), Rect2(48 + i * 330, 26, 316, 58), 26, "secondary")
		b.pressed.connect(_on_difficulty.bind(String(d)))
		_diff_buttons[d] = b
		i += 1
	_prev = UiKit.button(self, "<", Rect2(44, 94, 100, 96), 56, "secondary")
	_next = UiKit.button(self, ">", Rect2(936, 94, 100, 96), 56, "secondary")
	_prev.pressed.connect(func() -> void: _change(-1))
	_next.pressed.connect(func() -> void: _change(1))
	_title = UiKit.label(self, "", Rect2(150, 90, 780, 70), 56, HORIZONTAL_ALIGNMENT_CENTER)
	_sub = UiKit.label(self, "", Rect2(150, 158, 780, 36), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	# 本關怪物：每種一個小圖、名字 ×數量、特色
	_monsters = Control.new()
	_monsters.position = Vector2(40, 200)
	_monsters.size = Vector2(1000, 136)
	_monsters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_monsters)
	_details_btn = UiKit.button(self, I18n.t("home.details_show"), Rect2(860, 330, 180, 50), 22, "secondary")
	_details_btn.pressed.connect(_toggle_details)
	_info = UiKit.label(self, "", Rect2(48, 384, 984, 36), 23, HORIZONTAL_ALIGNMENT_CENTER)
	_mech = UiKit.label(self, "", Rect2(48, 420, 984, 36), 23, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.65, 0.55))
	_reward = UiKit.label(self, "", Rect2(48, 456, 984, 64), 23, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)
	# 中間：這一關的主角怪物大圖（關主關放關主，一般關放這一區的小妖怪），名字和特色
	_big = Control.new()
	_big.position = Vector2(BIG_X, BIG_Y)
	_big.size = Vector2(BIG_SIZE, BIG_SIZE)
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_big)
	var bob := create_tween().set_loops()
	bob.tween_property(_big, "position:y", BIG_Y - 14.0, 1.1).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_big, "position:y", BIG_Y, 1.1).set_trans(Tween.TRANS_SINE)
	_big_tag = UiKit.label(self, "", Rect2(240, 830, 600, 36), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	_big_name = UiKit.label(self, "", Rect2(190, 862, 700, 64), 50, HORIZONTAL_ALIGNMENT_CENTER)
	_big_desc = UiKit.label(self, "", Rect2(190, 926, 700, 34), 23, HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.9, 1.0))
	for l in [_big_tag, _big_name, _big_desc]:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08))
		l.add_theme_constant_override("outline_size", 10)
	# 進度寶箱：右邊一直排，打到 25%、50%、75%、100% 各可以領一次（下面 25%、上面 100%）
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.15, 0.85)
	bg.position = Vector2(CHEST_X + 50, CHEST_TOP)
	bg.size = Vector2(16, CHEST_SPAN)
	add_child(bg)
	_bar_bg = bg
	_bar_fill = ColorRect.new()
	_bar_fill.color = UiKit.COLOR_CONFIRM
	_bar_fill.position = Vector2(CHEST_X + 50, CHEST_TOP + CHEST_SPAN)
	_bar_fill.size = Vector2(16, 0)
	add_child(_bar_fill)
	for m in Meta.ints(Balance.config()["stage_chests"]["milestones"]):
		var y := CHEST_TOP + CHEST_SPAN * (1.0 - float(m) / 100.0) - 50.0
		var b := UiKit.button(self, "%d%%" % m, Rect2(CHEST_X, y, 116, 108), 22, "secondary")
		var text := b.get_node("Text") as Label
		UiKit.place(text, b, Rect2(0, 74, 116, 32))
		UiKit.icon(b, "item_progress_chest", Rect2(24, 6, 68, 66), Color(1.0, 0.7, 0.3))
		b.pressed.connect(_on_chest.bind(m))
		_chest_buttons[m] = b
	_chest_label = UiKit.label(self, I18n.t("home.progress_chests"), Rect2(CHEST_X - 30, CHEST_TOP + CHEST_SPAN + 56, 176, 32), 20, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	# 指揮官和寵物：縮小放在大怪物下面
	_stage_view = StageView.new()
	_stage_view.position = Vector2(250, 960)
	_stage_view.size = Vector2(580, 340)
	_stage_view.compact = true
	add_child(_stage_view)
	# 左邊一排：選關、任務、信箱、排行榜、社交
	var pick := UiKit.button(self, I18n.t("home.stage_list"), Rect2(20, SIDE_TOP, 150, 100), 26, "secondary")
	pick.pressed.connect(_open_stage_list)
	var side := [["lobby.missions", "open_missions"], ["lobby.mail", "open_mail"], ["lobby.ranking", "open_ranking"], ["lobby.social", "open_social"]]
	for k in side.size():
		var sb := UiKit.button(self, I18n.t(String(side[k][0])), Rect2(20, SIDE_TOP + 112 + k * 112, 150, 100), 26, "secondary")
		sb.pressed.connect(Callable(lobby, String(side[k][1])))
		var badge := UiKit.label(sb, "", Rect2(100, -8, 56, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		badge.add_theme_color_override("font_outline_color", Color(0.85, 0.1, 0.1))
		badge.add_theme_constant_override("outline_size", 14)
		_side_badges[String(side[k][1])] = badge
	_power = UiKit.label(self, "", Rect2(60, 1306, 960, 44), 26, HORIZONTAL_ALIGNMENT_CENTER)
	_start = UiKit.button(self, "", Rect2(150, 1356, 780, 150), 56, "confirm")
	_start.pressed.connect(_on_start)
	_apply_details()


## 關卡卡片的「詳情」：展開時卡片變長，顯示長鏈數、怪物數、機制、獎勵。
func _toggle_details() -> void:
	_details_open = not _details_open
	_apply_details()


func _apply_details() -> void:
	for l in [_info, _mech, _reward]:
		l.visible = _details_open
	UiKit.set_text(_details_btn, I18n.t("home.details_hide" if _details_open else "home.details_show"))
	UiKit.place(_card, self, Rect2(24, 12, 1032, CARD_H_OPEN if _details_open else CARD_H))


func refresh() -> void:
	stage = clampi(stage, 1, maxi(1, PlayerData.max_playable_stage(difficulty)))
	for d in _diff_buttons:
		var b: Button = _diff_buttons[d]
		UiKit.set_button_style(b, "selected" if d == difficulty else "secondary")
		(b.get_node("Text") as Label).add_theme_color_override("font_color", UiKit.difficulty_color(d))
	var p := Balance.stage_params(stage, difficulty)
	_title.text = I18n.t("stage.title", {"n": stage})
	_title.add_theme_color_override("font_color", UiKit.difficulty_color(difficulty))
	var state: String = I18n.t("lobby.stage_cleared") if PlayerData.is_cleared(stage, difficulty) else I18n.t("lobby.stage_new")
	if bool(p["boss"]):
		state = I18n.t("stage.boss") + "  " + state
	elif bool(p["checkpoint"]):
		state = I18n.t("stage.checkpoint") + "  " + state
	var boss_name := I18n.t("monster.%s.name" % String(Balance.chapter_boss(stage)["id"]))
	_sub.text = I18n.t("stage.chapter", {"n": Balance.chapter(stage), "boss": boss_name}) + "  ·  " + I18n.t("biome." + Meta.biome(stage)) + "  ·  " + state
	_draw_monsters(p)
	var tracks: int = (Balance.layouts()[p["layout"]]["tracks"] as Array).size()
	var parts: Array[String] = [I18n.tn("lobby.stage_chains", tracks), I18n.tn("lobby.stage_cells", int(p["cells"])), I18n.tn("lobby.stage_chests", (p["chests"] as Array).size())]
	if not (Balance.layouts()[p["layout"]]["rocks"] as Array).is_empty():
		parts.append(I18n.t("lobby.stage_rocks"))
	_info.text = I18n.t("common.list_separator").join(parts)
	var mechs: Array[String] = []
	for m in p["mechanics"]:
		mechs.append(I18n.t("mechanic.%s.name" % m))
	_mech.text = I18n.t("lobby.stage_mechanics", {"list": I18n.t("common.list_separator").join(mechs)}) if not mechs.is_empty() else I18n.t("home.no_mechanics")
	var first := not PlayerData.is_cleared(stage, difficulty)
	var r := Balance.stage_rewards(stage, difficulty, true, first, PlayerData.selected_weapon())
	_reward.text = I18n.t("lobby.reward_first" if first else "lobby.reward_replay", {"list": reward_text(r)})
	# 進度寶箱（只有普通難度）
	var best := int(PlayerData.profile.get("stage_best", {}).get(str(stage), 0))
	var claimed: Array = Meta.ints(PlayerData.profile.get("stage_claims", {}).get(str(stage), []))
	_bar_fill.size.y = CHEST_SPAN * best / 100.0
	_bar_fill.position.y = CHEST_TOP + CHEST_SPAN - _bar_fill.size.y
	for m in _chest_buttons:
		var b: Button = _chest_buttons[m]
		b.visible = difficulty == "normal"
		var done := claimed.has(m)
		var ready := best >= int(m) and not done
		UiKit.set_button_style(b, "yellow" if ready else ("selected" if done else "secondary"))
		b.disabled = not ready or lobby.busy or not AccountService.can_progress()
		b.modulate = Color(1, 1, 1, 0.55) if done else Color.WHITE
	_bar_bg.visible = difficulty == "normal"
	_bar_fill.visible = difficulty == "normal"
	_chest_label.visible = difficulty == "normal"
	_draw_big(p)
	var need := Balance.recommended_power(stage, difficulty)
	var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
	_power.text = I18n.t("lobby.power", {"need": roundi(need), "mine": roundi(mine)})
	_power.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if mine >= need - 0.5 else Color(1.0, 0.6, 0.5))
	var cost := Meta.stage_energy_cost(stage, difficulty)
	UiKit.set_text(_start, I18n.t("lobby.start") if cost == 0 else I18n.t("home.start_cost", {"n": cost}))
	var offline_locked := not AccountService.can_progress() and not PlayerData.is_cleared(stage, difficulty)
	_start.disabled = lobby.busy or offline_locked
	_prev.disabled = stage <= 1
	_next.disabled = stage >= PlayerData.max_playable_stage(difficulty)
	_stage_view.queue_redraw()
	(_side_badges["open_missions"] as Label).text = str(AccountService.missions_badge()) if AccountService.missions_badge() > 0 else ""
	(_side_badges["open_mail"] as Label).text = str(AccountService.mail_unread) if AccountService.mail_unread > 0 else ""
	if offline_locked:
		lobby.show_note(I18n.t("lobby.offline_practice_only"), Color(1.0, 0.7, 0.5))


## 中間的大怪物：關主關放章節關主，其他放這一區的小妖怪。換關時才重建。
func _draw_big(p: Dictionary) -> void:
	var kind := "boss" if (p["kinds"] as Array).has("boss") else "normal"
	var th := Balance.monster_theme(stage, kind)
	var key := "%s:%s:%d" % [kind, th["id"], stage if kind == "normal" else 0]
	var name_key := Balance.monster_name_key(stage, kind)
	_big_tag.text = I18n.t("home.big_boss" if kind == "boss" else "home.big_main")
	_big_name.text = I18n.t(name_key)
	_big_name.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3) if kind == "boss" else Color.WHITE)
	_big_desc.text = I18n.t("monster.%s.desc" % th["id"]) if String(th["id"]) != "" else ""
	key += ":%d" % (p["kinds"] as Array).count(kind)
	if key == _big_key:
		return
	_big_key = key
	clear(_big)
	var icon := MonsterIcon.new()
	icon.kind = kind
	icon.stage = stage
	icon.size = Vector2(BIG_SIZE, BIG_SIZE)
	_big.add_child(icon)
	# 怪物圖身體中間有一塊比較暗的區域（戰鬥中放血量數字用）；首頁大圖在那裡放這關有幾隻，和戰鬥中的樣子一致
	var n := 0
	for k in p["kinds"]:
		if String(k) == kind:
			n += 1
	if kind == "boss":
		return
	var cnt := UiKit.label(_big, "×" + str(n), Rect2(0, BIG_SIZE * 0.615 - 40.0, BIG_SIZE, 80), 54, HORIZONTAL_ALIGNMENT_CENTER)
	cnt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cnt.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12))
	cnt.add_theme_constant_override("outline_size", 10)


## 這一關會出現的怪物：每種畫一隻，下面是主題名稱、數量和特色（第十階段：REN 要每種怪物有自己的名字和特色）。
func _draw_monsters(p: Dictionary) -> void:
	clear(_monsters)
	var counts := {}
	var order := ["boss", "normal", "armored", "shielded", "splitter", "chest"]
	for k in p["kinds"]:
		counts[k] = int(counts.get(k, 0)) + 1
	var shown: Array = []
	for k in order:
		if counts.has(k):
			shown.append(k)
	var w := minf(166.0, 1000.0 / maxf(1.0, shown.size()))
	var x := 0.0
	for k in shown:
		var icon := MonsterIcon.new()
		icon.kind = k
		icon.stage = stage
		icon.position = Vector2(x + (w - 78.0) * 0.5, 0)
		icon.size = Vector2(78, 78)
		_monsters.add_child(icon)
		var gold: bool = k == "chest" or k == "boss"
		var text := I18n.t(Balance.monster_name_key(stage, k)) + " ×" + str(int(counts[k]))
		# 名字長（例：無頭機車騎士 ×1）時字縮小，不超出這一格
		var fs := clampi(int((w + 4.0) / maxf(1.0, text.length() * 0.82)), 18, 23)
		var l := UiKit.label(_monsters, text, Rect2(x - 4, 78, w + 8, 30), fs, HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35) if gold else Color.WHITE)
		UiKit.label(_monsters, I18n.t("monster.trait." + k), Rect2(x - 4, 106, w + 8, 26), 18, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
		x += w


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
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("stage_chest", {"stage": s, "milestone": m}), "kill_chest")
	if err == "":
		lobby.show_note(I18n.t("home.chest_got", {"list": reward_text(AccountService.last_meta.get("reward", {}))}), UiKit.COLOR_GOLD)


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
		var tag := I18n.t("biome." + Meta.biome(s))
		if bool(p["boss"]):
			tag += "  " + I18n.t("stage.boss")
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
