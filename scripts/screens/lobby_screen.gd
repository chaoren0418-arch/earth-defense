extends Control
## 遊戲大廳：選難度與關卡、看關卡獎勵與機制、選武器與升級武器、升級砲台、商店、設定、出擊。
## 所有文字走 I18n；稀有度、難度用顏色區分，圖片裡不放字。

var _stage := 1
var _difficulty := "normal"
var _busy := false
var _weapon_view := ""

var _gold_label: Label
var _gem_label: Label
var _name_label: Label
var _mode_label: Label
var _diff_buttons: Dictionary = {}
var _stage_label: Label
var _stage_state: Label
var _stage_info: Label
var _stage_mech: Label
var _stage_reward: Label
var _stage_hint: Label
var _prev_button: Button
var _next_button: Button
var _weapon_buttons: Dictionary = {}
var _weapon_title: Label
var _weapon_detail: Label
var _wup_button: Button
var _wgold_button: Button
var _turret_label: Label
var _upgrade_button: Button
var _start_button: Button
var _badge: Label
var _mail_badge: Label
var _message: Label
## 開著的子畫面（商店、設定）。
var _sheet: Control


func _ready() -> void:
	size = GameConfig.SCREEN_SIZE
	var bg := MenuBackground.new()
	bg.art_id = "lobby_bg"
	add_child(bg)
	_stage = PlayerData.max_playable_stage("normal")
	_weapon_view = PlayerData.selected_weapon()

	# 上方資訊列
	UiKit.panel(self, Rect2(20, 20, 1040, 140), "ui_topbar")
	_name_label = UiKit.label(self, "", Rect2(50, 30, 380, 60), 42)
	_mode_label = UiKit.label(self, "", Rect2(50, 92, 520, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.6))
	_gold_label = UiKit.label(self, "", Rect2(430, 30, 300, 56), 36, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GOLD)
	_gem_label = UiKit.label(self, "", Rect2(430, 88, 300, 50), 30, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GEM)
	var missions := UiKit.button(self, I18n.t("lobby.missions"), Rect2(750, 36, 150, 108), 28, "secondary")
	missions.pressed.connect(_open_missions)
	_badge = UiKit.label(missions, "", Rect2(96, -6, 60, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	_badge.add_theme_color_override("font_outline_color", Color(0.85, 0.1, 0.1))
	_badge.add_theme_constant_override("outline_size", 14)
	var settings := UiKit.button(self, I18n.t("lobby.settings"), Rect2(910, 36, 130, 108), 26, "secondary")
	settings.pressed.connect(_open_settings)

	# 難度與選關
	UiKit.panel(self, Rect2(30, 176, 1020, 520))
	var i := 0
	for d in Balance.difficulties():
		var b := UiKit.button(self, I18n.t("difficulty." + String(d)), Rect2(60 + i * 324, 192, 312, 76), 32, "secondary")
		b.pressed.connect(_on_difficulty.bind(String(d)))
		_diff_buttons[d] = b
		i += 1
	_prev_button = UiKit.button(self, "<", Rect2(56, 286, 120, 140), 70, "secondary")
	_next_button = UiKit.button(self, ">", Rect2(904, 286, 120, 140), 70, "secondary")
	if UiKit.is_rtl():
		UiKit.set_text(_prev_button, ">")
		UiKit.set_text(_next_button, "<")
	_prev_button.pressed.connect(func() -> void: _change_stage(-1))
	_next_button.pressed.connect(func() -> void: _change_stage(1))
	_stage_label = UiKit.label(self, "", Rect2(190, 278, 700, 104), 78, HORIZONTAL_ALIGNMENT_CENTER)
	_stage_state = UiKit.label(self, "", Rect2(190, 380, 700, 44), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75))
	_stage_info = UiKit.label(self, "", Rect2(56, 436, 968, 48), 28, HORIZONTAL_ALIGNMENT_CENTER)
	_stage_mech = UiKit.label(self, "", Rect2(56, 486, 968, 48), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.65, 0.55))
	_stage_reward = UiKit.label(self, "", Rect2(56, 536, 968, 76), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)
	_stage_hint = UiKit.label(self, "", Rect2(56, 616, 968, 64), 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)

	# 武器（10 把，稀有度用顏色表示）
	UiKit.panel(self, Rect2(30, 710, 1020, 760))
	UiKit.label(self, I18n.t("lobby.weapons"), Rect2(60, 718, 400, 52), 36)
	UiKit.label(self, I18n.t("lobby.weapons_hint2"), Rect2(420, 718, 600, 52), 24, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.6), true)
	i = 0
	for id in WeaponDB.ORDER:
		var col := i % 2
		var row := i / 2
		var b := UiKit.button(self, "", Rect2(56 + col * 488, 774 + row * 100, 476, 92), 26, "secondary")
		b.pressed.connect(_on_weapon.bind(id))
		var title := UiKit.label(b, I18n.t(WeaponDB.name_key(id)), Rect2(18, 4, 300, 48), 32, HORIZONTAL_ALIGNMENT_LEFT, WeaponDB.rarity_color(id))
		title.name = "Title"
		var lv := UiKit.label(b, "", Rect2(300, 4, 160, 48), 28, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 0.95, 0.6))
		lv.name = "Level"
		var sub := UiKit.label(b, "", Rect2(18, 48, 440, 38), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75))
		sub.name = "Sub"
		_weapon_buttons[id] = b
		i += 1
	_weapon_title = UiKit.label(self, "", Rect2(56, 1276, 968, 44), 30, HORIZONTAL_ALIGNMENT_LEFT)
	_weapon_detail = UiKit.label(self, "", Rect2(56, 1318, 600, 140), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), true)
	_weapon_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_wup_button = UiKit.button(self, "", Rect2(670, 1320, 354, 66), 26, "primary")
	_wup_button.pressed.connect(func() -> void: _on_weapon_upgrade(false))
	_wgold_button = UiKit.button(self, "", Rect2(670, 1394, 354, 66), 24, "secondary")
	_wgold_button.pressed.connect(func() -> void: _on_weapon_upgrade(true))

	# 砲台升級與商店
	UiKit.panel(self, Rect2(30, 1484, 1020, 150))
	_turret_label = UiKit.label(self, "", Rect2(56, 1494, 280, 130), 26, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	_upgrade_button = UiKit.button(self, "", Rect2(340, 1500, 222, 118), 26, "primary")
	var social := UiKit.button(self, I18n.t("lobby.social"), Rect2(570, 1500, 110, 118), 28, "secondary")
	social.pressed.connect(_open_social)
	var events := UiKit.button(self, I18n.t("lobby.events"), Rect2(688, 1500, 110, 118), 28, "secondary")
	events.pressed.connect(_open_events)
	_upgrade_button.pressed.connect(_on_upgrade)
	var bag := UiKit.button(self, I18n.t("lobby.backpack"), Rect2(806, 1500, 110, 118), 28, "secondary")
	bag.pressed.connect(_open_backpack)
	var shop := UiKit.button(self, I18n.t("lobby.shop"), Rect2(924, 1500, 110, 118), 28, "secondary")
	shop.pressed.connect(_open_shop)

	_start_button = UiKit.button(self, I18n.t("lobby.start"), Rect2(140, 1650, 800, 150), 70, "primary")
	_start_button.pressed.connect(_on_start)
	_message = UiKit.label(self, "", Rect2(40, 1806, 1000, 40), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5))
	_message.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08))
	_message.add_theme_constant_override("outline_size", 10)

	var logout := UiKit.button(self, I18n.t("lobby.logout"), Rect2(40, 1846, 220, 60), 26, "secondary")
	logout.pressed.connect(_on_logout)
	var mail := UiKit.button(self, I18n.t("lobby.mail"), Rect2(580, 1846, 220, 60), 26, "secondary")
	mail.pressed.connect(_open_mail)
	_mail_badge = UiKit.label(mail, "", Rect2(170, -10, 60, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	_mail_badge.add_theme_color_override("font_outline_color", Color(0.85, 0.1, 0.1))
	_mail_badge.add_theme_constant_override("outline_size", 12)
	var ranks := UiKit.button(self, I18n.t("lobby.ranking"), Rect2(820, 1846, 220, 60), 26, "secondary")
	ranks.pressed.connect(_open_ranking)

	PlayerData.changed.connect(_refresh)
	AccountService.status_changed.connect(_refresh)
	_refresh()
	_show_tutorial_tip()
	Music.play("lobby")
	_load_badges()
	_keep_reconnecting()


## 離線時每 20 秒試著重新連線一次（手機網路恢復後自動回到連線模式）。
func _keep_reconnecting() -> void:
	while is_inside_tree():
		if AccountService.mode == "offline" and AccountService.logged_in and AccountService.server_url() != "":
			if await AccountService.reconnect() and is_inside_tree():
				_show_error("")
				_message.text = I18n.t("account.reconnected")
				_message.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
				_load_badges()
		await get_tree().create_timer(20.0).timeout


## 連線時跟伺服器讀任務和信箱的未領數量（大廳紅點）。
func _load_badges() -> void:
	await AccountService.refresh_missions()
	await AccountService.refresh_mail()
	if is_inside_tree():
		_refresh_badges()


func _on_difficulty(d: String) -> void:
	if d != "normal" and PlayerData.max_playable_stage(d) < 1:
		_message.text = I18n.t("lobby.difficulty_locked", {"prev": I18n.t("difficulty." + Rules.previous_difficulty(d))})
		return
	_difficulty = d
	_stage = PlayerData.max_playable_stage(d)
	_message.text = ""
	_refresh()


func _change_stage(delta: int) -> void:
	_stage = clampi(_stage + delta, 1, maxi(1, PlayerData.max_playable_stage(_difficulty)))
	_refresh()


func _refresh() -> void:
	_name_label.text = PlayerData.nickname()
	_mode_label.text = AccountService.status_text()
	_gold_label.text = I18n.t("lobby.gold", {"gold": Art.format_number(PlayerData.gold())})
	_gem_label.text = I18n.t("lobby.gems", {"gems": Art.format_number(PlayerData.gems())})
	_stage = clampi(_stage, 1, maxi(1, PlayerData.max_playable_stage(_difficulty)))
	for d in _diff_buttons:
		var b: Button = _diff_buttons[d]
		UiKit.set_button_style(b, "selected" if d == _difficulty else "secondary")
		(b.get_node("Text") as Label).add_theme_color_override("font_color", UiKit.difficulty_color(d))
	_refresh_stage()
	_refresh_weapons()
	_refresh_turret()
	_refresh_badges()
	var offline_locked := not AccountService.can_progress() and not PlayerData.is_cleared(_stage, _difficulty)
	_start_button.disabled = _busy or offline_locked
	if offline_locked:
		_message.text = I18n.t("lobby.offline_practice_only")


func _refresh_stage() -> void:
	var p := Balance.stage_params(_stage, _difficulty)
	_stage_label.text = I18n.t("stage.title", {"n": _stage})
	_stage_label.add_theme_color_override("font_color", UiKit.difficulty_color(_difficulty))
	var state: String = I18n.t("lobby.stage_cleared") if PlayerData.is_cleared(_stage, _difficulty) else I18n.t("lobby.stage_new")
	if bool(p["boss"]):
		state = I18n.t("stage.boss") + "  " + state
	elif bool(p["checkpoint"]):
		state = I18n.t("stage.checkpoint") + "  " + state
	_stage_state.text = state
	var counts := {"armored": 0, "shielded": 0}
	for k in p["kinds"]:
		if counts.has(k):
			counts[k] += 1
	var tracks: int = (Balance.layouts()[p["layout"]]["tracks"] as Array).size()
	var parts: Array[String] = [I18n.tn("lobby.stage_chains", tracks), I18n.tn("lobby.stage_cells", int(p["cells"])),
		I18n.tn("lobby.stage_chests", (p["chests"] as Array).size())]
	if counts["armored"] > 0:
		parts.append(I18n.t("lobby.stage_armored", {"n": counts["armored"]}))
	if counts["shielded"] > 0:
		parts.append(I18n.t("lobby.stage_shielded", {"n": counts["shielded"]}))
	if not (Balance.layouts()[p["layout"]]["rocks"] as Array).is_empty():
		parts.append(I18n.t("lobby.stage_rocks"))
	_stage_info.text = I18n.t("common.list_separator").join(parts)
	var mechs: Array[String] = []
	for m in p["mechanics"]:
		mechs.append(I18n.t("mechanic.%s.name" % m))
	_stage_mech.text = I18n.t("lobby.stage_mechanics", {"list": I18n.t("common.list_separator").join(mechs)}) if not mechs.is_empty() else ""
	# 獎勵：第一次過關的獎勵；已過的關顯示重打獎勵
	var first := not PlayerData.is_cleared(_stage, _difficulty)
	var r := Balance.stage_rewards(_stage, _difficulty, true, first, PlayerData.selected_weapon())
	var rparts: Array[String] = [I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r["gold"]))})]
	for w in r["shards"]:
		rparts.append(I18n.t("lobby.reward_shards", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(r["shards"][w])}))
	if int(r["gems"]) > 0:
		rparts.append(I18n.t("lobby.reward_gems", {"n": int(r["gems"])}))
	_stage_reward.text = I18n.t("lobby.reward_first" if first else "lobby.reward_replay", {"list": I18n.t("common.list_separator").join(rparts)})
	var need := Balance.recommended_power(_stage, _difficulty)
	var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
	_stage_hint.text = I18n.t("lobby.power", {"need": roundi(need), "mine": roundi(mine)})
	_stage_hint.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if mine >= need - 0.5 else Color(1.0, 0.6, 0.5))
	_prev_button.disabled = _stage <= 1
	_next_button.disabled = _stage >= PlayerData.max_playable_stage(_difficulty)


