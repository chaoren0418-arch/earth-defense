extends SceneTree
## 卡牌畫面截圖：開一場戰鬥，直接打開三選一，各稀有度各截一張。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/card_probe.gd -- weapon=cannon out=資料夾

var _cfg := {"weapon": "cannon", "out": "/tmp/card_shots"}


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
	for weapon in String(_cfg["weapon"]).split(","):
		flow.battle_stage = 30
		flow.battle_difficulty = "normal"
		flow.battle_weapon = weapon
		flow.battle_weapon_level = 3
		flow.battle_turret_level = 5
		flow.battle_challenge = {}
		flow.simulation = false
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 90:
			await process_frame
		var battle := current_scene
		var picker = battle.get_node("CardPicker")
		var rar := ["green", "blue", "red", "purple", "gold"]
		for round in 2:
			var offer: Array = load("res://scripts/data/skill_db.gd").offer({}, 3, weapon, 30)
			var opts: Array = []
			for j in offer.size():
				var o: Dictionary = offer[j]
				o["rarity"] = rar[(round * 3 + j) % 5] if not String(o["id"]).begins_with("sig_") else o["rarity"]
				opts.append(o)
			print(weapon, " offer: ", opts)
			paused = true
			picker.open(opts, {"power": 2, "rapid": 1})
			for i in 40:
				await process_frame
			var img := root.get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%d.png" % [_cfg["out"], weapon, round])
			picker.visible = false
			paused = false
	quit()
