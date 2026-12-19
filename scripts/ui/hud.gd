class_name Hud
extends CanvasLayer
## 戰鬥畫面上的資訊：關卡、武器、剩餘怪物數、防線危險度、持有技能、暫停，
## 以及戰鬥結算（過關／失敗、獲得金幣）。所有文字走 I18n。

signal lobby_requested
signal next_requested
signal retry_requested
signal pause_requested
signal resume_requested

var _stage_label: Label
var _weapon_label: Label
var _remain_label: Label
var _danger_bar: ProgressBar
var _danger_fill: StyleBoxFlat
var _banner: Label
var _slots: Array[SkillIcon] = []
var _banner_tween: Tween

var _overlay: ColorRect
var _overlay_panel: Panel
var _overlay_title: Label
var _overlay_lines: Label
var _btn_primary: Button
var _btn_secondary: Button
var _primary_action := ""
var _secondary_action := ""


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := UiKit.full_rect_control(self)

	# 上方資訊列的底色：怪物鏈從畫面上方進場，進場那一段藏在資訊列後面，數字才不會疊在字上
	var top_band := ColorRect.new()
	top_band.color = Color(0.02, 0.03, 0.08, 0.96)
	top_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_band.position = Vector2.ZERO
	top_band.size = Vector2(GameConfig.SCREEN_SIZE.x, GameConfig.PATH_TOP_Y - 46.0)
	root.add_child(top_band)
	var band_line := ColorRect.new()
	band_line.color = Color(0.4, 0.85, 1.0, 0.25)
	band_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band_line.position = Vector2(0, top_band.size.y)
	band_line.size = Vector2(GameConfig.SCREEN_SIZE.x, 2)
	root.add_child(band_line)

	_stage_label = UiKit.label(root, "", Rect2(36, 24, 560, 70), 50)
	_weapon_label = UiKit.label(root, "", Rect2(36, 86, 860, 40), 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75))
	_remain_label = UiKit.label(root, "", Rect2(600, 24, 300, 70), 40, HORIZONTAL_ALIGNMENT_RIGHT)

	var pause := UiKit.button(root, "II", Rect2(920, 28, 124, 100), 48, "secondary")
	pause.pressed.connect(func() -> void: pause_requested.emit())

	UiKit.label(root, I18n.t("battle.danger"), Rect2(36, 134, 250, 40), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7))
	_danger_bar = ProgressBar.new()
	_danger_bar.max_value = 1.0
	_danger_bar.step = 0.001
	_danger_bar.show_percentage = false
	_danger_bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN if UiKit.is_rtl() else ProgressBar.FILL_BEGIN_TO_END
	_danger_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(12)
	_danger_fill = StyleBoxFlat.new()
	_danger_fill.bg_color = Color(0.4, 0.85, 1.0)
	_danger_fill.set_corner_radius_all(12)
	_danger_bar.add_theme_stylebox_override("background", bg)
	_danger_bar.add_theme_stylebox_override("fill", _danger_fill)
	root.add_child(_danger_bar)
	UiKit.place(_danger_bar, root, Rect2(300, 142, 744, 26))

	# 下方的技能格（最多 6 種）
	var slot_size := 120.0
	var gap := 40.0
	var total := GameConfig.MAX_SKILLS * slot_size + (GameConfig.MAX_SKILLS - 1) * gap
	var x0 := (GameConfig.SCREEN_SIZE.x - total) * 0.5
	for i in GameConfig.MAX_SKILLS:
		var icon := SkillIcon.new()
		root.add_child(icon)
		UiKit.place(icon, root, Rect2(x0 + i * (slot_size + gap), 1790, slot_size, slot_size))
		_slots.append(icon)

	_banner = UiKit.label(root, "", Rect2(0, 820, 1080, 160), 96, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.visible = false

	# 結算／暫停共用的遮罩與面板
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.7)
	_overlay.position = Vector2.ZERO
	_overlay.size = GameConfig.SCREEN_SIZE
	_overlay.visible = false
	root.add_child(_overlay)
	_overlay_panel = UiKit.panel(_overlay, Rect2(90, 560, 900, 800))
	_overlay_title = UiKit.label(_overlay_panel, "", Rect2(30, 50, 840, 130), 80, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay_lines = UiKit.label(_overlay_panel, "", Rect2(40, 200, 820, 260), 40, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	_btn_primary = UiKit.button(_overlay_panel, "", Rect2(150, 480, 600, 130), 52, "primary")
	_btn_secondary = UiKit.button(_overlay_panel, "", Rect2(150, 640, 600, 110), 44, "secondary")
	_btn_primary.pressed.connect(func() -> void: _emit_action(_primary_action))
	_btn_secondary.pressed.connect(func() -> void: _emit_action(_secondary_action))


func set_stage(number: int, checkpoint: bool, weapon_id: String, turret_level: int) -> void:
	var title := I18n.t("stage.title", {"n": number})
	if checkpoint:
		title += "  " + I18n.t("stage.checkpoint")
	_stage_label.text = title
	var w := WeaponDB.info(weapon_id)
	var tag := I18n.t("lobby.weapon_tag", {
		"type": I18n.t("damage." + String(w["damage_type"])),
		"pattern": I18n.t("pattern." + String(w["pattern"])),
	})
	_weapon_label.text = I18n.t("battle.weapon_line", {
		"weapon": I18n.t(WeaponDB.name_key(weapon_id)), "tag": tag, "level": turret_level})


func update_status(remaining: int, total: int, danger: float) -> void:
	_remain_label.text = I18n.t("battle.remaining", {"left": remaining, "total": total})
	_danger_bar.value = danger
	_danger_fill.bg_color = Color(0.4, 0.85, 1.0).lerp(Color(1.0, 0.25, 0.25), clampf((danger - 0.5) * 2.0, 0.0, 1.0))


func set_skills(levels: Dictionary) -> void:
	var ids: Array = []
	for id in levels:
		if int(levels[id]) > 0:
			ids.append(id)
	for i in _slots.size():
		if i < ids.size():
			_slots[i].set_skill(ids[i], int(levels[ids[i]]))
		else:
			_slots[i].set_skill("", 0)


func show_banner(text: String) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(1.0)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func() -> void: _banner.visible = false)


func show_pause() -> void:
	_show_overlay(I18n.t("battle.paused"), "", I18n.t("battle.resume"), "resume", I18n.t("battle.give_up"), "lobby")


func show_waiting(cleared: bool) -> void:
	_show_overlay(I18n.t("battle.cleared") if cleared else I18n.t("battle.defeat"), I18n.t("battle.result_wait"), "", "", "", "")


## result 來自 AccountService.report_battle()。
func show_result(cleared: bool, stage: int, result: Dictionary, has_next: bool) -> void:
	var lines := ""
	if result.get("rejected", false):
		lines = I18n.t("battle.rejected")
	else:
		lines = I18n.t("battle.gold_gained", {"gold": int(result.get("reward", 0))})
		if bool(result.get("first_clear", false)):
			lines += "\n" + I18n.t("battle.first_clear")
		elif cleared:
			lines += "\n" + I18n.t("battle.replay_note")
		else:
			lines += "\n" + I18n.t("battle.defeat_tip")
	if cleared:
		if has_next:
			_show_overlay(I18n.t("battle.stage_clear", {"n": stage}), lines, I18n.t("battle.next"), "next", I18n.t("battle.lobby"), "lobby")
		else:
			_show_overlay(I18n.t("battle.all_clear"), lines, I18n.t("battle.lobby"), "lobby", "", "")
	else:
		_show_overlay(I18n.t("battle.defeat"), lines, I18n.t("battle.retry"), "retry", I18n.t("battle.lobby"), "lobby")


func hide_overlay() -> void:
	_overlay.visible = false


func is_overlay_visible() -> bool:
	return _overlay.visible


## 結算畫面目前的主要按鈕動作（自動測試用）。
func primary_action() -> String:
	return _primary_action


func press_primary() -> void:
	_emit_action(_primary_action)


func _show_overlay(title: String, lines: String, primary_text: String, primary_action: String,
		secondary_text: String, secondary_action: String) -> void:
	_overlay_title.text = title
	_overlay_lines.text = lines
	_primary_action = primary_action
	_secondary_action = secondary_action
	UiKit.set_text(_btn_primary, primary_text)
	_btn_primary.visible = primary_text != ""
	UiKit.set_text(_btn_secondary, secondary_text)
	_btn_secondary.visible = secondary_text != ""
	_overlay.visible = true


func _emit_action(action: String) -> void:
	match action:
		"resume":
			_overlay.visible = false
			resume_requested.emit()
		"lobby":
			lobby_requested.emit()
		"next":
			next_requested.emit()
		"retry":
			retry_requested.emit()
