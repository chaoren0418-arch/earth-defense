class_name ReviveWave
extends Node2D
## 復活時從主角身邊往外推的金色衝擊波（一圈亮環＋一片淡光），約 0.7 秒。
## 有 fx_revive_wave 圖時用圖（Muse 之後補），沒有就用程式畫。

const DURATION := 0.7
const RADIUS := 1500.0

var _t := 0.0


func _ready() -> void:
	z_index = 4


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / DURATION
	var r := RADIUS * (1.0 - pow(1.0 - k, 2.2))
	var a := 1.0 - k
	if Art.draw_centered(self, "fx_revive_wave", Vector2(r, r) * 2.0, Color(1, 1, 1, a)):
		return
	draw_circle(Vector2.ZERO, r, Color(1.0, 0.86, 0.4, 0.16 * a))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(1.0, 0.62, 0.2, 0.55 * a), 46.0, true)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(1.0, 0.97, 0.78, 0.95 * a), 16.0, true)
