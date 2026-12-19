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
var _mech_label: Label
var _slots: Array[SkillIcon] = []
var _banner_tween: Tween
var _tip: Panel
var _tip_label: Label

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


func set_stage(number: int, difficulty: String, checkpoint: bool, weapon_id: String, turret_level: int, weapon_level: int) -> void:
	var title := I18n.t("stage.title", {"n": number})
	if difficulty != "normal":
		title += "  " + I18n.t("difficulty." + difficulty)
	if checkpoint:
		title += "  " + I18n.t("stage.checkpoint")
	_stage_label.text = title
	_stage_label.add_theme_color_override("font_color", UiKit.difficulty_color(difficulty))
	_weapon_label.text = I18n.t("battle.weapon_line2", {
		"weapon": I18n.t(WeaponDB.name_key(weapon_id)), "wlevel": weapon_level, "level": turret_level})
	_weapon_label.add_theme_color_override("font_color", WeaponDB.rarity_color(weapon_id).lerp(Color.WHITE, 0.35))


## 每日挑戰：標題換成「每日挑戰」。
func set_challenge(stage_number: int) -> void:
	_stage_label.text = I18n.t("challenge.title_stage", {"n": stage_number})
	_stage_label.add_theme_color_override("font_color", UiKit.COLOR_GEM)


## 團隊討伐：標題、剩下秒數與這場傷害。
func set_raid(level: int, phase: int) -> void:
	_stage_label.text = I18n.t("raid.title_level", {"n": level}) + ("  " + I18n.t("raid.phase2") if phase >= 2 else "")
	_stage_label.add_theme_color_override("font_color", UiKit.COLOR_GOLD)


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


func show_banner(text: String, color := Color.WHITE) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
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
