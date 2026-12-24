extends Control
## 大廳（第七階段改版）：上方資源列（0.12.2 起只有體力、金幣、鑽石）、中間是目前分頁、下方 6 個分頁：
##   商店、角色、寵物、戰鬥（首頁）、武器、活動。
## 每個分頁是 scripts/screens/pages/ 裡的一個 LobbyPage；任務、信箱、排行榜、社交、設定是蓋在上面的整頁視窗（sheet）。
## 配色：深色底、按鈕鮮明（REN 指定）。

const TABS := ["shop", "character", "pets", "battle", "weapons", "events"]
const TAB_Y := 1712.0
const PAGE_RECT := Rect2(0, 150, 1080, 1562)

var busy := false
var current_tab := "battle"

var _gold_label: Label
var _gem_label: Label
var _energy_label: Label
var _energy_timer: Label
var _message: Label
## 訊息列會自己收起來；還有幾秒（0 = 一直留著，只有大廳首頁的新手提示和離線提醒這樣用）。
const MESSAGE_SECONDS := 3.5
var _message_left := 0.0
var _tab_buttons: Dictionary = {}
var _page: LobbyPage
var _sheet: Control
var _bg: MenuBackground


func _ready() -> void:
	size = GameConfig.SCREEN_SIZE
	_bg = MenuBackground.new()
	_bg.art_id = "lobby_bg"
	add_child(_bg)
	_build_top_bar()
	_build_tab_bar()
	_message = UiKit.label(self, "", Rect2(190, TAB_Y - 62, 700, 58), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5))
	var mb := StyleBoxFlat.new()
	mb.bg_color = Color(0.03, 0.04, 0.1, 0.85)
	mb.set_corner_radius_all(28)
	_message.add_theme_stylebox_override("normal", mb)
	_message.visible = false
	_message.z_index = 5
	PlayerData.changed.connect(refresh)
	AccountService.status_changed.connect(refresh)
	show_tab(GameFlow.lobby_tab if TABS.has(GameFlow.lobby_tab) else "battle")
	GameFlow.lobby_tab = ""
	Music.play_scene(Music.lobby_scene())
	_load_badges()
	_keep_reconnecting()
	_tick_energy()
	_show_revive_refund.call_deferred()


## 上一場付了復活費卻沒打完（斷線、重新整理）：登入時已經退還，這裡告訴玩家。
func _show_revive_refund() -> void:
	if AccountService.revive_refund.is_empty() or not is_inside_tree():
		return
	var r: Dictionary = AccountService.revive_refund
	AccountService.revive_refund = {}
	RewardPopup.open(self, r, "", I18n.t("revive.refund"))


## 0.12.2（REN：上面那一排不要指揮官和大頭貼，只顯示體力、金幣、鑽石，像參考素材）：
## 三個資源膠囊（左邊大圖示壓在框上、中間數字、右邊綠色＋），體力下面一行小字是回復倒數。
## 「設定」移到首頁右側的圖示欄；連線狀態移到設定頁。
const PILL_W := 320.0
const PILL_H := 72.0
const PILL_Y := 28.0


