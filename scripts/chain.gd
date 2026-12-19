class_name Chain
extends Node2D
## 怪物鏈：一長串怪物沿 S 形路線往下走。
## - 開場先快速進場，之後用關卡設定的速度前進。
## - 打掉的怪物留下空位，後面的怪不會補上來（鏈子整體等速前進）。
## - 還活著的怪物裡最前面那隻走到終點 = 防線失守，直接輸。
## - 全部打光 = 過關。

signal cell_died(cell: ChainCell)
signal chest_opened(cell: ChainCell)
signal reached_end
signal cleared

const CELL_SCENE := preload("res://scenes/chain_cell.tscn")

## 相鄰兩隻怪物沿路線的間距。
@export var spacing := 100.0
@export var rush_speed := 900.0

var curve: Curve2D
var path_length := 0.0
var head_progress := 0.0
var speed := 45.0
var rush_until := 0.0
var total_cells := 0

var _cells: Array[ChainCell] = []
var _running := false


func start(stage: Dictionary) -> void:
	for cell in _cells:
		if is_instance_valid(cell):
			cell.queue_free()
	_cells.clear()

	curve = ChainPath.build(int(stage["rows"]))
	path_length = curve.get_baked_length()
	speed = float(stage["speed"])
	rush_until = path_length * float(stage["rush_ratio"])
	head_progress = 0.0
	total_cells = int(stage["cells"])
	var chests: Array = stage["chests"]
	for i in total_cells:
		var hp := float(stage["hp_base"]) + float(stage["hp_growth"]) * i
		var chest := chests.has(i)
		if chest:
			hp *= float(stage["chest_hp_x"])
		var cell := CELL_SCENE.instantiate() as ChainCell
		cell.setup(roundi(hp), chest, spacing * i)
		cell.position = curve.sample_baked(0.0)
		cell.died.connect(_on_cell_died)
		add_child(cell)
		_cells.append(cell)
	_running = true
	queue_redraw()


func stop() -> void:
	_running = false


func remaining() -> int:
	return _cells.size()


## 最前面那隻還活著的怪物走了多遠（像素）。
func front_progress() -> float:
	var front := 0.0
	for cell in _cells:
		front = maxf(front, head_progress - cell.offset)
	return front


## 0 = 剛進場，1 = 已到終點。HUD 用來顯示危險程度。
func danger_ratio() -> float:
	if path_length <= 0.0:
		return 0.0
	return clampf(front_progress() / path_length, 0.0, 1.0)


## 最前面那隻還活著、已進場的怪物（自動測試用）。
func front_cell() -> ChainCell:
	var best: ChainCell = null
	var best_d := -INF
	for cell in _cells:
		var d := head_progress - cell.offset
		if cell.on_path and d > best_d:
			best_d = d
			best = cell
	return best


func _physics_process(delta: float) -> void:
	if not _running or curve == null:
		return
	head_progress += (rush_speed if head_progress < rush_until else speed) * delta
	var front := -INF
	for cell in _cells:
		var d := head_progress - cell.offset
		if d < 0.0:
			cell.set_on_path(false)
			continue
		cell.set_on_path(true)
		cell.position = curve.sample_baked(minf(d, path_length))
		front = maxf(front, d)
	if front >= path_length:
		_running = false
		reached_end.emit()


func _on_cell_died(cell: ChainCell) -> void:
	_cells.erase(cell)
	cell_died.emit(cell)
	if cell.is_chest:
		chest_opened.emit(cell)
	if _cells.is_empty() and _running:
		_running = false
		cleared.emit()


func _draw() -> void:
	if curve == null:
		return
	# 路線軌道（佔位；之後可換成美術的地形）
	# 用不透明色畫，轉角重疊處才不會出現深淺不一的接縫；轉角補圓讓接頭變圓。
	var pts := curve.get_baked_points()
	var track := Color(0.08, 0.11, 0.22)
	draw_polyline(pts, track, 104.0)
	for i in curve.point_count:
		draw_circle(curve.get_point_position(i), 52.0, track)
	draw_polyline(pts, Color(0.3, 0.42, 0.7), 3.0, true)
	# 終點：防線
	var end := pts[pts.size() - 1]
	draw_circle(end, 60.0, Color(1.0, 0.25, 0.25, 0.25))
	draw_arc(end, 60.0, 0.0, TAU, 40, Color(1.0, 0.35, 0.35, 0.8), 4.0)
