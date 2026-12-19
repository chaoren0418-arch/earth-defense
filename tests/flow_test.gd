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
	var online: bool = acc.server_url() != ""
	print("[flow] server=%s" % acc.server_url())

	# 1. 登入畫面
	change_scene_to_file("res://scenes/login.tscn")
	_check(await _wait_scene("Login"), "登入畫面載入")
	await acc.login("測試指揮官")
	_check(acc.logged_in, "登入成功")
	_check(acc.is_online() == online, "連線模式正確（%s：%s）" % [acc.mode, acc.status_text()])
	_check(pd.nickname() == "測試指揮官", "暱稱已存")
	_check(pd.highest_cleared() == 0 and pd.turret_level() == 1, "新帳號從第 1 關、砲台 Lv1 開始")

	# 2. 大廳
	flow.goto_lobby()
	_check(await _wait_scene("Lobby"), "大廳載入")
	var locked_ok: bool = await acc.select_weapon("missile")
	_check(not locked_ok, "未解鎖的武器不能選")

	# 3. 戰鬥第 1 關（機器人玩家）
	flow.start_battle(1)
	_check(await _wait_scene("Battle"), "戰鬥畫面載入")
	var battle = current_scene
	battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
	var gold_before: int = pd.gold()
	var frames := 0
	while frames < 60 * 240 and not battle.hud.is_overlay_visible():
		TestBot.steer(battle)
		await physics_frame
		frames += 1
	# 等結算（線上要等伺服器回應；--fixed-fps 下影格跑得比真實時間快，所以用真實時間計時）
	var deadline := Time.get_ticks_msec() + 15000
	while battle.hud.primary_action() == "" and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(battle.is_cleared(), "機器人通過第 1 關（%.1f 秒，抽卡 %d 張）" % [battle.elapsed, battle.cards_drawn])
	_check(battle.cards_drawn > 0, "有打倒寶箱怪抽到卡")
	_check(pd.highest_cleared() == 1, "存檔記錄通過第 1 關")
	var gained: int = pd.gold() - gold_before
	_check(gained == Balance.first_clear_gold(1), "首通獎勵金幣正確（%d）" % gained)
	_check(battle.hud.primary_action() == "next", "結算畫面有「下一關」")

	# 4. 回大廳、升級砲台
	battle.hud.lobby_requested.emit()
	_check(await _wait_scene("Lobby"), "從結算回到大廳")
	var cost := Balance.upgrade_cost(1)
	var gold_now: int = pd.gold()
	var up_ok: bool = await acc.upgrade_turret()
	_check(up_ok and pd.turret_level() == 2 and pd.gold() == gold_now - cost, "升級砲台扣金幣、等級 +1")

	# 5. 重複挑戰第 1 關、故意輸（不開火）→ 失敗只拿安慰獎
	flow.start_battle(1)
	await _wait_scene("Battle")
	battle = current_scene
	battle.player.firing_enabled = false
	gold_now = pd.gold()
	frames = 0
	while frames < 60 * 240 and battle.hud.primary_action() == "":
		await physics_frame
		frames += 1
	_check(battle.is_game_over(), "不開火會輸")
	_check(battle.hud.primary_action() == "retry", "失敗畫面有「再試一次」")
	_check(pd.gold() - gold_now == Balance.battle_reward(1, false, false), "失敗安慰獎正確")
	_check(pd.highest_cleared() == 1, "失敗不影響最高通關")

	# 6. 登出
	battle.hud.lobby_requested.emit()
	await _wait_scene("Lobby")
	acc.logout()
	flow.goto_login()
	_check(await _wait_scene("Login"), "登出回到登入畫面")

	print("[flow] RESULT %s（%d 項失敗）" % ["PASS" if _failures.is_empty() else "FAIL", _failures.size()])
	quit(0 if _failures.is_empty() else 1)
