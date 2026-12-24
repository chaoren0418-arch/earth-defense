extends LobbyPage
## 活動分頁，四個子分頁：
## 副本（金幣、碎片、寵物蛋、裝備，每天各 2 次，不花體力）、挑戰大廳（每週換規則，4 個難度，
## 打到 20/40/60/80/100% 各領一次挑戰券）、每日挑戰（單人）、團隊討伐（伺服器計算）。

const SUBS := ["dungeons", "hall", "daily", "raid"]
const DUNGEON_COLORS := {"gold": Color(1.0, 0.82, 0.3), "shard": Color(0.6, 0.75, 1.0), "egg": Color(0.6, 0.95, 0.55), "gear": Color(0.95, 0.6, 0.4)}

var sub := "dungeons"
var _tabs: Dictionary = {}
var _box: Control


func build() -> void:
	_tabs = sub_tabs(SUBS, 10, _pick, "events.tab_")
	_box = Control.new()
	_box.position = Vector2(0, 110)
	_box.size = Vector2(1080, 1450)
	add_child(_box)


func _pick(id: String) -> void:
	sub = id
	refresh()


func refresh() -> void:
	mark_tabs(_tabs, sub)
	clear(_box)
	match sub:
		"dungeons":
			_draw_dungeons()
		"hall":
			_draw_hall()
		"daily":
			_draw_daily()
		_:
			_draw_raid()


func _can() -> bool:
	return not lobby.busy and AccountService.can_progress()


func _start(kind: String, key: String) -> void:
	if lobby.busy:
		return
	lobby.busy = true
	var err: String = await GameFlow.request_mode(kind, key)
	lobby.busy = false
	if err != "" and is_inside_tree():
		lobby.show_error(err)
		lobby.refresh()


# --- 副本 ---

func _draw_dungeons() -> void:
	var day := Rules.today()
	var lv := Meta.dungeon_level(PlayerData.profile)
	var conf: Dictionary = Balance.config()["dungeons"]
	InfoKit.chips(_box, [["home_dungeons", I18n.t("dungeon.level", {"n": lv}), UiKit.COLOR_YELLOW]], Rect2(0, 0, 1080, 72), InfoKit.KEY, "center")
	InfoKit.info_button(_box, Rect2(980, 0, 72, 72), I18n.t("events.tab_dungeons"),
		[I18n.t("dungeon.info1", {"n": int(conf["attempts"])}), I18n.t("dungeon.info2"), I18n.t("dungeon.info3"), I18n.t("dungeon.info4")])
	var ids := ["gold", "shard", "egg", "gear"]
	var tricks := {"gold": "icon_velocity", "shard": "mech_regen", "egg": "mech_enrage", "gear": "equip_armor_blue"}
	for i in ids.size():
		var id := String(ids[i])
		var card := UiKit.panel(_box, Rect2(24, 80 + i * 330, 1032, 316))
		var color: Color = DUNGEON_COLORS[id]
		var unlocked := Meta.dungeon_unlocked(PlayerData.profile, id)
		# 0.12.6：卡片上放這個副本的關主（第十二批 E），沒有圖才用副本圖示
		var boss := UiKit.icon(card, "dungeon_boss_" + id if Art.texture("dungeon_boss_" + id) else "dungeon_" + id, Rect2(14, 24, 268, 268), color)
		InfoKit.big(card, I18n.t("dungeon.%s.name" % id), Rect2(300, 14, 390, 68), 52, color, HORIZONTAL_ALIGNMENT_LEFT)
		InfoKit.chips(card, [[tricks[id], I18n.t("dungeon.%s.trick" % id, InfoKit.mech_params("regen") if id == "shard" else {}), InfoKit.MECH_TEXT]], Rect2(300, 86, 390, 60), InfoKit.NUM)
		InfoKit.slots(card, _dungeon_rewards(id), Rect2(300, 154, 390, 146), 22.0, "left", 34)
		if not unlocked:
			boss.modulate = Color(0.45, 0.45, 0.55)
			InfoKit.lock(card, InfoKit.unlock_text(int(conf["unlock_stage"][id])), Rect2(690, 120, 326, 76), InfoKit.NUM)
			continue
		var left := Meta.dungeons_left(PlayerData.profile, id, day)
		InfoKit.big(card, InfoKit.uses_left(left), Rect2(700, 44, 304, 62), 44, UiKit.COLOR_ENERGY if left > 0 else UiKit.COLOR_TEXT_DIM)
		var b := UiKit.button(card, I18n.t("dungeon.start"), Rect2(700, 122, 304, 150), 56, "confirm")
		Sfx.tag(b, "ui_start")
		b.disabled = left <= 0 or not _can()
		b.pressed.connect(_start.bind("dungeon", id))


