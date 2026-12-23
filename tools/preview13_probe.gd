extends SceneTree
## 0.13 預覽截圖：技能樹、角色頁技能分頁、裝備增益／分解／裝備箱、武器／寵物／關卡的屬性。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/preview13_probe.gd -- out=資料夾

var _out := "/tmp/preview13"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("out="):
			_out = String(a).substr(4)
	_run.call_deferred()


func _shot(name: String, frames := 30) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])


func _run() -> void:
	var pd = root.get_node("PlayerData")
	pd.persist = false
	pd.reset()
	pd.create_local("預覽")
	var p: Dictionary = pd.profile
	p["progress"]["normal"] = 80
	p["progress"]["hard"] = 40
	p["gold"] = 123456
	p["gems"] = 2345
	for w in p["weapons"]:
		if Balance.weapon_unlock_stage(w) <= 80:
			p["weapons"][w]["level"] = maxi(1, int(p["weapons"][w]["level"]))
			p["weapons"][w]["shards"] = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	p["items"]["egg_rare"] = 6
	for k in 6:
		Meta.hatch(p, "egg_rare", rng, Rules.today())
	# 技能：雷系點滿（主動技能已進化）、火和水各點到主動技能
	for i in [0, 1, 0, 0, 2, 2, 2, 3, 3, 4, 4, 5]:
		Meta.learn_skill(p, "thunder", i)
	for e in ["fire", "water"]:
		Meta.learn_skill(p, e, 0)
		Meta.learn_skill(p, e, 1)
	Meta.set_active_skill(p, "thunder")
	# 裝備：4 件綠色穿著，另外綠到金各一件在背包
	for slot in ["helmet", "armor", "gloves", "boots"]:
		Meta.gear_add(p, slot, "green")
	var extra := {"gold": "armor", "purple": "gloves", "red": "boots", "blue": "helmet", "green": "armor"}
	var red_uid := 0
	for r in extra:
		var it := Meta.gear_add(p, String(extra[r]), String(r))
		it["level"] = 5
		if r == "red":
			red_uid = int(it["uid"])
	p["items"]["gear_box"] = 2
	p["items"]["gear_box_epic"] = 1
	root.get_node("AccountService").logged_in = true
	root.get_node("AccountService").mode = "dev"
	DirAccess.make_dir_recursive_absolute(_out)
	change_scene_to_file("res://scenes/lobby.tscn")
	for i in 30:
		await process_frame
	var lobby := current_scene
	# --- 技能樹 ---
	lobby.show_tab("character")
	await _shot("00_tmp", 10)
	lobby.open_skill_tree()
	var sheet = lobby.get("_sheet")
	sheet.sel_element = "water"
	sheet.sel_node = 2
	sheet._rebuild()
	await _shot("01_技能樹_全貌（水系第3格可學）")
	sheet._zoom = 1.2
	sheet._pan = -sheet.node_pos("thunder", 3) * 1.2
	sheet.sel_element = "thunder"
	sheet.sel_node = 5
	sheet._rebuild()
	await _shot("02_技能樹_放大雷系（已點滿、主動技能已進化）")
	sheet._zoom = 1.0
	sheet._pan = -sheet.node_pos("fire", 2) * 1.0
	sheet.sel_element = "fire"
	sheet.sel_node = 0
	sheet._rebuild()
	await _shot("03_技能樹_節點說明（火系武器強化 1／3，可再學）")
	sheet.sel_element = "earth"
	sheet.sel_node = 2
	sheet._rebuild()
	await _shot("04_技能樹_未解鎖的節點（要先點內圈）")
	lobby.close_sheet()
	# --- 角色頁 ---
	var page = lobby.get("_page")
	page.tab = "skills"
	page.refresh()
	await _shot("05_角色頁_技能分頁")
	page.tab = "gear"
	page._bag_page = 0
	page._confirm_uid = red_uid
	page.refresh()
	await _shot("06_裝備_金紫紅增益條數（紅色那件按了分解等確認）")
	page._bag_page = 1
	page._confirm_uid = 0
	page.refresh()
	await _shot("07_裝備_藍綠增益條數")
	page.tab = "bag"
	page.refresh()
	await _shot("08_背包_裝備箱")
	page._on_open_gear("gear_box_epic")
	await _shot("09_開精良裝備箱", 150)
	for c in root.find_children("*", "", true, false):
		if c is RewardPopup:
			c.get_parent().queue_free()
	# --- 屬性 ---
	lobby.show_tab("weapons")
	await _shot("10_武器_屬性徽章")
	var wp = lobby.get("_page")
	wp._open_detail("arc")
	await _shot("11_武器詳情_屬性")
	lobby.close_sheet()
	lobby.show_tab("pets")
	await _shot("12_寵物_屬性徽章")
	lobby.show_tab("battle")
	var bp = lobby.get("_page")
	bp.stage = 81
	bp.refresh()
	await _shot("13_關卡_長龍屬性圖示")
	bp._open_details()
	await _shot("14_關卡詳情_屬性與相剋說明")
	DirAccess.remove_absolute(_out + "/00_tmp.png")
	quit()
