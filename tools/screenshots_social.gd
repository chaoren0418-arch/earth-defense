extends SceneTree
## 截圖檢查（連線功能）：社交三個分頁、活動頁的團隊討伐、討伐戰鬥與結算、設定頁的帳號。
## 需要本機伺服器用 --test-hooks 啟動，並設 EARTH_DEFENSE_SERVER：
##   python3 server/app.py --port 8791 --db /tmp/shots.db --trust-client-time --test-hooks &
##   EARTH_DEFENSE_SERVER=http://127.0.0.1:8791 xvfb-run -s "-screen 0 1080x1920x24" \
##     godot --path . --rendering-driver opengl3 --script res://tools/screenshots_social.gd
## SHOT_DIR=輸出資料夾（預設 user://shots_social）

var _dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 3:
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


## 建一個隊友帳號：加入隊伍和公會、加好友。
func _buddy(acc, name: String, party_code: String, guild_code: String, my_code: String) -> void:
	var url: String = acc.server_url()
	var login := await _http(url, "/api/v1/auth/guest", {"device_id": "shot-" + name.md5_text().substr(0, 12), "nickname": name})
	var tok := String(login.get("token", ""))
	await _http(url, "/api/v1/test/progress", {"normal": 55}, tok)
	if party_code != "":
		await _http(url, "/api/v1/parties/join", {"code": party_code}, tok)
	await _http(url, "/api/v1/guilds/join", {"code": guild_code}, tok)
	await _http(url, "/api/v1/friends/add", {"code": my_code}, tok)


func _run() -> void:
	_dir = OS.get_environment("SHOT_DIR")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://shots_social")
	DirAccess.make_dir_recursive_absolute(_dir)
	var pd = root.get_node("PlayerData")
	var acc = root.get_node("AccountService")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	change_scene_to_file("res://scenes/login.tscn")
	await _wait_scene("Login")
	await acc.login("指揮官")
	if not acc.is_online():
		push_error("需要本機伺服器（見檔案開頭）")
		quit(1)
		return
	var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 63})
	pd.replace(hook["data"]["profile"])
	await acc.social_action("/api/v1/guilds/create", {"name": "地球守備隊"})
	await acc.social_action("/api/v1/parties/create")
	await acc.refresh_social()
	var party_code := String(acc.social["party"]["code"])
	var guild_code := String(acc.social["guild"]["code"])
	var my_code := String(acc.social["me"]["code"])
	for name in ["阿明", "小華"]:
		await _buddy(acc, name, party_code, guild_code, my_code)
	for name in ["大雄", "靜香", "胖虎"]:
		await _buddy(acc, name, "", guild_code, my_code)
	await acc.refresh_social()
	# 接受其中兩個好友，其他留著當「想加你為好友」
	for c in (acc.social["requests_in"] as Array).slice(0, 2):
		await acc.social_action("/api/v1/friends/accept", {"player_id": String(c["player_id"])})
	await acc.social_action("/api/v1/raids/start", {"group": "party"})

	flow.goto_lobby()
	var lobby = await _wait_scene("Lobby")
	await _shot("13_lobby_online")
	lobby._open_social()
	await create_timer(1.0).timeout
	await _shot("14_social_friends")
	var sheet = lobby._sheet
	sheet.tab = "guild"
	sheet._redraw()
	await _shot("15_social_guild")
	sheet.tab = "party"
	sheet._redraw()
	await _shot("16_social_party")
	lobby._open_events()
	await create_timer(1.0).timeout
	await _shot("17_events_raid")
	lobby._open_settings()
	await _shot("18_settings_account")
	lobby._close_sheet()

	# 討伐出擊：打 20 秒就拍，然後等結算
	var rid := String(acc.social["raids"][0]["raid_id"])
	await flow.request_raid(rid)
	var battle = await _wait_scene("Battle", lobby)
	battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
	for i in 60 * 20:
		TestBot.steer(battle)
		await physics_frame
	await _shot("19_raid_battle")
	while not battle.hud.is_overlay_visible():
		TestBot.steer(battle)
		await physics_frame
	var deadline := Time.get_ticks_msec() + 10000
	while battle.hud.primary_action() == "" and Time.get_ticks_msec() < deadline:
		await process_frame
	await _shot("20_raid_result")
	quit(0)
