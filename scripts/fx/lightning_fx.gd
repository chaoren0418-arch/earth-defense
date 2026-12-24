class_name LightningFx
extends Node2D
## 連鎖閃電的折線特效，很快就淡掉。

var points := PackedVector2Array()
var duration := 0.25
## 外圈光的粗細（亮心是它的 0.3 倍）。
var width := 14.0
var color := Color(0.5, 0.8, 1.0)
var _t := 0.0


func _ready() -> void:
	# 每段之間加一點隨機抖動，看起來像電流。
	var jagged := PackedVector2Array()
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		jagged.append(a)
		for k in range(1, 4):
			var p := a.lerp(b, k / 4.0)
			var n := (b - a).orthogonal().normalized()
			jagged.append(p + n * randf_range(-18.0, 18.0))
	if points.size() > 0:
		jagged.append(points[points.size() - 1])
	points = jagged


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if points.size() < 2:
		return
	var a := 1.0 - _t / duration
	draw_polyline(points, Color(color.r, color.g, color.b, 0.5 * a), width)
	draw_polyline(points, Color(0.9, 0.97, 1.0, a), width * 0.29)