func _refresh_weapons() -> void:
	for id in _weapon_buttons:
		var b: Button = _weapon_buttons[id]
		var lv := b.get_node("Level") as Label
		var sub := b.get_node("Sub") as Label
		var level := PlayerData.weapon_level(id)
		var shards := PlayerData.weapon_shards(id)
		if level > 0:
			lv.text = I18n.t("lobby.weapon_level", {"level": level})
			if level >= Balance.weapon_level_max():
				sub.text = I18n.t("lobby.weapon_max")
			else:
				sub.text = I18n.t("lobby.weapon_shards", {"have": shards, "need": Balance.weapon_upgrade_shards(id, level)})
		else:
			lv.text = I18n.t("lobby.weapon_locked_short")
			sub.text = I18n.t("lobby.weapon_collect", {"have": shards, "need": Balance.weapon_unlock_shards(id)})
		var style := "secondary"
		if id == PlayerData.selected_weapon():
			style = "selected"
		UiKit.set_button_style(b, style)
		b.modulate = Color.WHITE if level > 0 else Color(1, 1, 1, 0.6)
	# 下方：目前看的這把武器的說明與升級
	var w := _weapon_view
	var info := WeaponDB.info(w)
	_weapon_title.text = I18n.t("lobby.weapon_title", {
		"weapon": I18n.t(WeaponDB.name_key(w)), "rarity": I18n.t("rarity." + WeaponDB.rarity(w)),
		"type": I18n.t("damage." + String(info["damage_type"])), "pattern": I18n.t("pattern." + String(info["pattern"]))})
	_weapon_title.add_theme_color_override("font_color", WeaponDB.rarity_color(w))
	_weapon_detail.text = I18n.t(WeaponDB.desc_key(w)) + "\n" + I18n.t("lobby.weapon_special", {"special": I18n.t(WeaponDB.special_key(w))})
	var level := PlayerData.weapon_level(w)
	if level <= 0:
		UiKit.set_text(_wup_button, I18n.t("lobby.weapon_get_at", {"n": Balance.weapon_unlock_stage(w)}))
		_wup_button.disabled = true
		_wgold_button.visible = false
	elif level >= Balance.weapon_level_max():
		UiKit.set_text(_wup_button, I18n.t("lobby.upgrade_max"))
		_wup_button.disabled = true
		_wgold_button.visible = false
	else:
		var price := Rules.weapon_upgrade_price(PlayerData.profile, w)
		UiKit.set_text(_wup_button, I18n.t("lobby.weapon_upgrade", {"need": int(price["shards"])}))
		_wup_button.disabled = _busy or int(price["missing"]) > 0 or not AccountService.can_progress()
		_wgold_button.visible = int(price["missing"]) > 0
		UiKit.set_text(_wgold_button, I18n.t("lobby.weapon_upgrade_gold", {"gold": Art.format_number(int(price["gold"])), "n": int(price["missing"])}))
		_wgold_button.disabled = _busy or PlayerData.gold() < int(price["gold"]) or not AccountService.can_progress()


