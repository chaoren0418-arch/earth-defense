extends SceneTree
## 戰鬥畫面截圖（看路線、鏈身、HUD）：指定關卡和路線，等幾秒後截圖。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/battle_probe.gd -- \
##       stage=30 layouts=coil_pin_l,coil_spiral_cw secs=12 fire=0 subs=scatter,knives out=資料夾
##   pets=ember_pig,thunder_ox（帶上陣的寵物）speed=3（倍速）shots=4（每隔 secs 秒拍一張，共幾張）
##   0.12.6：mode=dungeon:gold（副本，用 stage 當普通進度）或 mode=raid:種子:階段（團隊討伐，等級 = stage）；
##   sim=0 關掉模擬模式（要拍副本噴金幣、巨獸招式這類演出時用）。
##   0.13：skill=fire（或 fire:evo 進化）帶上指揮官主動技能，每張截圖前 lead 秒放一次。

var _cfg := {"stage": "30", "layouts": "", "secs": "10", "fire": "0", "subs": "", "weapon": "cannon", "out": "/tmp/battle_shots", "pets": "", "speed": "1", "shots": "1", "mode": "", "sim": "1", "skill": "", "lead": "0.3", "auto": "0"}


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
		flow.battle_pets = []
		for pid in String(_cfg["pets"]).split(",", false):
			flow.battle_pets.append({"id": pid, "level": 10, "star": 3, "power": Meta.pet_power(pid, 10, 3)})
		flow.simulation = _cfg["sim"] != "0"
		flow.battle_bonus = {}
		root.get_node("Settings").skill_auto = _cfg["auto"] == "1"
		if String(_cfg["skill"]) != "":
			var sk := String(_cfg["skill"]).split(":")
			flow.battle_bonus = {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0, "skill": sk[0], "skill_evolved": sk.size() > 1, "cd_x": 1.0, "skill_x": 1.0}
		flow.sim_overrides = {"layout": lay} if lay != "" else {}
		var mode := String(_cfg["mode"])
		if mode.begins_with("dungeon:"):
			pd.profile["progress"] = {"normal": int(_cfg["stage"])}
			flow.battle_mode = "dungeon"
			flow.battle_key = mode.substr(8)
		elif mode.begins_with("raid:"):
			var parts := mode.split(":")
			flow.battle_raid = Balance.raid_info(parts[1], int(_cfg["stage"]), int(parts[2]) if parts.size() > 2 else 1)
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 10:
			await process_frame
		var battle := current_scene
		if _cfg["fire"] == "0":
			for g in battle.gunners:
				g.firing_enabled = false
		if int(_cfg["speed"]) > 1:
			battle._set_speed(int(_cfg["speed"]))
			battle.hud.set_speed(int(_cfg["speed"]))
		var frames := int(float(_cfg["secs"]) * 60.0 / float(_cfg["speed"]))
		var name: String = lay if lay != "" else ("stage_" + String(_cfg["stage"]) if mode == "" else mode.replace(":", "_"))
		for shot in int(_cfg["shots"]):
			var lead := int(float(_cfg["lead"]) * 60.0 / float(_cfg["speed"]))
			for i in frames:
				await physics_frame
				if i == frames - lead and battle.commander_skill:
					battle.commander_skill.ready_at = battle.commander_skill.clock
					battle.commander_skill.try_cast()
				if battle.picker.visible:
					battle.picker.choose(0)
			var img := root.get_viewport().get_texture().get_image()
			img.save_png("%s/%s%s.png" % [_cfg["out"], name, "" if int(_cfg["shots"]) == 1 else "_%d" % (shot + 1)])
		Engine.time_scale = 1.0
	quit()
