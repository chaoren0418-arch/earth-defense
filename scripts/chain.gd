class_name Chain
extends Node2D
## 怪物鏈：一關裡的所有怪物。第二階段起一關可以有 1～3 條鏈（track），
## 每條各走自己的路線（data/layouts.json），可能從左右兩側進場、繞過岩石。
## - 開場先快速進場，之後用關卡設定的速度前進。
## - 打掉的怪物留下空位，後面的怪不會補上來（每條鏈整體等速前進）。
## - 任何一條鏈裡還活著的怪物走到終點 = 防線失守，直接輸。
## - 全部打光 = 過關。
## - 岩石會擋住玩家的子彈（磁軌砲、電弧、迫擊砲等例外，見各武器）。
## 關卡機制也在這裡處理：狂暴加速、再生、分裂、突進、進化。

signal cell_died(cell: ChainCell)
signal cell_damaged(cell: ChainCell, amount: int, crit: bool)
signal chest_opened(cell: ChainCell)
signal reached_end
signal cleared
## 關卡機制觸發（"enrage"／"surge"／"evolve"），HUD 用來提示、音效用來播放。
signal mechanic_triggered(id: String)

const CELL_SCENE := preload("res://scenes/chain_cell.tscn")


class Track:
	var curve: Curve2D
	var length := 0.0
	var head := 0.0
	var rush_until := 0.0
	## 進場衝刺結束後就不再衝刺（中間被打斷、鏈頭退回時不會又衝一次）。
	var rushed := false
	var cells: Array[ChainCell] = []
	## 冰晶砲專長：減速程度（0～上限）。
	var chill := 0.0
	var chill_cap := 0.3
	## 冰晶砲覺醒：凍結到這個時間點前完全停住。
	var frozen_until := 0.0
	## 散射砲專長：這一秒內還能被擊退幾像素。
	var knock_budget := 0.0
	## 0.13：這條長龍的屬性。
	var element := ""
	## 身體節點的圖（跟這條龍的鏈頭同一隻妖怪；空的＝用那一區一般怪的身體）。
	var body_art := ""
	var end_point := Vector2.ZERO
	## 復活後退回時，鏈頭要退到的位置（t.head 的值）；NAN = 沒有在退。
	var retreat_to := NAN
	var retreat_v := 0.0


## 相鄰兩隻怪物沿路線的間距。
@export var spacing := 100.0
@export var rush_speed := 900.0
## 中間被打掉時，前段退回補位的速度（像素／秒，只影響畫面，邏輯上立刻補位）。
@export var retreat_speed := 700.0

var tracks: Array[Track] = []
## 第一條鏈的路線（舊程式相容用）。
var curve: Curve2D
var path_length := 0.0
var speed := 55.0
## 冰凍力場等效果會調低這個倍率。
var speed_multiplier := 1.0
## 時間扭曲卡：關卡機制（狂暴、突進）的加速打幾折（0.3 = 加速幅度少 30%）。
var warp := 0.0
var total_cells := 0
var killed := 0
## 第十階段：怪物主題用的關卡（副本、挑戰等沒有關卡的是 0 = 不套主題）。
var theme_stage := 0
## 0.12.6：副本關主、討伐巨獸的圖（鏈頭 kind 是 boss 時用）和半徑（0 = 照一般關主）。
var boss_art := ""
var boss_radius := 0.0
## 0.12.6：副本鏈身的顏色（金幣副本偏金、碎片副本偏水晶藍）。
var cell_tint := Color.WHITE
var mechanics: Array = []
var enraged := false
## 岩石：Vector3(x, y, 半徑)。
var rocks: Array[Vector3] = []
## 散射砲專長：每秒最多擊退幾像素（Player 依卡牌等級設定）。
var knock_cap_per_sec := 0.0
var time := 0.0

var _initial_cells := 0
## 分裂出來、下一格才生的小怪：{track, hp, offset, resist}。
var _pending: Array[Dictionary] = []
var _running := false
## 有一條鏈走到終點、停下來等玩家決定要不要復活。
var _breached := false
## 復活後怪物退回時，還要停多久才再往前走（秒）。
var _hold_until := -1.0
var _surge_until := -1.0
var _next_surge := 0.0
var _next_evolve := 0.0


