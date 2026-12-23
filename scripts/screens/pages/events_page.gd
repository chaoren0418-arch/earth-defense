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
	UiKit.label(_box, I18n.t("dungeon.level_note", {"n": lv, "attempts": int(Balance.config()["dungeons"]["attempts"])}), Rect2(40, 0, 1000, 70), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW, true)
	var ids := ["gold", "shard", "egg", "gear"]
	for i in ids.size():
		var id := String(ids[i])
		var card := UiKit.panel(_box, Rect2(24, 80 + i * 330, 1032, 316))
		var color: Color = DUNGEON_COLORS[id]
		# 0.12.6：卡片上放這個副本的關主（第十二批 E），沒有圖才用副本圖示
		UiKit.icon(card, "dungeon_boss_" + id if Art.texture("dungeon_boss_" + id) else "dungeon_" + id, Rect2(10, 10, 240, 240), color)
		UiKit.label(card, I18n.t("dungeon.%s.name" % id), Rect2(260, 14, 500, 62), 42, HORIZONTAL_ALIGNMENT_LEFT, color)
		UiKit.label(card, I18n.t("dungeon.%s.desc" % id), Rect2(260, 78, 750, 70), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), true)
		var prev := Meta.dungeon_reward_preview(PlayerData.profile, id)
		var reward := ""
		match id:
			"gold":
				reward = I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(prev["gold"]))})
			"shard":
				reward = I18n.t("dungeon.reward_shards", {"n": int(prev["shards"])})
			"egg":
				reward = I18n.t("dungeon.reward_egg")
			"gear":
				reward = I18n.t("dungeon.reward_gear", {"n": int(prev["gear"])})
		UiKit.label(card, I18n.t("dungeon.full_reward", {"list": reward}), Rect2(260, 150, 750, 46), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
		var unlocked := Meta.dungeon_unlocked(PlayerData.profile, id)
		var left := Meta.dungeons_left(PlayerData.profile, id, day)
		var b := UiKit.button(card, I18n.t("dungeon.start"), Rect2(700, 208, 312, 92), 32, "confirm")
		if not unlocked:
			var need := int(Balance.config()["dungeons"]["unlock_stage"][id])
			UiKit.label(card, I18n.t("dungeon.locked", {"n": need}), Rect2(260, 220, 430, 70), 26, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_DANGER, true)
			b.disabled = true
			UiKit.lock_icon(card, Rect2(150, 150, 96, 96))
		else:
			UiKit.label(card, I18n.t("dungeon.left", {"n": left, "max": int(Balance.config()["dungeons"]["attempts"])}), Rect2(260, 220, 430, 70), 28, HORIZONTAL_ALIGNMENT_LEFT,
				UiKit.COLOR_ENERGY if left > 0 else UiKit.COLOR_TEXT_DIM)
			b.disabled = left <= 0 or not _can()
		b.pressed.connect(_start.bind("dungeon", id))


# --- 挑戰大廳 ---

func _draw_hall() -> void:
	var c: Dictionary = Balance.config()["challenge_hall"]
	if not Meta.hall_unlocked(PlayerData.profile):
		UiKit.label(_box, I18n.t("hall.locked", {"n": int(c["unlock_stage"])}), Rect2(40, 300, 1000, 120), 34, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER, true)
		return
	var week := Meta.week_of(Rules.today())
	var h := Meta.hall_state(PlayerData.profile, week)
	var left := Rules.seconds_to_weekly_reset(AccountService.now_unix())
	UiKit.label(_box, I18n.t("hall.note", {"days": left / 86400, "hours": (left / 3600) % 24}), Rect2(40, 0, 1000, 80), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW, true)
	var tiers: Array = c["tiers"]
	var ms := Meta.ints(c["milestones"])
	var tier_colors := [SkillDB.rarity_color("green"), SkillDB.rarity_color("blue"), SkillDB.rarity_color("purple"), SkillDB.rarity_color("gold")]
	for i in tiers.size():
		var tid := String(tiers[i]["id"])
		var card := UiKit.panel(_box, Rect2(24, 90 + i * 326, 1032, 316))
		UiKit.label(card, I18n.t("hall.tier_%s" % tid), Rect2(24, 10, 500, 60), 40, HORIZONTAL_ALIGNMENT_LEFT, tier_colors[i])
		var params := Meta.hall_params(PlayerData.profile, tid, week)
		var mechs: Array[String] = []
		for m in params.get("mechanics", []):
			mechs.append(I18n.t("mechanic.%s.name" % String(m)))
		UiKit.label(card, I18n.t("hall.rule", {"x": LobbyScreenFmt.mult(float(tiers[i]["hp_x"])), "list": I18n.t("common.list_separator").join(mechs)}), Rect2(24, 72, 700, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.65, 0.55))
		var best := int(h["best"].get(tid, 0))
		UiKit.label(card, I18n.t("hall.best", {"n": best}), Rect2(530, 14, 260, 50), 30, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GEM)
		var st := UiKit.button(card, I18n.t("hall.start"), Rect2(810, 10, 200, 100), 32, "confirm")
		st.disabled = not _can()
		st.pressed.connect(_start.bind("hall", tid))
		# 進度條和 5 個領獎點
		var bar := ColorRect.new()
		bar.color = Color(0.05, 0.07, 0.15)
		card.add_child(bar)
		UiKit.place(bar, card, Rect2(40, 150, 950, 18))
		var fill := ColorRect.new()
		fill.color = tier_colors[i]
		card.add_child(fill)
		UiKit.place(fill, card, Rect2(40, 150, 950 * best / 100.0, 18))
		var got: Array = Meta.ints(h["claimed"].get(tid, []))
		for k in ms.size():
			var m := int(ms[k])
			var r := Meta.hall_reward(tid, m)
			var x := 40.0 + 950.0 * m / 100.0 - 90.0
			var text := I18n.t("hall.ms_reward", {"n": int(r["tickets"])})
			if int(r["gems"]) > 0:
				text += "\n" + I18n.t("lobby.reward_gems", {"n": int(r["gems"])})
			var claimed := got.has(m)
			var b := UiKit.button(card, "%d%%\n%s" % [m, I18n.t("hall.claimed") if claimed else text], Rect2(x, 180, 176, 130), 20, "selected" if claimed else ("yellow" if best >= m else "secondary"))
			b.disabled = claimed or best < m or not _can()
			UiKit.set_claimable(b, not claimed and best >= m)
			b.pressed.connect(func() -> void:
				var err: String = await lobby.act(func() -> String: return await AccountService.meta("hall_claim", {"tier": tid, "milestone": m}), "kill_chest")
				if err == "":
					RewardPopup.open(self, r))


# --- 每日挑戰（單人） ---

func _draw_daily() -> void:
	var box := UiKit.panel(_box, Rect2(24, 0, 1032, 700))
	UiKit.label(box, I18n.t("challenge.title"), Rect2(30, 12, 970, 60), 42, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
	UiKit.label(box, I18n.t("challenge.desc"), Rect2(30, 72, 970, 96), 25, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), true)
	var info := PlayerData.challenge_today()
	var start := UiKit.button(box, I18n.t("challenge.start"), Rect2(216, 570, 600, 110), 40, "confirm")
	start.pressed.connect(_on_challenge)
	if info.is_empty():
		UiKit.label(box, I18n.t("challenge.locked", {"n": int(Balance.challenge_config()["unlock_stage"])}), Rect2(30, 200, 970, 80), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER, true)
		start.disabled = true
		return
	var lay: Dictionary = Balance.layouts()[String(info["layout"])]
	var parts: Array[String] = [I18n.t("stage.title", {"n": int(info["stage"])}), I18n.tn("lobby.stage_chains", (lay["tracks"] as Array).size())]
	if not (lay["rocks"] as Array).is_empty():
		parts.append(I18n.t("lobby.stage_rocks"))
	UiKit.label(box, I18n.t("common.list_separator").join(parts), Rect2(30, 176, 970, 52), 32, HORIZONTAL_ALIGNMENT_LEFT)
	var mechs: Array[String] = []
	for m in info["mechanics"]:
		mechs.append(I18n.t("mechanic.%s.name" % m))
	UiKit.label(box, I18n.t("lobby.stage_mechanics", {"list": I18n.t("common.list_separator").join(mechs)}), Rect2(30, 232, 970, 52), 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.65, 0.55))
	var r: Dictionary = info["rewards"]
	var rparts: Array[String] = [I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r["gold"]))}), I18n.t("lobby.reward_gems", {"n": int(r["gems"])})]
	for w in r["shards"]:
		rparts.append(I18n.t("lobby.reward_shards", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(r["shards"][w])}))
	UiKit.label(box, I18n.t("challenge.rewards", {"list": I18n.t("common.list_separator").join(rparts)}), Rect2(30, 290, 970, 90), 28, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD, true)
	var need := Balance.recommended_power(int(info["stage"]), "normal")
	var mine := Balance.power_level(PlayerData.turret_level(), maxi(1, PlayerData.weapon_level(PlayerData.selected_weapon())))
	UiKit.label(box, I18n.t("lobby.power", {"need": roundi(need), "mine": roundi(mine)}), Rect2(30, 388, 970, 44), 26, HORIZONTAL_ALIGNMENT_LEFT,
		UiKit.COLOR_ENERGY if mine >= need - 0.5 else UiKit.COLOR_DANGER)
	var state := I18n.t("challenge.done_today") if PlayerData.challenge_done_today() else I18n.t("challenge.reset_note")
	if not AccountService.can_progress():
		state = I18n.t("error.offline_challenge")
	UiKit.label(box, state, Rect2(30, 450, 970, 80), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
	start.disabled = PlayerData.challenge_done_today() or not _can()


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
	var raid := UiKit.panel(_box, Rect2(24, 0, 1032, 1000))
	# 0.12.6：上方的討伐橫幅（第十二批 F `raid_banner`），沒有圖就照舊只寫標題
	if Art.texture("raid_banner"):
		UiKit.icon(raid, "raid_banner", Rect2(216, -4, 600, 144))
		var tl := UiKit.label(raid, I18n.t("raid.title"), Rect2(316, 30, 400, 70), 40, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		UiKit.style_title(tl, 40, "gold")
	else:
		UiKit.label(raid, I18n.t("raid.title"), Rect2(30, 12, 970, 60), 42, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
	UiKit.label(raid, I18n.t("raid.desc"), Rect2(30, 136, 970, 84), 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), true)
	_draw_raid_lineup(raid)
	if not AccountService.is_online():
		UiKit.label(raid, I18n.t("social.needs_server"), Rect2(30, 430, 970, 140), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
		return
	var box := _box
	var err: String = await AccountService.refresh_social()
	if not is_instance_valid(raid) or box != _box or sub != "raid":
		return
	if err != "":
		UiKit.label(raid, I18n.t("error." + err), Rect2(30, 430, 970, 120), 30, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER, true)
		return
	_draw_raids(raid, AccountService.social)


## 討伐清單：進行中或可以領獎的討伐各一張卡；有隊伍或公會但沒有討伐時給「開始討伐」。
func _draw_raids(box: Control, s: Dictionary) -> void:
	var y := 420.0
	var raids: Array = s.get("raids", [])
	var att: Dictionary = s.get("attempts", {})
	var free_left := maxi(0, int(att.get("free", 3)) - int(att.get("used", 0)))
	var extra_left := maxi(0, int(att.get("free", 3)) + int(att.get("extra_max", 3)) - int(att.get("used", 0)) - free_left)
	var groups_with_raid := {}
	for r in raids:
		if String(r["state"]) == "active":
			groups_with_raid[String(r["group"])] = true
		if y > 720:
			break
		var card := UiKit.panel(box, Rect2(20, y, 990, 250))
		var group_name := I18n.t("raid.group_" + String(r["group"]))
		var boss: Dictionary = Balance.raid_boss(String(r["raid_id"]))
		var bid := String(boss.get("id", ""))
		var title := I18n.t("raid.card_title", {"group": group_name, "n": int(r["level"])})
		if bid != "":
			title = I18n.t("raid.card_title_boss", {"boss": I18n.t("raid.boss.%s.name" % bid), "title": title})
		UiKit.label(card, title + ("  " + I18n.t("raid.phase2") if int(r["phase"]) >= 2 and String(r["state"]) == "active" else ""),
			Rect2(20, 6, 800, 50), 30, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GOLD)
		if bid != "":
			# 0.12.6：卡片右上角放這隻巨獸（第二階段換變身後的圖）
			var art := "raid_boss_%s%s" % [bid, "_p2" if int(r["phase"]) >= 2 else ""]
			var ic := UiKit.icon(card, art, Rect2(820, -30, 160, 160), Color(1.0, 0.5, 0.4))
			ic.z_index = 1
		var pct := 100.0 * float(r["hp_left"]) / maxf(1.0, float(r["hp_max"]))
		var bar_bg := ColorRect.new()
		bar_bg.color = Color(0.15, 0.05, 0.05)
		card.add_child(bar_bg)
		UiKit.place(bar_bg, card, Rect2(20, 62, 790, 28))
		var bar := ColorRect.new()
		bar.color = Color(0.95, 0.3, 0.25)
		card.add_child(bar)
		UiKit.place(bar, card, Rect2(20, 62, 790 * pct / 100.0, 28))
		var state_text := ""
		match String(r["state"]):
			"active":
				state_text = I18n.t("raid.hp_and_time", {"pct": "%.1f" % pct, "hours": int(r["seconds_left"]) / 3600})
			"killed":
				state_text = I18n.t("raid.killed")
			_:
				state_text = I18n.t("raid.expired", {"pct": "%.1f" % (100.0 - pct)})
		UiKit.label(card, state_text, Rect2(20, 96, 950, 44), 26)
		var mine_text := I18n.t("raid.my_damage", {"damage": Art.format_number(int(r["my_damage"])), "rank": _raid_rank(r)}) if int(r["my_damage"]) > 0 else I18n.t("raid.my_damage_none")
		var rank := _raid_rank(r)
		var medal_w := 0.0
		if int(r["my_damage"]) > 0 and rank <= 3 and Art.texture("raid_medal_%d" % rank):
			UiKit.icon(card, "raid_medal_%d" % rank, Rect2(14, 136, 52, 52))
			medal_w = 56.0
		UiKit.label(card, mine_text, Rect2(20 + medal_w, 140, 580 - medal_w, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
		var rid := String(r["raid_id"])
		if bool(r["claimable"]):
			var claim := UiKit.button(card, I18n.t("raid.claim"), Rect2(640, 150, 330, 86), 32, "yellow")
			UiKit.set_claimable(claim, true)
			claim.pressed.connect(_on_raid_claim.bind(rid))
		elif String(r["state"]) == "active":
			UiKit.label(card, I18n.t("raid.attempts", {"n": free_left}), Rect2(20, 190, 580, 44), 24, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
			if free_left > 0:
				var fight := UiKit.button(card, I18n.t("raid.fight"), Rect2(640, 150, 330, 86), 32, "confirm")
				fight.pressed.connect(_on_raid_fight.bind(rid, false))
			else:
				var more := UiKit.button(card, I18n.t("raid.fight_gems", {"n": int(att.get("extra_gems", 10))}), Rect2(640, 150, 330, 86), 26, "yellow")
				more.disabled = extra_left <= 0 or PlayerData.gems() < int(att.get("extra_gems", 10))
				more.pressed.connect(_on_raid_fight.bind(rid, true))
		y += 262.0
	var any_group := false
	for g in ["party", "guild"]:
		var info = s.get(g)
		if info == null:
			continue
		any_group = true
		if groups_with_raid.has(g) or y > 860:
			continue
		var n := (info["members"] as Array).size()
		var b := UiKit.button(box, I18n.t("raid.start_" + g, {"n": n}), Rect2(130, y + 10, 770, 96), 32, "confirm")
		b.disabled = n < int(Balance.raid_config()["min_members"]) or PlayerData.highest("normal") < int(Balance.raid_config()["unlock_stage"])
		b.pressed.connect(_on_raid_start.bind(g))
		y += 116.0
	if not any_group:
		UiKit.label(box, I18n.t("raid.need_group"), Rect2(30, y + 10, 970, 120), 28, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
	elif y <= 540.0 and raids.is_empty():
		UiKit.label(box, I18n.t("raid.need_members", {"n": int(Balance.raid_config()["min_members"]), "stage": int(Balance.raid_config()["unlock_stage"])}),
			Rect2(30, y + 10, 970, 100), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)


## 五隻輪替的巨獸（每場討伐由伺服器隨機分到其中一隻）。
func _draw_raid_lineup(box: Control) -> void:
	var bosses: Array = Balance.raid_config().get("bosses", [])
	for i in bosses.size():
		var bid := String(bosses[i]["id"])
		var x := 30.0 + i * 194.0
		UiKit.icon(box, "raid_boss_" + bid, Rect2(x + 22, 222, 150, 150), Color(1.0, 0.5, 0.4))
		UiKit.label(box, I18n.t("raid.boss.%s.name" % bid), Rect2(x, 368, 194, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD)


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
	var err: String = await lobby.act(func() -> String: return await AccountService.social_action("/api/v1/raids/claim", {"raid_id": raid_id}), "ui_click")
	if err == "":
		var got: Dictionary = (AccountService.last_social.get("reward", {}) as Dictionary).duplicate()
		got["new_weapons"] = AccountService.last_social.get("new_weapons", [])
		RewardPopup.open(self, got, "chest_epic" if String(got.get("outcome", "")) == "kill" else "chest_rare")
