extends SceneTree
## 截圖檢查（第四階段）：大廳新按鈕與新手提示、任務（每日、成就）、設定頁、刪除帳號確認、
## 戰鬥中的新手提示；有設 EARTH_DEFENSE_SERVER 時再加信箱和排行榜（伺服器要用 --test-hooks）。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/screenshots_phase4.gd
## SHOT_DIR=輸出資料夾（預設 user://shots_phase4）

var _dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("[shot] ", name)


func _wait_scene(scene_name: String, prev: Node = null) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.name == scene_name and current_scene != prev:
			return current_scene
	return current_scene


func _http(url: String, path: String, body: Dictionary, token := "") -> Dictionary:
	var req := HTTPRequest.new()
	root.add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	req.request(url + path, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	var r: Array = await req.request_completed
	req.queue_free()
	var data = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return data if data is Dictionary else {}


func _run() -> void:
	_dir = OS.get_environment("SHOT_DIR")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://shots_phase4")
	DirAccess.make_dir_recursive_absolute(_dir)
	var pd = root.get_node("PlayerData")
	var acc = root.get_node("AccountService")
	var flow = root.get_node("GameFlow")
	var settings = root.get_node("Settings")
	pd.persist = false
	pd.reset()
	settings.tutorial = []
	root.get_node("I18n").set_locale(OS.get_environment("EARTH_DEFENSE_LOCALE") if OS.get_environment("EARTH_DEFENSE_LOCALE") != "" else "zh_TW")
	var online: bool = acc.server_url() != ""
	change_scene_to_file("res://scenes/login.tscn")
	await _wait_scene("Login")
	await acc.login("新指揮官")

	# 新帳號的大廳：新手提示「按開始」
	flow.goto_lobby()
	var lobby = await _wait_scene("Lobby")
	await _shot("p4_01_lobby_new")

	# 戰鬥中的新手提示
	await acc.begin_battle(1, "normal", "cannon")
	flow.start_battle(1)
	var battle = await _wait_scene("Battle")
	for i in 40:
		await physics_frame
	await _shot("p4_02_battle_tip")
	battle.player.position.x += 200
	for i in 30:
		await physics_frame
	await _shot("p4_03_battle_tip2")
	flow.goto_lobby()
	lobby = await _wait_scene("Lobby", battle)

	# 有進度的帳號：任務、成就
	if online:
		var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 63})
		pd.replace(hook["data"].get("profile", {}))
	else:
		pd.profile["progress"] = {"normal": 63, "hard": 12, "hell": 0}
		pd.profile["turret_level"] = 41
		pd.profile["stats"] = {"battles": 140, "clears": 120, "kills": 6200, "chests": 14, "challenge_clears": 3, "upgrades": 2, "boss_clears": 6}
		pd.profile["daily"] = {"day": Rules.today(), "count": {"battles": 3, "clears": 2, "kills": 96, "upgrades": 2}, "claimed": ["d_battle"], "bonus": false}
		pd.profile["login"] = {"day": "", "index": 3}
		pd.profile["achievements"] = {"a_stage": 3}
	pd.profile["gold"] = 12850
	pd.profile["gems"] = 85
	flow.goto_lobby()
	lobby = await _wait_scene("Lobby", lobby)
	await _shot("p4_04_lobby_badges")
	lobby._open_missions()
	await create_timer(0.5).timeout
	await _shot("p4_05_missions_daily")
	var sheet = lobby._sheet
	sheet.tab = "achievements"
	sheet._redraw()
	await _shot("p4_06_missions_achievements")
	lobby._open_settings()
	await _shot("p4_07_settings")
	lobby._confirm_delete(1)
	await _shot("p4_08_delete_confirm")
	lobby._close_sheet()

	if online:
		# 排行榜：多建幾個帳號
		var url: String = acc.server_url()
		var names := ["星河", "阿凱", "小雨", "老王", "Mira"]
		for i in names.size():
			var login := await _http(url, "/api/v1/auth/guest", {"device_id": "shot4-%02d-abcdef" % i, "nickname": names[i]})
			await _http(url, "/api/v1/test/progress", {"normal": 40 + i * 9}, String(login.get("token", "")))
		lobby._open_mail()
		await create_timer(0.8).timeout
		lobby._sheet._toggle(int(acc.mailbox["mails"][0]["id"]), true)
		await create_timer(0.8).timeout
		await _shot("p4_09_mail")
		lobby._open_ranking()
		await create_timer(0.8).timeout
		await _shot("p4_10_ranking")
		lobby._close_sheet()
	quit(0)
