extends SceneTree
## 寵物技能特效截圖（0.12.4）：每隻寵物單獨上陣，抓牠的特效剛出現的那一刻，截下特效附近 440×440。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/pet_fx_probe.gd -- \
##       pets=all speed=1 stage=60 out=資料夾
## 檔名：<寵物>_x<倍速>.png；另外存整張畫面 <寵物>_x<倍速>_full.png。

var _cfg := {"pets": "all", "speed": "1", "stage": "60", "out": "/tmp/pet_fx", "wait": "0.12"}
var _caught: PetFx = null
var _want := ""
var _pending: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	_run.call_deferred()


func _on_child(n: Node) -> void:
	if _caught == null and n is PetFx and (n as PetFx).pet_id == _want:
		_pending.append(n)


func _run() -> void:
	var pd = root.get_node("PlayerData")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	DirAccess.make_dir_recursive_absolute(String(_cfg["out"]))
	var ids: Array = []
	if _cfg["pets"] == "all":
		for k in Meta.cfg("pets")["list"]:
			ids.append(String(k))
	else:
		ids = Array(String(_cfg["pets"]).split(",", false))
	var speed := int(_cfg["speed"])
	for pid in ids:
		flow.battle_stage = int(_cfg["stage"])
		flow.battle_difficulty = "normal"
		flow.battle_weapon = "cannon"
		flow.battle_weapon_level = 3
		flow.battle_turret_level = 20
		flow.battle_challenge = {}
		flow.battle_raid = {}
		flow.battle_mode = "stage"
		flow.battle_subs = []
		flow.battle_pets = [{"id": pid, "level": 10, "star": 3, "power": Meta.pet_power(pid, 10, 3)}]
		flow.simulation = true
		flow.sim_overrides = {}
		change_scene_to_file("res://scenes/battle.tscn")
		for i in 10:
			await process_frame
		var battle := current_scene
		battle._set_speed(speed)
		battle.hud.set_speed(speed)
		_want = String(pid)
		_caught = null
		_pending.clear()
		battle.effects.child_entered_tree.connect(_on_child)
		# 霹靂貓：指揮官暴擊時的爪痕也算（暴擊率拉高，比較快抓到）
		var found := false
		for i in 60 * 40:
			await process_frame
			if battle.picker.visible:
				battle.picker.choose(0)
			# 只拍畫面中段的（上方會被暫停鈕、加速鈕擋住）
			for f in _pending:
				if is_instance_valid(f):
					var gy: float = (f as Node2D).get_global_transform_with_canvas().origin.y
					if gy > 330.0 and gy < 1500.0:
						_caught = f
						break
			# 一直循環的（偵察犬的瞄準框、雲朵羊的風環）留著，等牠跟著目標走進畫面中段
			_pending = _pending.filter(func(f): return is_instance_valid(f) and (f as PetFx).loop)
			if _caught != null and is_instance_valid(_caught):
				found = true
				break
		var tag := "%s_x%d" % [pid, speed]
		if not found:
			print("[petfx] MISS ", tag)
			continue
		# 等特效長到一半（遊戲時間 wait 秒）再拍
		var target_t := float(_cfg["wait"])
		for i in 120:
			if not is_instance_valid(_caught) or _caught._t >= target_t:
				break
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var pos := Vector2(540, 960)
		if is_instance_valid(_caught):
			pos = _caught.get_global_transform_with_canvas().origin
		img.save_png("%s/%s_full.png" % [_cfg["out"], tag])
		var r := Rect2i(int(clampf(pos.x - 220, 0, 1080 - 440)), int(clampf(pos.y - 260, 0, 1920 - 440)), 440, 440)
		img.get_region(r).save_png("%s/%s.png" % [_cfg["out"], tag])
		print("[petfx] OK ", tag, " at ", pos)
		Engine.time_scale = 1.0
	Engine.time_scale = 1.0
	quit()
