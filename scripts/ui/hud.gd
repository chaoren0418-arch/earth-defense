class_name Hud
extends CanvasLayer
## 戰鬥畫面上的資訊：關卡、武器、剩餘怪物數、防線危險度、持有技能、暫停，
## 以及戰鬥結算（過關／失敗、獲得金幣）。所有文字走 I18n。

signal lobby_requested
signal next_requested
signal retry_requested
signal pause_requested
signal resume_requested
## 0.12：加速按鈕（1 → 2 → 3 倍），參數是新的倍數。
signal speed_changed(speed: int)

var _stage_label: Label
var _weapon_label: Label
var _remain_label: Label
var _danger_bar: ProgressBar
var _danger_fill: StyleBoxFlat
var _banner: Label
var _mech_label: Label
var _cards_view: LoadoutCards
var _banner_tween: Tween
var _tip: Panel
var _tip_label: Label
var _diff_label: Label
var _speed_btn: Button
var _speed_icon: SpeedIcon

var _overlay: ColorRect
var _overlay_panel: Panel
var _sound_row: Control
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

	# 0.12（REN 參考素材）：上方只留關卡名、難度、消滅進度；左上暫停、下面加速。
	# 上緣淡淡的漸層，讓字在怪物上面也讀得到（不再是一整條不透明的資訊列）
	var top_band := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.03, 0.08, 0.85))
	grad.set_color(1, Color(0.02, 0.03, 0.08, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 64
	top_band.texture = gt
	top_band.stretch_mode = TextureRect.STRETCH_SCALE
	top_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_band.position = Vector2.ZERO
	top_band.size = Vector2(GameConfig.SCREEN_SIZE.x, 250)
	root.add_child(top_band)

	_stage_label = UiKit.label(root, "", Rect2(160, 16, 760, 64), 46, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.style_title(_stage_label, 46)
	_diff_label = UiKit.label(root, "", Rect2(400, 82, 280, 44), 26, HORIZONTAL_ALIGNMENT_CENTER)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.05, 0.06, 0.12, 0.85)
	pill.border_color = Color(1, 1, 1, 0.35)
	pill.set_border_width_all(2)
	pill.set_corner_radius_all(22)
	_diff_label.add_theme_stylebox_override("normal", pill)
	# 消滅進度（怪物已打倒的百分比）
	_remain_label = UiKit.label(root, "", Rect2(260, 130, 560, 48), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.82, 0.3))
	_remain_label.add_theme_color_override("font_outline_color", Color(0.15, 0.04, 0.02))
	_remain_label.add_theme_constant_override("outline_size", 10)
	# 團隊討伐才用：這場傷害
	_weapon_label = UiKit.label(root, "", Rect2(260, 176, 560, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	_weapon_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_weapon_label.add_theme_constant_override("outline_size", 8)

	var pause := UiKit.button(root, "II", Rect2(24, 24, 116, 100), 48, "secondary")
	pause.pressed.connect(func() -> void: pause_requested.emit())

	# 加速按鈕：圓形小妖怪頭（Muse 的 battle_speed 圖交了就換上），下面寫目前倍數
	_speed_btn = Button.new()
	_speed_btn.flat = true
	_speed_btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		_speed_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	root.add_child(_speed_btn)
	UiKit.place(_speed_btn, root, Rect2(22, 138, 120, 128))
	_speed_icon = SpeedIcon.new()
	_speed_icon.position = Vector2(14, 0)
	_speed_icon.size = Vector2(92, 92)
	_speed_btn.add_child(_speed_icon)
	var sl := UiKit.label(_speed_btn, "", Rect2(-10, 86, 140, 40), 26, HORIZONTAL_ALIGNMENT_CENTER)
	sl.name = "Text"
	UiKit.style_title(sl, 26)
	_speed_btn.pressed.connect(func() -> void:
		var nxt := Settings.battle_speed % 3 + 1
		Settings.set_value("battle_speed", nxt)
		set_speed(nxt)
		speed_changed.emit(nxt))
	set_speed(Settings.battle_speed)

	# 下方：這場每把武器拿到的卡（0.12：卡綁定武器）
	_cards_view = LoadoutCards.new()
	_cards_view.badge_size = 104.0
	_cards_view.icon_size = 46.0
	root.add_child(_cards_view)
	UiKit.place(_cards_view, root, Rect2(0, 1784, 1080, 132))

	# 這關的特殊機制（例：狂暴、再生）
	_mech_label = UiKit.label(root, "", Rect2(36, 1640, 1008, 40), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.65, 0.55))

	_banner = UiKit.label(root, "", Rect2(0, 820, 1080, 160), 96, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.visible = false

	# 結算／暫停共用的遮罩與面板
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.7)
	_overlay.position = Vector2.ZERO
	_overlay.size = GameConfig.SCREEN_SIZE
	_overlay.visible = false
	root.add_child(_overlay)
	_overlay_panel = UiKit.panel(_overlay, Rect2(90, 460, 900, 1000))
	_overlay_title = UiKit.label(_overlay_panel, "", Rect2(30, 50, 840, 130), 80, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay_lines = UiKit.label(_overlay_panel, "", Rect2(40, 190, 820, 460), 40, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	_btn_primary = UiKit.button(_overlay_panel, "", Rect2(150, 680, 600, 130), 52, "primary")
	_btn_secondary = UiKit.button(_overlay_panel, "", Rect2(150, 840, 600, 110), 44, "secondary")
	_btn_primary.pressed.connect(func() -> void: _emit_action(_primary_action))
	_btn_secondary.pressed.connect(func() -> void: _emit_action(_secondary_action))
	# 暫停時可以直接開關音效和音樂（不用回大廳）
	_sound_row = Control.new()
	_sound_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_panel.add_child(_sound_row)
	_sound_row.visible = false


func set_stage(number: int, difficulty: String, checkpoint: bool, _weapon_id: String = "", _turret_level: int = 0, _weapon_level: int = 0) -> void:
	var title := I18n.t("stage.title", {"n": number})
	if checkpoint:
		title += "  " + I18n.t("stage.checkpoint")
	_stage_label.text = title
	_diff_label.text = I18n.t("difficulty." + difficulty)
	_diff_label.add_theme_color_override("font_color", UiKit.difficulty_color(difficulty))
	_weapon_label.text = ""


## 加速按鈕顯示目前倍數（1 倍寫「原速」）。
func set_speed(speed: int) -> void:
	UiKit.set_text(_speed_btn, I18n.t("battle.speed_normal") if speed <= 1 else I18n.t("battle.speed_x", {"n": speed}))
	_speed_icon.speed = speed
	_speed_icon.queue_redraw()


func speed_button() -> Button:
	return _speed_btn


## 每日挑戰：標題換成「每日挑戰」。
## 0.12.6：副本的標題寫副本名稱（原本寫成「第 N 關」）。
## 0.13：指揮官技能按鈕（右下）。
func set_commander_skill(skill: CommanderSkill) -> void:
	var b := SkillButton.new()
	b.skill = skill
	b.position = Vector2(890, 1652)
	b.size = Vector2(168, 168)
	b.pressed_skill.connect(func() -> void: skill.try_cast())
	(get_child(0) as Control).add_child(b)


func set_mode_title(text: String) -> void:
	_stage_label.text = text
	_diff_label.visible = false


func set_challenge(stage_number: int) -> void:
	_stage_label.text = I18n.t("challenge.title_stage", {"n": stage_number})
	_diff_label.text = I18n.t("challenge.title")


## 團隊討伐：標題、剩下秒數與這場傷害。
func set_raid(level: int, phase: int, boss := "") -> void:
	var title := I18n.t("raid.boss_level", {"boss": I18n.t("raid.boss.%s.name" % boss), "n": level}) if boss != "" else I18n.t("raid.title_level", {"n": level})
	_stage_label.text = title + ("  " + I18n.t("raid.phase2") if phase >= 2 else "")


func update_raid(seconds_left: float, damage: int) -> void:
	_remain_label.text = I18n.t("raid.timer", {"sec": ceili(seconds_left)})
	_weapon_label.text = I18n.t("raid.damage_now", {"damage": Art.format_number(damage)})


## result 來自 AccountService.report_raid()：{accepted, raid:{hp_left, hp_max, state}, killed, attempts_left, error}
func show_raid_result(damage: int, result: Dictionary) -> void:
	var lines: Array[String] = []
	if result.has("error"):
		lines.append(I18n.t("error." + String(result["error"])))
	else:
		lines.append(I18n.t("raid.damage_done", {"damage": Art.format_number(int(result.get("accepted", damage)))}))
		if int(result.get("accepted", damage)) < damage:
			lines.append(I18n.t("raid.damage_capped"))
		var r: Dictionary = result.get("raid", {})
		if bool(result.get("killed", false)):
			lines.append(I18n.t("raid.killed"))
		elif not r.is_empty():
			var pct := 100.0 * float(r.get("hp_left", 0)) / maxf(1.0, float(r.get("hp_max", 1)))
			lines.append(I18n.t("raid.hp_left", {"pct": "%.1f" % pct}))
		lines.append(I18n.t("raid.attempts_left", {"n": int(result.get("attempts_left", 0))}))
	_show_overlay(I18n.t("raid.attempt_over"), "\n".join(lines), I18n.t("battle.lobby"), "lobby", "", "")


func set_mechanics(mechs: Array) -> void:
	var names: Array[String] = []
	for m in mechs:
		names.append(I18n.t("mechanic.%s.name" % m))
	_mech_label.text = "" if names.is_empty() else I18n.t("battle.mechanics", {"list": I18n.t("common.list_separator").join(names)})


func update_status(remaining: int, total: int, _danger: float = 0.0) -> void:
	# 0.12：上方只顯示「消滅進度」（已打倒的百分比），不再顯示剩餘數量和防線危險度
	var pct := 0 if total <= 0 else clampi(floori(100.0 * float(total - remaining) / float(total)), 0, 100)
	_remain_label.text = I18n.t("battle.progress", {"pct": pct})


func set_skills(weapons: Array, levels: Dictionary) -> void:
	_cards_view.show_cards(weapons, levels)


## 新手提示：畫面中下方的一塊說明框（不擋操作）。text 空字串就收起來。
func show_tip(text: String) -> void:
	if _tip == null:
		var root := get_child(0) as Control
		_tip = UiKit.panel(root, Rect2(70, 1400, 940, 170))
		_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip.modulate = Color(1.15, 1.15, 1.25, 0.95)
		_tip_label = UiKit.label(_tip, "", Rect2(30, 12, 880, 146), 34, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
		_tip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tip.visible = text != ""
	_tip_label.text = text


func tip_text() -> String:
	return _tip_label.text if _tip and _tip.visible else ""


var _banner_material: Material


func show_banner(text: String, color := Color.WHITE) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	# 0.12.6（高對比）：標題字的白→金漸層會把有顏色的字壓暗（招式名變成暗紅褐），有指定顏色時不套漸層，描邊加粗
	if _banner_material == null and _banner.material:
		_banner_material = _banner.material
	_banner.material = _banner_material if color == Color.WHITE else null
	_banner.add_theme_constant_override("outline_size", 18 if color != Color.WHITE else 12)
	_banner.add_theme_color_override("font_outline_color", Color(0.12, 0.03, 0.02) if color != Color.WHITE else Color(0.2, 0.08, 0.03))
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(1.0)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func() -> void: _banner.visible = false)


func show_pause() -> void:
	_show_overlay(I18n.t("battle.paused"), "", I18n.t("battle.resume"), "resume", I18n.t("battle.give_up"), "lobby")
	_draw_sound_row()


func _draw_sound_row() -> void:
	for c in _sound_row.get_children():
		c.queue_free()
	_sound_row.visible = true
	var i := 0
	for item in [["sfx_volume", "battle.sfx"], ["music_volume", "battle.music"]]:
		var key := String(item[0])
		var on: bool = float(Settings.get(key)) > 0.0
		var text := I18n.t("battle.sound_toggle", {"name": I18n.t(String(item[1])), "state": I18n.t("settings.on") if on else I18n.t("settings.off")})
		var b := UiKit.button(_sound_row, text, Rect2(60 + i * 400, 300, 380, 110), 36, "primary" if on else "secondary")
		b.pressed.connect(func() -> void:
			# 關掉時記住原本的音量，再打開時恢復（沒有記錄就用預設）
			if on:
				Settings.set_meta("last_" + key, float(Settings.get(key)))
				Settings.set_value(key, 0.0)
			else:
				Settings.set_value(key, float(Settings.get_meta("last_" + key, 0.8 if key == "sfx_volume" else 0.5)))
			_draw_sound_row())
		i += 1


func show_waiting(cleared: bool) -> void:
	_show_overlay(I18n.t("battle.cleared") if cleared else I18n.t("battle.defeat"), I18n.t("battle.result_wait"), "", "", "", "")


## result 來自 AccountService.report_battle()。
func show_result(cleared: bool, stage: int, difficulty: String, result: Dictionary, has_next: bool) -> void:
	var lines: Array[String] = []
	if result.get("rejected", false):
		lines.append(I18n.t("battle.rejected"))
	elif result.get("lost", false):
		lines.append(I18n.t("battle.connection_lost"))
	elif result.get("practice", false):
		lines.append(I18n.t("battle.practice_note"))
	else:
		lines.append(I18n.t("battle.gold_gained", {"gold": Art.format_number(int(result.get("gold", 0)))}))
		var shards: Dictionary = result.get("shards", {})
		for w in shards:
			lines.append(I18n.t("battle.shards_gained", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(shards[w])}))
		if int(result.get("gems", 0)) > 0:
			lines.append(I18n.t("battle.gems_gained", {"n": int(result["gems"])}))
		for w in result.get("new_weapons", []):
			lines.append(I18n.t("battle.weapon_obtained", {"weapon": I18n.t(WeaponDB.name_key(String(w)))}))
		var is_challenge := bool(result.get("challenge", false))
		if bool(result.get("first_clear", false)):
			lines.append(I18n.t("challenge.reward_claimed" if is_challenge else "battle.first_clear"))
		elif cleared:
			lines.append(I18n.t("challenge.already_claimed" if is_challenge else "battle.replay_note"))
		else:
			lines.append(I18n.t("battle.defeat_tip"))
	var text := "\n".join(lines)
	if cleared and bool(result.get("challenge", false)):
		_show_overlay(I18n.t("challenge.clear"), text, I18n.t("battle.lobby"), "lobby", "", "")
	elif cleared:
		if has_next and PlayerData.can_play(stage + 1, difficulty) and AccountService.can_progress():
			_show_overlay(I18n.t("battle.stage_clear", {"n": stage}), text, I18n.t("battle.next"), "next", I18n.t("battle.lobby"), "lobby")
		else:
			_show_overlay(I18n.t("battle.stage_clear", {"n": stage}) if has_next else I18n.t("battle.all_clear"), text, I18n.t("battle.lobby"), "lobby", "", "")
	else:
		_show_overlay(I18n.t("battle.defeat"), text, I18n.t("battle.retry"), "retry", I18n.t("battle.lobby"), "lobby")


## 副本、挑戰大廳的結算：進度 % 與獲得的東西。這兩種沒有「失敗」，鏈頭到防線就結束、照進度給獎勵。
func show_mode_result(kind: String, key: String, result: Dictionary) -> void:
	var lines: Array[String] = []
	if result.get("rejected", false):
		lines.append(I18n.t("battle.rejected"))
	elif result.get("lost", false):
		lines.append(I18n.t("battle.connection_lost"))
	else:
		lines.append(I18n.t("mode.progress", {"n": int(result.get("percent", 0))}))
		if int(result.get("gold", 0)) > 0:
			lines.append(I18n.t("battle.gold_gained", {"gold": Art.format_number(int(result["gold"]))}))
		var shards: Dictionary = result.get("shards", {})
		for w in shards:
			lines.append(I18n.t("battle.shards_gained", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(shards[w])}))
		var items: Dictionary = result.get("items", {})
		for it in items:
			lines.append(I18n.t("mode.item_gained", {"item": I18n.t("item.%s.name" % String(it)), "n": int(items[it])}))
		for g in result.get("gear", []):
			lines.append(I18n.t("mode.gear_gained", {"rarity": I18n.t("rarity." + String(g["rarity"])), "slot": I18n.t("equip.%s" % String(g["slot"]))}))
		if kind == "hall":
			lines.append(I18n.t("hall.best", {"n": int(result.get("best", 0))}))
	var title := I18n.t("dungeon.%s.name" % key) if kind == "dungeon" else I18n.t("hall.title")
	var again := AccountService.mode != "offline" and (kind == "hall" or Meta.dungeons_left(PlayerData.profile, key, Rules.today()) > 0)
	if again:
		_show_overlay(title, "\n".join(lines), I18n.t("battle.lobby"), "lobby", I18n.t("battle.retry"), "retry")
	else:
		_show_overlay(title, "\n".join(lines), I18n.t("battle.lobby"), "lobby", "", "")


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
	_sound_row.visible = false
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