## 副本獎勵格：寵物蛋和裝備分「一半」「打完」兩格。
func _dungeon_rewards(id: String) -> Array:
	var prev := Meta.dungeon_reward_preview(PlayerData.profile, id)
	var half := I18n.t("dungeon.half")
	var full := I18n.t("dungeon.full")
	match id:
		"gold":
			return [["icon_gold", Art.format_number(int(prev["gold"])), "gold"]]
		"shard":
			return [["s:" + PlayerData.selected_weapon(), "×%d" % int(prev["shards"]), "green"]]
		"egg":
			return [["item_egg_common", half, "green"], ["item_egg_rare", full, "blue"]]
	var g: Dictionary = Balance.config()["dungeons"]["reward"]["gear"]
	return [["item_gear", "%s×%d" % [half, int(g["pieces_half"])], "green"], ["item_gear", "%s×%d" % [full, int(g["pieces_full"])], "blue"]]


# --- 挑戰大廳 ---

func _draw_hall() -> void:
	var c: Dictionary = Balance.config()["challenge_hall"]
	if not Meta.hall_unlocked(PlayerData.profile):
		_locked_page("home_hall", int(c["unlock_stage"]))
		return
	var week := Meta.week_of(Rules.today())
	var h := Meta.hall_state(PlayerData.profile, week)
	InfoKit.timer(_box, Rules.seconds_to_weekly_reset(AccountService.now_unix()), Rect2(0, 0, 1080, 72), 44)
	InfoKit.info_button(_box, Rect2(980, 0, 72, 72), I18n.t("events.tab_hall"), [I18n.t("hall.info1"), I18n.t("hall.info2"), I18n.t("hall.info3")])
	var tiers: Array = c["tiers"]
	var ms := Meta.ints(c["milestones"])
	var tier_colors := [SkillDB.rarity_color("green"), SkillDB.rarity_color("blue"), SkillDB.rarity_color("purple"), SkillDB.rarity_color("gold")]
	for i in tiers.size():
		var tid := String(tiers[i]["id"])
		var card := UiKit.panel(_box, Rect2(24, 86 + i * 336, 1032, 326))
		InfoKit.big(card, I18n.t("hall.tier_%s" % tid), Rect2(24, 24, 140, 76), 54, tier_colors[i], HORIZONTAL_ALIGNMENT_LEFT)
		var params := Meta.hall_params(PlayerData.profile, tid, week)
		var line: Array = [["ui_hp", I18n.t("hall.hp", {"x": "×" + str(snappedf(float(tiers[i]["hp_x"]), 0.1))}), InfoKit.RED]]
		for m in params.get("mechanics", []):
			line.append(["x:" + String(m), I18n.t("mechanic.%s.name" % String(m)), InfoKit.MECH_TEXT])
		InfoKit.chips(card, line, Rect2(176, 32, 592, 60), 38, "left", 22.0)
		var best := int(h["best"].get(tid, 0))
		var st := UiKit.button(card, I18n.t("hall.start"), Rect2(780, 14, 228, 106), 48, "confirm")
		Sfx.tag(st, "ui_start")
		st.disabled = not _can()
		st.pressed.connect(_start.bind("hall", tid))
		InfoKit.bar(card, Rect2(24, 122, 984, 38), best / 100.0, tier_colors[i], I18n.t("hall.best", {"n": best}), 32)
		# 5 個領獎點平均排開（0.13：100% 那格不再超出右邊）
		var got: Array = Meta.ints(h["claimed"].get(tid, []))
		for k in ms.size():
			var m := int(ms[k])
			var r := Meta.hall_reward(tid, m)
			var claimed := got.has(m)
			var able := best >= m and not claimed
			var b := UiKit.button(card, "", Rect2(24 + k * 199, 166, 188, 154), 30, "yellow" if able else "secondary")
			var rows: Array = [[["", "%d%%" % m, UiKit.COLOR_YELLOW if able else Color(0.9, 0.93, 1.0)]]]
			if claimed:
				rows.append([["ui_check", I18n.t("hall.claimed"), InfoKit.GREEN]])
			else:
				rows.append([["icon_ticket", Art.format_price(int(r["tickets"]))]])
				if int(r["gems"]) > 0:
					rows.append([["icon_gem", Art.format_price(int(r["gems"]))]])
			InfoKit.face(b, rows, "%d%%" % m, 32, 42.0)
			b.disabled = not able or not _can()
			UiKit.set_claimable(b, able)
			b.pressed.connect(func() -> void:
				var err: String = await lobby.act(func() -> String: return await AccountService.meta("hall_claim", {"tier": tid, "milestone": m}), "claim")
				if err == "":
					RewardPopup.open(self, r))


