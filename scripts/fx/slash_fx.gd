class_name SlashFx
extends Node2D
## 刀光：在目標身上閃一道斜斬的月牙光（居合斬、劍氣命中用），0.22 秒消失。

@export var color := Color(1.0, 1.0, 1.0)
@export var size := 90.0
var angle := -0.6

var _t := 0.0
const DURATION := 0.22


func _ready() -> void:
	rotation = angle


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / DURATION
	var a := 1.0 - k
	var len := size * (0.6 + 0.8 * minf(1.0, k * 3.0))
	# 0.12.4：Muse 第三批交的月牙刀光 fx_slash 之前沒接上，現在有圖就畫圖（染一點武器顏色）
	var tex := Art.texture("fx_slash")
	if tex:
		var tint := Color.WHITE.lerp(color, 0.35)
		tint.a = a
		draw_texture_rect(tex, Rect2(Vector2(-len, -len * 0.5), Vector2(len * 2.0, len)), false, tint)
		return
	var c := color
	c.a = a
	# 一道細長的菱形光帶，中間白、外圈帶武器顏色
	var w := 10.0 * a + 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(-len, 0), Vector2(0, -w), Vector2(len, 0), Vector2(0, w)]), c)
	draw_colored_polygon(PackedVector2Array([Vector2(-len * 0.8, 0), Vector2(0, -w * 0.35), Vector2(len * 0.8, 0), Vector2(0, w * 0.35)]), Color(1, 1, 1, a))
