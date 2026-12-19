extends SceneTree
## 在「沒有任何系統字型」的環境跑匯出後的 .pck，拍登入、大廳、戰鬥三張圖，確認文字（尤其中文）不是方塊。
## 用法見 tools/web/check_export.sh。截圖存到 /tmp/pck_shots/。
var n := 0
func _initialize() -> void:
	_go.call_deferred()
func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/pck_shots/" + name + ".png")
func _go() -> void:
	change_scene_to_file("res://scenes/login.tscn")
	for i in 30: await process_frame
	await _shot("1_login")
	var acc = root.get_node("AccountService")
	await acc.login("網頁測試")
	root.get_node("GameFlow").goto_lobby()
	for i in 60: await process_frame
	await _shot("2_lobby")
	root.get_node("GameFlow").start_battle(1)
	for i in 400: await physics_frame
	await _shot("3_battle")
	quit()
