extends Node2D
## 背景：有 assets/art/background.png 就用圖，沒有就畫星空和下方的防線區。

var _stars: Array[Vector3] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	for i in 90:
		_stars.append(Vector3(rng.randf() * GameConfig.SCREEN_SIZE.x, rng.randf() * GameConfig.SCREEN_SIZE.y, rng.randf_range(1.0, 3.0)))


func _draw() -> void:
	var size := GameConfig.SCREEN_SIZE
	var tex := Art.texture("background")
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08))
	for s in _stars:
		draw_circle(Vector2(s.x, s.y), s.z, Color(0.8, 0.85, 1.0, 0.5))
	# 下方的防線區
	var zone_top := GameConfig.PATH_END_Y + 40.0
	draw_rect(Rect2(0, zone_top, size.x, size.y - zone_top), Color(0.05, 0.12, 0.25))
	draw_line(Vector2(0, zone_top), Vector2(size.x, zone_top), Color(0.4, 0.85, 1.0, 0.8), 4.0)
