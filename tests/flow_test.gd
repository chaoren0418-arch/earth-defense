extends SceneTree
## 整個流程的無畫面測試：登入 → 大廳 → 戰鬥 → 結算 → 回大廳 → 升級。
##
## 離線：  godot --headless --fixed-fps 60 --script res://tests/flow_test.gd
## 連伺服器：先啟動 server/app.py，再設環境變數 EARTH_DEFENSE_SERVER=http://127.0.0.1:8787
## 通過時結束碼 0，失敗 1。

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[flow] %s %s" % ["OK  " if cond else "FAIL", what])
	if not cond:
		_failures.append(what)


func _wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func _scene() -> Node:
	return current_scene


func _wait_scene(scene_name: String, max_frames := 300) -> bool:
	for i in max_frames:
		await process_frame
		if current_scene and current_scene.name == scene_name:
			return true
	return false


func _run() -> void:
	var pd = root.get_node("PlayerData")
	var acc = root.get_node("AccountService")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	var settings = root.get_node("Settings")
	settings.tutorial = []  # 每次測試都當成第一次玩，新手提示要出現
	var expect_mode := "dev"
	if acc.server_url() != "":
		expect_mode = "offline" if OS.get_environment("EARTH_DEFENSE_EXPECT_OFFLINE") == "1" else "online"
	print("[flow] server=%s expect=%s" % [acc.server_url(), expect_mode])

	# 1. 登入畫面
	change_scene_to_file("res://scenes/login.tscn")
	_check(await _wait_scene("Login"), "登入畫面載入")
	await acc.login("測試指揮官")
	_check(acc.logged_in, "登入成功")
	_check(acc.mode == expect_mode, "模式正確（%s：%s）" % [acc.mode, acc.status_text()])
	_check(pd.nickname() == "測試指揮官", "暱稱已存")
	_check(pd.highest("normal") == 0 and pd.turret_level() == 1 and pd.owns("cannon") and pd.owns("scatter") and pd.owns("knives") and not pd.owns("twin"),
		"新帳號：第 1 關、砲台 Lv1、三把綠色初始武器")

	# 2. 大廳
	flow.goto_lobby()
	_check(await _wait_scene("Lobby"), "大廳載入")
	_check(not await acc.select_weapon("missile"), "還沒擁有的武器不能選")
	var lobby0 = current_scene
	flow.back()
	_check(lobby0._sheet != null and is_instance_valid(lobby0._sheet), "返回鍵：大廳問要不要離開")
	flow.back()
	await process_frame
	_check(lobby0._sheet == null, "返回鍵：再按一次關掉確認")

	if expect_mode == "offline":
		# 離線防作弊：沒過的關不能打、不能升級
		var r: Dictionary = await acc.begin_battle(1, "normal", "cannon")
		_check(not r["ok"] and r["error"] == "offline_new_stage", "離線時不能打新關卡")
		_check(await acc.upgrade_turret() == "offline", "離線時不能升級")
		_check(not acc.can_progress(), "離線時不能改變進度")
		var ch: Dictionary = await acc.begin_challenge("cannon")
		_check(not ch["ok"] and ch["error"] == "offline_challenge", "離線時不能打每日挑戰")
		_finish()
		return

	# 3. 戰鬥第 1 關（機器人玩家）
	var start: Dictionary = await acc.begin_battle(1, "normal", "cannon")
	_check(start["ok"], "開戰（%s）" % str(start))
	flow.start_battle(1)
	_check(await _wait_scene("Battle"), "戰鬥畫面載入")
	var battle = current_scene
	battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
	var gold_before: int = pd.gold()
	var shards_before: int = pd.weapon_shards(Balance.reward_weapon(1))
	await _wait_frames(3)
	_check(battle.hud.tip_text() != "", "第一次打第 1 關有新手提示（%s）" % battle.hud.tip_text())
	flow.back()
	_check(paused and battle.hud.primary_action() == "resume", "返回鍵：戰鬥中暫停")
	flow.back()
	_check(not paused, "返回鍵：暫停時繼續戰鬥")
	battle.handle_app_paused()
	_check(paused, "切到背景時自動暫停")
	battle.hud.press_primary()
	_check(String(root.get_node("Music").current).begins_with("battle_"), "戰鬥時播放戰鬥音樂")
	await _play(battle)
	_check(battle.is_cleared(), "機器人通過第 1 關（%.1f 秒，抽卡 %d 張）" % [battle.elapsed, battle.cards_drawn])
	_check(battle.cards_drawn > 0, "有打倒寶箱怪抽到卡")
	_check(pd.highest("normal") == 1, "存檔記錄通過第 1 關")
	var expect := Balance.stage_rewards(1, "normal", true, true, "cannon")
	_check(pd.gold() - gold_before == int(expect["gold"]), "首通金幣正確（%d）" % (pd.gold() - gold_before))
	var w1 := Balance.reward_weapon(1)
	_check(pd.weapon_shards(w1) - shards_before == int(expect["shards"][w1]), "首通碎片正確（%s +%d）" % [w1, int(expect["shards"][w1])])
	_check(battle.hud.primary_action() == "next", "結算畫面有「下一關」")
	var sfx = root.get_node("Sfx")
	_check((sfx.played_count.get("clear", 0) > 0 or root.get_node("Music").current_jingle != "") and sfx.played_count.get("hit_pierce", 0) > 0, "有播放命中與過關的聲音")

	_check(settings.tutorial_seen("battle_basics"), "新手提示看完後記錄下來")

	# 4. 回大廳、升級砲台
	battle.hud.lobby_requested.emit()
	_check(await _wait_scene("Lobby"), "從結算回到大廳")
	_check(root.get_node("Music").current == "lobby", "大廳播放大廳音樂")

	# 4a. 每日任務與七日登入（連線時由伺服器算，開發模式本機算）
	_check(await acc.refresh_missions() == "", "讀取任務")
	var daily: Array = acc.missions["daily"]
	var d_battle: Dictionary = {}
	for m in daily:
		if m["id"] == "d_battle":
			d_battle = m
	_check(int(d_battle.get("progress", 0)) == 1, "出戰任務記到 1 場")
	_check(int(pd.profile["stats"].get("kills", 0)) > 0, "擊殺數有記錄（%d）" % int(pd.profile["stats"].get("kills", 0)))
	_check(acc.missions_badge() >= 1, "大廳任務紅點（%d）" % acc.missions_badge())
	var gold_login: int = pd.gold()
	_check(await acc.claim_mission("login") == "" and pd.gold() > gold_login, "領第 1 天登入獎勵（+%d 金幣）" % (pd.gold() - gold_login))
	_check(await acc.claim_mission("login") == "already_claimed", "同一天不能再領登入獎勵")
	_check(await acc.claim_mission("daily", "d_battle") == "not_done", "還沒完成的任務不能領")
	_check(await acc.claim_mission("daily", "d_clear") == "not_done", "過關任務要 2 次")
	var cost := Balance.upgrade_cost(1)
	var gold_now: int = pd.gold()
	var err: String = await acc.upgrade_turret()
	_check(err == "" and pd.turret_level() == 2 and pd.gold() == gold_now - cost, "升級砲台扣金幣、等級 +1")

	# 5. 難度：困難第 1 關解鎖了，困難第 2 關還沒
	_check(pd.max_playable_stage("hard") == 1 and pd.max_playable_stage("hell") == 0, "過普通第 1 關後，困難第 1 關解鎖、地獄還沒")
	var locked: Dictionary = await acc.begin_battle(2, "hard", "cannon")
	_check(not locked["ok"], "困難第 2 關還不能打")

	# 6. 故意輸（不開火）→ 失敗只拿安慰獎
	await acc.begin_battle(1, "normal", "cannon")
	flow.start_battle(1)
	await _wait_scene("Battle")
	battle = current_scene
	battle.player.firing_enabled = false
	gold_now = pd.gold()
	await _revive_flow(acc, pd, battle, expect_mode)
	_check(battle.is_game_over(), "不開火會輸")
	_check(battle.hud.primary_action() == "retry", "失敗畫面有「再試一次」")
	_check(pd.gold() - gold_now == int(Balance.stage_rewards(1, "normal", false, false, "cannon")["gold"]), "失敗安慰獎正確")
	_check(pd.highest("normal") == 1, "失敗不影響最高通關")
	# 「再試一次」要重新拿開戰憑證，才會算獎勵
	var old_battle = battle
	battle.hud.retry_requested.emit()
	var retry_deadline := Time.get_ticks_msec() + 15000  # 連線版要等伺服器發憑證，用真實時間計時
	while Time.get_ticks_msec() < retry_deadline:
		await process_frame
		if current_scene and current_scene.name == "Battle" and current_scene != old_battle:
			break
	battle = current_scene
	_check(battle != old_battle and battle.name == "Battle", "「再試一次」重新開戰")
	_check(acc.battle_mode == "stage" and (acc.mode == "dev" or acc._battle_id != ""), "再試一次有開戰憑證")
	await _revive_refund_flow(acc, pd, flow, battle)

	# 6b. 連線模式：社交、團隊討伐、Google 綁定（伺服器要用 --test-hooks 啟動）、信箱、排行榜
	if expect_mode == "online":
		await _online_social(acc, pd, flow)
		await _online_mail_ranking(acc, pd)

	# 7. 開發模式：商店、寶箱、武器升級（線上版由伺服器測試涵蓋）
	if expect_mode == "dev":
		pd.profile["gold"] = 1000000
		pd.profile["gems"] = 500
		var offers: Array = pd.shop_today()
		_check(offers.size() >= 6, "商店有碎片、寶箱、金幣品項（%d 格）" % offers.size())
		_check(await acc.buy("c3") == "", "用寶石買史詩寶箱")
		_check(int(pd.items().get("chest_epic", 0)) == 1, "背包裡有史詩寶箱")
		_check(await acc.open_item("chest_epic") == "", "開史詩寶箱")
		_check(pd.items().is_empty() and not (acc.last_open["shards"] as Dictionary).is_empty(), "寶箱開出碎片 %s" % str(acc.last_open["shards"]))
		pd.profile["weapons"]["cannon"]["shards"] = Balance.weapon_upgrade_shards("cannon", 1)
		_check(await acc.upgrade_weapon("cannon", false) == "" and pd.weapon_level("cannon") == 2, "用碎片升級機砲")
		_check(await acc.upgrade_weapon("cannon", false) == "not_enough_shards", "碎片不夠時不能升級")
		_check(await acc.upgrade_weapon("cannon", true) == "" and pd.weapon_level("cannon") == 3, "碎片不夠時可以用金幣補")

		# 每日挑戰：普通第 5 關後開放，一天領一次
		var locked_ch: Dictionary = await acc.begin_challenge("cannon")
		_check(not locked_ch["ok"] and locked_ch["error"] == "challenge_locked", "第 5 關前每日挑戰沒開放")
		pd.profile["progress"]["normal"] = 6
		pd.profile["turret_level"] = 40
		var info: Dictionary = pd.challenge_today()
		_check(int(info.get("stage", 0)) == 6 and (info["mechanics"] as Array).size() >= 1, "今天的挑戰：第 6 關、有特殊機制（%s）" % str(info))
		_check(await flow.request_challenge() == "", "開始每日挑戰")
		_check(await _wait_scene("Battle"), "挑戰戰鬥畫面載入")
		battle = current_scene
		_check(battle.params["layout"] == info["layout"] and battle.params["mechanics"] == info["mechanics"], "戰鬥用的是今天的路線和機制")
		battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
		var gems_before: int = pd.gems()
		await _play(battle)
		_check(battle.is_cleared(), "機器人通過每日挑戰")
		_check(pd.gems() - gems_before == int(info["rewards"]["gems"]) and pd.challenge_done_today(), "挑戰獎勵寶石 +%d、今天已完成" % int(info["rewards"]["gems"]))
		_check(pd.highest("normal") == 6, "挑戰不影響關卡進度")
		_check(battle.hud.primary_action() == "lobby", "挑戰結算只有回大廳")
		var again: Dictionary = await acc.begin_challenge("cannon")
		_check(not again["ok"] and again["error"] == "challenge_done", "同一天不能再領一次")
		battle.hud.lobby_requested.emit()
		await _wait_scene("Lobby")
		var gems_m: int = pd.gems()
		_check(await acc.claim_mission("daily", "d_challenge") == "" and pd.gems() - gems_m == 5, "領每日挑戰任務（寶石 +5）")
		_check(await acc.claim_mission("daily", "d_chest") == "", "領開寶箱任務")
		_check(await acc.claim_mission("achievement", "a_stage") == "not_done", "第 10 關前不能領過關成就")
		_check(await acc.refresh_mail() == "needs_server", "開發模式沒有信箱")

	# 7b. 刪除帳號：連線刪伺服器資料、開發模式刪本機存檔，都會登出
	var old_id := String(pd.profile.get("player_id", ""))
	_check(await acc.delete_account() == "" and not acc.logged_in and pd.highest("normal") == 0, "刪除帳號後登出、存檔清空")
	await acc.login("重新開始")
	_check(acc.logged_in and String(pd.profile.get("player_id", "")) != old_id and pd.highest("normal") == 0, "刪除後可以重新開始（新帳號）")

	# 8. 登出
	acc.logout()
	flow.goto_login()
	_check(await _wait_scene("Login"), "登出回到登入畫面")
	_finish()


