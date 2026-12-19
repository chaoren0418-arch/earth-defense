class_name MenuBackground
extends Control
## 登入與大廳的背景。有 assets/art/<art_id>.png 就用圖，沒有就畫星空和地球。

var art_id := "login_bg"
var _stars: Array[Vector3] = []


func _ready() -> void:
	position = Vector2.ZERO
	size = GameConfig.SCREEN_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	for i in 140:
		_stars.append(Vector3(rng.randf() * size.x, rng.randf() * size.y, rng.randf_range(1.0, 3.2)))


func _draw() -> void:
	var tex := Art.texture(art_id)
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.09))
	for s in _stars:
		draw_circle(Vector2(s.x, s.y), s.z, Color(0.8, 0.85, 1.0, 0.55))
	# 畫面下方的地球
	var center := Vector2(size.x * 0.5, size.y + 620)
	draw_circle(center, 980, Color(0.25, 0.6, 1.0, 0.12))
	draw_circle(center, 940, Color(0.1, 0.3, 0.6))
	draw_circle(center + Vector2(-200, -760), 160, Color(0.15, 0.5, 0.3, 0.7))
	draw_circle(center + Vector2(260, -820), 110, Color(0.15, 0.5, 0.3, 0.7))
	draw_arc(center, 960, PI, TAU, 96, Color(0.5, 0.85, 1.0, 0.6), 6.0)
