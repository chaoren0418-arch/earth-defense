class_name CommanderView
extends Control
## 一個指揮官造型的全身圖（角色分頁、造型選擇用）。

var skin := "commander"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	CharacterArt.draw_commander(self, skin, Vector2(size.x * 0.5, size.y - 4), s)