## params 來自 Balance.stage_params()。
func start(params: Dictionary) -> void:
	for t in tracks:
		for cell in t.cells:
			if is_instance_valid(cell):
				cell.queue_free()
	tracks.clear()
	rocks.clear()
	spacing = float(params.get("spacing", spacing))
	var layout: Dictionary = Balance.layouts().get(String(params.get("layout", "snake_l")), Balance.layouts()["snake_l"])
	for r in layout.get("rocks", []):
		rocks.append(Vector3(float(r[0]), float(r[1]), float(r[2])))
	var shares: Array = []
	for tdef in layout["tracks"]:
		var t := Track.new()
		t.curve = ChainPath.build_track(tdef, int(params["rows"]))
		t.length = t.curve.get_baked_length()
		t.rush_until = t.length * float(params["rush_ratio"])
		t.head = -float(tdef.get("delay", 0.0))
		var pts := t.curve.get_baked_points()
		t.end_point = pts[pts.size() - 1]
		var els: Array = params.get("elements", [])
		if not els.is_empty():
			t.element = String(els[tracks.size() % els.size()])
		tracks.append(t)
		shares.append(float(tdef["share"]))
	curve = tracks[0].curve
	path_length = tracks[0].length
	_build_track_lines()
	speed = float(params["speed"])
	speed_multiplier = 1.0
	mechanics = params.get("mechanics", [])
	enraged = false
	killed = 0
	_pending.clear()
	time = 0.0
	_breached = false
	_hold_until = -1.0
	_surge_until = -1.0
	_next_surge = float(Balance.mechanic("surge").get("every", 12.0))
	_next_evolve = float(Balance.mechanic("evolve").get("every", 20.0))

	var hps: Array = params["hps"]
	var kinds: Array = params["kinds"]
	var resist := float(params.get("resist_multiplier", 0.5))
	var assign := Balance.assign_tracks(hps.size(), shares)
	# REN 12/23：身體配色要跟鏈頭的妖怪一致。帶著關主（章節關主、副本關主、討伐巨獸）的那條龍，身體用關主自己的節點
	for i in kinds.size():
		if String(kinds[i]) == "boss":
			var bid := boss_body_id(params)
			if bid != "" and Art.texture("chain_node_" + bid):
				tracks[int(assign[i][0])].body_art = "chain_node_" + bid
	total_cells = hps.size()
	_initial_cells = total_cells
	# 0.12：從鏈尾往鏈頭生成，畫的順序就是鏈頭在最上面（鏈身一節壓一節，像參考圖）
	for i in range(total_cells - 1, -1, -1):
		var ti := int(assign[i][0])
		_spawn_cell(ti, int(hps[i]), String(kinds[i]), spacing * int(assign[i][1]), resist)
	_running = true
	queue_redraw()


func _spawn_cell(track_index: int, hp: int, kind: String, offset: float, resist: float) -> ChainCell:
	var t := tracks[track_index]
	var cell := CELL_SCENE.instantiate() as ChainCell
	cell.setup(hp, kind, offset, resist)
	cell.apply_theme(theme_stage)
	# 副本關主有自己的身體圖，不用再染色；沒有專屬身體的龍才染成副本的顏色
	if kind != "boss" and kind != "chest" and t.body_art == "":
		cell.self_modulate = cell_tint
	if kind == "boss" and boss_art != "":
		cell.boss_art = boss_art
		if boss_radius > 0.0:
			cell.radius = boss_radius
	cell.seg_len = spacing
	cell.path = t.curve
	cell.track = track_index
	cell.element = t.element
	if t.body_art != "":
		cell.body_art = t.body_art
	cell.position = t.curve.sample_baked(0.0)
	if mechanics.has("regen"):
		var m := Balance.mechanic("regen")
		cell.regen_per_sec = float(m["per_sec"])
		cell.regen_delay = float(m["delay"])
	cell.labels_by_chain = true
	cell.died.connect(_on_cell_died)
	cell.damaged.connect(func(c: ChainCell, amount: int, crit: bool) -> void: cell_damaged.emit(c, amount, crit))
	add_child(cell)
	t.cells.append(cell)
	return cell


## 關主的身體節點 id：討伐巨獸 raid_<id>、副本關主 dungeon_<id>、一般關卡是那一章的關主。
func boss_body_id(params: Dictionary) -> String:
	if params.has("raid_boss"):
		return "raid_" + String(params["raid_boss"])
	if params.has("dungeon"):
		return "dungeon_" + String(params["dungeon"])
	if theme_stage > 0:
		return String(Balance.chapter_boss(theme_stage)["id"])
	return ""


func stop() -> void:
	_running = false


