class_name FingerHint
extends Control
## 新手提示的手指（0.13）：在要按的按鈕上點一點。跟著 target 走，target 不見就消失；不擋點擊。

var target: Control
var _icon: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(120, 120)
	_icon = UiKit.icon(self, "ui_finger", Rect2(0, 0, 120, 120))
	var t := create_tween().set_loops()
	t.tween_property(_icon, "position", Vector2(14, 22), 0.45).set_trans(Tween.TRANS_SINE)
	t.tween_property(_icon, "position", Vector2.ZERO, 0.45).set_trans(Tween.TRANS_SINE)


func _process(_delta: float) -> void:
	if target == null or not is_instance_valid(target):
		queue_free()
		return
	visible = target.is_visible_in_tree()
	global_position = target.global_position + target.size * Vector2(0.62, 0.5)