func _play(battle, expect_win := true) -> void:
	var frames := 0
	while frames < 60 * 300 and not battle.hud.is_overlay_visible():
		if expect_win:
			TestBot.steer(battle)
		await physics_frame
		frames += 1
	# 等結算（線上要等伺服器回應；用真實時間計時）
	var deadline := Time.get_ticks_msec() + 15000
	while battle.hud.primary_action() == "" and Time.get_ticks_msec() < deadline:
		await process_frame


## 復活：第 1 次（第 1 關免費）、寶石不夠、第 2 次花寶石要確認、第 3 次直接結算。
func _revive_flow(acc, pd, battle, expect_mode: String) -> void:
	await _until_prompt(battle)
	_check(battle.hud.is_reviving() and paused and not battle.is_game_over(), "怪物走到終點：先問要不要復活，還沒結算")
	battle.hud.press_primary()
	_check(battle.revives_used == 0 and battle.hud.is_reviving(), "剛跳出來的 0.6 秒按了沒用")
	await _real_ms(700)
	flow_back()
	_check(battle.hud.is_reviving() and not battle.is_game_over(), "返回鍵不會誤當成放棄")
	battle.handle_app_paused()
	_check(battle.hud.is_reviving(), "切到背景再回來，還在復活畫面")
	var killed: int = battle.chain.killed
	battle.hud.press_primary()
	battle.hud.press_primary()
	battle.hud.press_primary()
	await _until(func() -> bool: return battle.revives_used > 0)
	_check(battle.revives_used == 1 and not paused and not battle.hud.is_overlay_visible(), "按復活（連按 3 下）只復活一次，繼續打")
	for i in 100:
		await physics_frame
	_check(battle.chain.danger_ratio() < 0.52 and battle.chain.killed >= killed, "妖怪退回一半（%.2f）" % battle.chain.danger_ratio())
	# 第 2 次：沒有寶石
	await _until_prompt(battle)
	_check(battle.hud.primary_action() == "" and pd.gems() == 0, "寶石不夠：復活不能按")
	_check(await acc.pay_revive(1, "normal", 2, 10) == "not_enough_gems", "寶石不夠：扣款會被擋")
	if expect_mode == "online":
		var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 1, "gems": 25})
		pd.replace(hook["data"].get("profile", {}))
	else:
		pd.profile["gems"] = 25
	battle._show_revive("")
	await _real_ms(700)
	battle.hud.press_primary()
	_check(battle.hud.primary_action() == "revive_back" and pd.gems() == 25, "花寶石要再確認一次，還沒扣")
	battle.hud.press_primary()
	_check(battle.hud.primary_action() == "revive" and pd.gems() == 25, "連點同一個位置只會退回去")
	battle.hud.press_primary()
	flow_back()
	_check(battle.hud.primary_action() == "revive", "返回鍵：從確認退回上一步")
	battle.hud.press_primary()
	battle.hud.revive_requested.emit()
	battle.hud.revive_requested.emit()
	await _until(func() -> bool: return battle.revives_used > 1)
	_check(battle.revives_used == 2 and pd.gems() == 15, "第 2 次復活扣 10 寶石，連按只扣一次（剩 %d）" % pd.gems())
	# 第 3 次：次數用完，直接結算
	await _play(battle, false)
	_check(not pd.profile.has("revive") and int(pd.profile["stats"].get("revives", 0)) == 2, "結算後復活費結清、記錄復活 2 次")