## 復活：走過 ratio（0.5 = 路線一半）的每一條鏈都沿著路線退回那裡，沒走到的不動。
## 退回用 seconds 秒滑過去，退完再停 hold 秒才往前走。血量、打掉的節數、狂暴都不變。
## 只看走到終點的那條不夠：一關最多 3 條鏈，另一條如果也快到了，復活完馬上又輸。
func revive(ratio: float, seconds: float, hold: float) -> void:
	for t in tracks:
		if t.cells.is_empty():
			continue
		var first := INF
		for cell in t.cells:
			first = minf(first, cell.offset)
		var target := t.length * ratio + first
		if t.head > target:
			t.retreat_to = target
			t.retreat_v = (t.head - target) / maxf(0.01, seconds)
	_hold_until = time + seconds + hold
	# 突進中復活：這次突進算結束，不會一退完就又衝過來
	_surge_until = -1.0
	_next_surge = maxf(_next_surge, _hold_until + 3.0)
	_breached = false
	_running = true
	if remaining() == 0:
		# 走到終點的同一刻，最後一隻也被打掉了
		_running = false
		cleared.emit()


func is_retreating() -> bool:
	return time < _hold_until


func is_running() -> bool:
	return _running


func remaining() -> int:
	var n := _pending.size()
	for t in tracks:
		n += t.cells.size()
	return n


func all_cells() -> Array[ChainCell]:
	var list: Array[ChainCell] = []
	for t in tracks:
		list.append_array(t.cells)
	return list


## 0 = 剛進場，1 = 已到終點。取所有鏈裡最危險的那條。HUD 用來顯示危險程度。
func danger_ratio() -> float:
	var worst := 0.0
	for t in tracks:
		for cell in t.cells:
			worst = maxf(worst, cell.danger)
	return clampf(worst, 0.0, 1.0)


## 已進場的怪，從最危險（最接近終點）排到最不危險。
func cells_from_front() -> Array[ChainCell]:
	var list: Array[ChainCell] = []
	for cell in all_cells():
		if cell.is_targetable():
			list.append(cell)
	list.sort_custom(func(a: ChainCell, b: ChainCell) -> bool: return a.danger > b.danger)
	return list


## 最危險（最接近終點）的那隻還活著、已進場的怪物。
func front_cell() -> ChainCell:
	var best: ChainCell = null
	for cell in all_cells():
		if cell.is_targetable() and (best == null or cell.danger > best.danger):
			best = cell
	return best


## 範圍內所有可被攻擊的怪。
func cells_near(center: Vector2, radius: float) -> Array[ChainCell]:
	var list: Array[ChainCell] = []
	for cell in all_cells():
		if not cell.is_targetable():
			continue
		var r := radius + cell.radius
		if cell.position.distance_squared_to(center) <= r * r:
			list.append(cell)
	return list


## 這個點是否在岩石裡（擋子彈用）。
func rock_at(point: Vector2, margin := 0.0) -> bool:
	for r in rocks:
		var rr := r.z + margin
		if Vector2(r.x, r.y).distance_squared_to(point) <= rr * rr:
			return true
	return false


## 從 (x, y_from) 往正上方直射到 y_to，中間會不會被岩石擋住。
func line_blocked(x: float, y_from: float, y_to: float, half_width := 10.0) -> bool:
	for r in rocks:
		if absf(r.x - x) < r.z + half_width and r.y < y_from and r.y > y_to:
			return true
	return false


## 散射砲專長：把被打中的那條鏈往回推（每秒有上限，且不會推回進場衝刺區）。
func knock_back(track_index: int, pixels: float) -> void:
	if track_index < 0 or track_index >= tracks.size():
		return
	var t := tracks[track_index]
	var amount := minf(pixels, t.knock_budget)
	if amount <= 0.0:
		return
	t.knock_budget -= amount
	t.head = maxf(t.rush_until, t.head - amount)


## 奇點砲的黑洞：把那條鏈往回拉（不受散射砲的每秒上限影響，但同樣不會拉回進場衝刺區）。
func pull_back(track_index: int, pixels: float) -> void:
	if track_index < 0 or track_index >= tracks.size():
		return
	var t := tracks[track_index]
	t.head = maxf(t.rush_until, t.head - pixels)


## 冰晶砲專長：被打中的那條鏈變慢（疊加到上限，會慢慢退）。
func add_chill(track_index: int, amount: float, cap: float) -> void:
	if track_index < 0 or track_index >= tracks.size():
		return
	var t := tracks[track_index]
	t.chill_cap = maxf(t.chill_cap, cap)
	t.chill = minf(t.chill_cap, t.chill + amount)