func _build_top_bar() -> void:
	var xs := [36.0, 380.0, 724.0]
	_energy_label = _resource(xs[0], "icon_energy", UiKit.COLOR_ENERGY, "TopEnergy", open_energy)
	_gold_label = _resource(xs[1], "icon_gold", UiKit.COLOR_GOLD, "TopGold", open_shop.bind("deals"))
	_gem_label = _resource(xs[2], "icon_gem", UiKit.COLOR_GEM, "TopGems", open_shop.bind("topup"))
	_energy_timer = UiKit.label(self, "", Rect2(xs[0] + 40, PILL_Y + PILL_H, PILL_W - 40, 40), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	_energy_timer.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_energy_timer.add_theme_constant_override("outline_size", 8)
	_energy_timer.z_index = 3


## 一個資源膠囊：整塊可以點（體力打開補充體力、金幣和鑽石打開商店）。
func _resource(x: float, icon_id: String, color: Color, node_name: String, on_press: Callable) -> Label:
	var b := Button.new()
	b.name = node_name
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = Vector2(x, PILL_Y)
	b.size = Vector2(PILL_W, PILL_H)
	b.z_index = 3
	add_child(b)
	var pill := Panel.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.14, 0.86)
	sb.border_color = Color(0.0, 0.0, 0.0, 0.9)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(int(PILL_H * 0.5))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	pill.add_theme_stylebox_override("panel", sb)
	pill.position = Vector2(26, 6)
	pill.size = Vector2(PILL_W - 26, PILL_H - 12)
	b.add_child(pill)
	UiKit.icon(b, icon_id, Rect2(-6, -4, 80, 80))
	var l := UiKit.label(b, "", Rect2(74, 6, PILL_W - 74 - 60, PILL_H - 12), 38, HORIZONTAL_ALIGNMENT_CENTER, color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	var plus := PlusBadge.new()
	plus.position = Vector2(PILL_W - 60, 9)
	plus.size = Vector2(54, 54)
	b.add_child(plus)
	b.pressed.connect(on_press)
	b.button_down.connect(func() -> void: b.scale = Vector2(0.96, 0.96))
	b.button_up.connect(func() -> void: b.scale = Vector2.ONE)
	b.pivot_offset = b.size * 0.5
	return l


func _build_tab_bar() -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.05, 0.07, 0.15, 0.98)
	bar.position = Vector2(0, TAB_Y)
	bar.size = Vector2(1080, 1920 - TAB_Y)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.z_index = 4
	add_child(bar)
	var w := 1080.0 / TABS.size()
	for i in TABS.size():
		var id := String(TABS[i])
		var b := UiKit.button(self, I18n.t("tab." + id), Rect2(i * w + 6, TAB_Y + 10, w - 12, 190), 38, "secondary")
		b.z_index = 5
		Sfx.tag(b, "ui_tab")
		var text := b.get_node("Text") as Label
		UiKit.place(text, b, Rect2(4, 122, w - 20, 60))
		var ic := UiKit.icon(b, "tab_" + id, Rect2((w - 12) * 0.5 - 52, 14, 104, 104), Color(0.5, 0.7, 1.0))
		ic.name = "Icon"
		var badge := UiKit.badge(b, Rect2(w - 62, -6, 46, 46))
		badge.name = "Badge"
		b.pressed.connect(show_tab.bind(id))
		_tab_buttons[id] = b


const LOBBY_TIPS := [
	["lobby_start", 0], ["lobby_upgrade", 1], ["lobby_missions", 2], ["lobby_weapons", 3], ["lobby_events", 5],
]
## 0.13：提示用手指指著要按的地方，下面只寫幾個字。
var _finger: FingerHint


## 新手提示（前 10 關）：每種只顯示到玩家做過那件事為止，下方訊息列寫幾個字，手指指著要按的地方。
func show_tutorial_tip() -> void:
	if _finger and is_instance_valid(_finger):
		_finger.queue_free()
	_finger = null
	# 只在首頁提示：訊息列在別的分頁會蓋住價錢、寵物名字和購買按鈕
	if current_tab != "battle":
		return
	var highest := PlayerData.highest_cleared()
	if highest >= 10 or _message.text != "":
		return
	for tip in LOBBY_TIPS:
		var id := String(tip[0])
		if highest < int(tip[1]) or Settings.tutorial_seen(id):
			continue
		if id == "lobby_start" and highest > 0:
			continue
		if id == "lobby_weapons" and PlayerData.owned_weapons().size() < 2:
			continue
		show_note(I18n.t("tutorial." + id), UiKit.COLOR_GEM, true)
		var target := _tip_target(id)
		if target:
			_finger = FingerHint.new()
			_finger.target = target
			_finger.z_index = 6
			add_child(_finger)
		return


