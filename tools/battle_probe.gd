extends SceneTree
## 戰鬥畫面截圖（看路線、鏈身、HUD）：指定關卡和路線，等幾秒後截圖。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/battle_probe.gd -- \
##       stage=30 layouts=coil_pin_l,coil_spiral_cw secs=12 fire=0 subs=scatter,knives out=資料夾

var _cfg := {"stage": "30", "layouts": "", "secs": "10", "fire": "0", "subs": "", "weapon": "cannon", "out": "/tmp/battle_shots"}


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
	var lays: Array = Array(String(_cfg["layouts"]).split(",", false))
	if lays.is_empty():
		lays = [""]
	for lay in lays:
		flow.battle_stage = int(_cfg["stage"])
		flow.battle_difficulty = "normal"
		flow.battle_weapon = String(_cfg["weapon"])
		flow.battle_weapon_level = 3
		flow.battle_turret_level = 20
		flow.battle_challenge = {}
		flow.battle_raid = {}
		flow.battle_mode = "stage"
		flow.battle_subs = []
		for s in String(_cfg["subs"]).split(",", false):
			flow.battle_subs.append({"id": s, "level": 3})
		flow.simulation = true
		flow.sim_overrides = {"layout": lay} if lay != "" else {}
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 10:
			await process_frame
		var battle := current_scene
		if _cfg["fire"] == "0":
			for g in battle.gunners:
				g.firing_enabled = false
		var frames := int(float(_cfg["secs"]) * 60.0)
		for i in frames:
			await physics_frame
			if battle.picker.visible:
				battle.picker.choose(0)
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [_cfg["out"], lay if lay != "" else "stage_" + String(_cfg["stage"])])
	quit()
