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
	await _shot("01_login")

	await acc.login("")
	# 中期存檔：解鎖幾把武器、有寶石和寶箱，大廳、背包、商店才有東西看
	pd.profile["progress"] = {"normal": 63, "hard": 21, "hell": 0}
	pd.profile["turret_level"] = 41
	pd.profile["gold"] = 12850
	pd.profile["gems"] = 85
	pd.profile["items"] = {"chest_common": 2, "chest_rare": 1}
	var levels := {"cannon": [5, 6], "scatter": [4, 3], "beam": [3, 9], "missile": [2, 1], "arc": [1, 4], "cryo": [0, 12]}
	for w in levels:
		pd.profile["weapons"][w] = {"level": levels[w][0], "shards": levels[w][1]}
	pd.profile["selected_weapon"] = "arc"
	flow.goto_lobby()
	var lobby = await _wait_scene_node("Lobby")
	await _shot("02_lobby")
	lobby._open_backpack()
	await _shot("03_backpack")
	lobby._open_shop()
	await _shot("04_shop")
	lobby._open_events()
	await _shot("05_events")
	lobby._close_sheet()

	# 戰鬥：兩條龍、繞岩石的關卡
	flow.simulation = true
	flow.battle_weapon = "arc"
	flow.battle_weapon_level = 3
	flow.battle_turret_level = 41
	flow.battle_challenge = {}
	flow.battle_stage = 64
	flow.battle_difficulty = "normal"
	change_scene_to_file("res://scenes/battle.tscn")
	var battle = await _wait_scene_node("Battle")
	for i in 60 * 60:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			break
	await _shot("06_card_pick")
	if battle.picker.visible:
		battle.picker.choose(0)
	for i in 60 * 5:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(1)
	await _shot("07_battle")
	battle.hud.show_result(true, 64, "normal", {"gold": 1234, "shards": {"arc": 2}, "gems": 0, "first_clear": true, "new_weapons": []}, true)
	await _shot("08_result")
	battle.hud.show_result(false, 64, "normal", {"gold": 123, "shards": {}, "gems": 0}, false)
	await _shot("09_defeat")

	# 關主關（三條龍，困難難度）
	flow.battle_stage = 80
	flow.battle_difficulty = "hard"
	flow.battle_turret_level = 60
	change_scene_to_file("res://scenes/battle.tscn")
	battle = await _wait_scene_node("Battle", battle)
	for i in 60 * 8:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(0)
	await _shot("10_boss_hard")

	# 每日挑戰
	var info := Balance.challenge_info("20261219", 63)
	flow.battle_difficulty = "normal"
	flow.battle_turret_level = 41
	flow.start_challenge(info)
	flow.simulation = true
	battle = await _wait_scene_node("Battle", battle)
	for i in 60 * 6:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(0)
	await _shot("11_challenge")
	battle.hud.show_result(true, int(info["stage"]), "normal", {"gold": 2600, "gems": 5, "shards": {"missile": 4}, "first_clear": true, "new_weapons": [], "challenge": true}, false)
	await _shot("12_challenge_result")
	quit(0)


func _wait_scene_node(scene_name: String, prev: Node = null) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.name == scene_name and current_scene != prev:
			return current_scene
	return current_scene