## 付了復活費卻沒打完（重新整理網頁＝重新登入）：退還，回大廳有通知。
func _revive_refund_flow(acc, pd, flow, battle) -> void:
	_check(await acc.pay_revive(1, "normal", 1, 0) == "" and await acc.pay_revive(1, "normal", 2, 10) == "" and pd.gems() == 5, "付第 2 次復活費")
	await acc.login("測試指揮官")
	_check(pd.gems() == 15 and int(acc.revive_refund.get("gems", 0)) == 10, "沒打完重新登入：寶石退還")
	flow.goto_lobby()
	await _wait_scene("Lobby")
	await _wait_frames(3)
	var pop: Node = null
	for c in root.find_children("*", "", true, false):
		if c is RewardPopup:
			pop = c
	_check(pop != null and acc.revive_refund.is_empty(), "大廳跳出退費通知")
	if pop:
		pop.get_parent().queue_free()


func flow_back() -> void:
	root.get_node("GameFlow").back()


func _until(cond: Callable, ms := 15000) -> void:
	var deadline := Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await process_frame


func _real_ms(ms: int) -> void:
	var t := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < t:
		await process_frame


func _until_prompt(battle) -> void:
	var frames := 0
	while frames < 60 * 300 and not battle.hud.is_overlay_visible():
		await physics_frame
		frames += 1


