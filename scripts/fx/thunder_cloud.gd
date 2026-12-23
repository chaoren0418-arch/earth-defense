class_name ThunderCloud
extends Node2D
## 雷雲：跟著最前面的怪移動，每隔 every 秒往下打一道雷（打最靠近雲下方的怪）；chains > 0 時雷再跳到旁邊的怪。

var chain: Chain
var duration := 3.0
var every := 0.3
var damage := 15.0
var source: Dictionary = {}
var chains := 0
var rank := 0

var _t := 0.0
var _next := 0.1


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration or chain == null:
		queue_free()
		return
	var targets := chain.cells_from_front()
	if not targets.is_empty():
		var goal := targets[mini(rank, targets.size() - 1)].position + Vector2(0, -150)
		position = position.lerp(goal, minf(1.0, delta * 6.0))
	if _t >= _next:
		_next += every
		_strike()
	queue_redraw()


func _strike() -> void:
	var best: ChainCell = null
	for c in chain.cells_near(position + Vector2(0, 150), 140.0):
		if best == null or c.danger > best.danger:
			best = c
	if best == null:
		return
	var pts := PackedVector2Array([position + Vector2(0, 20), best.position])
	best.take_damage(damage, "energy", source)
	var cur := best
	for k in chains:
		var nxt: ChainCell = null
		for c in chain.cells_near(cur.position, 170.0):
			if c != cur and c != best:
				nxt = c
				break
		if nxt == null:
			break
		nxt.take_damage(damage * 0.7, "energy", source)
		pts.append(nxt.position)
		cur = nxt
	var fx := LightningFx.new()
	fx.points = pts
	fx.color = Color(0.8, 0.9, 1.0)
	get_parent().add_child(fx)
	Sfx.play("zap", -14.0, 0.15)


func _draw() -> void:
	var fade := clampf((duration - _t) / 0.3, 0.0, 1.0) * clampf(_t / 0.2, 0.0, 1.0)
	# 0.12.6：雷雲法杖的招式圖（第十一批 wfx_storm：烏雲＋下劈的雷，4 格循環），雲畫在這裡，雷照舊另外劈
	if Art.texture("wfx_storm"):
		Art.draw_sheet(self, "wfx_storm", 4, Art.sheet_frame(4, _t / 0.6, true), Vector2(0, 40), 220.0, Color(1, 1, 1, fade))
		return
	var c := Color(0.35, 0.38, 0.55, 0.9 * fade)
	draw_circle(Vector2(-40, 0), 34.0, c)
	draw_circle(Vector2(0, -14), 44.0, c)
	draw_circle(Vector2(42, 0), 32.0, c)
	draw_rect(Rect2(-70, 0, 140, 26), c)
	draw_circle(Vector2(-10, -20), 22.0, Color(0.6, 0.65, 0.85, 0.6 * fade))
