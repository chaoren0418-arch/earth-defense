class_name MissionsSheet
extends ColorRect
## 大廳的「任務」頁：每日分頁（七日登入、每日任務、全勤獎）和成就分頁。
## 內容來自 AccountService.missions（連線時伺服器算，開發模式本機算），領獎後重畫。

signal closed
## 按「前往」：帶玩家去能完成這個任務的分頁。
signal go_to(tab: String, sub: String)

const ICONS := {"d_battle": "tab_battle", "d_clear": "home_stage_list", "d_kills": "icon_elite", "d_upgrade": "tab_character", "d_chest": "ui_chest_monster", "d_challenge": "home_daily", "d_raid": "home_raid",
	"a_stage": "home_stage_list", "a_hard": "home_stage_list", "a_hell": "home_stage_list", "a_kills": "icon_elite", "a_weapons": "tab_weapons", "a_turret": "icon_power", "a_chests": "ui_chest_monster", "a_challenge": "home_daily", "a_raid": "home_raid"}
const GOTO := {"d_upgrade": ["character", ""], "d_challenge": ["events", "daily"], "d_raid": ["events", "raid"], "a_weapons": ["weapons", ""], "a_turret": ["character", ""], "a_challenge": ["events", "daily"], "a_raid": ["events", "raid"]}

var tab := "daily"
var _body: Control
var _message: Label
var _busy := false


