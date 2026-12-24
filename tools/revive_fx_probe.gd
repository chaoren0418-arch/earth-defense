extends SceneTree
## 復活光圈在戰鬥畫面上長怎樣：開一場戰鬥，照 battle.gd _revive_fx() 在主角位置放 ReviveWave，拍幾格。
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --resolution 1080x1920 \
##       --fixed-fps 60 --script res://tools/revive_fx_probe.gd -- frames=4,10,18,28 out=資料夾

var _cfg := {"frames": "4,10,18,28", "out": "/tmp/revive_fx", "stage": "1"}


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
	for i in 90:
		await physics_frame
	var ring := ReviveWave.new()
	ring.position = battle.player.position
	battle.effects.add_child(ring)
	var at := 0
	for f in String(_cfg["frames"]).split(",", false):
		for i in int(f) - at:
			await process_frame
		at = int(f)
		root.get_viewport().get_texture().get_image().save_png("%s/revive_%s.png" % [_cfg["out"], f])
	quit()