func _refresh_turret() -> void:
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
		_upgrade_button.disabled = _busy or PlayerData.gold() < cost or not AccountService.can_progress()


static func _fmt_mult(m: float) -> String:
	if m >= 1000.0:
		return Art.format_number(roundi(m))
	var i18n := UiKit.i18n()
	return i18n.format_decimal(m, 2) if i18n else "%.2f" % m


func _show_error(code: String) -> void:
	_message.text = "" if code == "" else I18n.t("error." + code)
	_message.add_theme_color_override("font_color", Color(1.0, 0.7, 0.5))
	if code == "":
		_show_tutorial_tip()


## 新手提示（大廳）：依進度提示下一件該做的事，做過一次就不再提示。存在本機設定。
const LOBBY_TIPS := [
	["lobby_start", 0], ["lobby_upgrade", 1], ["lobby_missions", 2], ["lobby_weapons", 3], ["lobby_events", 5],
]


func _show_tutorial_tip() -> void:
	var highest := PlayerData.highest_cleared()
	_message.text = ""
	# 老玩家（例如換手機、刪掉重裝）不需要新手提示
	if highest >= 10:
		return
	for tip in LOBBY_TIPS:
		var id := String(tip[0])
		if highest < int(tip[1]) or Settings.tutorial_seen(id):
			continue
		if id == "lobby_start" and highest > 0:
			continue
		if id == "lobby_weapons" and PlayerData.owned_weapons().size() < 2:
			continue
		_message.text = I18n.t("tutorial." + id)
		_message.add_theme_color_override("font_color", UiKit.COLOR_GEM)
		return
	_message.text = ""