func _ready() -> void:
	color = Color(0.02, 0.03, 0.08, 0.96)
	size = GameConfig.SCREEN_SIZE
	UiKit.label(self, I18n.t("missions.title"), Rect2(40, 150, 1000, 100), 68, HORIZONTAL_ALIGNMENT_CENTER)
	var i := 0
	for t in ["daily", "achievements"]:
		var b := UiKit.button(self, I18n.t("missions.tab_" + t), Rect2(60 + i * 486, 262, 474, 94), 46, "secondary")
		Sfx.tag(b, "ui_tab")
		b.name = "Tab_" + t
		b.pressed.connect(func() -> void:
			tab = t
			_redraw())
		i += 1
	_message = UiKit.label(self, "", Rect2(40, 1634, 1000, 60), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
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
	var err: String = await AccountService.refresh_missions()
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
	for t in ["daily", "achievements"]:
		UiKit.set_button_style(get_node("Tab_" + t) as Button, "selected" if t == tab else "secondary")
	var m: Dictionary = AccountService.missions
	if m.is_empty():
		return
	if tab == "daily":
		_draw_daily(m)
	else:
		_draw_achievements(m)


func _draw_daily(m: Dictionary) -> void:
	# 七日登入：一排七格，今天那格亮起來、下面就是「領取」
	var login: Dictionary = m["login"]
	var rewards: Array = login["rewards"]
	var today_index := int(login["index"])
	var claimed := bool(login["claimed_today"])
	for k in rewards.size():
		var is_today := k == today_index
		var done := k < today_index or (is_today and claimed)
		var able := is_today and not claimed
		var rect := Rect2(40 + k * 144, 372, 136, 214)
		var cell: Control = _body
		if able:
			var b := UiKit.button(_body, I18n.t("missions.claim"), rect, 42, "yellow")
			for st in ["normal", "hover", "pressed", "disabled"]:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.93, 0.6, 0.1) if st != "disabled" else Color(0.4, 0.42, 0.5)
				sb.border_color = UiKit.COLOR_YELLOW
				sb.set_border_width_all(5)
				sb.set_corner_radius_all(20)
				b.add_theme_stylebox_override(st, sb)
			b.set_meta("press_art", false)
			UiKit.place(b.get_node("Text"), b, Rect2(4, 148, 128, 58))
			b.disabled = _busy or not AccountService.can_progress()
			b.pressed.connect(_claim.bind("login", ""))
			UiKit.set_claimable(b, not b.disabled)
			cell = b
		else:
			cell = InfoKit.pill(_body, rect, InfoKit.CARD_BG, InfoKit.CARD_BORDER, 20)
		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.size = rect.size
		cell.add_child(box)
		InfoKit.big(box, str(k + 1), Rect2(10, 4, 46, 44), 36, Color.WHITE if able else UiKit.COLOR_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		var list := InfoKit.reward_chips(rewards[k])
		InfoKit.pic(box, list[-1][0], Rect2(20, 42, 96, 96))
		if list.size() > 1:
			InfoKit.pic(box, list[0][0], Rect2(74, 8, 56, 56))
		if not able and not done:
			InfoKit.big(box, String(list[-1][1]), Rect2(4, 152, 128, 52), 36)
		if done:
			box.modulate = Color(1, 1, 1, 0.4)
			UiKit.icon(cell, "ui_check", Rect2(28, 116, 80, 80))
	# 每日任務和全勤獎：一列一個，圖示、名字、進度條、獎勵、按鈕
	var rows: Array = []
	for d in m["daily"]:
		rows.append([String(ICONS.get(d["id"], "home_missions")), I18n.t("mission.%s" % d["id"], {"n": int(d["goal"])}), int(d["progress"]), int(d["goal"]), d["reward"], bool(d["claimed"]), bool(d["claimable"]), "daily", String(d["id"])])
	var bonus: Dictionary = m["bonus"]
	rows.append(["hall_trophy", I18n.t("missions.bonus_short"), int(bonus["done"]), int(bonus["need"]), bonus["reward"], bool(bonus["claimed"]), bool(bonus["claimable"]), "bonus", ""])
	var step := minf(140.0, 1030.0 / rows.size())
	for i in rows.size():
		_row(604.0 + i * step, step - 8.0, rows[i])


func _draw_achievements(m: Dictionary) -> void:
	var list: Array = m["achievements"]
	var step := minf(140.0, 1250.0 / maxi(1, list.size()))
	for i in list.size():
		var a: Dictionary = list[i]
		var maxed := bool(a["maxed"])
		var row := _row(372.0 + i * step, step - 8.0, [String(ICONS.get(a["id"], "hall_trophy")), I18n.t("achievement.%s" % a["id"], {"n": Art.format_number(int(a["goal"]))}),
			int(a["progress"]), int(a["goal"]), {} if maxed else a["reward"], maxed, bool(a["claimable"]), "achievement", String(a["id"])])
		# 階段用星星：完成幾階亮幾顆
		var stars := "★".repeat(int(a["tier"])) + "☆".repeat(int(a["tiers"]) - int(a["tier"]))
		if maxed:
			InfoKit.big(row, stars, Rect2(446, (step - 64.0) * 0.5, 320, 56), 38, UiKit.COLOR_YELLOW)
		else:
			InfoKit.big(row, stars, Rect2(446, 6, 320, 40), 30, UiKit.COLOR_YELLOW)


## 一列任務：圖示、短名字、進度條、獎勵圖示、按鈕（可領「領取」、領過「已領」、還沒完成「前往」）。
func _row(y: float, h: float, d: Array) -> Control:
	var kind := String(d[7])
	var id := String(d[8])
	var row := UiKit.panel(_body, Rect2(40, y, 1000, h))
	var s := h - 24.0
	InfoKit.pic(row, String(d[0]), Rect2(14, 12, s, s))
	var mid := h * 0.5
	InfoKit.big(row, String(d[1]), Rect2(s + 28, mid - 60, 300, 58), 40, UiKit.COLOR_GEM if kind == "bonus" else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	InfoKit.bar(row, Rect2(s + 28, mid + 8, 280, 38), float(d[2]) / maxf(1.0, float(d[3])), UiKit.COLOR_CONFIRM, "%s/%s" % [Art.format_number(int(d[2])), Art.format_number(int(d[3]))], 32)
	if not (d[4] as Dictionary).is_empty():
		var top := kind == "achievement"
		InfoKit.chips(row, InfoKit.reward_chips(d[4]), Rect2(446, mid - (14.0 if top else 34.0), 320, 60.0 if top else 68.0), 38, "center", 16.0)
	var claimed := bool(d[5])
	var able := bool(d[6])
	var text := I18n.t("missions.claim") if able else (I18n.t("missions.done") if claimed else I18n.t("missions.go"))
	var b := UiKit.button(row, text, Rect2(780, 14, 204, h - 28), 42, "yellow" if able else ("secondary" if claimed else "primary"))
	b.disabled = claimed or _busy or (able and not AccountService.can_progress())
	UiKit.set_claimable(b, able and not b.disabled)
	if able:
		b.pressed.connect(_claim.bind(kind, id))
	else:
		var g: Array = GOTO.get(id, ["battle", ""])
		b.pressed.connect(func() -> void: go_to.emit(String(g[0]), String(g[1])))
	return row


func _claim(kind: String, id: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.claim_mission(kind, id)
	_busy = false
	if not is_inside_tree():
		return
	if err == "":
		Sfx.play("claim")
		_show_message("")
		RewardPopup.open(self, AccountService.last_claim)
	else:
		_show_message(I18n.t("error." + err))
	_redraw()