## 每個提示要指的按鈕；不在畫面上就不指。
func _tip_target(id: String) -> Control:
	match id:
		"lobby_upgrade":
			return _tab_buttons["character"]
		"lobby_weapons":
			return _tab_buttons["weapons"]
		"lobby_events":
			return _tab_buttons["events"]
	if current_tab != "battle" or _page == null:
		return null
	return _page.get("_start") if id == "lobby_start" else _page.find_child("Side_missions", true, false) as Control


## 切換分頁。
func show_tab(id: String) -> void:
	if busy and _page != null:
		return
	close_sheet()
	current_tab = id
	if _page and is_instance_valid(_page):
		_page.queue_free()
	var script: GDScript = load("res://scripts/screens/pages/%s_page.gd" % id)
	_page = script.new()
	_page.lobby = self
	_page.position = PAGE_RECT.position
	_page.size = PAGE_RECT.size
	add_child(_page)
	move_child(_page, 1)
	_bg.art_id = "lobby_bg" if id == "battle" else "bg_" + id
	_bg.queue_redraw()
	for t in _tab_buttons:
		var b: Button = _tab_buttons[t]
		UiKit.set_button_style(b, "selected" if t == id else "secondary")
	_page.build()
	show_error("")
	refresh()
	if id == "events":
		Settings.mark_tutorial("lobby_events")
	show_tutorial_tip()


func refresh() -> void:
	if not is_inside_tree():
		return
	_gold_label.text = Art.format_number(PlayerData.gold())
	_gem_label.text = Art.format_number(PlayerData.gems())
	_refresh_energy()
	_refresh_badges()
	if _page and is_instance_valid(_page):
		_page.refresh()


func _refresh_energy() -> void:
	var now := AccountService.now_unix()
	var e := Meta.energy_now(PlayerData.profile, now)
	var cap := int(Balance.config()["energy"]["max"])
	_energy_label.text = "%d/%d" % [e, cap]
	var left := Meta.energy_next_seconds(PlayerData.profile, now)
	_energy_timer.text = I18n.t("lobby.energy_next", {"time": "%d:%02d" % [left / 60, left % 60]}) if left > 0 else I18n.t("lobby.energy_full")


func _tick_energy() -> void:
	while is_inside_tree():
		await get_tree().create_timer(1.0).timeout
		if is_inside_tree():
			_refresh_energy()


## 離線時每 20 秒試著重新連線一次（手機網路恢復後自動回到連線模式）。
func _keep_reconnecting() -> void:
	while is_inside_tree():
		if AccountService.mode == "offline" and AccountService.logged_in and AccountService.server_url() != "":
			if await AccountService.reconnect() and is_inside_tree():
				show_error("")
				show_note(I18n.t("account.reconnected"), Color(0.6, 1.0, 0.6))
				_load_badges()
		await get_tree().create_timer(20.0).timeout


## 連線時跟伺服器讀任務和信箱的未領數量（紅點）。
func _load_badges() -> void:
	await AccountService.refresh_missions()
	await AccountService.refresh_mail()
	if is_inside_tree():
		refresh()


func _refresh_badges() -> void:
	var n: int = AccountService.missions_badge() + AccountService.mail_unread
	(_tab_buttons["battle"].get_node("Badge") as BadgeDot).count = n
	var eggs := int(PlayerData.items().get("egg_common", 0)) + int(PlayerData.items().get("egg_rare", 0))
	(_tab_buttons["pets"].get_node("Badge") as BadgeDot).count = eggs


## 顯示錯誤代碼對應的訊息（空字串 = 清掉訊息）。
func show_error(code: String) -> void:
	_message.text = "" if code == "" else I18n.t("error." + code)
	_message.visible = code != ""
	if code != "":
		Sfx.play("ui_deny")
	_message.add_theme_color_override("font_color", Color(1.0, 0.7, 0.5))
	_message_left = MESSAGE_SECONDS
	_message.z_index = 12  # 蓋得過整頁視窗（體力頁、武器詳情），不然錯誤訊息會被擋在後面