func freeze(track_index: int, seconds: float) -> void:
	if track_index < 0 or track_index >= tracks.size():
		return
	var t := tracks[track_index]
	t.frozen_until = maxf(t.frozen_until, time + seconds)


func track_chill(track_index: int) -> float:
	return tracks[track_index].chill if track_index < tracks.size() else 0.0


## 目前整體的速度倍率（不含冰晶減速）：卡牌、狂暴、突進。
func global_speed_x() -> float:
	var x := speed_multiplier
	if enraged:
		x *= 1.0 + (float(Balance.mechanic("enrage")["speed_x"]) - 1.0) * (1.0 - warp)
	if time < _surge_until:
		x *= 1.0 + (float(Balance.mechanic("surge")["speed_x"]) - 1.0) * (1.0 - warp)
	return x


func is_surging() -> bool:
	return time < _surge_until


## 路線用 Line2D 畫：圓角接頭一次畫成一整塊。原本每個轉角點各畫一個圓補接縫，
## 一條路線有好幾百個點，手機上會變成好幾百次繪圖呼叫。
var _track_lines: Array[Line2D] = []
var _deco: Node2D


func _build_track_lines() -> void:
	for l in _track_lines:
		l.queue_free()
	_track_lines.clear()
	# 第九階段：REN 要求不讓玩家看到軌道，怪物路線不再畫底色和邊線（只有怪物本身在走）。
	if _deco:
		_deco.queue_free()
	_deco = Node2D.new()
	_deco.name = "Deco"
	_deco.draw.connect(_draw_deco)
	add_child(_deco)


## 所有怪物的血量數字畫在這一層（在怪物上面），合併繪圖呼叫。
var _label_layer: Node2D


func _ensure_label_layer() -> void:
	if _label_layer:
		return
	_label_layer = Node2D.new()
	_label_layer.name = "CellLabels"
	_label_layer.z_index = 2
	_label_layer.draw.connect(_draw_labels)
	add_child(_label_layer)


func _draw_labels() -> void:
	for t in tracks:
		for c in t.cells:
			if is_instance_valid(c) and c.visible:
				_label_layer.draw_set_transform(c.position, 0.0, c.scale)
				c.draw_marks(_label_layer)
				c.draw_label(_label_layer, Vector2.ZERO)
	_label_layer.draw_set_transform(Vector2.ZERO)
	_draw_status_icons()


## 0.12.6 狀態小圖示（第十一批 status_*）：怪物頭上顯示燃燒、中毒、流血、易傷（被標記）；
## 減速、凍住是整條鏈的狀態，只畫在鏈頭上。沒有圖就不畫（照舊只有顏色圈）。
const STATUS_ICON := 34.0
const ELEM_ICON := 58.0


func _draw_status_icons() -> void:
	if Art.texture("status_burn") == null:
		return
	for t in tracks:
		_draw_track_element(t)
		var head_done := false
		for c in t.cells:
			if not is_instance_valid(c) or not c.visible:
				continue
			var icons: Array[String] = []
			for tag in ["burn", "poison", "bleed"]:
				if c.has_dot(tag):
					icons.append("status_" + tag)
			if c.is_shocked():
				icons.append("status_mark")
			if not head_done and c.is_head:
				head_done = true
				if time < t.frozen_until:
					icons.append("status_frozen")
				elif t.chill > 0.05:
					icons.append("status_slow")
			if icons.is_empty():
				continue
			var y := c.position.y - c.radius * c.scale.y - 18.0
			var x0 := c.position.x - (icons.size() - 1) * STATUS_ICON * 0.5
			for k in icons.size():
				Art.draw_centered(_label_layer, icons[k], Vector2(STATUS_ICON, STATUS_ICON), Color.WHITE, Vector2(x0 + k * STATUS_ICON, y))


## 0.13：鏈頭旁邊畫這條長龍的屬性徽章（左上角）。
func _draw_track_element(t: Track) -> void:
	if t.element == "":
		return
	for c in t.cells:
		if is_instance_valid(c) and c.visible and c.is_head:
			var r := c.radius * c.scale.x
			Art.draw_centered(_label_layer, "elem_" + t.element, Vector2(ELEM_ICON, ELEM_ICON), Color.WHITE, c.position + Vector2(-r * 0.95, -r * 0.95))
			return


