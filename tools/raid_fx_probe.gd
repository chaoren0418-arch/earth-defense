extends SceneTree
## 巨獸招式圖在戰鬥畫面上長怎樣：開一場戰鬥，照 battle.gd _raid_skill() 的位置和大小放招式圖，
## 每個巨獸拍 0.15／0.4／0.65 秒三張。
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --resolution 1080x1920 \
##       --fixed-fps 60 --script res://tools/raid_fx_probe.gd -- bosses=cloud_whale,moss_tortoise out=資料夾

var _cfg := {"bosses": "cloud_whale,moss_tortoise,drum_ape,lava_centipede,storm_roc", "out": "/tmp/raid_fx", "stage": "28"}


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
	for bid in String(_cfg["bosses"]).split(",", false):
		var fx := SheetFx.spawn(battle.effects, "raid_skill_" + bid, Vector2(540, 760), 1000.0, 0.9)
		if fx == null:
			continue
		fx.z_index = 5
		var at := 0
		for f in [9, 24, 39]:
			for i in f - at:
				await process_frame
			at = f
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [_cfg["out"], bid, f])
		for i in 60:
			await process_frame
	quit()
