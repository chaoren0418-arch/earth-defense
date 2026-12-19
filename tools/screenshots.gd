extends SceneTree
## 截圖檢查：登入、大廳、戰鬥（抽卡中、戰鬥中）、結算各拍一張。
## 需要畫面（不能用 --headless），雲端用 xvfb-run：
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/screenshots.gd
## 環境變數：
##   SHOT_DIR=輸出資料夾（預設 user://shots）
##   EARTH_DEFENSE_LOCALE=語系代碼
##   EARTH_DEFENSE_PSEUDO=1   假語系：每段字加長約 40%，檢查版面會不會被撐破
##   EARTH_DEFENSE_FORCE_RTL=1   強制右到左版面

var _dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join(name + ".png"))
	print("[shot] ", name)


func _wait_scene(scene_name: String) -> void:
	for i in 300:
		await process_frame
		if current_scene and current_scene.name == scene_name:
			return


func _run() -> void:
	_dir = OS.get_environment("SHOT_DIR")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var pd = root.get_node("PlayerData")
	var acc = root.get_node("AccountService")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()

	change_scene_to_file("res://scenes/login.tscn")
	await _wait_scene("Login")
	await _shot("1_login")

	await acc.login("")
	# 給一個中期存檔，大廳才看得到解鎖的武器與較大的數字
	pd.profile["highest_cleared"] = 23
	pd.profile["turret_level"] = 41
	pd.profile["gold"] = 12850
	pd.profile["selected_weapon"] = "beam"
	flow.goto_lobby()
	await _wait_scene("Lobby")
	await _shot("2_lobby")

	flow.simulation = true
	flow.start_battle(24)
	await _wait_scene("Battle")
	var battle = current_scene
	# 打到第一隻寶箱怪掉卡
	for i in 60 * 60:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			break
	await _shot("3_card_pick")
	if battle.picker.visible:
		battle.picker.choose(0)
	for i in 60 * 6:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(1)
	await _shot("4_battle")
	battle.hud.show_result(true, 24, {"reward": 1234, "first_clear": true}, true)
	await _shot("5_result")
	battle.hud.show_result(false, 24, {"reward": 123}, false)
	await _shot("6_defeat")
	quit(0)