func _on_weapon(id: String) -> void:
	if _busy:
		return
	Sfx.play("ui_click")
	_weapon_view = id
	Settings.mark_tutorial("lobby_weapons")
	if PlayerData.owns(id) and id != PlayerData.selected_weapon():
		_busy = true
		await AccountService.select_weapon(id)
		_busy = false
	_refresh()


func _on_weapon_upgrade(use_gold: bool) -> void:
	if _busy:
		return
	_busy = true
	_refresh()
	var err: String = await AccountService.upgrade_weapon(_weapon_view, use_gold)
	_busy = false
	_show_error(err)
	if err == "":
		Sfx.play("coin")
	_refresh()


func _on_upgrade() -> void:
	if _busy:
		return
	_busy = true
	_refresh()
	var err: String = await AccountService.upgrade_turret()
	_busy = false
	if err == "":
		Settings.mark_tutorial("lobby_upgrade")
	_show_error(err)
	if err == "":
		Sfx.play("coin")
	_refresh()


func _on_start() -> void:
	if _busy:
		return
	Settings.mark_tutorial("lobby_start")
	_busy = true
	_refresh()
	var err: String = await GameFlow.request_battle(_stage, _difficulty)
	_busy = false
	if err != "":
		_show_error(err)
		_refresh()


func _on_logout() -> void:
	AccountService.logout()
	GameFlow.goto_login()


# --- 商店 -----------------------------------------------------------------

# --- 任務、信箱、排行榜 ------------------------------------------------------

func _open_missions() -> void:
	_close_sheet()
	Settings.mark_tutorial("lobby_missions")
	var sheet := MissionsSheet.new()
	sheet.closed.connect(_refresh)
	add_child(sheet)
	_sheet = sheet


func _open_mail() -> void:
	_close_sheet()
	var sheet := MailSheet.new()
	sheet.closed.connect(_refresh)
	add_child(sheet)
	_sheet = sheet


func _open_ranking() -> void:
	_close_sheet()
	var sheet := RankingSheet.new()
	add_child(sheet)
	_sheet = sheet


func _refresh_badges() -> void:
	var n: int = AccountService.missions_badge()
	_badge.text = str(n) if n > 0 else ""
	var m: int = AccountService.mail_unread
	_mail_badge.text = str(m) if m > 0 else ""


