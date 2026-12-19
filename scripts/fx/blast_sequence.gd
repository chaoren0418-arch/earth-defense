class_name BlastSequence
extends Node2D
## 一串依序發生的小爆炸（連環炮、地毯轟炸）：spots 裡每一點隔 gap 秒炸一次。
## plane = true 時畫一台從左飛到右的小飛機（地毯轟炸）。

var chain: Chain
var spots: Array[Vector2] = []
var gap := 0.08
var radius := 80.0
var damage := 10.0
var ratio := 0.6
var damage_type := "explosive"
var source: Dictionary = {}
var color := Color(1.0, 0.5, 0.3)
var knock := 0.0
var plane := false
var art_id := ""

var _t := 0.0
var _i := 0


func _physics_process(delta: float) -> void:
	_t += delta
	while _i < spots.size() and _t >= gap * (_i + 1):
		_pop(spots[_i])
		_i += 1
	if _i >= spots.size() and _t > gap * spots.size() + 0.4:
		queue_free()
	queue_redraw()


func _pop(at: Vector2) -> void:
	if chain:
		var near := chain.cells_near(at, radius)
		for k in near.size():
			near[k].take_damage(damage * (1.0 if k == 0 else ratio), damage_type, source)
			if knock > 0.0:
				chain.pull_back(near[k].track, knock)
	var fx := Explosion.new()
	fx.position = at
	fx.max_radius = radius
	fx.color = color
	fx.debris = 3
	fx.use_art = true
	get_parent().add_child(fx)
	Sfx.play("explode", -16.0, 0.2)


func _draw() -> void:
	if not plane or spots.is_empty():
		return
	var x0 := -120.0
	var x1 := GameConfig.SCREEN_SIZE.x + 120.0
	var k := clampf(_t / (gap * spots.size() + 0.3), 0.0, 1.0)
	var p := Vector2(lerpf(x0, x1, k), spots[0].y - 230.0) - position
	draw_colored_polygon(PackedVector2Array([p + Vector2(46, 0), p + Vector2(-40, -14), p + Vector2(-40, 14)]), Color(0.55, 0.6, 0.7))
	draw_rect(Rect2(p + Vector2(-14, -40), Vector2(18, 80)), Color(0.45, 0.5, 0.6))
	draw_circle(p + Vector2(30, 0), 8.0, Color(0.6, 0.85, 1.0))
