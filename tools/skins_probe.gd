extends SceneTree
## 0.13.8 角色頁拍照：三項修煉（新手、到上限、一次升 10 級、滿級、舊存檔超過上限）、造型的穿戴和收藏、收藏加成總表、商城兌換。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/skins_probe.gd -- out=資料夾
## 也可以拿匯出的 pck 拍：godot --main-pack build/web/earth-defense-<版本>.pck … --script tools/skins_probe.gd -- out=資料夾

var _out := "/tmp/skins_shots"
var _pd
var _lobby


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _wait(25)
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])


## 換一份存檔打開角色頁。
func _open(stage: int, levels: Array, gold: int, skins: Array, wear: String, amount := 1) -> Object:
	_lobby.close_sheet()
	var p: Dictionary = _pd.profile
	p["progress"]["normal"] = stage
	p["gold"] = gold
	p["gems"] = 5000
	p["tickets"] = 1000
	p["turret_level"] = levels[0]
	p["character"]["crit"] = levels[1]
	p["character"]["haste"] = levels[2]
	p["character"]["skins"] = ["commander", "commander_f"] + skins
	p["character"]["skin"] = wear
	_lobby.show_tab("character")
	await _wait(5)
	var page = _lobby.get("_page")
	page.view_skin = wear
	page._skin_page = -1
	page.amount = amount
	page.refresh()
	return page


func _view(page: Object, skin: String, name: String) -> void:
	page.view_skin = skin
	page._skin_page = -1
	page.refresh()
	await _shot(name)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	_pd = root.get_node("PlayerData")
	_pd.persist = false
	_pd.reset()
	_pd.create_local("截圖")
	root.get_node("AccountService").logged_in = true
	root.get_node("AccountService").mode = "dev"
	change_scene_to_file("res://scenes/lobby.tscn")
	await _wait(30)
	_lobby = current_scene
	Meta_ensure()
	var paid := ["cadet", "samurai", "viking"]
	await _open(12, [9, 4, 6], 640, [], "commander")
	await _shot("01_new_player")
	var pg = await _open(30, [100, 100, 100], 88000, paid, "samurai")
	await _shot("02_cap100_locked")
	pg = await _open(70, [71, 66, 84], 26000, paid, "viking", 10)
	await _shot("03_up10")
	await _view(pg, "general", "04_not_owned_gems")
	await _view(pg, "centurion", "05_not_owned_tickets")
	pg = await _open(70, [120, 210, 300], 26000, paid, "viking", 999)
	await _shot("06_legacy_over_cap")
	pg = await _open(80, [200, 200, 200], 9000000, paid, "viking")
	await _shot("07_cap200_locked")
	pg._open_collection()
	await _shot("08_collection_5")
	var all: Array = Array(Balance_config()["skins"].keys()).filter(func(k): return not String(k).begins_with("commander"))
	pg = await _open(200, [300, 300, 300], 987000000, all, "valkyrie")
	await _shot("09_max")
	for k in ["pirate", "aztec", "cadet", "pharaoh_guard"]:
		await _view(pg, k, "10_" + k)
	pg._open_collection()
	await _shot("11_collection_all")
	pg = await _open(70, [71, 66, 84], 26000, paid + ["archer"], "viking")
	_lobby.open_shop("exchange")
	await _shot("12_shop_exchange")
	# 真的按一次：升 10 級、買造型
	pg = await _open(70, [71, 66, 84], 26000, paid, "viking", 10)
	pg._stat_rows["crit"][2].pressed.emit()
	await _wait(12)
	root.get_viewport().get_texture().get_image().save_png(_out + "/13_up10_fx.png")
	await _wait(60)
	print("CHECK crit ", _pd.profile["character"]["crit"])
	await _view(pg, "general", "14_before_buy")
	for b in pg._body.get_children():
		if b is Button and (b as Button).position.y > 700:
			b.pressed.emit()
			break
	await _wait(14)
	root.get_viewport().get_texture().get_image().save_png(_out + "/15_buy_fx.png")
	print("CHECK skins ", _pd.profile["character"]["skins"])
	quit()


# 用 --main-pack 跑時，這支腳本不在專案裡，class_name 查得到但保險起見從載入的腳本拿
func Meta_ensure() -> void:
	load("res://scripts/core/meta.gd").ensure(_pd.profile)


func Balance_config() -> Dictionary:
	return load("res://scripts/data/balance.gd").config()
