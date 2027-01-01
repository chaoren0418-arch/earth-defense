extends SceneTree
## 在「沒有任何系統字型」的環境跑匯出後的 .pck，拍登入、大廳、戰鬥、抽卡、失敗復活，確認文字（尤其中文）不是方塊。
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
	# 抽卡：三種卡（一般、武器專屬、專屬卡最後一級），確認字型、圖示和版面（0.13.10）
	var pick = current_scene.picker
	paused = true
	pick.open([{"id": "power", "rarity": "green", "weapon": "cannon"}, {"id": "sig_cannon", "rarity": "gold", "weapon": "cannon"},
		{"id": "spread", "rarity": "blue", "weapon": "cannon"}], current_scene.skill_levels, current_scene.skill_values, current_scene.weapon_ids())
	for i in 40: await process_frame
	await _shot("3b_cards")
	paused = false
	root.get_node("GameFlow").start_battle(1)
	for i in 400: await physics_frame
	# 失敗復活：不開火等怪物走到終點 → 復活畫面 → 按復活 → 退回後
	var b = current_scene
	root.get_node("AccountService").begin_battle(1, "normal", "cannon")
	for g in b.gunners:
		g.firing_enabled = false
	for i in 60 * 200:
		if b.hud.is_reviving():
			break
		await physics_frame
	var t := Time.get_ticks_msec() + 700
	while Time.get_ticks_msec() < t:
		await process_frame
	for i in 70: await process_frame
	await _shot("4_revive")
	b.hud.press_primary()
	for i in 40: await physics_frame
	await _shot("5_revived")
	print("REVIVES ", b.revives_used)
	quit()
