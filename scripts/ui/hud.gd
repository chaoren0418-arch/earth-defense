class_name Hud
extends CanvasLayer
## 戰鬥畫面上的資訊：關卡、武器、剩餘怪物數、防線危險度、持有技能、暫停，
## 以及戰鬥結算（過關／失敗、獲得金幣）。所有文字走 I18n。

signal lobby_requested
signal next_requested
signal retry_requested
signal pause_requested
signal resume_requested
## 復活畫面：付錢復活、放棄看結果。
signal revive_requested
signal give_up_requested
## 0.12：加速按鈕（1 → 2 → 3 倍），參數是新的倍數。
signal speed_changed(speed: int)

var _stage_label: Label
var _weapon_label: Label
var _remain_label: Label
var _danger_bar: ProgressBar
var _danger_fill: StyleBoxFlat
var _banner: Label
var _mech_row: Control
var _cards_view: LoadoutCards
var _banner_tween: Tween
var _tip: Panel
var _tip_text := ""
var _diff_label: Label
var _speed_btn: Button
var _speed_icon: SpeedIcon

var _overlay: ColorRect
var _overlay_panel: Panel
var _result_fx: ResultFx
var _ribbon: Control
var _sound_row: Control
## 結算內容（獎勵格、標籤、建議按鈕），每次打開結算重畫。
var _result_box: Control
var _summary := ""
var _result_tween: Tween
var _panel_tween: Tween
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
	_diff_label = UiKit.label(root, "", Rect2(420, 82, 240, 50), 34, HORIZONTAL_ALIGNMENT_CENTER)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.05, 0.06, 0.12, 0.85)
	pill.border_color = Color(1, 1, 1, 0.35)
	pill.set_border_width_all(2)
	pill.set_corner_radius_all(22)
	_diff_label.add_theme_stylebox_override("normal", pill)
	# 消滅進度（怪物已打倒的百分比）
	_remain_label = UiKit.label(root, "", Rect2(260, 134, 560, 60), 46, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.82, 0.3))
	_remain_label.add_theme_color_override("font_outline_color", Color(0.15, 0.04, 0.02))
	_remain_label.add_theme_constant_override("outline_size", 10)
	# 團隊討伐才用：這場傷害
	_weapon_label = UiKit.label(root, "", Rect2(260, 192, 560, 50), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	_weapon_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_weapon_label.add_theme_constant_override("outline_size", 8)

	var pause := UiKit.button(root, "II", Rect2(24, 24, 116, 100), 48, "secondary")
	Sfx.tag(pause, "ui_open")
	pause.pressed.connect(func() -> void: pause_requested.emit())

	# 加速按鈕：圓形小妖怪頭（Muse 的 battle_speed 圖交了就換上），下面寫目前倍數
	_speed_btn = Button.new()
	Sfx.tag(_speed_btn, "ui_toggle")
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
	var sl := UiKit.label(_speed_btn, "", Rect2(-14, 84, 148, 46), 34, HORIZONTAL_ALIGNMENT_CENTER)
	sl.name = "Text"
	UiKit.style_title(sl, 34)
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

	# 這關的特殊機制：紅圈圖示＋名字（例：狂暴、再生）
	_mech_row = Control.new()
	_mech_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mech_row.position = Vector2(30, 1686)
	root.add_child(_mech_row)

	_banner = UiKit.label(root, "", Rect2(0, 820, 1080, 160), 96, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.visible = false

	# 結算／暫停共用的遮罩與面板
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.7)
	_overlay.position = Vector2.ZERO
	_overlay.size = GameConfig.SCREEN_SIZE
	_overlay.visible = false
	root.add_child(_overlay)
	_result_fx = ResultFx.new()
	_result_fx.size = GameConfig.SCREEN_SIZE
	_overlay.add_child(_result_fx)
	_overlay_panel = UiKit.panel(_overlay, Rect2(90, 460, 900, 1000))
	_overlay_panel.pivot_offset = Vector2(450, 500)
	# 過關時標題下面的緞帶（跟「獲得獎勵」同一條）
	_ribbon = Control.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.draw.connect(func() -> void: Art.draw_centered(_ribbon, "reward_ribbon", Vector2(1040, 220), Color.WHITE, Vector2(450, 126)))
	_ribbon.visible = false
	_overlay_panel.add_child(_ribbon)
	_overlay_title = UiKit.label(_overlay_panel, "", Rect2(30, 50, 840, 130), 80, HORIZONTAL_ALIGNMENT_CENTER)
	_overlay_lines = UiKit.label(_overlay_panel, "", Rect2(40, 190, 820, 460), 50, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	_result_box = Control.new()
	_result_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.size = Vector2(900, 1000)
	_result_box.pivot_offset = Vector2(450, 340)
	_overlay_panel.add_child(_result_box)
	_btn_primary = UiKit.button(_overlay_panel, "", Rect2(150, 676, 600, 144), 60, "confirm")
	_btn_secondary = UiKit.button(_overlay_panel, "", Rect2(150, 838, 600, 120), 50, "secondary")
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
	(get_child(0) as Control).move_child(b, _overlay.get_index())  # 放在暫停、結算的下面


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
	# 難度膠囊借來寫這場傷害（討伐沒有難度），深色底在怪物上面也看得清楚
	_diff_label.text = I18n.t("raid.damage_now", {"damage": Art.format_number(damage)})
	_diff_label.add_theme_color_override("font_color", UiKit.COLOR_YELLOW)


## result 來自 AccountService.report_raid()：{accepted, raid:{hp_left, hp_max, state}, killed, attempts_left, error}
func show_raid_result(damage: int, result: Dictionary) -> void:
	var title := I18n.t("raid.attempt_over")
	if result.has("error"):
		_show_overlay(title, I18n.t("error." + String(result["error"])), I18n.t("battle.lobby"), "lobby", "", "")
		return
	_show_overlay(title, "", I18n.t("battle.lobby"), "lobby", "", "")
	var got := int(result.get("accepted", damage))
	_summary = I18n.t("raid.damage_done", {"damage": Art.format_number(got)})
	InfoKit.big(_result_box, I18n.t("raid.dealt"), Rect2(0, 190, 900, 60), 46, UiKit.COLOR_TEXT_DIM)
	InfoKit.big(_result_box, Art.format_number(got), Rect2(0, 246, 900, 130), 110, UiKit.COLOR_YELLOW)
	if got < damage:
		InfoKit.big(_result_box, I18n.t("raid.damage_capped"), Rect2(0, 374, 900, 50), 42, InfoKit.RED)
	var r: Dictionary = result.get("raid", {})
	if bool(result.get("killed", false)):
		_celebrate("win")
		InfoKit.chips(_result_box, [["ui_check", I18n.t("raid.killed"), InfoKit.GREEN]], Rect2(0, 440, 900, 90), 60, "center")
	elif not r.is_empty():
		var pct := 100.0 * float(r.get("hp_left", 0)) / maxf(1.0, float(r.get("hp_max", 1)))
		InfoKit.bar(_result_box, Rect2(90, 440, 720, 66), pct / 100.0, Color(0.95, 0.3, 0.25), I18n.t("raid.hp_left_short", {"pct": "%.1f" % pct}), 44)
	InfoKit.big(_result_box, InfoKit.uses_left(int(result.get("attempts_left", 0))), Rect2(0, 544, 900, 80), 50, UiKit.COLOR_ENERGY)


func set_mechanics(mechs: Array) -> void:
	for c in _mech_row.get_children():
		c.queue_free()
	var list: Array = []
	for m in mechs:
		list.append(["x:" + String(m), I18n.t("mechanic.%s.name" % m), InfoKit.MECH_TEXT])
	if not list.is_empty():
		InfoKit.chips(_mech_row, list, Rect2(0, 0, 640, 72), 40, "left", 30.0)


## 指揮官走到左邊、站在機制名稱後面時，那排字變淡，不會蓋在人身上。
func dim_mechanics(player_x: float) -> void:
	if _mech_row.get_child_count() == 0:
		return
	var right := 0.0
	for c in _mech_row.get_children():
		if not c.is_queued_for_deletion():
			right = maxf(right, _mech_row.position.x + (c as Control).size.x * (c as Control).scale.x)
	_mech_row.modulate.a = move_toward(_mech_row.modulate.a, 0.22 if player_x - 60.0 < right else 1.0, 0.08)


func update_status(remaining: int, total: int, _danger: float = 0.0) -> void:
	# 0.12：上方只顯示「消滅進度」（已打倒的百分比），不再顯示剩餘數量和防線危險度
	var pct := 0 if total <= 0 else clampi(floori(100.0 * float(total - remaining) / float(total)), 0, 100)
	_remain_label.text = I18n.t("battle.progress", {"pct": pct})


func set_skills(weapons: Array, levels: Dictionary) -> void:
	_cards_view.show_cards(weapons, levels)


## 新手提示：畫面中下方一塊，手指圖＋一句短字（不擋操作）。text 空字串就收起來。
func show_tip(text: String) -> void:
	_tip_text = text
	if _tip:
		_tip.queue_free()
		_tip = null
	if text == "":
		return
	var root := get_child(0) as Control
	_tip = InfoKit.pill(root, Rect2(130, 1410, 820, 160), Color(0.06, 0.08, 0.2, 0.92), UiKit.COLOR_YELLOW, 40)
	InfoKit.chips(_tip, [["ui_finger", text]], Rect2(20, 25, 780, 110), 60, "center")


func tip_text() -> String:
	return _tip_text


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
		var b := UiKit.button(_sound_row, "", Rect2(60 + i * 400, 280, 380, 240), 36, "primary" if on else "secondary")
		Sfx.tag(b, "ui_toggle")
		var ic := "ui_sound" if key == "sfx_volume" else "ui_music"
		InfoKit.face(b, [[[ic, ""]], [["", I18n.t(String(item[1]))], ["", I18n.t("settings.on") if on else I18n.t("settings.off"), InfoKit.GREEN if on else UiKit.COLOR_TEXT_DIM]]], text, 50, 116.0)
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


## 結算的演出：過關＝金光、彩紙、緞帶；失守＝四周暗紅。獎勵格慢半拍彈出來。
func _celebrate(kind: String) -> void:
	_result_fx.mode = kind
	_ribbon.visible = kind == "win" and Art.texture("reward_ribbon") != null
	_overlay_title.modulate = Color(1.0, 0.66, 0.6) if kind == "lose" else Color.WHITE
	_result_box.scale = Vector2(0.7, 0.7)
	_result_box.modulate.a = 0.0
	if _result_tween:
		_result_tween.kill()
	_result_tween = create_tween()
	_result_tween.tween_interval(0.12)
	_result_tween.tween_property(_result_box, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_result_tween.parallel().tween_property(_result_box, "modulate:a", 1.0, 0.16)


## 沒有獎勵可以顯示的三種情況，寫一句話。沒有就回傳 ""。
func _no_reward_text(result: Dictionary) -> String:
	if result.get("rejected", false):
		return I18n.t("battle.rejected")
	if result.get("lost", false):
		return I18n.t("battle.connection_lost")
	if result.get("practice", false):
		return I18n.t("battle.practice_note")
	return ""


## 給自動測試看的結算內容（「獲得金幣 2,116」…），畫面上是獎勵格。
func result_summary() -> String:
	return _summary if _summary != "" else _overlay_lines.text


## result 來自 AccountService.report_battle()。
func show_result(cleared: bool, stage: int, difficulty: String, result: Dictionary, has_next: bool) -> void:
	var is_challenge := bool(result.get("challenge", false))
	var note := _no_reward_text(result)
	if note != "" and not result.get("practice", false):
		# 斷線或伺服器沒收：標題不能寫「第 N 關 通過！」，下面又說不算
		_show_overlay(I18n.t("battle.not_counted"), note, I18n.t("battle.lobby") if cleared else I18n.t("battle.retry"), "lobby" if cleared else "retry", "" if cleared else I18n.t("battle.lobby"), "" if cleared else "lobby")
		return
	if cleared and is_challenge:
		_show_overlay(I18n.t("challenge.clear"), note, I18n.t("battle.lobby"), "lobby", "", "")
	elif cleared:
		if has_next and PlayerData.can_play(stage + 1, difficulty) and AccountService.can_progress():
			_show_overlay(I18n.t("battle.stage_clear", {"n": stage}), note, I18n.t("battle.next"), "next", I18n.t("battle.lobby"), "lobby")
		else:
			_show_overlay(I18n.t("battle.stage_clear", {"n": stage}) if has_next else I18n.t("battle.all_clear"), note, I18n.t("battle.lobby"), "lobby", "", "")
	else:
		_show_overlay(I18n.t("battle.defeat"), note, I18n.t("battle.retry"), "retry", I18n.t("battle.lobby"), "lobby")
	if note != "":
		return
	_celebrate("win" if cleared else "lose")
	_summary = I18n.t("battle.gold_gained", {"gold": Art.format_number(int(result.get("gold", 0)))})
	var list := _reward_slots(result)
	if cleared:
		InfoKit.slots(_result_box, list, Rect2(40, 252, 820, 230), 50.0, "center", 50)
		if bool(result.get("first_clear", false)):
			InfoKit.tag(_result_box, I18n.t("challenge.reward_claimed" if is_challenge else "battle.first_clear"), Rect2(200, 552, 500, 88) if is_challenge else Rect2(320, 552, 260, 88), 54)
		else:
			InfoKit.big(_result_box, I18n.t("challenge.already_claimed" if is_challenge else "battle.replay_note"), Rect2(40, 556, 820, 76), 46, UiKit.COLOR_TEXT_DIM)
		return
	# 失敗：小一點的獎勵，下面三個可以變強的地方，按了直接去
	InfoKit.slots(_result_box, list, Rect2(40, 184, 820, 176), 50.0, "center", 44)
	var tips := [["character", "battle.tip_upgrade"], ["pets", "battle.tip_pets"], ["weapons", "battle.tip_weapon"]]
	for i in tips.size():
		var tab := String(tips[i][0])
		var b := UiKit.button(_result_box, "", Rect2(60 + i * 265, 392, 250, 256), 44, "secondary")
		InfoKit.face(b, [[["tab_" + tab, ""]], [["", I18n.t(String(tips[i][1]))]]], I18n.t(String(tips[i][1])), 48, 132.0)
		b.pressed.connect(func() -> void:
			GameFlow.lobby_tab = tab
			_emit_action("lobby"))


## 獎勵格：新武器放最前面，標「新武器」。
func _reward_slots(result: Dictionary) -> Array:
	var out: Array = []
	for w in result.get("new_weapons", []):
		out.append(["w:" + String(w), I18n.t("battle.new_weapon"), WeaponDB.rarity(String(w))])
	return out + InfoKit.rewards(result)


## 副本、挑戰大廳的結算：進度 % 與獲得的東西。這兩種沒有「失敗」，鏈頭到防線就結束、照進度給獎勵。
func show_mode_result(kind: String, key: String, result: Dictionary) -> void:
	var title := I18n.t("dungeon.%s.name" % key) if kind == "dungeon" else I18n.t("hall.tier_title", {"tier": I18n.t("hall.tier_%s" % key)})
	var again := AccountService.mode != "offline" and (kind == "hall" or Meta.dungeons_left(PlayerData.profile, key, Rules.today()) > 0)
	var note := _no_reward_text(result)
	_show_overlay(title, note, I18n.t("battle.lobby"), "lobby", I18n.t("battle.retry") if again else "", "retry" if again else "")
	if note != "":
		return
	var pct := int(result.get("percent", 0))
	_summary = I18n.t("mode.progress", {"n": pct})
	# 打滿 100% 才慶祝；有緞帶時內容往下讓一點
	_celebrate("win" if pct >= 100 else "")
	var top := 250.0 if pct >= 100 else 200.0
	InfoKit.bar(_result_box, Rect2(90, top, 720, 72), pct / 100.0, UiKit.COLOR_CONFIRM, _summary, 50)
	var list := _reward_slots(result)
	if kind == "hall":
		InfoKit.chips(_result_box, [["ui_best", I18n.t("hall.best", {"n": int(result.get("best", 0))}), UiKit.COLOR_YELLOW]], Rect2(0, top + 130.0, 900, 110), 66, "center")
		return
	if list.is_empty():
		InfoKit.big(_result_box, I18n.t("battle.no_reward"), Rect2(40, 400, 820, 90), 54, UiKit.COLOR_TEXT_DIM)
	else:
		InfoKit.slots(_result_box, list, Rect2(40, top + 130.0, 820, 240), 40.0, "center", 50)


# --- 復活-----------------------------------------------------------

## 剛跳出來的這段時間按鈕按了沒用：玩家正在拖主角、點技能，手指常常剛好在按鈕上。
const REVIVE_LOCK_MS := 600
var _revive_info: Dictionary = {}
var _locked_until := 0


## info：cost {wallet, price}、left 剩幾次、percent 進度、monster 圖、back_to、error 上一次按失敗的原因。
func show_revive(info: Dictionary) -> void:
	if not is_reviving():
		_locked_until = Time.get_ticks_msec() + REVIVE_LOCK_MS
	_revive_info = info
	var wallet := String(info["cost"]["wallet"])
	var price := int(info["cost"]["price"])
	var icon := "icon_gem" if wallet == "gems" else "icon_gold"
	var have := PlayerData.gems() if wallet == "gems" else PlayerData.gold()
	var enough := have >= price
	var err := String(info.get("error", ""))
	_show_overlay(I18n.t("battle.defeat"), "", I18n.t("revive.do"), "revive" if enough else "", I18n.t("revive.give_up") if enough else I18n.t("revive.see_result"), "give_up")
	_overlay_title.modulate = Color(1.0, 0.66, 0.6)
	_result_fx.mode = "lose"
	InfoKit.bar(_result_box, Rect2(90, 178, 720, 64), int(info["percent"]) / 100.0, UiKit.COLOR_CONFIRM, I18n.t("battle.progress", {"pct": int(info["percent"])}), 44)
	var path := RevivePath.new()
	path.monster = String(info["monster"])
	path.skin = GameFlow.battle_skin
	path.back_to = float(info["back_to"])
	path.position = Vector2(90, 268)
	path.size = Vector2(720, 216)
	_result_box.add_child(path)
	# 上一次按失敗：這一行改成寫原因
	var bad := err != "" and enough
	InfoKit.big(_result_box, I18n.t("revive.offline" if err == "offline" else "error." + err) if bad else I18n.t("revive.back_half"), Rect2(40, 488, 820, 64), 46, InfoKit.RED if bad else UiKit.COLOR_YELLOW)
	# 手上有多少、還能復活幾次
	var color := UiKit.COLOR_GEM if wallet == "gems" else UiKit.COLOR_GOLD
	InfoKit.chips(_result_box, [[icon, Art.format_number(have), color if enough else InfoKit.RED], ["", InfoKit.uses_left(int(info["left"]))]], Rect2(40, 566, 820, 60), 44, "center", 60.0)
	var price_text := Art.format_price(price) if price > 0 else I18n.t("revive.free")
	if not enough:
		# 錢不夠：價格照樣給看，按鈕變灰，下面那顆變成主要的
		UiKit.set_button_style(_btn_primary, "secondary")
		_btn_primary.disabled = true
		InfoKit.face(_btn_primary, [["", I18n.t("error.not_enough_" + wallet), InfoKit.RED], [icon, price_text, InfoKit.RED]], I18n.t("error.not_enough_" + wallet), 46, 64.0)
		UiKit.set_button_style(_btn_secondary, "primary")
	else:
		UiKit.set_button_style(_btn_primary, "confirm")
		# 復活按鈕前面放鳳凰羽毛（Muse 第 16 批 L 組 ui_revive）
		InfoKit.face(_btn_primary, [["ui_revive", I18n.t("revive.do")], [icon if price > 0 else "", price_text]], I18n.t("revive.do") + " " + price_text, 60, 80.0)


## 花寶石要再按一次確認；兩顆按鈕上下對調，連點同一個位置只會退回去，不會扣寶石。
func _confirm_gems() -> void:
	var price := int(_revive_info["cost"]["price"])
	_show_overlay(I18n.t("revive.confirm_title"), "", I18n.t("revive.cancel"), "revive_back", I18n.t("revive.confirm"), "revive_pay")
	UiKit.set_button_style(_btn_primary, "secondary")
	UiKit.set_button_style(_btn_secondary, "confirm")
	InfoKit.slots(_result_box, [["icon_gem", "-" + str(price), "purple"]], Rect2(40, 220, 820, 240), 40.0, "center", 56)
	InfoKit.chips(_result_box, [["icon_gem", Art.format_number(PlayerData.gems()), UiKit.COLOR_GEM], ["to", ""], ["icon_gem", Art.format_number(PlayerData.gems() - price), UiKit.COLOR_GEM]], Rect2(40, 510, 820, 70), 50, "center", 26.0)


## 正在扣款：畫面不變，按鈕不能再按。
func show_revive_busy() -> void:
	_primary_action = ""
	_secondary_action = ""
	UiKit.set_button_style(_btn_primary, "secondary")
	InfoKit.plain(_btn_primary, I18n.t("revive.paying"))
	_btn_primary.disabled = true
	_btn_secondary.visible = false


func is_reviving() -> bool:
	return _overlay.visible and ["revive", "revive_back", "give_up"].has(_secondary_action if _primary_action == "" else _primary_action)


## 返回鍵：在確認那一步就退回上一步。
func revive_back() -> void:
	if _primary_action == "revive_back":
		_emit_action("revive_back")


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
	for c in _result_box.get_children():
		(c as CanvasItem).visible = false
		c.queue_free()
	_summary = ""
	_overlay_title.text = title
	_overlay_lines.text = lines
	_primary_action = primary_action
	_secondary_action = secondary_action
	# 復活畫面會換按鈕的顏色和內容，其他畫面都用回原本的
	for b in [_btn_primary, _btn_secondary]:
		(b as Button).disabled = false
		InfoKit.plain(b, "")
	UiKit.set_button_style(_btn_primary, "confirm")
	UiKit.set_button_style(_btn_secondary, "secondary")
	UiKit.set_text(_btn_primary, primary_text)
	_btn_primary.visible = primary_text != ""
	for it in [[_btn_primary, primary_action], [_btn_secondary, secondary_action]]:
		Sfx.tag(it[0], "ui_start" if String(it[1]) in ["next", "retry"] else "ui_close")
	UiKit.set_text(_btn_secondary, secondary_text)
	_btn_secondary.visible = secondary_text != ""
	# 只有一顆按鈕時往下移一點，框的下半部才不會空一大塊
	_btn_primary.position.y = 676.0 if secondary_text != "" else 752.0
	_result_fx.mode = ""
	_ribbon.visible = false
	_overlay_title.modulate = Color.WHITE
	_result_box.scale = Vector2.ONE
	_result_box.modulate.a = 1.0
	if not _overlay.visible:
		# 框彈出來，不是瞬間蓋上
		_overlay.modulate.a = 0.0
		_overlay_panel.scale = Vector2(0.86, 0.86)
		if _panel_tween:
			_panel_tween.kill()
		_panel_tween = create_tween()
		_panel_tween.tween_property(_overlay, "modulate:a", 1.0, 0.14)
		_panel_tween.parallel().tween_property(_overlay_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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
		"revive":
			if Time.get_ticks_msec() < _locked_until:
				return
			if String(_revive_info["cost"]["wallet"]) == "gems" and int(_revive_info["cost"]["price"]) > 0:
				_confirm_gems()
			else:
				revive_requested.emit()
		"revive_pay":
			revive_requested.emit()
		"revive_back":
			show_revive(_revive_info)
		"give_up":
			if Time.get_ticks_msec() < _locked_until:
				return
			give_up_requested.emit()