func _process(_delta: float) -> void:
	_ensure_label_layer()
	_label_layer.queue_redraw()


func _physics_process(delta: float) -> void:
	if not _running or tracks.is_empty():
		return
	time += delta
	_update_mechanics()
	var gx := global_speed_x()
	for ti in tracks.size():
		var t := tracks[ti]
		t.knock_budget = minf(knock_cap_per_sec, t.knock_budget + knock_cap_per_sec * delta)
		t.chill = maxf(0.0, t.chill - 0.12 * delta)
		var v := rush_speed
		if t.rushed or t.head >= t.rush_until:
			t.rushed = true
			v = speed * gx * (1.0 - t.chill)
			if time < t.frozen_until:
				v = 0.0
		var retreating := not is_nan(t.retreat_to)
		if retreating:
			t.head = minf(t.head, maxf(t.retreat_to, t.head - t.retreat_v * delta))
			if t.head <= t.retreat_to:
				t.retreat_to = NAN
		elif time >= _hold_until:
			t.head += v * delta
		var head_cell: ChainCell = null
		for cell in t.cells:
			if head_cell == null or cell.offset < head_cell.offset:
				head_cell = cell
		for cell in t.cells:
			var h := cell == head_cell
			cell.set_head(h)
			var d := t.head - cell.offset
			cell.progress = d
			cell.danger = d / t.length
			# 畫面位置：往前走直接跟上；中間被打掉、前段要退回補位時，用 retreat_speed 滑回去
			if cell.vis_d > d and not retreating:
				cell.vis_d = maxf(d, cell.vis_d - retreat_speed * delta)
			else:
				cell.vis_d = d
			if cell.vis_d < 0.0:
				cell.set_on_path(false)
				continue
			cell.set_on_path(true)
			var at := minf(cell.vis_d, t.length)
			cell.position = t.curve.sample_baked(at)
			var ahead := t.curve.sample_baked(minf(at + 10.0, t.length))
			if ahead.distance_squared_to(cell.position) > 1.0:
				var f := (ahead - cell.position).angle()
				if absf(angle_difference(cell.facing, f)) > 0.03:
					cell.facing = f
					cell.queue_redraw()
			cell.follow_path()
			if d >= t.length and _running:
				_running = false
				_breached = true
				reached_end.emit()
				return


func _update_mechanics() -> void:
	if mechanics.has("surge") and time >= _next_surge:
		var m := Balance.mechanic("surge")
		_surge_until = time + float(m["duration"])
		_next_surge = time + float(m["every"])
		mechanic_triggered.emit("surge")
	if mechanics.has("evolve") and time >= _next_evolve:
		var m := Balance.mechanic("evolve")
		_next_evolve = time + float(m["every"])
		for cell in all_cells():
			if cell.is_targetable():
				cell.evolve(float(m["hp_gain"]))
		mechanic_triggered.emit("evolve")


## 鏈永遠連在一起：一隻怪被打掉，前段（比牠更接近終點的那些）退回一格補位，後段不動。
## 做法：鏈頭往回一格，後段每隻的 offset 也減一格（兩者相抵，後段位置不變）。
## 分裂怪例外：裂出的小怪補進原位，後段往後推（鏈變長，前段不動）。
func _close_gap(cell: ChainCell, inserted: int) -> void:
	if cell.track >= tracks.size():
		return
	var t := tracks[cell.track]
	var o := cell.offset
	var shift := spacing * float(inserted - 1)  # inserted = 0 時 = -spacing
	if inserted == 0:
		t.head -= spacing
		t.retreat_to -= spacing  # 退回途中打掉鏈頭：目的地跟著少一格（沒在退時是 NAN，減了還是 NAN）
	for c in t.cells:
		if c != cell and c.offset > o + 0.5:
			c.offset += shift
	# 同一格裡還沒生出來的小怪也要跟著移，不然範圍攻擊一次打倒好幾隻時，會有兩隻疊在一起、另一處空一格
	for p in _pending:
		if int(p["track"]) == cell.track and float(p["offset"]) > o + 0.5:
			p["offset"] = float(p["offset"]) + shift


