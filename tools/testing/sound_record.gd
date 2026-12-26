extends SceneTree
## 把遊戲真正播出來的聲音錄成 wav（配樂、環境聲、音效混在一起，跟玩家聽到的一樣）。照真實時間跑，錄幾秒就要幾秒。
##   godot --headless --path . --max-fps 60 --script res://tools/testing/sound_record.gd -- stage=27 weapon=cannon seconds=40 out=/tmp/a.wav
##   mode=stage／dungeon／raid，key=副本代號（dungeon）或數字（raid，選到哪隻討伐獸）。
##   speed=1／2／3，pets=寵物,寵物，sfx=／music= 音量 0～1（預設是遊戲的預設值）。

var _o := {"stage": "27", "weapon": "cannon", "pets": "ember_pig", "seconds": "40", "speed": "1", "sfx": "0.8", "music": "0.5", "mode": "stage", "key": "", "out": "/tmp/sound.wav"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_o[kv[0]] = kv[1]
	_run.call_deferred()


func _run() -> void:
	var pd := root.get_node("PlayerData")
	var flow := root.get_node("GameFlow")
	var st := root.get_node("Settings")
	pd.persist = false
	pd.reset()
	st.tutorial = ["battle_basics"]
	st.sfx_volume = float(_o["sfx"])
	st.music_volume = float(_o["music"])
	st.battle_speed = int(_o["speed"])
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, rec)
	flow.battle_stage = int(_o["stage"])
	flow.battle_difficulty = "normal"
	flow.battle_weapon = String(_o["weapon"])
	flow.battle_weapon_level = 3
	flow.battle_turret_level = 20
	flow.battle_challenge = {}
	flow.battle_raid = Balance.raid_info(String(_o["key"]), 10, 1) if _o["mode"] == "raid" else {}
	flow.battle_mode = "dungeon" if _o["mode"] == "dungeon" else "stage"
	flow.battle_key = String(_o["key"]) if _o["mode"] == "dungeon" else ""
	flow.battle_subs = []
	flow.battle_pets = []
	for pid in String(_o["pets"]).split(",", false):
		flow.battle_pets.append({"id": pid, "level": 10, "star": 3, "power": Meta.pet_power(pid, 10, 3)})
	flow.battle_bonus = {}
	flow.sim_overrides = {}
	flow.simulation = false
	rec.set_recording_active(true)
	var t0 := Time.get_ticks_msec()
	var frames := 0
	change_scene_to_file("res://scenes/battle.tscn")
	while Time.get_ticks_msec() - t0 < int(_o["seconds"]) * 1000:
		await physics_frame
		frames += 1
		var b := current_scene
		if b == null or b.name != "Battle":
			continue
		if b.picker.visible:
			if frames % 90 == 0:
				b.picker.choose(0)
		elif b.state == 0 and not b.is_cleared():
			TestBot.steer(b)
	rec.set_recording_active(false)
	rec.get_recording().save_to_wav(String(_o["out"]))
	print("RESULT 錄了 %s 秒，%d 格，播過的音效 %s" % [_o["seconds"], frames, str(root.get_node("Sfx").heard_count)])
	quit()
