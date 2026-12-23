class_name Zone
extends Node2D
## 第九階段的地面區域：荊棘叢、鐮刀迴旋斬、隕石坑、地雷、冰牆。
## 每 tick 秒對範圍內的怪造成 tick_damage，可以順便讓那條鏈變慢（chill）或提高受到的傷害（vuln，借用感電的欄位）。
## style = "mine" 時是地雷：有怪進入 trigger 範圍就爆炸一次（radius 範圍），然後消失。

var chain: Chain
var style := "thorn"
var radius := 90.0
var duration := 2.5
var tick := 0.25
var tick_damage := 5.0
var damage_type := "kinetic"
var source: Dictionary = {}
var chill := 0.0
var chill_cap := 0.2
var vuln := 0.0
var color := Color(0.45, 0.85, 0.35)
## 地雷
var trigger := 70.0
var blast_damage := 0.0
var blast_ratio := 0.7
var freeze_on_blast := 0.0
## 冰牆：擋住哪一條鏈（-1 = 不擋）。
var hold_track := -1
var art_id := ""

signal exploded(zone: Zone)

var _t := 0.0
var _next := 0.0


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	if chain == null:
		return
	if style == "mine":
		for c in chain.cells_near(position, trigger):
			_blast()
			return
		return
	if hold_track >= 0:
		chain.freeze(hold_track, 0.05)
	if _t >= _next:
		_next += tick
		var tracks := {}
		for c in chain.cells_near(position, radius):
			if tick_damage > 0.0:
				c.take_damage(tick_damage, damage_type, source)
			if vuln > 0.0:
				c.shock_until = maxf(c.shock_until, c.clock + tick + 0.2)
				c.shock_bonus = maxf(c.shock_bonus, vuln)
			tracks[c.track] = true
		if chill > 0.0:
			for t in tracks:
				chain.add_chill(int(t), chill, chill_cap)
	queue_redraw()


func _blast() -> void:
	var near := chain.cells_near(position, radius)
	for i in near.size():
		near[i].take_damage(blast_damage * (1.0 if i == 0 else blast_ratio), damage_type, source)
		if freeze_on_blast > 0.0:
			chain.freeze(near[i].track, freeze_on_blast)
	var fx := Explosion.new()
	fx.position = position
	fx.max_radius = radius
	fx.color = color
	fx.debris = 6
	fx.use_art = true
	get_parent().add_child.call_deferred(fx)
	Sfx.play("explode", -8.0, 0.1)
	Battle.shake_current(4.0)
	exploded.emit(self)
	queue_free()


func _draw() -> void:
	var fade := clampf((duration - _t) / 0.35, 0.0, 1.0) * clampf(_t / 0.12, 0.0, 1.0)
	match style:
		"mine":
			var blink := 0.5 + 0.5 * sin(_t * 10.0)
			if not Art.draw_centered(self, art_id, Vector2(64, 64)):
				draw_circle(Vector2.ZERO, 24.0, Color(0.2, 0.2, 0.25))
				draw_circle(Vector2.ZERO, 18.0, Color(0.4, 0.4, 0.45))
			draw_circle(Vector2(0, -4), 6.0, Color(1.0, 0.25, 0.2, 0.4 + 0.6 * blink))
			draw_arc(Vector2.ZERO, trigger, 0.0, TAU, 28, Color(1.0, 0.4, 0.3, 0.18), 2.0)
		"scythe":
			var a := _t * 18.0
			draw_circle(Vector2.ZERO, radius, Color(color.r, color.g, color.b, 0.16 * fade))
			for k in 3:
				var ang := a + TAU * k / 3.0
				draw_arc(Vector2.ZERO, radius * 0.85, ang, ang + 1.4, 14, Color(1, 1, 1, 0.75 * fade), 6.0)
			if not Art.draw_centered(self, art_id, Vector2(110, 110), Color(1, 1, 1, fade)):
				draw_arc(Vector2.ZERO, 40.0, a, a + 4.0, 16, Color(color.r, color.g, color.b, fade), 10.0)
		"wall":
			var w := radius * 1.1
			# 0.12.6：冰川長戟的冰牆圖（第十一批 wfx_icewall：長出來 → 完整 → 碎掉）
			if Art.texture("wfx_icewall"):
				var k := 1 if _t > 0.2 else 0
				if duration - _t < 0.3:
					k = 3
				elif _t > 0.4:
					k = 2
				Art.draw_sheet(self, "wfx_icewall", 4, k, Vector2(0, -20), w * 1.6)
				return
			draw_rect(Rect2(-w * 0.5, -28, w, 56), Color(0.75, 0.95, 1.0, 0.75 * fade))
			draw_rect(Rect2(-w * 0.5, -28, w, 56), Color(1, 1, 1, 0.9 * fade), false, 4.0)
			for k in 5:
				var x := -w * 0.5 + w * (k + 0.5) / 5.0
				draw_colored_polygon(PackedVector2Array([Vector2(x - 16, -28), Vector2(x, -64 - 10 * (k % 2)), Vector2(x + 16, -28)]), Color(0.85, 0.97, 1.0, 0.85 * fade))
			draw_circle(Vector2.ZERO, radius, Color(0.6, 0.9, 1.0, 0.08 * fade))
		"crater":
			draw_circle(Vector2.ZERO, radius, Color(0.25, 0.15, 0.1, 0.45 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, Color(1.0, 0.5, 0.2, 0.6 * fade), 4.0)
			draw_circle(Vector2.ZERO, radius * 0.5, Color(1.0, 0.45, 0.15, 0.2 * fade))
		"fire":
			var wob := 1.0 + 0.06 * sin(_t * 14.0)
			draw_circle(Vector2.ZERO, radius * wob, Color(1.0, 0.45, 0.15, 0.3 * fade))
			draw_arc(Vector2.ZERO, radius * wob, 0.0, TAU, 32, Color(1.0, 0.7, 0.3, 0.8 * fade), 4.0)
		_:
			# 荊棘叢：綠色圓 + 幾根尖刺
			draw_circle(Vector2.ZERO, radius, Color(color.r, color.g, color.b, 0.22 * fade))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(0.6, 1.0, 0.45, 0.75 * fade), 3.0)
			for k in 8:
				var d := Vector2.RIGHT.rotated(TAU * k / 8.0 + 0.3)
				var base := d * radius * 0.55
				draw_colored_polygon(PackedVector2Array([base + d.orthogonal() * 8.0, base + d * 26.0, base - d.orthogonal() * 8.0]), Color(0.3, 0.6, 0.2, 0.9 * fade))
