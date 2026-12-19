class_name PetView
extends Control
## 一隻寵物的圖（寵物分頁用）。locked 時畫成暗色剪影。

var pet := ""
var locked := false
var _t := 0.0
var animate := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if animate:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if pet == "":
		return
	var s := minf(size.x, size.y)
	if locked:
		modulate = Color(0.12, 0.14, 0.25, 0.9)
	CharacterArt.draw_pet(self, pet, Vector2(size.x * 0.5, size.y - 2), s, _t * 3.0)
