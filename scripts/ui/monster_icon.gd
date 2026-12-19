class_name MonsterIcon
extends Control
## 怪物外形預覽：用戰鬥中同一個怪物元件（有 Muse 的圖就是圖，沒有就是程式畫的佔位圖形），不顯示血量。

const CELL_SCENE := preload("res://scenes/chain_cell.tscn")

var kind := "normal"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cell := CELL_SCENE.instantiate() as ChainCell
	cell.setup(1, kind, 0.0, 0.5)
	cell.labels_by_chain = true
	cell.monitoring = false
	cell.monitorable = false
	add_child(cell)
	cell.set_on_path(true)
	var s := minf(size.x, size.y) / (cell.radius * 2.6)
	cell.scale = Vector2(s, s)
	cell.position = size * 0.5
	cell.set_process(false)