func _on_cell_died(cell: ChainCell) -> void:
	var minis := int(Balance.mechanic("splitter")["minis"]) if cell.kind == "splitter" else 0
	_close_gap(cell, minis)
	if cell.track < tracks.size():
		tracks[cell.track].cells.erase(cell)
	killed += 1
	if cell.kind == "splitter":
		_split(cell)
	cell_died.emit(cell)
	if cell.is_chest:
		chest_opened.emit(cell)
	if mechanics.has("enrage") and not enraged and killed >= _initial_cells * float(Balance.mechanic("enrage")["at_kill_ratio"]):
		enraged = true
		mechanic_triggered.emit("enrage")
	if remaining() == 0 and _running:
		_running = false
		cleared.emit()


## 分裂怪被打倒：在原地後面生出小怪（同一條鏈，跟著鏈走）。
func _split(cell: ChainCell) -> void:
	var m := Balance.mechanic("splitter")
	var n := int(m["minis"])
	for k in n:
		var off := cell.offset + spacing * k
		var p := {"track": cell.track, "hp": maxi(1, roundi(cell.max_hp * float(m["mini_hp"]))), "offset": off, "resist": cell.resist_multiplier}
		_pending.append(p)
		_spawn_pending.call_deferred(p)
	total_cells += n


func _spawn_pending(p: Dictionary) -> void:
	if not _pending.has(p):
		return  # 已經換關
	_pending.erase(p)
	var track_index := int(p["track"])
	var offset := float(p["offset"])
	if _running or _breached:
		var mini := _spawn_cell(track_index, int(p["hp"]), "mini", offset, float(p["resist"]))
		# 插進繪圖順序裡：排在前一隻的下面，身體才是一節壓一節，不會有小怪浮在上面
		var front: ChainCell = null
		for c in tracks[track_index].cells:
			if c.offset < offset - 0.5 and (front == null or c.offset > front.offset):
				front = c
		if front:
			move_child(mini, front.get_index())


func _draw() -> void:
	pass  # 路線、終點、岩石都畫在子節點（見 _build_track_lines），怪物才會蓋在上面


## 終點防線和岩石：畫在路線線條上面、怪物下面。
func _draw_deco() -> void:
	if tracks.is_empty():
		return
	# 0.11.2：REN 不要終點的標記和說明（防線本身就是終點），終點不再畫東西
	# 岩石：有 rock.png 就用圖；沒有就用程式畫一顆有明暗面、粗黑邊、地上影子的石頭
	for r in rocks:
		var c := Vector2(r.x, r.y)
		_deco.draw_set_transform(c + Vector2(0, r.z * 0.78), 0.0, Vector2(1.0, 0.34))
		_deco.draw_circle(Vector2.ZERO, r.z * 1.02, Color(0, 0, 0, 0.32))
		_deco.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if Art.draw_centered(_deco, "rock", Vector2(r.z, r.z) * 2.2, Color.WHITE, c):
			continue
		var pts := PackedVector2Array()
		for i in 9:
			var rr := r.z * (0.9 + 0.1 * sin(i * 2.3 + r.x))
			pts.append(Vector2.RIGHT.rotated(TAU * i / 9.0) * rr)
		var ring := func(k: float, off := Vector2.ZERO) -> PackedVector2Array:
			var out := PackedVector2Array()
			for p in pts:
				out.append(c + off + p * k)
			return out
		_deco.draw_colored_polygon(ring.call(1.07), Color(0.1, 0.08, 0.12))
		_deco.draw_colored_polygon(ring.call(0.96), Color(0.33, 0.3, 0.36))
		_deco.draw_colored_polygon(ring.call(0.8, Vector2(-r.z * 0.1, -r.z * 0.13)), Color(0.47, 0.44, 0.5))
		_deco.draw_colored_polygon(ring.call(0.48, Vector2(-r.z * 0.2, -r.z * 0.28)), Color(0.62, 0.59, 0.65))
		# 裂縫和一點青苔
		var line := Color(0.17, 0.14, 0.2)
		_deco.draw_polyline(PackedVector2Array([c + Vector2(0.05, -0.5) * r.z, c + Vector2(0.2, -0.12) * r.z, c + Vector2(0.06, 0.16) * r.z, c + Vector2(0.24, 0.5) * r.z]), line, 4.0, true)
		_deco.draw_polyline(PackedVector2Array([c + Vector2(0.2, -0.12) * r.z, c + Vector2(0.52, 0.02) * r.z]), line, 3.0, true)
		_deco.draw_circle(c + Vector2(-0.46, 0.4) * r.z, r.z * 0.15, Color(0.38, 0.5, 0.3))
		_deco.draw_circle(c + Vector2(-0.24, 0.52) * r.z, r.z * 0.11, Color(0.45, 0.58, 0.34))
