extends SceneTree
## 怪物鏈測試：中間一隻被打掉，前段要退回補位，整條鏈保持等距相連；分裂怪裂出的小怪補進原位。
##   godot --headless --fixed-fps 60 --script res://tests/chain_test.gd

var _fails := 0


func _initialize() -> void:
	_go.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _gaps(chain: Chain, ti: int) -> Array:
	var cells: Array = []
	for c in chain.tracks[ti].cells:
		if is_instance_valid(c) and not c.is_queued_for_deletion() and c.hp > 0:
			cells.append(c)
	cells.sort_custom(func(a, b): return a.offset < b.offset)
	var gaps: Array = []
	for i in range(1, cells.size()):
		gaps.append(snappedf(cells[i].offset - cells[i - 1].offset, 0.01))
	return gaps


func _go() -> void:
	var params := Balance.stage_params(20, "normal")
	params["mechanics"] = []
	params["layout"] = "coil_pin_l"
	var chain := Chain.new()
	root.add_child(chain)
	chain.start(params)
	for i in 600:
		await physics_frame
	var t: Chain.Track = chain.tracks[0]
	var n := t.cells.size()
	var head_before := t.head
	var sorted: Array = t.cells.duplicate()
	sorted.sort_custom(func(a, b): return a.offset < b.offset)
	var vi := n / 3
	while sorted[vi].kind == "splitter":
		vi += 1
	var victim: ChainCell = sorted[vi]
	var behind: ChainCell = sorted[vi + 1]
	var front: ChainCell = sorted[vi - 1]
	var behind_d := t.head - behind.offset
	var front_d := t.head - front.offset
	victim.take_damage(victim.hp * 10, "explosive")
	await physics_frame
	var sp := chain.spacing
	check(absf((t.head - behind.offset) - behind_d) < sp * 0.1, "後段位置不變")
	check((t.head - front.offset) < front_d - sp * 0.8, "前段退回約一格")
	var gaps := _gaps(chain, 0)
	var ok := true
	for g in gaps:
		if absf(g - sp) > 0.5:
			ok = false
	check(ok, "整條鏈等距相連（%d 隻）" % gaps.size())
	# 畫面上前段是慢慢滑回去，不是瞬移
	check(front.vis_d > t.head - front.offset + 1.0, "前段用滑的退回")
	for i in 120:
		await physics_frame
	check(absf(front.vis_d - (t.head - front.offset)) < 1.0, "滑回後畫面與邏輯位置一致")
	# 打掉鏈頭
	sorted = []
	for c in t.cells:
		if c.hp > 0:
			sorted.append(c)
	sorted.sort_custom(func(a, b): return a.offset < b.offset)
	var second: ChainCell = sorted[1]
	var second_d := t.head - second.offset
	sorted[0].take_damage(sorted[0].hp * 10, "explosive")
	await physics_frame
	check(absf((t.head - second.offset) - second_d) < sp * 0.1, "打掉最前面一隻，第二隻原地變成鏈頭")
	# 0.12.1：大廳、圖鑑的怪物預覽要畫整隻妖怪（0.12.0 曾誤畫成鏈身圓環）
	var icon := MonsterIcon.new()
	icon.size = Vector2(200, 200)
	icon.stage = 1
	root.add_child(icon)
	await process_frame
	var pc := icon.get_child(0) as ChainCell
	check(pc != null and pc.portrait, "怪物預覽畫整隻妖怪，不畫鏈身節點")
	icon.queue_free()
	print("chain_test fails=", _fails)
	quit(1 if _fails > 0 else 0)