func _open_shop() -> void:
	_close_sheet()
	_sheet = _make_sheet(I18n.t("lobby.shop"))
	UiKit.label(_sheet, I18n.t("lobby.gold", {"gold": Art.format_number(PlayerData.gold())}) + "    " + I18n.t("lobby.gems", {"gems": Art.format_number(PlayerData.gems())}),
		Rect2(60, 290, 960, 50), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
	var offers := PlayerData.shop_today()
	var y := 350.0
	for o in offers:
		var row := UiKit.panel(_sheet, Rect2(40, y, 1000, 118))
		var item := String(o.get("item", ""))
		var title := ""
		var color := Color.WHITE
		var note := ""
		if item == "gold":
			title = I18n.t("shop.gold_pack", {"gold": Art.format_number(int(o["gold"]))})
			color = UiKit.COLOR_GOLD
		elif item != "":
			title = I18n.t("item.%s.name" % item)
			color = SkillDB.rarity_color(String(Balance.item_info(item).get("rarity", "green")))
			note = I18n.t("item.%s.desc" % item)
		else:
			var w := String(o["weapon"])
			title = I18n.t(WeaponDB.name_key(w)) + "  " + I18n.t("shop.shards", {"n": int(o["shards"])})
			color = WeaponDB.rarity_color(w)
			note = I18n.t("shop.upcoming") if not PlayerData.owns(w) else ""
		UiKit.label(row, title, Rect2(20, 6, 600, 52), 34, HORIZONTAL_ALIGNMENT_LEFT, color)
		var limit := I18n.t("shop.limit", {"left": int(o["limit"]) - int(o["bought"]), "limit": int(o["limit"])})
		UiKit.label(row, limit if note == "" else note + "  " + limit, Rect2(20, 60, 640, 48), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7), true)
		var price_key := "shop.price_gems" if o["currency"] == "gems" else "shop.price_gold"
		var b := UiKit.button(row, I18n.t(price_key, {"price": Art.format_number(int(o["price"]))}), Rect2(680, 14, 300, 90), 28,
			"primary" if o["currency"] == "gold" else "selected")
		var wallet := PlayerData.gems() if o["currency"] == "gems" else PlayerData.gold()
		b.disabled = int(o["bought"]) >= int(o["limit"]) or wallet < int(o["price"]) or not AccountService.can_progress()
		b.pressed.connect(_on_buy.bind(String(o["slot"])))
		y += 128.0
	UiKit.label(_sheet, I18n.t("shop.refresh_note"), Rect2(60, y + 6, 960, 44), 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true)
	var topup := UiKit.button(_sheet, I18n.t("shop.topup"), Rect2(240, y + 56, 600, 90), 32, "secondary")
	topup.disabled = true
	UiKit.label(_sheet, I18n.t("shop.gems_note"), Rect2(60, y + 150, 960, 80), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM, true)


# --- 活動：每日挑戰（單人）、團隊討伐（之後） --------------------------------

