class_name UpgradeFx
extends Control
## 養成成功的特效（0.13.5）：升級、升星、學技能、換造型、換裝備成功時，在那個東西上面放一圈光、
## 一把往上飛的光點，需要的話加一行往上飄的短字（例如「Lv +1」）。大約 0.9 秒，自己消失，不擋點擊。
##
## 用法：UpgradeFx.burst(畫布, 全域矩形, "Lv +1", 顏色)。

const LIFE := 0.9
const DOTS := 16

var color := Color(1.0, 0.85, 0.35)
var radius := 120.0
var _t := 0.0
var _dots: Array = []


static func burst(host: Node, at: Rect2, text := "", col := Color(1.0, 0.85, 0.35)) -> UpgradeFx:
	var fx := UpgradeFx.new()
	fx.color = col
	fx.radius = clampf(maxf(at.size.x, at.size.y) * 0.62, 70.0, 330.0)
	fx.z_index = 40
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(fx)
	fx.global_position = at.get_center()
	if text != "":
		# 靠畫面邊緣時字往內移，不會被切掉
		var shift := clampf(fx.global_position.x, 150.0, GameConfig.SCREEN_SIZE.x - 150.0) - fx.global_position.x
		var l := UiKit.label(fx, text, Rect2(-240 + shift, -fx.radius * 0.35 - 45, 480, 90), 64, HORIZONTAL_ALIGNMENT_CENTER, InfoKit.GREEN)
		l.name = "Text"
		var tw := l.create_tween()
		tw.tween_property(l, "position:y", l.position.y - 90.0, LIFE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return fx


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in DOTS:
		var a := TAU * i / DOTS + rng.randf_range(-0.15, 0.15)
		_dots.append({"dir": Vector2.from_angle(a), "far": rng.randf_range(0.9, 1.5), "size": rng.randf_range(6.0, 13.0)})


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	var l := get_node_or_null("Text") as Label
	if l:
		l.modulate.a = clampf((LIFE - _t) / 0.25, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / LIFE, 0.0, 1.0)
	var out := 1.0 - pow(1.0 - k, 3.0)
	var fade := 1.0 - k
	# 中間一下亮光（柔邊：一圈一圈疊）
	for i in 6:
		draw_circle(Vector2.ZERO, radius * (0.35 + 0.16 * i) * (0.6 + 0.4 * out), Color(color.r, color.g, color.b, 0.13 * fade * fade))
	# 往外擴的兩圈光環
	draw_arc(Vector2.ZERO, radius * (0.35 + 0.85 * out), 0.0, TAU, 64, Color(color.r, color.g, color.b, 0.9 * fade), 12.0 * fade + 2.0, true)
	draw_arc(Vector2.ZERO, radius * (0.2 + 0.65 * out), 0.0, TAU, 64, Color(1, 1, 1, 0.7 * fade), 6.0 * fade + 1.0, true)
	# 光點往外、再往上飄
	for d in _dots:
		var p: Vector2 = (d["dir"] as Vector2) * radius * float(d["far"]) * out + Vector2(0, -70.0 * k * k)
		var s := float(d["size"]) * (0.4 + 0.6 * fade)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.7), p + Vector2(s * 0.7, 0), p + Vector2(0, s * 1.7), p + Vector2(-s * 0.7, 0)]), Color(color.lightened(0.45), fade))
