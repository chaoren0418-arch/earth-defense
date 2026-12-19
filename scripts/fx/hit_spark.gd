class_name HitSpark
extends Node2D
## 命中火花：幾條往外噴的短線，0.18 秒消失。

@export var color := Color(1.0, 0.9, 0.5)
@export var count := 6
@export var length := 26.0

var _t := 0.0
var _dirs: Array[Vector2] = []
const DURATION := 0.18


func _ready() -> void:
	for i in count:
		_dirs.append(Vector2.UP.rotated(randf_range(-1.6, 1.6)) * randf_range(0.6, 1.0))


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / DURATION
	var c := color
	c.a = 1.0 - k
	for d in _dirs:
		var a := d * length * (0.3 + k)
		var b := d * length * (0.8 + k * 1.4)
		draw_line(a, b, c, 4.0 * (1.0 - k) + 1.0)
	draw_circle(Vector2.ZERO, 14.0 * (1.0 - k), Color(1, 1, 1, 0.7 * (1.0 - k)))
