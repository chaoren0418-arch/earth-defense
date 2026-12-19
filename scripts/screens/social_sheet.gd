class_name SocialSheet
extends ColorRect
## 大廳的「社交」頁：好友、公會、隊伍三個分頁。資料都在伺服器（AccountService.social），
## 每個動作送出後重新讀一次再重畫。沒連上伺服器時只顯示說明。

signal closed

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
		var b := UiKit.button(self, I18n.t("social.tab_" + t), Rect2(60 + i * 324, 270, 312, 86), 34, "secondary")
		b.name = "Tab_" + t
		b.pressed.connect(func() -> void:
			tab = t
			_redraw())
		i += 1
	_message = UiKit.label(self, "", Rect2(40, 1620, 1000, 70), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1700, 400, 130), 44, "secondary")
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
		UiKit.label(_body, I18n.t("social.needs_server"), Rect2(80, 420, 920, 200), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8), true)
		return
	var s: Dictionary = AccountService.social
	if s.is_empty():
		return
	var me: Dictionary = s.get("me", {})
	UiKit.label(_body, I18n.t("social.my_code", {"code": String(me.get("code", ""))}), Rect2(60, 370, 960, 56), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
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
	edit.add_theme_font_size_override("font_size", 36)
	edit.text_direction = Control.TEXT_DIRECTION_AUTO
	_body.add_child(edit)
	UiKit.place(edit, _body, Rect2(60, y, 620, 96))
	var b := UiKit.button(_body, button_text, Rect2(700, y, 320, 96), 32, "primary")
	b.pressed.connect(func() -> void: action.call(edit.text))


func _list(y: float, height: float, rows: int) -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	UiKit.place(scroll, _body, Rect2(40, y, 1000, height))
	var inner := Control.new()
	inner.custom_minimum_size = Vector2(1000, rows * 112)
	scroll.add_child(inner)
	return inner


## 一列玩家：暱稱、進度；buttons 是 [[文字, 樣式, Callable], ...]，從右邊排過來。
func _player_row(parent: Control, index: int, card: Dictionary, note: String, buttons: Array) -> void:
	var row := UiKit.panel(parent, Rect2(0, index * 112, 1000, 102))
	var name_text := String(card.get("nickname", ""))
	if name_text == "":
		name_text = I18n.t("common.default_nickname")
	UiKit.label(row, name_text, Rect2(20, 4, 520, 50), 32)
	var sub := I18n.t("social.progress", {"n": int(card.get("progress", 0)), "level": int(card.get("turret_level", 1))})
	UiKit.label(row, sub + ("  " + note if note != "" else ""), Rect2(20, 54, 560, 40), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7))
	var x := 1000.0 - 16.0
	for spec in buttons:
		x -= 190.0
		var b := UiKit.button(row, String(spec[0]), Rect2(x, 14, 180, 74), 26, String(spec[1]))
		b.pressed.connect(spec[2])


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
		Sfx.play("ui_click")
	_redraw()


# --- 好友 -----------------------------------------------------------------

