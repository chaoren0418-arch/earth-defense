class_name MissionsSheet
extends ColorRect
## 大廳的「任務」頁：每日分頁（七日登入、每日任務、全勤獎）和成就分頁。
## 內容來自 AccountService.missions（連線時伺服器算，開發模式本機算），領獎後重畫。

signal closed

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
		var b := UiKit.button(self, I18n.t("missions.tab_" + t), Rect2(60 + i * 486, 270, 474, 86), 34, "secondary")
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


func reload() -> void:
	var err: String = await AccountService.refresh_missions()
	if not is_inside_tree():
		return
	_show_message("" if err == "" else I18n.t("error." + err))
	_redraw()


func _show_message(text: String, c := Color(1.0, 0.7, 0.5)) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", c)


## 獎勵寫成一行：「金幣 120・寶石 5・稀有寶箱 ×1」。
static func reward_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	if int(r.get("gold", 0)) > 0:
		parts.append(I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r["gold"]))}))
	if int(r.get("gems", 0)) > 0:
		parts.append(I18n.t("lobby.reward_gems", {"n": int(r["gems"])}))
	var items: Dictionary = r.get("items", {})
	for k in items:
		parts.append(I18n.t("missions.reward_item", {"item": I18n.t("item.%s.name" % k), "n": int(items[k])}))
	return I18n.t("common.list_separator").join(parts)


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
	var can := AccountService.can_progress()
	# 七日登入：一排七格，今天要領的那格亮起來
	var login: Dictionary = m["login"]
	var box := UiKit.panel(_body, Rect2(40, 372, 1000, 250))
	UiKit.label(box, I18n.t("missions.login_title"), Rect2(24, 8, 600, 50), 32, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
	var rewards: Array = login["rewards"]
	var today_index := int(login["index"])
	var claimed := bool(login["claimed_today"])
	for k in rewards.size():
		var cell_style := "ui_panel"
		var cell := UiKit.panel(box, Rect2(18 + k * 138, 62, 130, 118), cell_style)
		var done := k < today_index or (k == today_index and claimed)
		var is_today := k == today_index
		cell.modulate = Color(1, 1, 1, 0.45) if done else (Color(1.3, 1.2, 0.8) if is_today else Color.WHITE)
		UiKit.label(cell, I18n.t("missions.login_day", {"n": k + 1}), Rect2(4, 2, 122, 34), 22, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.label(cell, _short_reward(rewards[k]), Rect2(4, 36, 122, 78), 20, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85), true)
	var lb := UiKit.button(box, I18n.t("missions.claimed") if claimed else I18n.t("missions.claim"), Rect2(660, 186, 320, 56), 26, "secondary" if claimed else "primary")
	lb.disabled = claimed or not can or _busy
	lb.pressed.connect(_claim.bind("login", ""))
	UiKit.label(box, I18n.t("missions.login_note"), Rect2(24, 188, 620, 54), 20, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.6), true)
	# 每日任務
	var y := 636.0
	for d in m["daily"]:
		var row := UiKit.panel(_body, Rect2(40, y, 1000, 112))
		UiKit.label(row, I18n.t("mission.%s" % d["id"], {"n": int(d["goal"])}), Rect2(20, 6, 640, 48), 30)
		var prog := "%d/%d" % [int(d["progress"]), int(d["goal"])]
		UiKit.label(row, prog + "　" + reward_text(d["reward"]), Rect2(20, 56, 640, 48), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD, true)
		_claim_button(row, bool(d["claimed"]), bool(d["claimable"]), "daily", String(d["id"]))
		y += 120.0
	var bonus: Dictionary = m["bonus"]
	var brow := UiKit.panel(_body, Rect2(40, y + 6, 1000, 112))
	UiKit.label(brow, I18n.t("missions.bonus", {"done": int(bonus["done"]), "need": int(bonus["need"])}), Rect2(20, 6, 640, 48), 30, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
	UiKit.label(brow, reward_text(bonus["reward"]), Rect2(20, 56, 640, 48), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD, true)
	_claim_button(brow, bool(bonus["claimed"]), bool(bonus["claimable"]), "bonus", "")
	if y + 130 < 1610:
		UiKit.label(_body, I18n.t("missions.reset_note"), Rect2(40, y + 126, 1000, 44), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.55), true)


func _draw_achievements(m: Dictionary) -> void:
	var y := 372.0
	for a in m["achievements"]:
		var row := UiKit.panel(_body, Rect2(40, y, 1000, 128))
		var tier_text := I18n.t("missions.tier", {"n": mini(int(a["tier"]) + 1, int(a["tiers"])), "max": int(a["tiers"])})
		UiKit.label(row, I18n.t("achievement.%s" % a["id"], {"n": Art.format_number(int(a["goal"]))}), Rect2(20, 6, 520, 52), 30)
		UiKit.label(row, tier_text, Rect2(540, 6, 120, 52), 24, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.6))
		var line := I18n.t("missions.all_done") if bool(a["maxed"]) else "%s/%s　%s" % [Art.format_number(int(a["progress"])), Art.format_number(int(a["goal"])), reward_text(a["reward"])]
		UiKit.label(row, line, Rect2(20, 62, 640, 56), 22, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD, true)
		_claim_button(row, bool(a["maxed"]), bool(a["claimable"]), "achievement", String(a["id"]))
		y += 136.0


func _claim_button(row: Control, claimed: bool, claimable: bool, kind: String, id: String) -> void:
	var text := I18n.t("missions.claimed") if claimed else (I18n.t("missions.claim") if claimable else I18n.t("missions.not_done"))
	var b := UiKit.button(row, text, Rect2(690, 16, 290, 80 if kind != "achievement" else 96), 28, "primary" if claimable else "secondary")
	b.disabled = not claimable or _busy or not AccountService.can_progress()
	b.pressed.connect(_claim.bind(kind, id))


func _short_reward(r: Dictionary) -> String:
	var items: Dictionary = r.get("items", {})
	var lines: Array[String] = []
	if int(r.get("gems", 0)) > 0:
		lines.append(I18n.t("missions.short_gems", {"n": int(r["gems"])}))
	if int(r.get("gold", 0)) > 0:
		lines.append(I18n.t("missions.short_gold", {"n": Art.format_number(int(r["gold"]))}))
	for k in items:
		lines.append(I18n.t("item.%s.short" % k))
	return "\n".join(lines)


func _claim(kind: String, id: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.claim_mission(kind, id)
	_busy = false
	if not is_inside_tree():
		return
	if err == "":
		Sfx.play("ui_click")
		_show_message(I18n.t("missions.got", {"list": reward_text(AccountService.last_claim)}), UiKit.COLOR_GOLD)
		RewardPopup.open(self, AccountService.last_claim)
	else:
		_show_message(I18n.t("error." + err))
	_redraw()
