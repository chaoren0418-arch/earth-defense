extends SceneTree
## 轉彎對照圖（REN 12/28：身體節點改圓形，45 度、90 度轉彎要是一條順的線）：
## 開真的戰鬥、不開火，走到指定秒數拍一張。同樣的參數在新舊版本各跑一次，就是同一條路線、同一刻的對照。
## 中間的時間不畫畫面（只跑邏輯），所以很快。
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --resolution 1080x1920 --fixed-fps 60 \
##       --script res://tools/turn_probe.gd -- layout=coil_spiral_cw stage=30 at=12 name=turn90 out=資料夾
##   kinds=armored,shielded,splitter  把長龍前面幾隻換成指定種類（看特殊節點）；mode=dungeon:gold、raid:種子
##   fire=1 weapon=venom subs=scatter,knives  真的開火（看受傷閃白、中毒圈、補位）
##   split=1  拍之前把所有分裂怪打倒（看小怪節點）

var _cfg := {"stage": "30", "layout": "", "at": "12", "name": "shot", "out": "/tmp/turn_shots", "kinds": "", "mode": "", "split": "0", "fire": "0", "weapon": "cannon", "subs": ""}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	_run.call_deferred()


func _run() -> void:
	var pd = root.get_node("PlayerData")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	DirAccess.make_dir_recursive_absolute(String(_cfg["out"]))
	flow.battle_stage = int(_cfg["stage"])
	flow.battle_difficulty = "normal"
	flow.battle_weapon = String(_cfg["weapon"])
	flow.battle_weapon_level = 3
	flow.battle_turret_level = 20
	flow.battle_challenge = {}
	flow.battle_raid = {}
	flow.battle_mode = "stage"
	flow.battle_subs = []
	for w in String(_cfg["subs"]).split(",", false):
		flow.battle_subs.append({"id": w, "level": 3})
	flow.battle_pets = []
	flow.simulation = true
	flow.battle_bonus = {}
	flow.sim_overrides = {"layout": _cfg["layout"]} if _cfg["layout"] != "" else {}
	var mode := String(_cfg["mode"])
	if mode.begins_with("dungeon:"):
		pd.profile["progress"] = {"normal": int(_cfg["stage"])}
		flow.battle_mode = "dungeon"
		flow.battle_key = mode.substr(8)
	elif mode.begins_with("raid:"):
		flow.battle_raid = Balance.raid_info(mode.substr(5), int(_cfg["stage"]), 1)
	seed(7)
	change_scene_to_file("res://scenes/battle.tscn")
	await process_frame
	await process_frame
	await process_frame
	var battle := current_scene
	for g in battle.gunners:
		g.firing_enabled = _cfg["fire"] == "1"
	RenderingServer.render_loop_enabled = false
	var kinds := String(_cfg["kinds"]).split(",", false)
	if not kinds.is_empty():
		for t in battle.chain.tracks:
			var list: Array = t.cells.duplicate()
			list.sort_custom(func(a, b): return a.offset < b.offset)
			for i in range(1, list.size()):
				var k := String(kinds[(i - 1) % kinds.size()])
				if k != "" and list[i].kind != "boss":
					list[i].kind = k
					list[i].queue_redraw()
	var n := int(float(_cfg["at"]) * 60.0)
	for i in n:
		if i == n - 90 and _cfg["split"] == "1":
			for c in battle.chain.all_cells():
				if c.kind == "splitter" and c.is_targetable():
					c.take_damage(float(c.max_hp) * 20.0, "explosive")
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(0)
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_cfg["out"], _cfg["name"]])
	quit()