func _open_events() -> void:
	_close_sheet()
	Settings.mark_tutorial("lobby_events")
	_sheet = _make_sheet(I18n.t("lobby.events"))
	var box := UiKit.panel(_sheet, Rect2(40, 296, 1000, 604))
	UiKit.label(box, I18n.t("challenge.title"), Rect2(30, 12, 940, 60), 42, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
	UiKit.label(box, I18n.t("challenge.desc"), Rect2(30, 72, 940, 96), 25, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8), true)
	var info := PlayerData.challenge_today()
	var start := UiKit.button(box, I18n.t("challenge.start"), Rect2(200, 484, 600, 100), 40, "primary")
	start.pressed.connect(_on_challenge)
	if info.is_empty():
		UiKit.label(box, I18n.t("challenge.locked", {"n": int(Balance.challenge_config()["unlock_stage"])}), Rect2(30, 200, 940, 80), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
		start.disabled = true
	else:
		var lay: Dictionary = Balance.layouts()[String(info["layout"])]
		var parts: Array[String] = [I18n.t("stage.title", {"n": int(info["stage"])}), I18n.tn("lobby.stage_chains", (lay["tracks"] as Array).size())]
		if not (lay["rocks"] as Array).is_empty():
			parts.append(I18n.t("lobby.stage_rocks"))
		UiKit.label(box, I18n.t("common.list_separator").join(parts), Rect2(30, 170, 940, 52), 32, HORIZONTAL_ALIGNMENT_LEFT)
		var mechs: Array[String] = []
		for m in info["mechanics"]:
			mechs.append(I18n.t("mechanic.%s.name" % m))
		UiKit.label(box, I18n.t("lobby.stage_mechanics", {"list": I18n.t("common.list_separator").join(mechs)}), Rect2(30, 224, 940, 52), 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.65, 0.55))
		var r: Dictionary = info["rewards"]
		var rparts: Array[String] = [I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r["gold"]))}), I18n.t("lobby.reward_gems", {"n": int(r["gems"])})]
		for w in r["shards"]:
			rparts.append(I18n.t("lobby.reward_shards", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(r["shards"][w])}))
		UiKit.label(box, I18n.t("challenge.rewards", {"list": I18n.t("common.list_separator").join(rparts)}), Rect2(30, 278, 940, 80), 28, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD, true)
		var need := Balance.recommended_power(int(info["stage"]), "normal")
		var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
		UiKit.label(box, I18n.t("lobby.power", {"need": roundi(need), "mine": roundi(mine)}), Rect2(30, 360, 940, 44), 26, HORIZONTAL_ALIGNMENT_LEFT,
			Color(0.6, 1.0, 0.6) if mine >= need - 0.5 else Color(1.0, 0.6, 0.5))
		var state := I18n.t("challenge.done_today") if PlayerData.challenge_done_today() else I18n.t("challenge.reset_note")
		if not AccountService.can_progress():
			state = I18n.t("error.offline_challenge")
		UiKit.label(box, state, Rect2(30, 406, 940, 70), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)
		start.disabled = _busy or PlayerData.challenge_done_today() or not AccountService.can_progress()
	# 團隊討伐：隊伍或公會一起打一隻巨獸，全部由伺服器計算
	var raid := UiKit.panel(_sheet, Rect2(40, 916, 1000, 770))
	raid.name = "RaidBox"
	UiKit.label(raid, I18n.t("raid.title"), Rect2(30, 12, 940, 60), 42, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
	UiKit.label(raid, I18n.t("raid.desc"), Rect2(30, 72, 940, 110), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8), true)
	if not AccountService.is_online():
		UiKit.label(raid, I18n.t("social.needs_server"), Rect2(30, 220, 940, 140), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
		return
	var sheet := _sheet
	var err: String = await AccountService.refresh_social()
	if sheet != _sheet or not is_instance_valid(raid):
		return
	if err != "":
		UiKit.label(raid, I18n.t("error." + err), Rect2(30, 220, 940, 120), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
		return
	_draw_raids(raid, AccountService.social)


## 討伐清單：進行中或可以領獎的討伐各一張卡；有隊伍或公會但沒有討伐時給「開始討伐」。
func _draw_raids(box: Control, s: Dictionary) -> void:
	var y := 190.0
	var raids: Array = s.get("raids", [])
	var att: Dictionary = s.get("attempts", {})
	var free_left := maxi(0, int(att.get("free", 3)) - int(att.get("used", 0)))
	var extra_left := maxi(0, int(att.get("free", 3)) + int(att.get("extra_max", 3)) - int(att.get("used", 0)) - free_left)
	var groups_with_raid := {}
	for r in raids:
		if String(r["state"]) == "active":
			groups_with_raid[String(r["group"])] = true
		if y > 600:
			break
		var card := UiKit.panel(box, Rect2(20, y, 960, 250))
		var group_name := I18n.t("raid.group_" + String(r["group"]))
		UiKit.label(card, I18n.t("raid.card_title", {"group": group_name, "n": int(r["level"])}) + ("  " + I18n.t("raid.phase2") if int(r["phase"]) >= 2 and String(r["state"]) == "active" else ""),
			Rect2(20, 6, 920, 50), 32, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
		var pct := 100.0 * float(r["hp_left"]) / maxf(1.0, float(r["hp_max"]))
		var bar_bg := ColorRect.new()
		bar_bg.color = Color(0.15, 0.05, 0.05)
		card.add_child(bar_bg)
		UiKit.place(bar_bg, card, Rect2(20, 62, 920, 28))
		var bar := ColorRect.new()
		bar.color = Color(0.95, 0.3, 0.25)
		card.add_child(bar)
		UiKit.place(bar, card, Rect2(20, 62, 920 * pct / 100.0, 28))
		var state_text := ""
		match String(r["state"]):
			"active":
				state_text = I18n.t("raid.hp_and_time", {"pct": "%.1f" % pct, "hours": int(r["seconds_left"]) / 3600})
			"killed":
				state_text = I18n.t("raid.killed")
			_:
				state_text = I18n.t("raid.expired", {"pct": "%.1f" % (100.0 - pct)})
		UiKit.label(card, state_text, Rect2(20, 96, 920, 44), 26)
		var mine_text := I18n.t("raid.my_damage", {"damage": Art.format_number(int(r["my_damage"])), "rank": _raid_rank(r)}) if int(r["my_damage"]) > 0 else I18n.t("raid.my_damage_none")
		UiKit.label(card, mine_text, Rect2(20, 140, 560, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8))
		var rid := String(r["raid_id"])
		if bool(r["claimable"]):
			var claim := UiKit.button(card, I18n.t("raid.claim"), Rect2(620, 150, 320, 86), 32, "primary")
			claim.pressed.connect(_on_raid_claim.bind(rid))
		elif String(r["state"]) == "active":
			UiKit.label(card, I18n.t("raid.attempts", {"n": free_left}), Rect2(20, 190, 560, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7))
			if free_left > 0:
				var fight := UiKit.button(card, I18n.t("raid.fight"), Rect2(620, 150, 320, 86), 32, "primary")
				fight.pressed.connect(_on_raid_fight.bind(rid, false))
			else:
				var more := UiKit.button(card, I18n.t("raid.fight_gems", {"n": int(att.get("extra_gems", 10))}), Rect2(620, 150, 320, 86), 26, "selected")
				more.disabled = extra_left <= 0 or PlayerData.gems() < int(att.get("extra_gems", 10))
				more.pressed.connect(_on_raid_fight.bind(rid, true))
		y += 262.0
	var any_group := false
	for g in ["party", "guild"]:
		var info = s.get(g)
		if info == null:
			continue
		any_group = true
		if groups_with_raid.has(g) or y > 640:
			continue
		var n := (info["members"] as Array).size()
		var b := UiKit.button(box, I18n.t("raid.start_" + g, {"n": n}), Rect2(120, y + 10, 760, 96), 32, "primary")
		b.disabled = n < int(Balance.raid_config()["min_members"]) or PlayerData.highest("normal") < int(Balance.raid_config()["unlock_stage"])
		b.pressed.connect(_on_raid_start.bind(g))
		y += 116.0
	if not any_group:
		UiKit.label(box, I18n.t("raid.need_group"), Rect2(30, y + 10, 940, 120), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
	elif y <= 300.0 and raids.is_empty():
		UiKit.label(box, I18n.t("raid.need_members", {"n": int(Balance.raid_config()["min_members"]), "stage": int(Balance.raid_config()["unlock_stage"])}),
			Rect2(30, y + 10, 940, 100), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)


func _raid_rank(r: Dictionary) -> int:
	var board: Array = r.get("board", [])
	for i in board.size():
		if bool(board[i].get("me", false)):
			return i + 1
	return board.size() + 1


func _on_raid_start(group: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.social_action("/api/v1/raids/start", {"group": group})
	_busy = false
	_open_events()
	_show_error(err)


func _on_raid_fight(raid_id: String, use_gems: bool) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await GameFlow.request_raid(raid_id, use_gems)
	_busy = false
	if err != "":
		_close_sheet()
		_show_error(err)
		_refresh()


func _on_raid_claim(raid_id: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.social_action("/api/v1/raids/claim", {"raid_id": raid_id})
	_busy = false
	if err == "":
		Sfx.play("kill_chest")
	_open_events()
	_show_error(err)


func _on_challenge() -> void:
	if _busy:
		return
	_busy = true
	var err: String = await GameFlow.request_challenge()
	_busy = false
	if err != "":
		_close_sheet()
		_show_error(err)
		_refresh()


# --- 背包 -----------------------------------------------------------------

func _open_backpack(opened_text := "") -> void:
	_close_sheet()
	_sheet = _make_sheet(I18n.t("lobby.backpack"))
	UiKit.label(_sheet, I18n.t("lobby.gold", {"gold": Art.format_number(PlayerData.gold())}) + "    " + I18n.t("lobby.gems", {"gems": Art.format_number(PlayerData.gems())}),
		Rect2(60, 290, 960, 50), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)
	# 武器欄：全部武器的等級、碎片（未擁有的顯示收集進度）
	UiKit.label(_sheet, I18n.t("backpack.weapons"), Rect2(60, 350, 960, 48), 32)
	var i := 0
	for id in WeaponDB.ORDER:
		var col := i % 2
		var row := i / 2
		var cell := UiKit.panel(_sheet, Rect2(40 + col * 506, 404 + row * 96, 494, 88))
		UiKit.label(cell, I18n.t(WeaponDB.name_key(id)) + "  " + I18n.t("rarity." + WeaponDB.rarity(id)), Rect2(16, 2, 470, 44), 28, HORIZONTAL_ALIGNMENT_LEFT, WeaponDB.rarity_color(id))
		var level := PlayerData.weapon_level(id)
		var sub := I18n.t("backpack.weapon_owned", {"level": level, "shards": PlayerData.weapon_shards(id)}) if level > 0 \
			else I18n.t("lobby.weapon_collect", {"have": PlayerData.weapon_shards(id), "need": Balance.weapon_unlock_shards(id)})
		UiKit.label(cell, sub, Rect2(16, 44, 470, 40), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75))
		i += 1
	# 道具（寶箱等）
	var y := 404.0 + 5 * 96 + 14
	UiKit.label(_sheet, I18n.t("backpack.items"), Rect2(60, y, 960, 48), 32)
	y += 54
	var items := PlayerData.items()
	if items.is_empty():
		UiKit.label(_sheet, I18n.t("backpack.empty"), Rect2(60, y, 960, 60), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6))
		y += 70
	for item in items:
		var row := UiKit.panel(_sheet, Rect2(40, y, 1000, 100))
		var c := SkillDB.rarity_color(String(Balance.item_info(String(item)).get("rarity", "green")))
		UiKit.label(row, I18n.t("item.%s.name" % item) + "  ×" + str(int(items[item])), Rect2(20, 4, 640, 50), 32, HORIZONTAL_ALIGNMENT_LEFT, c)
		UiKit.label(row, I18n.t("item.%s.desc" % item), Rect2(20, 54, 640, 40), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7), true)
		var b := UiKit.button(row, I18n.t("backpack.open"), Rect2(700, 10, 280, 80), 32, "primary")
		b.disabled = not AccountService.can_progress()
		b.pressed.connect(_on_open_item.bind(String(item)))
		y += 110
	if opened_text != "":
		UiKit.label(_sheet, opened_text, Rect2(60, y + 10, 960, 160), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)


func _on_open_item(item: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.open_item(item)
	_busy = false
	_show_error(err)
	var text := ""
	if err == "":
		Sfx.play("kill_chest")
		var r: Dictionary = AccountService.last_open
		var parts: Array[String] = [I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r.get("gold", 0)))})]
		var shards: Dictionary = r.get("shards", {})
		for w in shards:
			parts.append(I18n.t("lobby.reward_shards", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(shards[w])}))
		for w in r.get("new_weapons", []):
			parts.append(I18n.t("battle.weapon_obtained", {"weapon": I18n.t(WeaponDB.name_key(String(w)))}))
		text = I18n.t("backpack.opened", {"list": I18n.t("common.list_separator").join(parts)})
	_open_backpack(text)
	_refresh()


