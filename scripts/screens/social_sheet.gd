class_name SocialSheet
extends ColorRect
## 大廳的「社交」頁：好友、公會、隊伍三個分頁。資料都在伺服器（AccountService.social），
## 每個動作送出後重新讀一次再重畫。沒連上伺服器時只顯示說明。

signal closed
## 隊伍頁的「去討伐」。
signal go_raid

var tab := "friends"
var _body: Control
var _message: Label
var _busy := false


func _ready() -> void:
	color = Color(0.02, 0.03, 0.08, 0.96)
	size = GameConfig.SCREEN_SIZE
	UiKit.label(self, I18n.t("social.title"), Rect2(40, 150, 1000, 100), 68, HORIZONTAL_ALIGNMENT_CENTER)
	var i := 0
	for t in ["friends", "guild", "party"]:
		var b := UiKit.button(self, I18n.t("social.tab_" + t), Rect2(60 + i * 324, 262, 312, 94), 46, "secondary")
		Sfx.tag(b, "ui_tab")
		b.name = "Tab_" + t
		b.pressed.connect(func() -> void:
			tab = t
			_redraw())
		i += 1
	_message = UiKit.label(self, "", Rect2(40, 1630, 1000, 62), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1700, 400, 130), 44, "secondary")
	Sfx.tag(close, "ui_close")
	close.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	_body = Control.new()
	_body.size = GameConfig.SCREEN_SIZE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	reload()


## 重新跟伺服器讀資料再重畫。
func reload() -> void:
	if not AccountService.is_online():
		_redraw()
		return
	_show_message(I18n.t("social.loading"), Color(1, 1, 1, 0.6))
	var err: String = await AccountService.refresh_social()
	if not is_inside_tree():
		return
	_show_message("" if err == "" else I18n.t("error." + err))
	_redraw()


func _show_message(text: String, c := Color(1.0, 0.7, 0.5)) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", c)


