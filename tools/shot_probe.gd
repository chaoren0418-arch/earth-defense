extends SceneTree
## 子彈飛行中長怎樣：每把武器開一場戰鬥，照真的出手流程，開火後拍幾張（看子彈圖方向、大小、有沒有切邊）。
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --resolution 1080x1920 \
##       --fixed-fps 60 --script res://tools/shot_probe.gd -- weapons=axe,swordwave frames=50,80,110 out=資料夾

var _cfg := {"weapons": "axe", "frames": "50,80,110", "out": "/tmp/shot_probe", "stage": "45", "watch": ""}
## watch=MortarShell：等到畫面上出現第一顆砲彈／隕石，再照 frames 的間隔拍（隕石只飛 0.5 秒，固定時間拍不到）。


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
	for w in String(_cfg["weapons"]).split(",", false):
		flow.battle_stage = int(_cfg["stage"])
		flow.battle_difficulty = "normal"
		flow.battle_weapon = w
		flow.battle_weapon_level = 5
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
		for i in 3:
			await process_frame
		var at := 0
		if String(_cfg["watch"]) != "":
			for i in 1800:
				await physics_frame
				var found := false
				for c in current_scene.effects.get_children():
					if c.get_class() == String(_cfg["watch"]) or (c.get_script() != null and c.get_script().get_global_name() == String(_cfg["watch"])):
						found = true
				if found:
					break
		for f in String(_cfg["frames"]).split(",", false):
			for i in int(f) - at:
				await physics_frame
			at = int(f)
			await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_cfg["out"], w, f])
	quit()
