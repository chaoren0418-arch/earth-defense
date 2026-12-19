class_name MortarShell
extends Node2D
## 電漿迫擊砲彈：從砲台拋物線飛到目標點（飛過岩石），落地爆炸並留下電漿池。

signal landed(shell: MortarShell)

var start := Vector2.ZERO
var target := Vector2.ZERO
var flight := 0.55
var art_id := "bullet_mortar"
var color := Color(1.0, 0.45, 0.9)
var art_px := 60.0
var arc_height := 260.0
## 任意附帶資料（手榴彈彈跳次數、子母彈的深度…）。
var data: Dictionary = {}

var _t := 0.0


func _ready() -> void:
	position = start


func _physics_process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / flight, 0.0, 1.0)
	position = start.lerp(target, k) + Vector2(0, -sin(k * PI) * arc_height)
	scale = Vector2.ONE * (1.0 + 0.5 * sin(k * PI))
	if k >= 1.0:
		landed.emit(self)
		queue_free()
	queue_redraw()


func _draw() -> void:
	if not Art.draw_centered(self, art_id, Vector2(art_px, art_px)):
		draw_circle(Vector2.ZERO, art_px / 3.0, color)
		draw_circle(Vector2.ZERO, art_px / 6.0, color.lightened(0.6))
