class_name SkillBolt
extends Node2D
## 0.13 指揮官技能的飛行招式（烈焰彈、天風斬）：直線飛出畫面，穿過的怪各打一次。

var art_id := ""
var frames := 4
var art_w := 240.0
var hit_w := 140.0
var dir := Vector2.UP
var speed := 1600.0
var rotate_art := false
var on_hit: Callable
var _t := 0.0
var _hit: Dictionary = {}


func _ready() -> void:
	z_index = 4
	if rotate_art:
		rotation = dir.angle() + PI * 0.5


func _physics_process(delta: float) -> void:
	_t += delta
	position += dir * speed * delta
	var ch: Chain = Battle.current.chain if Battle.current else null
	if ch:
		for c in ch.cells_near(position, hit_w * 0.5 + 40.0):
			var id := c.get_instance_id()
			if _hit.has(id) or not c.is_targetable():
				continue
			_hit[id] = true
			if on_hit.is_valid():
				on_hit.call(c)
	if position.y < -300 or position.x < -300 or position.x > 1380:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var f := Art.sheet_frame(frames, _t / 0.4, true)
	if not Art.draw_sheet(self, art_id, frames, f, Vector2.ZERO, art_w):
		draw_circle(Vector2.ZERO, hit_w * 0.5, Color(1, 0.6, 0.2, 0.6))
