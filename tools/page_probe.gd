extends SceneTree
## 大廳各分頁截圖（改版面時快速看效果，不用跑整套點擊審查）：
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/page_probe.gd -- \
##     progress=60 tabs=battle,weapons,pets out=資料夾 [stages=10,61] [pets=1]
## progress：普通難度通關到第幾關（武器會依解鎖關卡給一級）；pets=1 時孵兩隻寵物放上出戰位。

var _cfg := {"progress": "60", "tabs": "battle", "out": "/tmp/page_shots", "stages": "", "pets": "1", "meta13": "0"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	_run.call_deferred()


func _run() -> void:
	var pd = root.get_node("PlayerData")
	pd.persist = false
	pd.reset()
	pd.create_local("截圖")
	var n := int(_cfg["progress"])
	var p: Dictionary = pd.profile
	p["progress"]["normal"] = n
	p["gold"] = 123456
	p["gems"] = 2345
	for w in p["weapons"]:
		if Balance.weapon_unlock_stage(w) <= n:
			p["weapons"][w]["level"] = maxi(1, int(p["weapons"][w]["level"]))
			p["weapons"][w]["shards"] = 3
	if _cfg["pets"] == "1":
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		p["items"]["egg_rare"] = 6
		for k in 6:
			Meta.hatch(p, "egg_rare", rng, Rules.today())
	if _cfg["meta13"] == "1":
		# 0.13：點一些技能、給幾件不同稀有度的裝備和裝備箱
		for e in ["thunder", "fire", "water"]:
			for i in (6 if e == "thunder" else 2):
				Meta.learn_skill(p, e, i)
		Meta.learn_skill(p, "thunder", 0)
		Meta.set_active_skill(p, "thunder")
		for r in ["gold", "purple", "red", "blue", "green", "purple"]:
			var it := Meta.gear_add(p, ["armor", "helmet", "gloves", "boots", "armor", "boots"][["gold", "purple", "red", "blue", "green", "purple"].find(r)], r)
			it["level"] = 5
		p["items"]["gear_box"] = 2
		p["items"]["gear_box_epic"] = 1
	root.get_node("AccountService").logged_in = true
	DirAccess.make_dir_recursive_absolute(String(_cfg["out"]))
	change_scene_to_file("res://scenes/lobby.tscn")
	for i in 30:
		await process_frame
	var lobby := current_scene
	for tab_spec in String(_cfg["tabs"]).split(","):
		# 0.12.6：tabs=events:dungeons、shop:gacha 這種寫法可以指定分頁
		var parts := String(tab_spec).split(":")
		var tab := String(parts[0])
		lobby.show_tab(tab)
		for i in 20:
			await process_frame
		if parts.size() > 1:
			var pg = lobby.get("_page")
			if parts[1] == "tree":
				lobby.open_skill_tree()
			elif "sub" in pg:
				pg.sub = String(parts[1])
			else:
				pg.tab = String(parts[1])
			pg.refresh()
			for i in 30:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_cfg["out"], tab, parts[1]])
			continue
		if tab == "battle" and String(_cfg["stages"]) != "":
			for s in String(_cfg["stages"]).split(","):
				var page = lobby.get("_page")
				page.stage = int(s)
				page.refresh()
				for i in 30:
					await process_frame
				root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_cfg["out"], tab, s])
		else:
			root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_cfg["out"], tab])
		if tab in ["weapons", "pets"] and _cfg.get("detail", "1") == "1":
			var page = lobby.get("_page")
			if tab == "weapons":
				page._open_detail(pd.selected_weapon())
			else:
				page._open_detail(String((pd.profile["pets"]["owned"] as Dictionary).keys()[0]))
			for i in 20:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_detail.png" % [_cfg["out"], tab])
			lobby.close_sheet()
		if tab == "battle" and _cfg.get("diffmenu", "0") == "1":
			var bp = lobby.get("_page")
			bp._toggle_diff_menu()
			for i in 10:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/battle_diffmenu.png" % _cfg["out"])
			bp._toggle_diff_menu()
	quit()
