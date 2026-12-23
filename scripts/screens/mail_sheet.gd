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
		UiKit.label(_body, I18n.t("mail.needs_server"), Rect2(80, 420, 920, 200), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8), true)
		return
	var mails: Array = AccountService.mailbox.get("mails", [])
	if mails.is_empty():
		UiKit.label(_body, I18n.t("mail.empty"), Rect2(80, 420, 920, 120), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
		return
	var any_reward := false
	for m in mails:
		if bool(m["has_reward"]) and not bool(m["claimed"]):
			any_reward = true
	var all := UiKit.button(_body, I18n.t("mail.claim_all"), Rect2(640, 270, 400, 80), 30, "primary" if any_reward else "secondary")
	all.disabled = not any_reward or _busy
	all.pressed.connect(_do.bind("claim", -1))
	var y := 370.0
	for m in mails:
		if y > 1500:
			break
		var id := int(m["id"])
		var opened := id == _open_id
		var h := 330.0 if opened else 120.0
		var row := UiKit.panel(_body, Rect2(40, y, 1000, h))
		var unread := not bool(m["read"])
		UiKit.label(row, ("● " if unread else "") + title_of(m), Rect2(20, 8, 640, 52), 32, HORIZONTAL_ALIGNMENT_LEFT,
			UiKit.COLOR_GEM if unread else Color.WHITE)
		var days := maxi(0, ceili((float(m["expires_at"]) - Time.get_unix_time_from_system()) / 86400.0))
		var sub := I18n.t("mail.expires", {"n": days})
		if bool(m["has_reward"]):
			sub = MissionsSheet.reward_text(m["rewards"]) + "　" + (I18n.t("mail.claimed") if bool(m["claimed"]) else sub)
		UiKit.label(row, sub, Rect2(20, 62, 640, 48), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD if bool(m["has_reward"]) else Color(1, 1, 1, 0.6), true)
		var open := UiKit.button(row, I18n.t("mail.close") if opened else I18n.t("mail.open"), Rect2(690, 16, 290, 88), 28, "secondary")
		open.pressed.connect(_toggle.bind(id, unread))
		if opened:
			var body := UiKit.label(row, body_of(m), Rect2(20, 120, 960, 120), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), true)
			body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			if bool(m["has_reward"]) and not bool(m["claimed"]):
				var claim := UiKit.button(row, I18n.t("missions.claim"), Rect2(20, 246, 460, 72), 28, "primary")
				claim.disabled = _busy
				claim.pressed.connect(_do.bind("claim", id))
			else:
				var del := UiKit.button(row, I18n.t("mail.delete"), Rect2(20, 246, 460, 72), 26, "secondary")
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
		Sfx.play("coin")
		text = I18n.t("missions.got", {"list": MissionsSheet.reward_text(AccountService.last_claim)})
		RewardPopup.open(self, AccountService.last_claim)
	_show(err, text)
	_redraw()
