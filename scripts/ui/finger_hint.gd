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
	# 大按鈕指右半邊（不蓋住按鈕中間的字），小按鈕指右下角；靠畫面邊緣時往內移，手指不會被切掉
	var at := Vector2(0.78, 0.45) if target.size.x > 300.0 else Vector2(0.58, 0.28)
	var p := target.global_position + target.size * at
	p.x = clampf(p.x, 8.0, GameConfig.SCREEN_SIZE.x - size.x - 22.0)
	global_position = p
