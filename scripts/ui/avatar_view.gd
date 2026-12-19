class_name AvatarView
extends Control
## 上方資源列左邊的頭像：圓框裡畫目前造型的指揮官上半身（超出圓框的部分會被裁掉）。

var _face: Control
var _ring: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	PlayerData.changed.connect(_redraw)


func _redraw() -> void:
	_face.queue_redraw()


func _draw() -> void:
	draw_circle(size * 0.5, minf(size.x, size.y) * 0.5, Color(0.16, 0.22, 0.42))


func _draw_face() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var skin := String(PlayerData.character().get("skin", "commander"))
	# 只看得到頭和肩膀：把整個人放大、往下移，讓頭在圓框中間
	CharacterArt.draw_commander(_face, skin, c + Vector2(0, r * 2.5), r * 3.4)


func _draw_ring() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	_ring.draw_arc(c, r - 3, 0.0, TAU, 48, UiKit.COLOR_YELLOW, 6.0)
