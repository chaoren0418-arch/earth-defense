class_name MailSheet
extends ColorRect
## 大廳的「信箱」：系統信（翻譯 key）和營運寄的信（文字），可以領附帶的獎勵。要連上伺服器。

signal closed

var _body: Control
var _message: Label
var _busy := false
var _open_id := -1


func _ready() -> void:
	color = Color(0.02, 0.03, 0.08, 0.96)
	size = GameConfig.SCREEN_SIZE
	UiKit.label(self, I18n.t("mail.title"), Rect2(40, 150, 1000, 100), 68, HORIZONTAL_ALIGNMENT_CENTER)
	_message = UiKit.label(self, "", Rect2(40, 1626, 1000, 64), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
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


func reload() -> void:
	if not AccountService.is_online():
		_redraw()
		return
	var err: String = await AccountService.refresh_mail()
	if is_inside_tree():
		_show(err)
		_redraw()


func _show(err: String, text := "") -> void:
	_message.text = text if err == "" else I18n.t("error." + err)
	_message.add_theme_color_override("font_color", UiKit.COLOR_GOLD if err == "" else Color(1.0, 0.7, 0.5))


static func title_of(m: Dictionary) -> String:
	return I18n.t(String(m["title_key"]), m.get("params", {})) if String(m.get("title_key", "")) != "" else String(m.get("title", ""))


static func body_of(m: Dictionary) -> String:
	return I18n.t(String(m["body_key"]), m.get("params", {})) if String(m.get("body_key", "")) != "" else String(m.get("body", ""))


func _redraw() -> void:
	for c in _body.get_children():
		c.queue_free()
	if not AccountService.is_online():
		InfoKit.offline(_body, Rect2(80, 520, 920, 520), reload)
		return
	var mails: Array = AccountService.mailbox.get("mails", [])
	if mails.is_empty():
		UiKit.icon(_body, "home_mail", Rect2(400, 520, 280, 280)).modulate = Color(1, 1, 1, 0.6)
		InfoKit.big(_body, I18n.t("mail.empty"), Rect2(80, 820, 920, 80), 52, UiKit.COLOR_TEXT_DIM)
		return
	var any_reward := false
	for m in mails:
		if bool(m["has_reward"]) and not bool(m["claimed"]):
			any_reward = true
	var all := UiKit.button(_body, I18n.t("mail.claim_all"), Rect2(680, 262, 360, 100), 42, "yellow" if any_reward else "secondary")
	all.disabled = not any_reward or _busy
	all.pressed.connect(_do.bind("claim", -1))
	UiKit.set_claimable(all, not all.disabled)
	var y := 382.0
	for m in mails:
		if y > 1470:
			break
		var id := int(m["id"])
		var opened := id == _open_id
		var h := 400.0 if opened else 150.0
		var row := UiKit.panel(_body, Rect2(40, y, 1000, h))
		var unread := not bool(m["read"])
		UiKit.label(row, title_of(m), Rect2(24, 8, 660, 66), 40, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM if unread else Color.WHITE)
		if unread:
			UiKit.badge(row, Rect2(-10, -12, 46, 46)).count = 1
		# 第二行：獎勵圖示（領過打勾）和剩幾天
		var days := maxi(0, ceili((float(m["expires_at"]) - Time.get_unix_time_from_system()) / 86400.0))
		var got := bool(m["claimed"])
		var line: Array = InfoKit.reward_chips(m["rewards"]) if bool(m["has_reward"]) else []
		if not line.is_empty() and got:
			line.append(["ui_check", I18n.t("missions.done"), InfoKit.GREEN])
		else:
			line.append(["ui_time", I18n.t("mail.expires", {"n": days}), UiKit.COLOR_TEXT_DIM])
		InfoKit.chips(row, line, Rect2(24, 80, 660, 56), 36, "left", 22.0)
		var open := UiKit.button(row, I18n.t("mail.close") if opened else I18n.t("mail.open"), Rect2(716, 24, 264, 102), 42, "secondary")
		open.pressed.connect(_toggle.bind(id, unread))
		if opened:
			UiKit.label(row, body_of(m), Rect2(30, 146, 940, 136), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.95), true)
			if bool(m["has_reward"]) and not got:
				var claim := UiKit.button(row, I18n.t("missions.claim"), Rect2(280, 288, 440, 100), 44, "yellow")
				claim.disabled = _busy
				UiKit.set_claimable(claim, not _busy)
				claim.pressed.connect(_do.bind("claim", id))
			else:
				var del := UiKit.button(row, I18n.t("mail.delete"), Rect2(280, 288, 440, 100), 42, "secondary")
				del.disabled = _busy
				del.pressed.connect(_do.bind("delete", id))
		y += h + 10.0


func _toggle(id: int, unread: bool) -> void:
	_open_id = -1 if _open_id == id else id
	if _open_id >= 0 and unread:
		await _do("read", id)
		return
	_redraw()


func _do(action: String, id: int) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.mail_action(action, id)
	_busy = false
	if not is_inside_tree():
		return
	if action == "delete" and err == "":
		_open_id = -1
	var text := ""
	if action == "claim" and err == "":
		Sfx.play("claim")
		RewardPopup.open(self, AccountService.last_claim)
	_show(err, text)
	_redraw()
