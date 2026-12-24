extends SceneTree
## 血量數字清楚嗎（REN 12/24：怪物肚子改淺色後，小怪的白字黑框要一眼讀得到）：
## 每一關開戰幾秒後截圖，並把畫面上每個鏈頭的位置寫進 heads.json，讓 tools/art/hp_crops.py 放大裁出來。
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --resolution 1080x1920 \
##       --script res://tools/hp_probe.gd -- stages=3,28,53 secs=4 out=資料夾

var _cfg := {"stages": "3", "secs": "4", "out": "/tmp/hp_shots"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	_run.call_deferred()


func _cells(n: Node, out: Array) -> void:
	if n is ChainCell:
		out.append(n)
	for c in n.get_children():
		_cells(c, out)


func _run() -> void:
	var pd = root.get_node("PlayerData")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	DirAccess.make_dir_recursive_absolute(String(_cfg["out"]))
	var info := {}
	for s in String(_cfg["stages"]).split(",", false):
		flow.battle_stage = int(s)
		flow.battle_difficulty = "normal"
		flow.battle_weapon = "cannon"
		flow.battle_weapon_level = 3
		flow.battle_turret_level = 20
		flow.battle_challenge = {}
		flow.battle_raid = {}
		flow.battle_mode = "stage"
		flow.battle_subs = []
		flow.battle_pets = []
		flow.simulation = true
		flow.battle_bonus = {}
		flow.sim_overrides = {}
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 10:
			await process_frame
		var battle := current_scene
		for g in battle.gunners:
			g.firing_enabled = false
		for i in int(float(_cfg["secs"]) * 60.0):
			await physics_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/stage_%s.png" % [_cfg["out"], s])
		var cells: Array = []
		_cells(battle, cells)
		var xf: Transform2D = root.get_viewport().get_canvas_transform()
		var heads: Array = []
		var others: Array = []
		for c in cells:
			var cc := c as ChainCell
			if not cc.visible or not cc.is_targetable():
				continue
			var p: Vector2 = xf * cc.global_position
			if p.x < 0 or p.y < 0 or p.x > 1080 or p.y > 1500:
				continue
			(heads if cc.is_head else others).append([p.x, p.y, cc.kind])
		info[s] = {"heads": heads, "others": others}
	var f := FileAccess.open("%s/heads.json" % _cfg["out"], FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	quit()