## keep = true：一直留著（首頁的新手提示、離線提醒），而且不會蓋到整頁視窗上。
func show_note(text: String, color := UiKit.COLOR_GEM, keep := false) -> void:
	_message.text = text
	_message.visible = text != ""
	_message.add_theme_color_override("font_color", color)
	_message_left = 0.0 if keep else MESSAGE_SECONDS
	_message.z_index = 5 if keep else 12


func _process(delta: float) -> void:
	if _message_left <= 0.0:
		return
	_message_left -= delta
	if _message_left <= 0.0 and _message.text != "":
		show_error("")
		_message_left = 0.0
		show_tutorial_tip()


## 養成成功的特效：at 是畫面上的位置（全域），text 是往上飄的短字。
func celebrate(at: Rect2, text := "", color := UiKit.COLOR_GOLD) -> void:
	UpgradeFx.burst(self, at, text, color)


func message_text() -> String:
	return _message.text


## 執行一個會改存檔的動作（回傳錯誤代碼的 Callable），期間擋住重複點擊；成功時播音效、重畫。
func act(action: Callable, ok_sound := "coin") -> String:
	if busy:
		return "busy"
	busy = true
	var err: String = await action.call()
	busy = false
	show_error(err)
	if err == "" and ok_sound != "":
		Sfx.play(ok_sound)
	if is_inside_tree():
		refresh()
	return err


# --- 蓋在上面的整頁視窗：任務、信箱、排行榜、社交、設定 -------------------------

## 0.13：指揮官技能樹（角色頁「技能」子分頁的按鈕開啟）。
func open_skill_tree() -> void:
	close_sheet()
	var sheet := SkillTreeSheet.new()
	sheet.lobby = self
	sheet.closed.connect(refresh)
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet
	Sfx.play("ui_open")


func open_missions() -> void:
	close_sheet()
	Settings.mark_tutorial("lobby_missions")
	var sheet := MissionsSheet.new()
	sheet.closed.connect(refresh)
	sheet.go_to.connect(func(tab: String, sub: String) -> void:
		close_sheet()
		show_tab(tab)
		if sub != "" and _page and "sub" in _page:
			_page.set("sub", sub)
			_page.refresh())
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet
	Sfx.play("ui_open")


func open_mail() -> void:
	close_sheet()
	var sheet := MailSheet.new()
	sheet.closed.connect(refresh)
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet
	Sfx.play("ui_open")


func open_ranking() -> void:
	close_sheet()
	var sheet := RankingSheet.new()
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet
	Sfx.play("ui_open")


func open_social() -> void:
	close_sheet()
	var sheet := SocialSheet.new()
	sheet.z_index = 10
	sheet.go_raid.connect(func() -> void:
		close_sheet()
		show_tab("events")
		_page.set("sub", "raid")
		_page.refresh())
	add_child(sheet)
	_sheet = sheet
	Sfx.play("ui_open")