## 另一個玩家（隊友）直接打伺服器 API。
func _http(acc, method: int, path: String, body: Dictionary, token := "") -> Dictionary:
	var req := HTTPRequest.new()
	root.add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	req.request(acc.server_url() + path, headers, method, JSON.stringify(body))
	var r: Array = await req.request_completed
	req.queue_free()
	var data = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return {"status": int(r[1]), "data": data if data is Dictionary else {}}


func _online_social(acc, pd, flow) -> void:
	_check(await acc.refresh_social() == "" and String(acc.social["me"]["code"]).length() == 8, "讀取社交資料、有好友碼")
	var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 40})
	_check(hook["ok"], "測試用：把進度設到第 40 關（伺服器要開 --test-hooks）")
	pd.replace(hook["data"].get("profile", {}))
	_check(await acc.social_action("/api/v1/parties/create") == "" and acc.social["party"] != null, "建立隊伍")
	var party_code := String(acc.social["party"]["code"])
	# 隊友：另一個訪客帳號
	var buddy: Dictionary = await _http(acc, HTTPClient.METHOD_POST, "/api/v1/auth/guest", {"device_id": "flow-buddy-000001", "nickname": "隊友"})
	var bt := String(buddy["data"].get("token", ""))
	await _http(acc, HTTPClient.METHOD_POST, "/api/v1/test/progress", {"normal": 40}, bt)
	var joined: Dictionary = await _http(acc, HTTPClient.METHOD_POST, "/api/v1/parties/join", {"code": party_code}, bt)
	_check(joined["status"] == 200, "隊友用隊伍碼加入")
	await _http(acc, HTTPClient.METHOD_POST, "/api/v1/friends/add", {"code": String(acc.social["me"]["code"])}, bt)
	await acc.refresh_social()
	_check((acc.social["requests_in"] as Array).size() == 1, "收到好友邀請")
	var buddy_id := String(acc.social["requests_in"][0]["player_id"])
	_check(await acc.social_action("/api/v1/friends/accept", {"player_id": buddy_id}) == "" and (acc.social["friends"] as Array).size() == 1, "接受好友")
	_check((acc.social["party"]["members"] as Array).size() == 2, "隊伍有 2 人")
	_check(await acc.social_action("/api/v1/raids/start", {"group": "party"}) == "", "開始隊伍討伐")
	var raid: Dictionary = acc.social["raids"][0]
	var hp_before := int(raid["hp_left"])
	_check(hp_before == Balance.raid_hp(40, 2), "討伐血量和公式一致（%d）" % hp_before)
	_check(await flow.request_raid(String(raid["raid_id"])) == "", "討伐出擊")
	_check(await _wait_scene("Battle"), "討伐戰鬥畫面載入")
	var battle = current_scene
	_check(not battle.raid.is_empty() and battle.params["kinds"][0] == "boss", "討伐模式：最前面是巨獸")
	battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
	await _play(battle)
	var accepted := int(battle.result.get("accepted", 0))
	_check(accepted > 0 and accepted == battle.damage_total, "伺服器承認這場傷害（%d）" % accepted)
	_check(battle.hud.primary_action() == "lobby", "出擊結束只有回大廳")
	await acc.refresh_social()
	var after: Dictionary = acc.social["raids"][0]
	_check(int(after["hp_left"]) == hp_before - accepted and int(after["my_damage"]) == accepted, "血條扣掉這場傷害")
	battle.hud.lobby_requested.emit()
	await _wait_scene("Lobby")
	if OS.get_environment("EARTH_DEFENSE_GOOGLE_TEST_TOKEN") != "":
		_check(not acc.google_linked(), "一開始是訪客帳號")
		var err: String = await acc.login_google("")
		_check(err == "" and acc.google_linked(), "綁定 Google（%s）" % err)
		_check(pd.highest("normal") == 40, "綁定後進度不變")