## 整頁還沒解鎖：暗掉的圖＋鎖頭＋「第 N 關解鎖」。
func _locked_page(art: String, unlock: int) -> void:
	UiKit.icon(_box, art, Rect2(380, 300, 320, 320)).modulate = Color(0.45, 0.45, 0.55)
	InfoKit.lock(_box, InfoKit.unlock_text(unlock), Rect2(140, 660, 800, 100), 60)


# --- 每日挑戰（單人） ---

func _draw_daily() -> void:
	var info := PlayerData.challenge_today()
	if info.is_empty():
		_locked_page("home_daily", int(Balance.challenge_config()["unlock_stage"]))
		return
	var box := UiKit.panel(_box, Rect2(24, 0, 1032, 1110))
	var lay: Dictionary = Balance.layouts()[String(info["layout"])]
	InfoKit.big(box, I18n.t("challenge.title"), Rect2(30, 18, 420, 80), 58, UiKit.COLOR_GEM, HORIZONTAL_ALIGNMENT_LEFT)
	InfoKit.timer(box, Rules.seconds_to_daily_reset(AccountService.now_unix()), Rect2(450, 24, 460, 70), 42, "right")
	InfoKit.info_button(box, Rect2(930, 24, 72, 72), I18n.t("challenge.title"), [I18n.t("challenge.info1"), I18n.t("challenge.info2"), I18n.t("challenge.info3")])
	var need := Balance.recommended_power(int(info["stage"]), "normal")
	var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
	InfoKit.chips(box, [["m:%d:normal" % int(info["stage"]), I18n.t("home.chains", {"n": (lay["tracks"] as Array).size()})]], Rect2(40, 124, 420, 84), 48)
	InfoKit.chips(box, [["ui_power", I18n.t("home.power", {"n": roundi(mine)}), InfoKit.GREEN if mine >= need - 0.5 else InfoKit.RED], ["", I18n.t("home.power_need", {"n": roundi(need)})]], Rect2(470, 130, 532, 72), 42, "right", 26.0)
	InfoKit.mech_row(box, info["mechanics"], Rect2(30, 236, 972, 176))
	InfoKit.big(box, I18n.t("stage.clear_reward"), Rect2(0, 440, 1032, 70), 50, UiKit.COLOR_GOLD)
	InfoKit.slots(box, InfoKit.rewards(info["rewards"]), Rect2(20, 524, 992, 230), 40.0, "center", 46)
	var done := PlayerData.challenge_done_today()
	if done:
		InfoKit.chips(box, [["ui_check", I18n.t("challenge.done_today"), InfoKit.GREEN]], Rect2(0, 790, 1032, 72), 48, "center")
	elif not AccountService.can_progress():
		InfoKit.chips(box, [["ui_offline", I18n.t("error.offline_challenge"), InfoKit.RED]], Rect2(0, 790, 1032, 72), 44, "center")
	var start := UiKit.button(box, I18n.t("challenge.start"), Rect2(166, 884, 700, 170), 64, "confirm")
	Sfx.tag(start, "ui_start")
	start.pressed.connect(_on_challenge)
	start.disabled = done or not _can()


func _on_challenge() -> void:
	if lobby.busy:
		return
	lobby.busy = true
	var err: String = await GameFlow.request_challenge()
	lobby.busy = false
	if err != "" and is_inside_tree():
		lobby.show_error(err)
		lobby.refresh()


# --- 團隊討伐（伺服器計算） ---