func _on_buy(slot: String) -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.buy(slot)
	_busy = false
	_show_error(err)
	if err == "":
		Sfx.play("coin")
	_open_shop()
	_refresh()


# --- 社交 -----------------------------------------------------------------

func _open_social() -> void:
	_close_sheet()
	var sheet := SocialSheet.new()
	add_child(sheet)
	_sheet = sheet


# --- 設定 -----------------------------------------------------------------

func _open_settings() -> void:
	_close_sheet()
	_sheet = _make_sheet(I18n.t("lobby.settings"))
	var lang := UiKit.button(_sheet, I18n.t("settings.language", {"name": I18n.locale_info()["native"]}), Rect2(80, 300, 920, 70), 30, "secondary")
	lang.pressed.connect(func() -> void: add_child(LanguagePicker.new()))
	_volume_row(388, "settings.sfx", "sfx_volume", Settings.sfx_volume)
	_volume_row(536, "settings.music", "music_volume", Settings.music_volume)
	_toggle_row(688, "settings.shake", "screen_shake", Settings.screen_shake)
	_toggle_row(792, "settings.numbers", "damage_numbers", Settings.damage_numbers)
	_toggle_row(896, "settings.vibration", "vibration", Settings.vibration)
	# 帳號：訪客可以綁定 Google，換手機時用 Google 登入拿回進度
	UiKit.label(_sheet, I18n.t("settings.account"), Rect2(80, 1010, 920, 56), 36)
	var linked: bool = AccountService.google_linked()
	UiKit.label(_sheet, I18n.t("settings.google_linked") if linked else I18n.t("settings.guest_account"), Rect2(80, 1066, 920, 90), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.75), true)
	var bind := UiKit.button(_sheet, I18n.t("settings.link_google"), Rect2(80, 1162, 920, 90), 32, "primary")
	bind.disabled = linked or not AccountService.is_online()
	bind.pressed.connect(_on_link_google)
	if not AccountService.is_online() and not linked:
		UiKit.label(_sheet, I18n.t("social.needs_server"), Rect2(80, 1256, 920, 60), 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true)
	var del := UiKit.button(_sheet, I18n.t("settings.delete_account"), Rect2(80, 1330, 920, 80), 28, "secondary")
	(del.get_node("Text") as Label).add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	del.disabled = not AccountService.can_progress()
	del.pressed.connect(_confirm_delete.bind(1))
	UiKit.label(_sheet, I18n.t("app.version", {"version": GameConfig.VERSION}), Rect2(80, 1620, 920, 50), 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.4))


