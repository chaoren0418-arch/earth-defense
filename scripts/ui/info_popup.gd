class_name InfoPopup
extends Control
## 「i」按鈕打開的說明：標題＋一行一件事，點任何地方關閉。長說明都收在這裡，畫面上只留圖和短字。


static func open(host: Node, title: String, lines: Array) -> InfoPopup:
	var layer := CanvasLayer.new()
	layer.layer = 58
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var root := host.get_tree().current_scene if host.get_tree().current_scene else host
	root.add_child(layer)
	var p := InfoPopup.new()
	p.size = GameConfig.SCREEN_SIZE
	layer.add_child(p)
	p._fill(title, lines)
	return p


func _fill(title: String, lines: Array) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.82)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var row := 104.0
	var h := 190.0 + lines.size() * row + 40.0
	var box := InfoKit.pill(self, Rect2(80, (size.y - h) * 0.5 - 60, 920, h), Color(0.09, 0.12, 0.26, 0.98), UiKit.COLOR_YELLOW, 32)
	InfoKit.big(box, title, Rect2(30, 34, 860, 90), 60, UiKit.COLOR_YELLOW)
	for i in lines.size():
		var line := UiKit.label(box, String(lines[i]), Rect2(50, 160 + i * row, 820, row - 8), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(0.96, 0.98, 1.0), true)
		line.material = null
	UiKit.label(self, UiKit.i18n().t("reward.tap_close"), Rect2(240, box.position.y + h + 24, 600, 60), 34, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		get_parent().queue_free()
