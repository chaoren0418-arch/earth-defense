extends SceneTree
## 卡牌畫面截圖：開一場戰鬥，直接打開三選一，各稀有度各截一張。
## 0.12：subs=副武器（逗號分隔），卡會分給主武器和副武器；同時截一張戰鬥畫面（下方每把武器的卡）。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/card_probe.gd -- weapon=cannon subs=knives,missile out=資料夾

var _cfg := {"weapon": "cannon", "subs": "", "out": "/tmp/card_shots"}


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
		flow.battle_subs = []
		for s in String(_cfg["subs"]).split(",", false):
			flow.battle_subs.append({"id": s, "level": 2})
		flow.simulation = false
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 90:
			await process_frame
		var battle := current_scene
		var picker = battle.get_node("CardPicker")
		var rar := ["green", "blue", "red", "purple", "gold"]
		var weapons: Array = battle.weapon_ids()
		# 先給每把武器幾張卡，看「已持有」和戰鬥下方的顯示
		var lv: Dictionary = battle.skill_levels
		var demo := [["power", "rapid"], ["pierce"], ["crit", "area"]]
		for k in weapons.size():
			for id in demo[k % 3]:
				if SkillDB.applies(id, weapons[k]):
					picker.card_chosen.emit(id, "blue", weapons[k])
		for i in 20:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s_battle.png" % [_cfg["out"], weapon])
		for round in 2:
			var offer: Array = SkillDB.offer(lv, 3, weapons, 30)
			for j in offer.size():
				var o: Dictionary = offer[j]
				if not SkillDB.is_signature(String(o["id"])):
					o["rarity"] = rar[(round * 3 + j) % 5]
			print(weapon, " offer: ", offer)
			paused = true
			picker.open(offer, lv, battle.skill_values, weapons)
			for i in 40:
				await process_frame
			var img := root.get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%d.png" % [_cfg["out"], weapon, round])
			picker.visible = false
			paused = false
	quit()