func _online_mail_ranking(acc, pd) -> void:
	acc._go_offline_after_failure()
	_check(acc.mode == "offline" and not acc.can_progress(), "模擬斷線：進入離線模式")
	_check(await acc.reconnect() and acc.mode == "online" and pd.highest("normal") == 40, "網路恢復後自動重新連線，進度不變")
	_check(await acc.refresh_mail() == "" and acc.mail_unread >= 1, "信箱有歡迎信（未讀 %d）" % acc.mail_unread)
	var gems_before: int = pd.gems()
	_check(await acc.mail_action("claim") == "" and pd.gems() - gems_before == 30, "領歡迎信獎勵（寶石 +30）")
	_check(await acc.mail_action("claim") == "nothing_to_claim", "領過的信不能再領")
	var r: Dictionary = await acc.ranking("normal", "global")
	_check(r["error"] == "" and r["me"] != null and int(r["me"]["value"]) == 40, "排行榜上有自己（第 %s 名）" % str(r.get("me", {}).get("rank", "?")))
	var f: Dictionary = await acc.ranking("normal", "friends")
	_check(f["error"] == "" and (f["top"] as Array).size() == 2, "好友榜有自己和隊友")
	_check(await acc.refresh_missions() == "", "線上讀取任務")
	var has_raid := false
	for m in acc.missions["daily"]:
		if m["id"] == "d_raid" and int(m["progress"]) == 1:
			has_raid = true
	_check(has_raid, "討伐出擊記進每日任務")


func _finish() -> void:
	print("[flow] RESULT %s（%d 項失敗）" % ["PASS" if _failures.is_empty() else "FAIL", _failures.size()])
	quit(0 if _failures.is_empty() else 1)
