class_name SheetFx
extends Node2D
## 播一次（或循環）一張橫排分格的特效圖，播完自己消失。0.12.6 起副本、討伐、武器招式圖共用。
## 沒有圖時什麼都不畫（呼叫的人照舊畫自己的程式特效）。

var art_id := ""
var frames := 4
var duration := 0.5
## 畫面上的寬度（高度照格子比例）。
var width := 200.0
var loop := false
## loop 時總共播多久（0 = 播一輪就停）。
var life := 0.0
var color := Color.WHITE
## 中心往上偏移（光柱這種底部對齊的圖用）。
var anchor_y := 0.0
var _t := 0.0


static func spawn(parent: Node, id: String, pos: Vector2, w: float, dur := 0.5, n_frames := 4) -> SheetFx:
	if Art.texture(id) == null:
		return null
	var fx := SheetFx.new()
	fx.art_id = id
	fx.width = w
	fx.duration = dur
	fx.frames = n_frames
	fx.position = pos
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	_t += delta
	var end := life if loop and life > 0.0 else duration
	if _t >= end:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var f := Art.sheet_frame(frames, _t / duration, loop)
	var c := color
	if loop and life > 0.0:
		c.a *= clampf((life - _t) / 0.25, 0.0, 1.0)
	Art.draw_sheet(self, art_id, frames, f, Vector2(0, anchor_y), width, c)
