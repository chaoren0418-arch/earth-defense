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
	_message = UiKit.label(self, "", Rect2(40, TAB_Y - 50, 1000, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5))
	_message.z_index = 5
	PlayerData.changed.connect(refresh)
	AccountService.status_changed.connect(refresh)
	show_tab("battle")
	Music.play("lobby")
	_load_badges()
	_keep_reconnecting()
	_tick_energy()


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
	_energy_timer = UiKit.label(self, "", Rect2(xs[0] + 40, PILL_Y + PILL_H + 2, PILL_W - 40, 30), 20, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	_energy_timer.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_energy_timer.add_theme_constant_override("outline_size", 6)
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
	var l := UiKit.label(b, "", Rect2(76, 6, PILL_W - 76 - 62, PILL_H - 12), 32, HORIZONTAL_ALIGNMENT_CENTER, color)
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
		var b := UiKit.button(self, I18n.t("tab." + id), Rect2(i * w + 6, TAB_Y + 10, w - 12, 190), 28, "secondary")
		b.z_index = 5
		var text := b.get_node("Text") as Label
		UiKit.place(text, b, Rect2(4, 128, w - 20, 54))
		var ic := UiKit.icon(b, "tab_" + id, Rect2((w - 12) * 0.5 - 52, 14, 104, 104), Color(0.5, 0.7, 1.0))
		ic.name = "Icon"
		var badge := UiKit.label(b, "", Rect2(w - 70, -4, 60, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		badge.name = "Badge"
		badge.add_theme_color_override("font_outline_color", Color(0.85, 0.1, 0.1))
		badge.add_theme_constant_override("outline_size", 14)
		b.pressed.connect(show_tab.bind(id))
		_tab_buttons[id] = b


const LOBBY_TIPS := [
	["lobby_start", 0], ["lobby_upgrade", 1], ["lobby_missions", 2], ["lobby_weapons", 3], ["lobby_events", 5],
]


## 新手提示（前 10 關）：每種只顯示到玩家做過那件事為止，顯示在下方訊息列。
func show_tutorial_tip() -> void:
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
		show_note(I18n.t("tutorial." + id))
		return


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
				_message.text = I18n.t("account.reconnected")
				_message.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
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
	(_tab_buttons["battle"].get_node("Badge") as Label).text = str(n) if n > 0 else ""
	var eggs := int(PlayerData.items().get("egg_common", 0)) + int(PlayerData.items().get("egg_rare", 0))
	(_tab_buttons["pets"].get_node("Badge") as Label).text = str(eggs) if eggs > 0 else ""


## 顯示錯誤代碼對應的訊息（空字串 = 清掉訊息）。
func show_error(code: String) -> void:
	_message.text = "" if code == "" else I18n.t("error." + code)
	_message.add_theme_color_override("font_color", Color(1.0, 0.7, 0.5))


func show_note(text: String, color := UiKit.COLOR_GEM) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", color)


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

func open_missions() -> void:
	close_sheet()
	Settings.mark_tutorial("lobby_missions")
	var sheet := MissionsSheet.new()
	sheet.closed.connect(refresh)
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet


func open_mail() -> void:
	close_sheet()
	var sheet := MailSheet.new()
	sheet.closed.connect(refresh)
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet


func open_ranking() -> void:
	close_sheet()
	var sheet := RankingSheet.new()
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet


func open_social() -> void:
	close_sheet()
	var sheet := SocialSheet.new()
	sheet.z_index = 10
	add_child(sheet)
	_sheet = sheet


func open_settings() -> void:
	close_sheet()
	_sheet = make_sheet(I18n.t("lobby.settings"))
	var lang := UiKit.button(_sheet, I18n.t("settings.language", {"name": I18n.locale_info()["native"]}), Rect2(80, 300, 920, 70), 30, "secondary")
	lang.pressed.connect(func() -> void: add_child(LanguagePicker.new()))
	_volume_row(388, "settings.sfx", "sfx_volume", Settings.sfx_volume)
	_volume_row(536, "settings.music", "music_volume", Settings.music_volume)
	_toggle_row(688, "settings.shake", "screen_shake", Settings.screen_shake)
	_toggle_row(792, "settings.numbers", "damage_numbers", Settings.damage_numbers)
	_toggle_row(896, "settings.vibration", "vibration", Settings.vibration)
	UiKit.label(_sheet, I18n.t("settings.account"), Rect2(80, 1010, 920, 56), 36)
	var linked: bool = AccountService.google_linked()
	UiKit.label(_sheet, I18n.t("settings.google_linked") if linked else I18n.t("settings.guest_account"), Rect2(80, 1066, 920, 90), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75), true)
	var bind := UiKit.button(_sheet, I18n.t("settings.link_google"), Rect2(80, 1162, 920, 90), 32, "primary")
	bind.disabled = linked or not AccountService.is_online()
	bind.pressed.connect(_on_link_google)
	if not AccountService.is_online() and not linked:
		UiKit.label(_sheet, I18n.t("social.needs_server"), Rect2(80, 1256, 920, 60), 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true)
	var del := UiKit.button(_sheet, I18n.t("settings.delete_account"), Rect2(80, 1330, 920, 80), 28, "secondary")
	(del.get_node("Text") as Label).add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	del.disabled = not AccountService.can_progress()
	del.pressed.connect(_confirm_delete.bind(1))
	var logout := UiKit.button(_sheet, I18n.t("lobby.logout"), Rect2(80, 1430, 920, 80), 28, "secondary")
	logout.pressed.connect(_on_logout)
	# 0.12.2：暱稱、指揮官等級、連線狀態原本在大廳頂部，移到這裡
	UiKit.label(_sheet, "%s · %s · %s" % [PlayerData.nickname(), I18n.t("lobby.commander_level", {"n": PlayerData.turret_level()}), AccountService.status_text()], Rect2(80, 1560, 920, 50), 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true)
	UiKit.label(_sheet, I18n.t("app.version", {"version": GameConfig.VERSION}), Rect2(80, 1620, 920, 50), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.4))


func _volume_row(y: float, key: String, setting: String, value: float) -> void:
	UiKit.label(_sheet, I18n.t(key), Rect2(80, y, 920, 52), 34)
	var levels := [0.0, 0.25, 0.5, 0.75, 1.0]
	for i in levels.size():
		var b := UiKit.button(_sheet, str(int(levels[i] * 100)) + "%", Rect2(80 + i * 186, y + 56, 170, 84), 30,
			"selected" if is_equal_approx(value, levels[i]) else "secondary")
		b.pressed.connect(func() -> void:
			Settings.set_value(setting, levels[i])
			Sfx.play("ui_click")
			open_settings())


func _toggle_row(y: float, key: String, setting: String, value: bool) -> void:
	UiKit.label(_sheet, I18n.t(key), Rect2(80, y, 600, 96), 34, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	var b := UiKit.button(_sheet, I18n.t("settings.on") if value else I18n.t("settings.off"), Rect2(700, y + 6, 300, 84), 32,
		"primary" if value else "secondary")
	b.pressed.connect(func() -> void:
		Settings.set_value(setting, not value)
		if setting == "vibration" and not value:
			Settings.vibrate(60)
		open_settings())


## 刪除帳號要按兩次確認；刪掉後伺服器上的存檔、好友、公會資料都會清掉，回到登入畫面。
func _confirm_delete(step: int) -> void:
	close_sheet()
	_sheet = make_sheet(I18n.t("settings.delete_account"))
	UiKit.label(_sheet, I18n.t("settings.delete_warn" if step == 1 else "settings.delete_warn2"), Rect2(80, 360, 920, 400), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.6), true)
	var yes := UiKit.button(_sheet, I18n.t("settings.delete_yes" if step == 1 else "settings.delete_final"), Rect2(140, 820, 800, 120), 38, "danger")
	yes.pressed.connect(func() -> void:
		if step == 1:
			_confirm_delete(2)
		else:
			_do_delete())
	var no := UiKit.button(_sheet, I18n.t("settings.delete_no"), Rect2(140, 970, 800, 120), 38, "secondary")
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
	var quit := UiKit.button(_sheet, I18n.t("lobby.quit_yes"), Rect2(140, 760, 800, 120), 40, "secondary")
	quit.pressed.connect(func() -> void: get_tree().quit())
	var stay := UiKit.button(_sheet, I18n.t("lobby.quit_no"), Rect2(140, 600, 800, 120), 40, "primary")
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
	UiKit.icon(sheet, "icon_energy", Rect2(440, 300, 200, 200), UiKit.COLOR_ENERGY)
	UiKit.label(sheet, "%d / %d" % [cur, int(c["max"])], Rect2(40, 510, 1000, 90), 64, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_ENERGY)
	UiKit.label(sheet, I18n.t("energy.rules", {"min": int(c["regen_seconds"]) / 60, "max": int(c["max"]), "cost": int(c["stage_cost"]), "free": int(c["free_until_stage"]), "refund": int(c["fail_refund"])}),
		Rect2(80, 620, 920, 220), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
	var r: Dictionary = c["refill"]
	var used := 0
	var s2: Dictionary = PlayerData.profile.get("shop2", {})
	if String(s2.get("day", "")) == Rules.today():
		used = int(s2.get("refills", 0))
	var left := int(r["daily_limit"]) - used
	var b := UiKit.button(sheet, I18n.t("energy.refill", {"gems": int(r["gems"]), "n": int(r["amount"])}), Rect2(190, 880, 700, 140), 40, "yellow")
	b.disabled = left <= 0 or PlayerData.gems() < int(r["gems"]) or busy or not AccountService.can_progress()
	b.pressed.connect(func() -> void:
		var err: String = await act(func() -> String: return await AccountService.meta("energy_refill"), "coin")
		open_energy()
		show_error(err))
	UiKit.label(sheet, I18n.t("energy.refill_left", {"n": left, "max": int(r["daily_limit"])}), Rect2(40, 1030, 1000, 50), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	var shop := UiKit.button(sheet, I18n.t("energy.to_shop"), Rect2(290, 1120, 500, 110), 32, "secondary")
	shop.pressed.connect(func() -> void:
		close_sheet()
		show_tab("shop"))


## 整頁視窗：深色底、標題、下方「關閉」。
func make_sheet(title: String) -> Control:
	close_sheet()
	var sheet := ColorRect.new()
	sheet.color = Color(0.03, 0.04, 0.1, 0.97)
	sheet.position = Vector2.ZERO
	sheet.size = GameConfig.SCREEN_SIZE
	sheet.z_index = 10
	add_child(sheet)
	UiKit.label(sheet, title, Rect2(40, 150, 1000, 110), 68, HORIZONTAL_ALIGNMENT_CENTER)
	var close := UiKit.button(sheet, I18n.t("common.close"), Rect2(340, 1740, 400, 130), 44, "secondary")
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
