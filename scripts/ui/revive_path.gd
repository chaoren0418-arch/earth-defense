class_name RevivePath
extends Control
## 復活畫面中間的小動畫：一條路，右邊是主角，妖怪從主角旁邊滑回路的一半，停一下再重播。
## 不用寫字就看得懂「復活後妖怪會退到哪裡」。

const SLIDE := 0.9
const WAIT := 1.1

var monster := "m:1:normal"
var skin := "commander"
## 退回到路的幾成（balance.json revive.retreat_to）。
var back_to := 0.5

var _mon: Control
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := size.y
	var hero := CommanderView.new()
	hero.skin = skin
	add_child(hero)
	hero.position = Vector2(size.x - h * 0.98, 0)
	hero.size = Vector2(h, h)
	_mon = Control.new()
	_mon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mon.size = Vector2(h, h) * 0.86
	add_child(_mon)
	InfoKit.pic(_mon, monster, Rect2(Vector2.ZERO, _mon.size))
	_place()


func _x(k: float) -> float:
	return lerpf(size.y * 0.3, size.x - size.y * 1.3, k)


func _process(delta: float) -> void:
	_t = fmod(_t + delta, WAIT * 2.0 + SLIDE)
	_place()


func _place() -> void:
	var k := clampf((_t - WAIT * 0.6) / SLIDE, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	_mon.position = Vector2(_x(lerpf(1.0, back_to, k)) - _mon.size.x * 0.5, size.y * 0.06)
	queue_redraw()


func _draw() -> void:
	var y := size.y * 0.86
	var a := Vector2(size.y * 0.1, y)
	var b := Vector2(size.x - size.y * 0.1, y)
	draw_line(a, b, Color(0.02, 0.03, 0.08, 0.9), 30.0)
	draw_circle(a, 15.0, Color(0.02, 0.03, 0.08, 0.9))
	draw_circle(b, 15.0, Color(0.02, 0.03, 0.08, 0.9))
	# 妖怪已經走過的路是紅色，退回之後讓出來的那一段變綠色
	var mx := _mon.position.x + _mon.size.x * 0.5 if _mon else _x(1.0)
	var safe_to := _x(1.0) + size.y * 0.3
	draw_line(a, Vector2(mx, y), Color(0.95, 0.34, 0.3), 16.0)
	if safe_to - mx > 4.0:
		draw_line(Vector2(mx, y), Vector2(safe_to, y), Color(0.35, 0.85, 0.45), 16.0)
