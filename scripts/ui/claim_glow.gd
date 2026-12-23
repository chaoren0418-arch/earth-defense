class_name ClaimGlow
extends Control
## 可領取的提示（第十二批 D）：按鈕外一圈一明一暗呼吸的金色光框（`ui_claim_glow`），
## 再加一道每隔幾秒從左掃到右的反光（`fx_button_shine`）。用 UiKit.set_claimable(按鈕, true) 掛上去。

const PAD := 26.0
const SHINE_EVERY := 2.6

var _t := 0.0
var _shine: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine = Control.new()
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.clip_contents = true
	add_child(_shine)
	_shine.draw.connect(_draw_shine)
	_fit()


func _fit() -> void:
	var host := get_parent() as Control
	if host == null:
		return
	position = Vector2(-PAD, -PAD)
	size = host.size + Vector2(PAD, PAD) * 2.0
	_shine.position = Vector2(PAD, PAD)
	_shine.size = host.size


func _process(delta: float) -> void:
	_t += delta
	_fit()
	queue_redraw()
	_shine.queue_redraw()


func _draw() -> void:
	var a := 0.55 + 0.45 * sin(_t * 3.2)
	var tex := Art.texture("ui_claim_glow")
	if tex:
		# 圖 512×256，中間 420×170 透明：把透明區對齊按鈕，外圈的光剛好露在按鈕外
		var host := size - Vector2(PAD, PAD) * 2.0
		var k := Vector2(host.x / 420.0, host.y / 170.0)
		var full := Vector2(512, 256) * k
		draw_texture_rect(tex, Rect2((size - full) * 0.5, full), false, Color(1, 1, 1, a))
		return
	var r := Rect2(Vector2(PAD, PAD) * 0.5, size - Vector2(PAD, PAD))
	draw_rect(r, Color(1.0, 0.85, 0.35, a * 0.9), false, 6.0)


func _draw_shine() -> void:
	var phase := fposmod(_t, SHINE_EVERY) / 0.7
	if phase > 1.0:
		return
	var w := _shine.size.y * 2.0
	var x := lerpf(-w, _shine.size.x + w * 0.2, phase)
	var tex := Art.texture("fx_button_shine")
	if tex:
		_shine.draw_texture_rect(tex, Rect2(x, 0, w, _shine.size.y), false, Color(1, 1, 1, 0.8))
	else:
		_shine.draw_colored_polygon(PackedVector2Array([Vector2(x, _shine.size.y), Vector2(x + w * 0.3, 0), Vector2(x + w * 0.5, 0), Vector2(x + w * 0.2, _shine.size.y)]), Color(1, 1, 1, 0.35))