func _draw_friends(s: Dictionary) -> void:
	_input_row(440, I18n.t("social.code_placeholder"), I18n.t("social.add_friend"), 8,
		func(text: String) -> void: _do("/api/v1/friends/add", {"code": text.strip_edges().to_upper()}))
	var requests: Array = s.get("requests_in", [])
	var friends: Array = s.get("friends", [])
	var outgoing: Array = s.get("requests_out", [])
	var in_party := s.get("party") != null
	var rows := requests.size() + friends.size() + outgoing.size()
	UiKit.label(_body, I18n.t("social.friends_count", {"n": friends.size(), "max": 50}), Rect2(60, 556, 960, 50), 30)
	if rows == 0:
		UiKit.label(_body, I18n.t("social.friends_empty"), Rect2(80, 640, 920, 160), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true)
		return
	var list := _list(612, 1000, rows)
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
		UiKit.label(_body, I18n.t("social.guild_none"), Rect2(60, 440, 960, 90), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)
		UiKit.label(_body, I18n.t("social.guild_create_label"), Rect2(60, 550, 960, 50), 30)
		_input_row(606, I18n.t("social.guild_name_placeholder"), I18n.t("social.create"), 16,
			func(text: String) -> void: _do("/api/v1/guilds/create", {"name": text}))
		UiKit.label(_body, I18n.t("social.guild_join_label"), Rect2(60, 740, 960, 50), 30)
		_input_row(796, I18n.t("social.code_placeholder"), I18n.t("social.join"), 6,
			func(text: String) -> void: _do("/api/v1/guilds/join", {"code": text.strip_edges().to_upper()}))
		return
	var members: Array = g["members"]
	UiKit.label(_body, String(g["name"]), Rect2(60, 440, 960, 70), 44, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
	UiKit.label(_body, I18n.t("social.guild_code", {"code": String(g["code"]), "n": members.size(), "max": int(g["max"])}),
		Rect2(60, 512, 960, 50), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8))
	var leave := UiKit.button(_body, I18n.t("social.leave"), Rect2(760, 572, 260, 80), 28, "danger")
	leave.pressed.connect(func() -> void: _do("/api/v1/guilds/leave"))
	var list := _list(668, 940, members.size())
	var in_party := s.get("party") != null
	var me := String(s.get("me", {}).get("player_id", ""))
	for i in members.size():
		var c: Dictionary = members[i]
		var pid := String(c["player_id"])
		var buttons: Array = []
		if in_party and pid != me:
			buttons.append([I18n.t("social.invite"), "primary", func() -> void: _do("/api/v1/parties/invite", {"player_id": pid})])
		_player_row(list, i, c, I18n.t("social.leader") if pid == String(g["leader"]) else "", buttons)


# --- 隊伍 -----------------------------------------------------------------

func _draw_party(s: Dictionary) -> void:
	var p = s.get("party")
	var invites: Array = s.get("party_invites", [])
	if p == null:
		UiKit.label(_body, I18n.t("social.party_none"), Rect2(60, 440, 960, 90), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)
		var create := UiKit.button(_body, I18n.t("social.party_create"), Rect2(240, 540, 600, 100), 36, "primary")
		create.pressed.connect(func() -> void: _do("/api/v1/parties/create"))
		UiKit.label(_body, I18n.t("social.party_join_label"), Rect2(60, 670, 960, 50), 30)
		_input_row(726, I18n.t("social.code_placeholder"), I18n.t("social.join"), 6,
			func(text: String) -> void: _do("/api/v1/parties/join", {"code": text.strip_edges().to_upper()}))
		if not invites.is_empty():
			UiKit.label(_body, I18n.t("social.party_invites"), Rect2(60, 850, 960, 50), 30)
			var list := _list(906, 680, invites.size())
			for i in invites.size():
				var inv: Dictionary = invites[i]
				var party_id := String(inv["party_id"])
				_player_row(list, i, inv["from"], I18n.t("social.invited_you"), [
					[I18n.t("social.accept"), "primary", func() -> void: _do("/api/v1/parties/accept", {"party_id": party_id})],
				])
		return
	var members: Array = p["members"]
	UiKit.label(_body, I18n.t("social.party_code", {"code": String(p["code"]), "n": members.size(), "max": int(p["max"])}),
		Rect2(60, 440, 960, 60), 34, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
	UiKit.label(_body, I18n.t("social.party_hint"), Rect2(60, 500, 960, 80), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
	var leave := UiKit.button(_body, I18n.t("social.leave"), Rect2(760, 584, 260, 80), 28, "danger")
	leave.pressed.connect(func() -> void: _do("/api/v1/parties/leave"))
	var list := _list(680, 920, members.size())
	for i in members.size():
		var c: Dictionary = members[i]
		_player_row(list, i, c, I18n.t("social.leader") if String(c["player_id"]) == String(p["leader"]) else "", [])
