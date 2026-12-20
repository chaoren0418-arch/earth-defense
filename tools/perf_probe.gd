extends SceneTree
## 效能與觸控探測：真的畫出畫面（不能 --headless），跑幾場戰鬥，記錄每一格的
## 腳本時間、物理時間、畫面總時間、繪圖呼叫數、節點數、記憶體；開場先送觸控拖曳事件，
## 確認砲台會跟著手指走。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/perf_probe.gd -- out=perf.json
## 參數（-- 後面）：
##   cases=12:cannon,150:arc,170:singularity   關卡:武器，逗號分隔
##   seconds=45   每場最多跑幾秒
##   out=結果 JSON 路徑
##   shots=資料夾   在第 4、10 秒各存一張戰鬥截圖（<關卡>_<武器>_<秒>.png），看畫面用

var _cfg := {"cases": "12:cannon,100:mortar,150:arc,170:singularity,190:orbital", "seconds": "45", "out": "user://perf.json"}
var _results: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() == 2:
			_cfg[kv[0]] = kv[1]
	_run.call_deferred()


func _wait_scene(scene_name: String, prev: Node = null) -> Node:
	for i in 600:
		await process_frame
		if current_scene and current_scene.name == scene_name and current_scene != prev:
			return current_scene
	return null


func _run() -> void:
	var pd = root.get_node("PlayerData")
	var flow = root.get_node("GameFlow")
	pd.persist = false
	pd.reset()
	Engine.max_fps = 60
	var prev: Node = null
	for case in String(_cfg["cases"]).split(","):
		var parts := case.split(":")
		var stage := int(parts[0])
		var weapon := String(parts[1])
		flow.battle_stage = stage
		flow.battle_difficulty = "normal"
		flow.battle_weapon = weapon
		flow.battle_weapon_level = Balance.expected_weapon_level(stage)
		flow.battle_turret_level = clampi(Balance.expected_turret_level(stage) + 3, 1, Balance.turret_level_max())
		flow.battle_challenge = {}
		flow.simulation = false
		get_root().get_tree().paused = false
		change_scene_to_file("res://scenes/battle.tscn")
		var battle = await _wait_scene("Battle", prev)
		prev = battle
		battle.auto_pick = func(options: Array) -> int: return TestBot.pick(options, battle.skill_levels)
		var touch := await _touch_test(battle)
		_results.append(await _measure(battle, stage, weapon, touch))
	var f := FileAccess.open(String(_cfg["out"]), FileAccess.WRITE)
	f.store_string(JSON.stringify({"cases": _results, "renderer": RenderingServer.get_video_adapter_name(),
		"cpu": OS.get_processor_name(), "cores": OS.get_processor_count()}, "  "))
	f.close()
	print("[perf] wrote ", _cfg["out"])
	quit(0)


## 送一組觸控拖曳（按下 → 往左拖 300 → 往右拖 500 → 放開），看砲台位置有沒有跟著動。
func _touch_test(battle) -> Dictionary:
	var player = battle.player
	await process_frame
	var x0: float = player.position.x
	var window_scale := float(root.size.x) / 1080.0
	var start := Vector2(540, 1500) * window_scale
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = start
	down.pressed = true
	Input.parse_input_event(down)
	var pos := start
	for step in [-300.0, 500.0]:
		for k in 10:
			var d := InputEventScreenDrag.new()
			d.index = 0
			d.relative = Vector2(step / 10.0, 0) * window_scale
			pos += d.relative
			d.position = pos
			Input.parse_input_event(d)
			await physics_frame
		await physics_frame
		await physics_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = pos
	up.pressed = false
	Input.parse_input_event(up)
	await physics_frame
	await physics_frame
	var x1: float = player.position.x
	var expect := clampf(clampf(x0 - 300.0, GameConfig.PLAYER_MIN_X, GameConfig.PLAYER_MAX_X) + 500.0, GameConfig.PLAYER_MIN_X, GameConfig.PLAYER_MAX_X)
	return {"x_before": x0, "x_after": x1, "x_expected": expect, "ok": absf(x1 - expect) < 2.0}


func _measure(battle, stage: int, weapon: String, touch: Dictionary) -> Dictionary:
	var frames: Array = []
	var proc: Array = []
	var phys: Array = []
	var draws: Array = []
	var nodes_max := 0
	var mem_max := 0
	var last := Time.get_ticks_usec()
	var limit := float(_cfg["seconds"])
	var t0 := Time.get_ticks_msec()
	var shot_dir := String(_cfg.get("shots", ""))
	var shot_at: Array = [4.0, 10.0]
	while (Time.get_ticks_msec() - t0) / 1000.0 < limit and not battle.is_cleared() and not battle.is_game_over():
		TestBot.steer(battle)
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		nodes_max = maxi(nodes_max, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		mem_max = maxi(mem_max, int(Performance.get_monitor(Performance.MEMORY_STATIC)))
		if shot_dir != "" and not shot_at.is_empty() and (Time.get_ticks_msec() - t0) / 1000.0 >= float(shot_at[0]):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%d_%s_%d.png" % [shot_dir, stage, weapon, int(shot_at[0])])
			shot_at.pop_front()
	var out := {
		"stage": stage, "weapon": weapon, "layout": battle.params["layout"], "mechanics": battle.params["mechanics"],
		"seconds": (Time.get_ticks_msec() - t0) / 1000.0, "frames": frames.size(),
		"result": "cleared" if battle.is_cleared() else ("lost" if battle.is_game_over() else "running"),
		"frame_ms": _stats(frames), "script_ms": _stats(proc), "physics_ms": _stats(phys), "draw_calls": _stats(draws),
		"nodes_max": nodes_max, "static_mem_mb": snappedf(mem_max / 1048576.0, 0.1), "touch": touch,
	}
	print("[perf] ", JSON.stringify(out))
	return out


func _stats(a: Array) -> Dictionary:
	if a.is_empty():
		return {}
	var s := a.duplicate()
	s.sort()
	var total := 0.0
	for v in s:
		total += float(v)
	return {"avg": snappedf(total / s.size(), 0.01), "p95": snappedf(float(s[int(s.size() * 0.95)]), 0.01), "max": snappedf(float(s[-1]), 0.01)}