func open_settings() -> void:
	close_sheet()
	_sheet = make_sheet(I18n.t("lobby.settings"))
	_volume_row(280, "ui_sound", "settings.sfx", "sfx_volume", Settings.sfx_volume)
	_volume_row(410, "ui_music", "settings.music", "music_volume", Settings.music_volume)
	_toggle_row(552, "ui_shake", "settings.shake", "screen_shake", Settings.screen_shake)
	_toggle_row(668, "ui_number", "settings.numbers", "damage_numbers", Settings.damage_numbers)
	_toggle_row(784, "ui_vibration", "settings.vibration", "vibration", Settings.vibration)
	UiKit.icon(_sheet, "ui_globe", Rect2(88, 912, 80, 80), UiKit.COLOR_GEM)
	var lang := UiKit.button(_sheet, String(I18n.locale_info()["native"]), Rect2(540, 902, 460, 100), 44, "secondary")
	lang.pressed.connect(func() -> void: add_child(LanguagePicker.new()))
	UiKit.label(_sheet, I18n.t("settings.language_short"), Rect2(190, 902, 340, 100), 44)
	# 帳號：綁定狀態一行、風險一行
	var linked: bool = AccountService.google_linked()
	var acc := InfoKit.pill(_sheet, Rect2(60, 1032, 960, 268), InfoKit.CARD_BG, InfoKit.CARD_BORDER, 24)
	if linked:
		InfoKit.chips(acc, [["ui_check", I18n.t("settings.google_linked"), InfoKit.GREEN]], Rect2(20, 90, 920, 80), 48, "center")
	else:
		UiKit.label(acc, I18n.t("settings.guest_account"), Rect2(30, 14, 900, 60), 46, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.label(acc, I18n.t("settings.guest_risk"), Rect2(30, 74, 900, 52), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.75, 0.55))
		var bind := UiKit.button(acc, I18n.t("settings.link_google"), Rect2(180, 138, 600, 110), 44, "primary")
		bind.disabled = not AccountService.is_online()
		bind.pressed.connect(_on_link_google)
	var logout := UiKit.button(_sheet, I18n.t("lobby.logout"), Rect2(60, 1330, 468, 110), 42, "secondary")
	logout.pressed.connect(_on_logout)
	var del := UiKit.button(_sheet, I18n.t("settings.delete_account"), Rect2(552, 1330, 468, 110), 42, "secondary")
	(del.get_node("Text") as Label).add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	del.disabled = not AccountService.can_progress()
	del.pressed.connect(_confirm_delete.bind(1))
	# 0.12.2：暱稱、指揮官等級、連線狀態原本在大廳頂部，移到這裡（一行一件事）
	UiKit.label(_sheet, PlayerData.nickname(), Rect2(80, 1466, 920, 60), 42, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
	UiKit.label(_sheet, I18n.t("lobby.commander_level", {"n": PlayerData.turret_level()}), Rect2(80, 1526, 920, 50), 36, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	UiKit.label(_sheet, AccountService.status_text(), Rect2(80, 1576, 920, 50), 34, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	UiKit.label(_sheet, I18n.t("app.version", {"version": GameConfig.VERSION}), Rect2(80, 1634, 920, 46), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.5))


func _volume_row(y: float, icon_id: String, key: String, setting: String, value: float) -> void:
	UiKit.icon(_sheet, icon_id, Rect2(88, y + 12, 80, 80))
	UiKit.label(_sheet, I18n.t(key), Rect2(190, y, 170, 104), 44)
	var levels := [0.0, 0.25, 0.5, 0.75, 1.0]
	for i in levels.size():
		var b := UiKit.button(_sheet, str(int(levels[i] * 100)), Rect2(364 + i * 130, y, 122, 104), 42,
			"selected" if is_equal_approx(value, levels[i]) else "secondary")
		Sfx.tag(b, "ui_toggle")
		b.pressed.connect(func() -> void:
			Settings.set_value(setting, levels[i])
			open_settings())


func _toggle_row(y: float, icon_id: String, key: String, setting: String, value: bool) -> void:
	UiKit.icon(_sheet, icon_id, Rect2(88, y + 10, 80, 80))
	UiKit.label(_sheet, I18n.t(key), Rect2(190, y, 480, 100), 44)
	var b := UiKit.button(_sheet, I18n.t("settings.on") if value else I18n.t("settings.off"), Rect2(740, y, 260, 100), 44,
		"primary" if value else "secondary")
	Sfx.tag(b, "ui_toggle")
	b.pressed.connect(func() -> void:
		Settings.set_value(setting, not value)
		if setting == "vibration" and not value:
			Settings.vibrate(60)
		open_settings())


## 刪除帳號要按兩次確認；刪掉後伺服器上的存檔、好友、公會資料都會清掉，回到登入畫面。
func _confirm_delete(step: int) -> void:
	close_sheet()
	_sheet = make_sheet(I18n.t("settings.delete_account"))
	UiKit.label(_sheet, I18n.t("settings.delete_warn" if step == 1 else "settings.delete_warn2"), Rect2(80, 330, 920, 440), 52, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.6), true)
	var yes := UiKit.button(_sheet, I18n.t("settings.delete_yes" if step == 1 else "settings.delete_final"), Rect2(140, 820, 800, 120), 46, "danger")
	yes.pressed.connect(func() -> void:
		if step == 1:
			_confirm_delete(2)
		else:
			_do_delete())
	var no := UiKit.button(_sheet, I18n.t("settings.delete_no"), Rect2(140, 970, 800, 120), 46, "secondary")
	Sfx.tag(no, "ui_close")
	no.pressed.connect(open_settings)


func _do_delete() -> void:
	if busy:
		return
	busy = true
	var err: String = await AccountService.delete_account()
	busy = false
	if err != "":
		close_sheet()
		show_error(err)
		return
	GameFlow.goto_login()


func _on_link_google() -> void:
	if busy:
		return
	if not GoogleSignIn.available():
		close_sheet()
		show_error("google_unavailable")
		return
	busy = true
	var err: String = await AccountService.login_google(PlayerData.nickname())
	busy = false
	close_sheet()
	show_error(err)
	refresh()


func _on_logout() -> void:
	AccountService.logout()
	GameFlow.goto_login()


## Android 返回鍵：有開著的視窗就關掉；不在首頁就回首頁；都沒有就問要不要離開遊戲。
func handle_back() -> void:
	for c in get_children():
		if c is LanguagePicker:
			c.queue_free()
			return
	if _sheet and is_instance_valid(_sheet):
		if _sheet.has_signal("closed"):
			_sheet.emit_signal("closed")
		close_sheet()
		return
	if _page and is_instance_valid(_page) and _page.handle_back():
		return
	if current_tab != "battle":
		show_tab("battle")
		return
	if OS.has_feature("web"):
		return  # 網頁版：關掉分頁就是離開，不顯示「離開遊戲」
	_sheet = make_sheet(I18n.t("lobby.quit_title"))
	var quit := UiKit.button(_sheet, I18n.t("lobby.quit_yes"), Rect2(140, 780, 800, 140), 52, "secondary")
	quit.pressed.connect(func() -> void: get_tree().quit())
	var stay := UiKit.button(_sheet, I18n.t("lobby.quit_no"), Rect2(140, 600, 800, 140), 52, "primary")
	Sfx.tag(stay, "ui_close")
	stay.pressed.connect(close_sheet)


## 補充體力：說明回復速度，用寶石買體力（每天有次數），或去商城買體力包。
## 打開商店的某個子分頁（頂部金幣、鑽石的＋）。
func open_shop(sub: String) -> void:
	if busy:
		return
	show_tab("shop")
	if _page and "sub" in _page:
		_page.sub = sub
		_page.refresh()


func open_energy() -> void:
	var sheet := make_sheet(I18n.t("energy.title"))
	var c: Dictionary = Balance.config()["energy"]
	var now := AccountService.now_unix()
	var cur := Meta.energy_now(PlayerData.profile, now)
	UiKit.icon(sheet, "icon_energy", Rect2(415, 270, 250, 250), UiKit.COLOR_ENERGY)
	InfoKit.big(sheet, "%d / %d" % [cur, int(c["max"])], Rect2(40, 520, 1000, 120), 96, UiKit.COLOR_ENERGY if cur >= int(c["stage_cost"]) else InfoKit.RED)
	InfoKit.info_button(sheet, Rect2(930, 168, 80, 80), I18n.t("energy.title"), [I18n.t("energy.info1", {"n": int(c["max"])}), I18n.t("energy.info2"), I18n.t("energy.info3")])
	# 三行：多久回一點、每場花多少、沒過關退多少
	var lines := [["ui_time", I18n.t("energy.every_min", {"n": int(c["regen_seconds"]) / 60}), "+1", InfoKit.GREEN],
		["ui_power", I18n.t("energy.per_battle"), "-%d" % int(c["stage_cost"]), InfoKit.RED],
		["ui_refresh", I18n.t("energy.refund"), "+%d" % int(c["fail_refund"]), InfoKit.GREEN]]
	for i in lines.size():
		var row := InfoKit.pill(sheet, Rect2(130, 670 + i * 128, 820, 116), InfoKit.CARD_BG, InfoKit.CARD_BORDER, 24)
		InfoKit.chips(row, [[lines[i][0], lines[i][1]]], Rect2(40, 20, 460, 76), 48)
		InfoKit.chips(row, [["icon_energy", lines[i][2], lines[i][3]]], Rect2(520, 20, 260, 76), 52, "right")
	if PlayerData.highest("normal") < int(c["free_until_stage"]):
		UiKit.label(sheet, I18n.t("energy.free_until", {"n": int(c["free_until_stage"])}), Rect2(40, 1056, 1000, 56), 42, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	var r: Dictionary = c["refill"]
	var used := 0
	var s2: Dictionary = PlayerData.profile.get("shop2", {})
	if String(s2.get("day", "")) == Rules.today():
		used = int(s2.get("refills", 0))
	var left := int(r["daily_limit"]) - used
	var b := UiKit.button(sheet, I18n.t("energy.refill", {"gems": int(r["gems"]), "n": int(r["amount"])}), Rect2(140, 1120, 800, 180), 40, "yellow")
	InfoKit.face(b, [["icon_gem", Art.format_price(int(r["gems"]))], ["to", ""], ["icon_energy", "+%d" % int(r["amount"])]], I18n.t("energy.refill", {"gems": int(r["gems"]), "n": int(r["amount"])}), 64, 96.0)
	b.disabled = left <= 0 or PlayerData.gems() < int(r["gems"]) or busy or not AccountService.can_progress()
	b.pressed.connect(func() -> void:
		var err: String = await act(func() -> String: return await AccountService.meta("energy_refill"), "refresh")
		open_energy()
		show_error(err))
	UiKit.label(sheet, InfoKit.uses_left(left), Rect2(40, 1310, 1000, 64), 44, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_ENERGY if left > 0 else UiKit.COLOR_TEXT_DIM)
	var shop := UiKit.button(sheet, "", Rect2(340, 1420, 400, 130), 44, "secondary")
	InfoKit.face(shop, [["home_shop", I18n.t("energy.to_shop")]], I18n.t("energy.to_shop"), 50, 84.0)
	shop.pressed.connect(func() -> void:
		close_sheet()
		show_tab("shop"))


## 整頁視窗：深色底、標題、下方「關閉」。
func make_sheet(title: String) -> Control:
	# 換設定、升級後重畫同一頁時不算重新打開
	if not has_sheet():
		Sfx.play("ui_open")
	close_sheet()
	var sheet := ColorRect.new()
	sheet.color = Color(0.03, 0.04, 0.1, 0.97)
	sheet.position = Vector2.ZERO
	sheet.size = GameConfig.SCREEN_SIZE
	sheet.z_index = 10
	add_child(sheet)
	UiKit.label(sheet, title, Rect2(40, 150, 1000, 110), 68, HORIZONTAL_ALIGNMENT_CENTER)
	var close := UiKit.button(sheet, I18n.t("common.close"), Rect2(340, 1740, 400, 130), 44, "secondary")
	Sfx.tag(close, "ui_close")
	close.pressed.connect(close_sheet)
	_sheet = sheet
	return sheet


func close_sheet() -> void:
	if _sheet and is_instance_valid(_sheet):
		_sheet.queue_free()
	_sheet = null
	if _page and is_instance_valid(_page):
		_page.refresh()


func has_sheet() -> bool:
	return _sheet != null and is_instance_valid(_sheet)