func _redraw() -> void:
	for c in _body.get_children():
		c.queue_free()
	for t in ["friends", "guild", "party"]:
		UiKit.set_button_style(get_node("Tab_" + t) as Button, "selected" if t == tab else "secondary")
	if not AccountService.is_online():
		InfoKit.offline(_body, Rect2(80, 520, 920, 520), reload)
		return
	var s: Dictionary = AccountService.social
	if s.is_empty():
		return
	var me: Dictionary = s.get("me", {})
	# 我的好友碼：小標、大字的碼、複製
	var code := String(me.get("code", ""))
	var cb := InfoKit.pill(_body, Rect2(60, 372, 960, 92), InfoKit.CARD_BG, InfoKit.CARD_BORDER, 24)
	UiKit.label(cb, I18n.t("social.code_label"), Rect2(24, 8, 250, 76), 38, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
	UiKit.label(cb, code, Rect2(276, 6, 440, 80), 52, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
	_copy_button(cb, code, Rect2(736, 6, 210, 80))
	match tab:
		"friends":
			_draw_friends(s)
		"guild":
			_draw_guild(s)
		"party":
			_draw_party(s)


# --- 共用：輸入框 + 按鈕、捲動清單、一列玩家 ---------------------------------

func _input_row(y: float, placeholder: String, button_text: String, max_len: int, action: Callable) -> void:
	var edit := LineEdit.new()
	edit.max_length = max_len
	edit.placeholder_text = placeholder
	edit.add_theme_font_size_override("font_size", 40)
	edit.text_direction = Control.TEXT_DIRECTION_AUTO
	UiKit.style_edit(edit)
	_body.add_child(edit)
	UiKit.place(edit, _body, Rect2(60, y, 640, 104))
	var b := UiKit.button(_body, button_text, Rect2(716, y, 304, 104), 44, "primary")
	b.pressed.connect(func() -> void: action.call(edit.text))


func _list(y: float, height: float, rows: int) -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	UiKit.place(scroll, _body, Rect2(40, y, 1000, height))
	var inner := Control.new()
	inner.custom_minimum_size = Vector2(1000, rows * 132)
	scroll.add_child(inner)
	return inner


## 一列玩家：暱稱、進度；buttons 是 [[文字, 樣式, Callable], ...]，從右邊排過來。
func _player_row(parent: Control, index: int, card: Dictionary, note: String, buttons: Array) -> void:
	var row := UiKit.panel(parent, Rect2(0, index * 132, 1000, 122))
	var name_text := String(card.get("nickname", ""))
	if name_text == "":
		name_text = I18n.t("common.default_nickname")
	UiKit.label(row, name_text, Rect2(24, 8, 540, 58), 42)
	# 第二行只放一件事：有狀態寫狀態（隊長、想加你好友），沒有就寫過到第幾關
	if note != "":
		UiKit.label(row, note, Rect2(24, 66, 540, 48), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	else:
		UiKit.label(row, I18n.t("social.progress", {"n": int(card.get("progress", 0))}), Rect2(24, 66, 540, 48), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
	var x := 1000.0 - 14.0
	for spec in buttons:
		x -= 204.0
		var b := UiKit.button(row, String(spec[0]), Rect2(x, 12, 196, 98), 38, String(spec[1]))
		b.pressed.connect(spec[2])


## 複製好友碼、公會碼、隊伍碼。
func _copy_button(parent: Control, code: String, rect: Rect2) -> void:
	var b := UiKit.button(parent, I18n.t("social.copy"), rect, 40, "primary")
	b.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code)
		_show_message(I18n.t("social.copied"), UiKit.COLOR_GOLD))


## 名稱＋代碼＋人數＋離開（公會和隊伍共用）。
func _group_head(title: String, label: String, code: String, n: int, most: int, leave_path: String) -> void:
	var y := 484.0
	if title != "":
		UiKit.label(_body, title, Rect2(60, y, 960, 74), 52, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
		y += 78.0
	var cb := InfoKit.pill(_body, Rect2(60, y, 960, 92), InfoKit.CARD_BG, UiKit.COLOR_YELLOW, 24)
	UiKit.label(cb, label, Rect2(24, 6, 690, 80), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
	_copy_button(cb, code, Rect2(736, 6, 210, 80))
	InfoKit.chips(_body, [["home_social", I18n.t("social.members", {"n": n, "max": most})]], Rect2(60, y + 108, 400, 78), 44)
	var leave := UiKit.button(_body, I18n.t("social.leave"), Rect2(780, y + 106, 240, 84), 40, "danger")
	leave.pressed.connect(func() -> void: _do(leave_path))


func _do(path: String, body: Dictionary = {}) -> void:
	if _busy:
		return
	_busy = true
	_show_message(I18n.t("social.loading"), Color(1, 1, 1, 0.6))
	var err: String = await AccountService.social_action(path, body)
	_busy = false
	if not is_inside_tree():
		return
	_show_message("" if err == "" else I18n.t("error." + err))
	if err == "":
		Sfx.play("ui_equip")
	_redraw()


# --- 好友 -----------------------------------------------------------------

func _draw_friends(s: Dictionary) -> void:
	_input_row(484, I18n.t("social.code_placeholder"), I18n.t("social.add_friend"), 8,
		func(text: String) -> void: _do("/api/v1/friends/add", {"code": text.strip_edges().to_upper()}))
	var requests: Array = s.get("requests_in", [])
	var friends: Array = s.get("friends", [])
	var outgoing: Array = s.get("requests_out", [])
	var in_party := s.get("party") != null
	var rows := requests.size() + friends.size() + outgoing.size()
	UiKit.label(_body, I18n.t("social.friends_count", {"n": friends.size(), "max": 50}), Rect2(60, 602, 960, 56), 40)
	if rows == 0:
		UiKit.icon(_body, "home_social", Rect2(400, 720, 280, 280)).modulate = Color(1, 1, 1, 0.7)
		InfoKit.big(_body, I18n.t("social.friends_empty"), Rect2(80, 1010, 920, 76), 52)
		InfoKit.big(_body, I18n.t("social.friends_empty_hint"), Rect2(80, 1086, 920, 60), 40, UiKit.COLOR_TEXT_DIM)
		return
	var list := _list(666, 950, rows)
	var i := 0
	for c in requests:
		var pid := String(c["player_id"])
		_player_row(list, i, c, I18n.t("social.wants_friend"), [
			[I18n.t("social.decline"), "secondary", func() -> void: _do("/api/v1/friends/remove", {"player_id": pid})],
			[I18n.t("social.accept"), "primary", func() -> void: _do("/api/v1/friends/accept", {"player_id": pid})],
		])
		i += 1
	for c in friends:
		var pid := String(c["player_id"])
		var buttons: Array = [[I18n.t("social.remove"), "secondary", func() -> void: _do("/api/v1/friends/remove", {"player_id": pid})]]
		if in_party:
			buttons.append([I18n.t("social.invite"), "primary", func() -> void: _do("/api/v1/parties/invite", {"player_id": pid})])
		_player_row(list, i, c, "", buttons)
		i += 1
	for c in outgoing:
		var pid := String(c["player_id"])
		_player_row(list, i, c, I18n.t("social.waiting_reply"), [
			[I18n.t("social.cancel"), "secondary", func() -> void: _do("/api/v1/friends/remove", {"player_id": pid})],
		])
		i += 1


# --- 公會 -----------------------------------------------------------------

func _draw_guild(s: Dictionary) -> void:
	var g = s.get("guild")
	if g == null:
		InfoKit.big(_body, I18n.t("social.guild_none"), Rect2(60, 500, 960, 80), 52, UiKit.COLOR_TEXT_DIM)
		UiKit.label(_body, I18n.t("social.guild_create_label"), Rect2(60, 630, 960, 64), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
		_input_row(700, I18n.t("social.guild_name_placeholder"), I18n.t("social.create"), 16,
			func(text: String) -> void: _do("/api/v1/guilds/create", {"name": text}))
		UiKit.label(_body, I18n.t("social.guild_join_label"), Rect2(60, 870, 960, 64), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
		_input_row(940, I18n.t("social.code_placeholder"), I18n.t("social.join"), 6,
			func(text: String) -> void: _do("/api/v1/guilds/join", {"code": text.strip_edges().to_upper()}))
		return
	var members: Array = g["members"]
	_group_head(String(g["name"]), I18n.t("social.guild_code", {"code": String(g["code"])}), String(g["code"]), members.size(), int(g["max"]), "/api/v1/guilds/leave")
	var list := _list(774, 846, members.size())
	var in_party := s.get("party") != null
	var me := String(s.get("me", {}).get("player_id", ""))
	for i in members.size():
		var c: Dictionary = members[i]
		var pid := String(c["player_id"])
		var buttons: Array = []
		if in_party and pid != me:
			buttons.append([I18n.t("social.invite"), "primary", func() -> void: _do("/api/v1/parties/invite", {"player_id": pid})])
		_player_row(list, i, c, I18n.t("social.guild_leader") if pid == String(g["leader"]) else "", buttons)


# --- 隊伍 -----------------------------------------------------------------

func _draw_party(s: Dictionary) -> void:
	var p = s.get("party")
	var invites: Array = s.get("party_invites", [])
	if p == null:
		InfoKit.big(_body, I18n.t("social.party_none"), Rect2(60, 490, 960, 76), 52, UiKit.COLOR_TEXT_DIM)
		var create := UiKit.button(_body, I18n.t("social.party_create"), Rect2(240, 590, 600, 130), 52, "confirm")
		create.pressed.connect(func() -> void: _do("/api/v1/parties/create"))
		UiKit.label(_body, I18n.t("social.party_join_label"), Rect2(60, 760, 960, 64), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
		_input_row(830, I18n.t("social.code_placeholder"), I18n.t("social.join"), 6,
			func(text: String) -> void: _do("/api/v1/parties/join", {"code": text.strip_edges().to_upper()}))
		if not invites.is_empty():
			UiKit.label(_body, I18n.t("social.party_invites"), Rect2(60, 970, 960, 64), 46, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
			var list := _list(1040, 580, invites.size())
			for i in invites.size():
				var inv: Dictionary = invites[i]
				var party_id := String(inv["party_id"])
				_player_row(list, i, inv["from"], I18n.t("social.invited_you"), [
					[I18n.t("social.accept"), "primary", func() -> void: _do("/api/v1/parties/accept", {"party_id": party_id})],
				])
		return
	var members: Array = p["members"]
	_group_head("", I18n.t("social.party_code", {"code": String(p["code"])}), String(p["code"]), members.size(), int(p["max"]), "/api/v1/parties/leave")
	var raid := UiKit.button(_body, "", Rect2(270, 1490, 540, 130), 50, "confirm")
	InfoKit.face(raid, [["home_raid", I18n.t("social.to_raid")]], I18n.t("social.to_raid"), 52, 84.0)
	raid.pressed.connect(func() -> void: go_raid.emit())
	if members.size() < int(p["max"]):
		InfoKit.big(_body, I18n.t("social.party_hint"), Rect2(60, 1410, 960, 64), 42, UiKit.COLOR_TEXT_DIM)
	var list := _list(696, 700, members.size())
	for i in members.size():
		var c: Dictionary = members[i]
		_player_row(list, i, c, I18n.t("social.leader") if String(c["player_id"]) == String(p["leader"]) else "", [])
