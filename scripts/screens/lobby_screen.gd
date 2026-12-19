extends Control
## 遊戲大廳：選關、選主武器、用金幣升級砲台、出擊。所有文字走 I18n。

var _stage := 1
var _busy := false

var _gold_label: Label
var _name_label: Label
var _mode_label: Label
var _stage_label: Label
var _stage_state: Label
var _stage_info: Label
var _stage_hint: Label
var _prev_button: Button
var _next_button: Button
var _weapon_buttons: Dictionary = {}
var _turret_label: Label
var _upgrade_button: Button
var _start_button: Button


func _ready() -> void:
	size = GameConfig.SCREEN_SIZE
	var bg := MenuBackground.new()
	bg.art_id = "lobby_bg"
	add_child(bg)
	_stage = PlayerData.max_playable_stage()

	# 上方資訊列
	UiKit.panel(self, Rect2(20, 20, 1040, 140), "ui_topbar")
	_name_label = UiKit.label(self, "", Rect2(60, 34, 440, 64), 44)
	_mode_label = UiKit.label(self, "", Rect2(60, 94, 600, 44), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.6))
	_gold_label = UiKit.label(self, "", Rect2(500, 40, 300, 90), 44, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GOLD)
	var lang := UiKit.button(self, I18n.locale_info()["native"], Rect2(820, 44, 220, 82), 30, "secondary")
	lang.pressed.connect(func() -> void: add_child(LanguagePicker.new()))

	# 選關
	UiKit.panel(self, Rect2(40, 190, 1000, 470))
	_prev_button = UiKit.button(self, "<", Rect2(70, 250, 150, 150), 80, "secondary")
	_next_button = UiKit.button(self, ">", Rect2(860, 250, 150, 150), 80, "secondary")
	if UiKit.is_rtl():
		# 右到左時「上一關」在右邊，箭頭方向也跟著反過來。
		UiKit.set_text(_prev_button, ">")
		UiKit.set_text(_next_button, "<")
	_prev_button.pressed.connect(func() -> void: _change_stage(-1))
	_next_button.pressed.connect(func() -> void: _change_stage(1))
	_stage_label = UiKit.label(self, "", Rect2(230, 240, 620, 130), 90, HORIZONTAL_ALIGNMENT_CENTER)
	_stage_state = UiKit.label(self, "", Rect2(230, 368, 620, 50), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75))
	_stage_info = UiKit.label(self, "", Rect2(70, 440, 940, 60), 32, HORIZONTAL_ALIGNMENT_CENTER)
	_stage_hint = UiKit.label(self, "", Rect2(70, 520, 940, 100), 32, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)

	# 主武器
	UiKit.panel(self, Rect2(40, 690, 1000, 640))
	UiKit.label(self, I18n.t("lobby.weapons"), Rect2(80, 705, 300, 60), 40)
	UiKit.label(self, I18n.t("lobby.weapons_hint"), Rect2(380, 705, 640, 60), 26, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.6), true)
	var i := 0
	for id in WeaponDB.ORDER:
		var col := i % 2
		var row := i / 2
		var b := UiKit.button(self, "", Rect2(70 + col * 480, 780 + row * 270, 460, 250), 30, "secondary")
		b.pressed.connect(_on_weapon.bind(id))
		var w := WeaponDB.info(id)
		var title := UiKit.label(b, I18n.t(WeaponDB.name_key(id)), Rect2(24, 18, 412, 64), 44)
		title.name = "Title"
		var tag := UiKit.label(b, "", Rect2(24, 82, 412, 44), 28, HORIZONTAL_ALIGNMENT_LEFT, WeaponDB.damage_type_color(String(w["damage_type"])))
		tag.name = "Tag"
		var desc := UiKit.label(b, "", Rect2(24, 128, 412, 110), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8), true)
		desc.name = "Desc"
		desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_weapon_buttons[id] = b
		i += 1

	# 砲台升級
	UiKit.panel(self, Rect2(40, 1360, 1000, 230))
	_turret_label = UiKit.label(self, "", Rect2(80, 1380, 540, 190), 36, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	_upgrade_button = UiKit.button(self, "", Rect2(640, 1395, 370, 160), 38, "primary")
	_upgrade_button.pressed.connect(_on_upgrade)

	_start_button = UiKit.button(self, I18n.t("lobby.start"), Rect2(140, 1630, 800, 170), 76, "primary")
	_start_button.pressed.connect(_on_start)

	var logout := UiKit.button(self, I18n.t("lobby.logout"), Rect2(40, 1830, 240, 70), 30, "secondary")
	logout.pressed.connect(_on_logout)

	PlayerData.changed.connect(_refresh)
	AccountService.status_changed.connect(_refresh)
	_refresh()


func _change_stage(delta: int) -> void:
	_stage = clampi(_stage + delta, 1, PlayerData.max_playable_stage())
	_refresh()


func _refresh() -> void:
	_name_label.text = PlayerData.nickname()
	_mode_label.text = AccountService.status_text()
	_gold_label.text = I18n.t("lobby.gold", {"gold": Art.format_number(PlayerData.gold())})
	_stage = clampi(_stage, 1, PlayerData.max_playable_stage())

	# 關卡資訊
	var p := Balance.stage_params(_stage)
	_stage_label.text = I18n.t("stage.title", {"n": _stage})
	var state: String = I18n.t("lobby.stage_cleared") if _stage <= PlayerData.highest_cleared() else I18n.t("lobby.stage_new")
	if bool(p["checkpoint"]):
		state = I18n.t("stage.checkpoint") + "  " + state
	_stage_state.text = state
	var counts := {"armored": 0, "shielded": 0}
	for k in p["kinds"]:
		if counts.has(k):
			counts[k] += 1
	var parts: Array[String] = [
		I18n.tn("lobby.stage_cells", int(p["cells"])),
		I18n.tn("lobby.stage_chests", (p["chests"] as Array).size()),
	]
	if counts["armored"] > 0:
		parts.append(I18n.t("lobby.stage_armored", {"n": counts["armored"]}))
	if counts["shielded"] > 0:
		parts.append(I18n.t("lobby.stage_shielded", {"n": counts["shielded"]}))
	_stage_info.text = I18n.t("common.list_separator").join(parts)
	var suggested: int = Balance.expected_turret_level(_stage)
	var mine: int = PlayerData.turret_level()
	_stage_hint.text = I18n.t("lobby.suggested", {"need": suggested, "mine": mine})
	_stage_hint.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if mine >= suggested else Color(1.0, 0.6, 0.5))
	_prev_button.disabled = _stage <= 1
	_next_button.disabled = _stage >= PlayerData.max_playable_stage()

	# 武器
	for id in _weapon_buttons:
		var b: Button = _weapon_buttons[id]
		var w := WeaponDB.info(id)
		var unlocked: bool = Balance.weapon_unlocked(id, PlayerData.highest_cleared())
		var selected: bool = PlayerData.selected_weapon() == id
		var tag: Label = b.get_node("Tag")
		var desc: Label = b.get_node("Desc")
		if unlocked:
			tag.text = I18n.t("lobby.weapon_tag", {
				"type": I18n.t("damage." + String(w["damage_type"])),
				"pattern": I18n.t("pattern." + String(w["pattern"])),
			})
			if selected:
				tag.text += "  " + I18n.t("lobby.weapon_in_use")
			desc.text = I18n.t(WeaponDB.desc_key(id))
		else:
			tag.text = I18n.t("lobby.weapon_locked")
			desc.text = I18n.t("lobby.weapon_unlock_at", {"n": Balance.weapon_unlock_stage(id)})
		b.disabled = not unlocked
		UiKit.set_button_style(b, "selected" if selected else "secondary")

	# 砲台
	var level: int = PlayerData.turret_level()
	var mult: float = Balance.turret_multiplier(level)
	if level >= Balance.turret_level_max():
		_turret_label.text = I18n.t("lobby.turret_level", {"level": level}) + "\n" + I18n.t("lobby.turret_power_max", {"mult": _fmt_mult(mult)})
		UiKit.set_text(_upgrade_button, I18n.t("lobby.upgrade_max"))
		_upgrade_button.disabled = true
	else:
		var cost: int = Balance.upgrade_cost(level)
		_turret_label.text = I18n.t("lobby.turret_level", {"level": level}) + "\n" + I18n.t("lobby.turret_power", {
			"from": _fmt_mult(mult), "to": _fmt_mult(Balance.turret_multiplier(level + 1))})
		UiKit.set_text(_upgrade_button, I18n.t("lobby.upgrade") + "\n" + I18n.t("lobby.upgrade_cost", {"cost": Art.format_number(cost)}))
		_upgrade_button.disabled = _busy or PlayerData.gold() < cost
	_start_button.disabled = _busy


static func _fmt_mult(m: float) -> String:
	if m >= 1000.0:
		return Art.format_number(roundi(m))
	var i18n := UiKit.i18n()
	return i18n.format_decimal(m, 2) if i18n else "%.2f" % m


func _on_weapon(id: String) -> void:
	if _busy:
		return
	_busy = true
	await AccountService.select_weapon(id)
	_busy = false
	_refresh()


func _on_upgrade() -> void:
	if _busy:
		return
	_busy = true
	_refresh()
	await AccountService.upgrade_turret()
	_busy = false
	_refresh()


func _on_start() -> void:
	GameFlow.start_battle(_stage)


func _on_logout() -> void:
	AccountService.logout()
	GameFlow.goto_login()