func _volume_row(y: float, key: String, setting: String, value: float) -> void:
	UiKit.label(_sheet, I18n.t(key), Rect2(80, y, 920, 52), 34)
	var levels := [0.0, 0.25, 0.5, 0.75, 1.0]
	for i in levels.size():
		var b := UiKit.button(_sheet, str(int(levels[i] * 100)) + "%", Rect2(80 + i * 186, y + 56, 170, 84), 30,
			"selected" if is_equal_approx(value, levels[i]) else "secondary")
		b.pressed.connect(func() -> void:
			Settings.set_value(setting, levels[i])
			Sfx.play("ui_click")
			_open_settings())


## 刪除帳號要按兩次確認；刪掉後伺服器上的存檔、好友、公會資料都會清掉，回到登入畫面。
func _confirm_delete(step: int) -> void:
	_close_sheet()
	_sheet = _make_sheet(I18n.t("settings.delete_account"))
	UiKit.label(_sheet, I18n.t("settings.delete_warn" if step == 1 else "settings.delete_warn2"), Rect2(80, 360, 920, 400), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.6), true)
	var yes := UiKit.button(_sheet, I18n.t("settings.delete_yes" if step == 1 else "settings.delete_final"), Rect2(140, 820, 800, 120), 38, "primary")
	yes.pressed.connect(func() -> void:
		if step == 1:
			_confirm_delete(2)
		else:
			_do_delete())
	var no := UiKit.button(_sheet, I18n.t("settings.delete_no"), Rect2(140, 970, 800, 120), 38, "secondary")
	no.pressed.connect(_open_settings)


func _do_delete() -> void:
	if _busy:
		return
	_busy = true
	var err: String = await AccountService.delete_account()
	_busy = false
	if err != "":
		_close_sheet()
		_show_error(err)
		return
	GameFlow.goto_login()


func _on_link_google() -> void:
	if _busy:
		return
	if not GoogleSignIn.available():
		_close_sheet()
		_show_error("google_unavailable")
		return
	_busy = true
	var err: String = await AccountService.login_google(PlayerData.nickname())
	_busy = false
	_close_sheet()
	_show_error(err)
	_refresh()


func _toggle_row(y: float, key: String, setting: String, value: bool) -> void:
	UiKit.label(_sheet, I18n.t(key), Rect2(80, y, 600, 96), 34, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	var b := UiKit.button(_sheet, I18n.t("settings.on") if value else I18n.t("settings.off"), Rect2(700, y + 6, 300, 84), 32,
		"primary" if value else "secondary")
	b.pressed.connect(func() -> void:
		Settings.set_value(setting, not value)
		if setting == "vibration" and not value:
			Settings.vibrate(60)
		_open_settings())


## Android 返回鍵：有開著的分頁就關掉；沒有就問要不要離開遊戲。
func handle_back() -> void:
	for c in get_children():
		if c is LanguagePicker:
			c.queue_free()
			return
	if _sheet and is_instance_valid(_sheet):
		if _sheet.has_signal("closed"):
			_sheet.emit_signal("closed")
		_close_sheet()
		return
	if OS.has_feature("web"):
		return  # 網頁版：關掉分頁就是離開，不顯示「離開遊戲」（按了也關不掉瀏覽器分頁）
	_sheet = _make_sheet(I18n.t("lobby.quit_title"))
	var quit := UiKit.button(_sheet, I18n.t("lobby.quit_yes"), Rect2(140, 760, 800, 120), 40, "secondary")
	quit.pressed.connect(func() -> void: get_tree().quit())
	var stay := UiKit.button(_sheet, I18n.t("lobby.quit_no"), Rect2(140, 600, 800, 120), 40, "primary")
	stay.pressed.connect(_close_sheet)


func _make_sheet(title: String) -> Control:
	var sheet := ColorRect.new()
	sheet.color = Color(0.02, 0.03, 0.08, 0.96)
	sheet.position = Vector2.ZERO
	sheet.size = GameConfig.SCREEN_SIZE
	add_child(sheet)
	UiKit.label(sheet, title, Rect2(40, 180, 1000, 110), 72, HORIZONTAL_ALIGNMENT_CENTER)
	var close := UiKit.button(sheet, I18n.t("common.close"), Rect2(340, 1700, 400, 130), 44, "secondary")
	close.pressed.connect(_close_sheet)
	return sheet


func _close_sheet() -> void:
	if _sheet and is_instance_valid(_sheet):
		_sheet.queue_free()
	_sheet = null
