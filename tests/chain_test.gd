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


## 復活：三條鏈的關卡，走過一半的都退到一半，沒走到的不動；血量、隻數、已打掉的都不變；不會馬上又輸。
func _revive() -> void:
	var params := Balance.stage_params(100, "normal")
	params["mechanics"] = ["surge"]
	params["layout"] = "coil_triple"
	var chain := Chain.new()
	root.add_child(chain)
	chain.start(params)
	var ends := [0]
	chain.reached_end.connect(func(): ends[0] += 1)
	for i in 700:
		await physics_frame
	var front: ChainCell = chain.front_cell()
	front.take_damage(front.hp * 20, "explosive")
	await physics_frame
	# 第 1 條快到終點、第 2 條走了八成、第 3 條才兩成
	chain.tracks[0].head = chain.tracks[0].length - 5.0
	chain.tracks[1].head = chain.tracks[1].length * 0.8
	chain.tracks[2].head = chain.tracks[2].length * 0.2
	for t in chain.tracks:
		t.rushed = true
	for i in 60:
		if ends[0] > 0:
			break
		await physics_frame
	check(ends[0] == 1 and not chain.is_running(), "走到終點停下來")
	var killed := chain.killed
	var left := chain.remaining()
	var hp := 0
	for c in chain.all_cells():
		hp += c.hp
	var third := chain.tracks[2].head
	chain.revive(0.5, 1.1, 0.6)
	check(chain.is_running() and chain.is_retreating(), "復活：鏈繼續動、正在往後退")
	var mono := true
	var last: float = chain.tracks[0].head
	for i in 66:
		await physics_frame
		mono = mono and chain.tracks[0].head <= last + 0.01
		last = chain.tracks[0].head
	check(mono, "退回途中只往後、不往前")
	var hp2 := 0
	for c in chain.all_cells():
		hp2 += c.hp
	check(absf(chain.tracks[0].head / chain.tracks[0].length - 0.5) < 0.01 and absf(chain.tracks[1].head / chain.tracks[1].length - 0.5) < 0.01, "走過一半的鏈都退到一半（%.2f、%.2f）" % [chain.tracks[0].head / chain.tracks[0].length, chain.tracks[1].head / chain.tracks[1].length])
	check(absf(chain.tracks[2].head - third) < 1.0, "還沒走到一半的鏈不動")
	check(chain.killed == killed and chain.remaining() == left and hp2 == hp, "打掉的數量、剩下的隻數和血量不變")
	check(absf(chain.tracks[0].cells[-1].vis_d - (chain.tracks[0].head - chain.tracks[0].cells[-1].offset)) < 1.0, "畫面位置跟著一起退")
	# 退回途中打掉鏈頭，也不會把鏈往前推
	chain.tracks[0].head = chain.tracks[0].length * 0.9
	chain.revive(0.5, 1.0, 0.5)
	for i in 20:
		await physics_frame
	var h0: float = chain.tracks[0].head
	var hc: ChainCell = null
	for c in chain.tracks[0].cells:
		if hc == null or c.offset < hc.offset:
			hc = c
	hc.take_damage(hc.hp * 20, "explosive")
	await physics_frame
	check(chain.tracks[0].head < h0, "退回途中打掉鏈頭，鏈不會往前跳")
	for i in 200:
		await physics_frame
	check(ends[0] == 1, "復活後 3 秒內不會又走到終點")
	chain.queue_free()
	# 走到終點的同一刻全部打光：復活後直接算過關，不會卡住
	var p2 := Balance.stage_params(1, "normal")
	p2["hps"] = [5, 5]
	p2["kinds"] = ["normal", "normal"]
	chain = Chain.new()
	root.add_child(chain)
	chain.start(p2)
	var cleared := [0]
	chain.cleared.connect(func(): cleared[0] += 1)
	for i in 300:
		await physics_frame
	chain.tracks[0].head = chain.tracks[0].length + 1.0
	await physics_frame
	for i in 5:
		for c in chain.all_cells():
			c.take_damage(500, "explosive")
		await physics_frame
	check(chain.remaining() == 0 and cleared[0] == 0, "停住時打光不會自己結束")
	chain.revive(0.5, 1.0, 0.5)
	check(cleared[0] == 1, "復活時已經沒有怪：直接過關")
	chain.queue_free()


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
	chain.queue_free()
	await _revive()
	print("chain_test fails=", _fails)
	quit(1 if _fails > 0 else 0)