func _draw_raid() -> void:
	var raid := UiKit.panel(_box, Rect2(24, 0, 1032, 1430))
	# 0.12.6：上方的討伐橫幅（第十二批 F `raid_banner`），沒有圖就照舊只寫標題
	if Art.texture("raid_banner"):
		InfoKit.wide(raid, "raid_banner", Rect2(216, -10, 600, 144))
	var tl := UiKit.label(raid, I18n.t("raid.title"), Rect2(296, 22, 440, 76), 50, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	UiKit.style_title(tl, 50, "gold")
	InfoKit.info_button(raid, Rect2(930, 24, 72, 72), I18n.t("raid.title"), [I18n.t("raid.info1"), I18n.t("raid.info2"), I18n.t("raid.info3")])
	# 三張圖說明玩法：組隊 → 一起打 → 分獎勵
	InfoKit.chips(raid, [["home_social", I18n.t("raid.step1")], ["to", ""], ["home_raid", I18n.t("raid.step2")], ["to", ""], ["hall_trophy", I18n.t("raid.step3")]], Rect2(20, 148, 992, 76), 42, "center", 20.0)
	_draw_raid_lineup(raid)
	if not AccountService.is_online():
		InfoKit.offline(raid, Rect2(60, 560, 912, 520), refresh)
		return
	var box := _box
	var err: String = await AccountService.refresh_social()
	if not is_instance_valid(raid) or box != _box or sub != "raid":
		return
	if err != "":
		UiKit.label(raid, I18n.t("error." + err), Rect2(30, 560, 970, 120), 44, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER, true)
		return
	_draw_raids(raid, AccountService.social)


## 討伐清單：進行中或可以領獎的討伐各一張卡；有隊伍或公會但沒有討伐時給「開始討伐」。
func _draw_raids(box: Control, s: Dictionary) -> void:
	var y := 470.0
	var raids: Array = s.get("raids", [])
	var att: Dictionary = s.get("attempts", {})
	var free_left := maxi(0, int(att.get("free", 3)) - int(att.get("used", 0)))
	var extra_left := maxi(0, int(att.get("free", 3)) + int(att.get("extra_max", 3)) - int(att.get("used", 0)) - free_left)
	var groups_with_raid := {}
	for r in raids:
		if String(r["state"]) == "active":
			groups_with_raid[String(r["group"])] = true
		if y > 900:
			break
		_raid_card(box, r, y, att, free_left, extra_left)
		y += 336.0
	var any_group := false
	for g in ["party", "guild"]:
		var info = s.get(g)
		if info == null:
			continue
		any_group = true
		if groups_with_raid.has(g) or y > 1240:
			continue
		var n := (info["members"] as Array).size()
		var need_n := int(Balance.raid_config()["min_members"])
		var need_stage := int(Balance.raid_config()["unlock_stage"])
		var b := UiKit.button(box, "", Rect2(130, y + 10, 770, 130), 52, "confirm")
		var text := I18n.t("raid.start_" + g)
		InfoKit.face(b, [["home_raid", text], ["home_social", str(n)]], text, 52, 84.0)
		b.disabled = n < need_n or PlayerData.highest("normal") < need_stage
		b.pressed.connect(_on_raid_start.bind(g))
		y += 146.0
		# 不能開始的原因寫一句：關卡還沒到，或人數不夠
		if PlayerData.highest("normal") < need_stage:
			InfoKit.lock(box, InfoKit.unlock_text(need_stage), Rect2(130, y, 770, 60), 42)
			y += 70.0
		elif n < need_n:
			InfoKit.big(box, I18n.t("raid.need_members", {"n": need_n}), Rect2(130, y, 770, 60), 42, InfoKit.RED)
			y += 70.0
	if not any_group:
		InfoKit.big(box, I18n.t("raid.need_group"), Rect2(30, y + 60, 970, 80), 54, UiKit.COLOR_TEXT_DIM)
		var go := UiKit.button(box, "", Rect2(230, y + 170, 570, 140), 52, "confirm")
		InfoKit.face(go, [["home_social", I18n.t("raid.to_social")]], I18n.t("raid.to_social"), 54, 84.0)
		go.pressed.connect(func() -> void:
			lobby.open_social()
			lobby._sheet.tab = "party")


## 一場討伐一張卡：巨獸圖、名字、血條、剩多久、我的傷害、按鈕。
func _raid_card(box: Control, r: Dictionary, y: float, att: Dictionary, free_left: int, extra_left: int) -> void:
	var card := UiKit.panel(box, Rect2(20, y, 990, 322))
	var state := String(r["state"])
	var bid := String(Balance.raid_boss(String(r["raid_id"])).get("id", ""))
	var x := 24.0
	if bid != "":
		# 第二階段換變身後的圖
		UiKit.icon(card, "raid_boss_%s%s" % [bid, "_p2" if int(r["phase"]) >= 2 else ""], Rect2(10, 16, 230, 230), Color(1.0, 0.5, 0.4))
		x = 256.0
	var title := I18n.t("raid.boss.%s.name" % bid) if bid != "" else I18n.t("raid.title")
	InfoKit.chips(card, [["", title, UiKit.COLOR_GOLD], ["", "Lv %d" % int(r["level"]), UiKit.COLOR_YELLOW], ["home_social", I18n.t("raid.group_" + String(r["group"]))]], Rect2(x, 10, 970 - x, 66), 44, "left", 22.0)
	if int(r["phase"]) >= 2 and state == "active":
		InfoKit.tag(card, I18n.t("raid.phase2"), Rect2(30, 240, 190, 56), 34)
	var pct := 100.0 * float(r["hp_left"]) / maxf(1.0, float(r["hp_max"]))
	InfoKit.bar(card, Rect2(x, 84, 970 - x, 48), pct / 100.0, Color(0.95, 0.3, 0.25), "%.1f%%" % pct, 36)
	match state:
		"active":
			InfoKit.chips(card, [["ui_time", I18n.t("raid.hours", {"n": int(r["seconds_left"]) / 3600}), UiKit.COLOR_YELLOW], ["", InfoKit.uses_left(free_left), UiKit.COLOR_ENERGY if free_left > 0 else UiKit.COLOR_TEXT_DIM]], Rect2(x, 142, 970 - x, 58), 38)
		"killed":
			InfoKit.chips(card, [["ui_check", I18n.t("raid.killed"), InfoKit.GREEN]], Rect2(x, 142, 970 - x, 58), 42)
		_:
			InfoKit.chips(card, [["ui_time", I18n.t("raid.expired"), InfoKit.RED]], Rect2(x, 142, 970 - x, 58), 42)
	# 我的傷害和名次
	var rank := _raid_rank(r)
	var mine: Array = [["", I18n.t("raid.my_damage_none"), UiKit.COLOR_TEXT_DIM]]
	if int(r["my_damage"]) > 0:
		mine = [["raid_medal_%d" % rank if rank <= 3 else "", I18n.t("raid.rank", {"rank": rank}), UiKit.COLOR_YELLOW], ["", I18n.t("raid.mine", {"damage": Art.format_number(int(r["my_damage"]))})]]
	InfoKit.chips(card, mine, Rect2(x, 222, 640 - x, 72), 38, "left", 20.0)
	var rid := String(r["raid_id"])
	var rect := Rect2(660, 208, 310, 102)
	if bool(r["claimable"]):
		var claim := UiKit.button(card, I18n.t("raid.claim"), rect, 44, "yellow")
		UiKit.set_claimable(claim, true)
		claim.pressed.connect(_on_raid_claim.bind(rid))
	elif state == "active" and free_left > 0:
		var fight := UiKit.button(card, I18n.t("raid.fight"), rect, 50, "confirm")
		Sfx.tag(fight, "ui_start")
		fight.pressed.connect(_on_raid_fight.bind(rid, false))
	elif state == "active":
		var gems := int(att.get("extra_gems", 10))
		var more := UiKit.button(card, "", rect, 44, "yellow")
		InfoKit.face(more, [["", I18n.t("raid.fight_again")], ["icon_gem", str(gems)]], I18n.t("raid.fight_gems", {"n": gems}), 46, 66.0)
		more.disabled = extra_left <= 0 or PlayerData.gems() < gems
		more.pressed.connect(_on_raid_fight.bind(rid, true))


## 五隻輪替的巨獸（每場討伐由伺服器隨機分到其中一隻）。
func _draw_raid_lineup(box: Control) -> void:
	var bosses: Array = Balance.raid_config().get("bosses", [])
	for i in bosses.size():
		var bid := String(bosses[i]["id"])
		var x := 30.0 + i * 194.0
		UiKit.icon(box, "raid_boss_" + bid, Rect2(x + 12, 236, 170, 170), Color(1.0, 0.5, 0.4))
		UiKit.label(box, I18n.t("raid.boss.%s.name" % bid), Rect2(x, 404, 194, 48), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)


func _raid_rank(r: Dictionary) -> int:
	var board: Array = r.get("board", [])
	for i in board.size():
		if bool(board[i].get("me", false)):
			return i + 1
	return board.size() + 1


func _on_raid_start(group: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.social_action("/api/v1/raids/start", {"group": group}), "")
	if err == "":
		refresh()


func _on_raid_fight(raid_id: String, use_gems: bool) -> void:
	if lobby.busy:
		return
	lobby.busy = true
	var err: String = await GameFlow.request_raid(raid_id, use_gems)
	lobby.busy = false
	if err != "" and is_inside_tree():
		lobby.show_error(err)
		lobby.refresh()


func _on_raid_claim(raid_id: String) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.social_action("/api/v1/raids/claim", {"raid_id": raid_id}), "")
	if err == "":
		var got: Dictionary = (AccountService.last_social.get("reward", {}) as Dictionary).duplicate()
		got["new_weapons"] = AccountService.last_social.get("new_weapons", [])
		RewardPopup.open(self, got, "chest_epic" if String(got.get("outcome", "")) == "kill" else "chest_rare")
