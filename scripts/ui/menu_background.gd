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
		_draw_shade()
		return
	if art_id == "lobby_bg":
		_draw_lobby()
		return
	if art_id.begins_with("bg_"):
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.COLOR_BG)
		for s in _stars:
			draw_circle(Vector2(s.x, s.y), s.z * 0.8, Color(0.7, 0.75, 1.0, 0.25))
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


## Muse 的介面背景偏亮：上方（資源列、關卡卡片）和下方（按鈕、分頁）各疊一層深色漸層，讓字和按鈕看得清楚。
## 商店、副本、寵物頁的背景幾乎被面板蓋住，只壓暗一點。
func _draw_shade() -> void:
	var bright := art_id == "lobby_bg" or art_id == "login_bg"
	var shade := Color(0.03, 0.04, 0.12)
	var top_a := 0.62 if bright else 0.35
	var bot_a := 0.7 if bright else 0.35
	var clear := Color(shade, 0.0)
	# 用頂點顏色畫兩塊漸層（一塊一塊疊的話，重疊的地方會出現細橫線）
	var h1 := size.y * 0.42
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, h1), Vector2(0, h1)]),
		PackedColorArray([Color(shade, top_a), Color(shade, top_a), clear, clear]))
	var y0 := size.y * 0.72
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, size.y), Vector2(0, size.y)]),
		PackedColorArray([clear, clear, Color(shade, bot_a), Color(shade, bot_a)]))
	if not bright:
		draw_rect(Rect2(Vector2.ZERO, size), Color(shade, 0.25))


## 首頁（沒有 Muse 的圖時）：傍晚深藍天空、遠山和雷達塔剪影、中間一塊圓形草地平台給指揮官和寵物站。
func _draw_lobby() -> void:
	var top := Color(0.06, 0.08, 0.2)
	var bottom := Color(0.16, 0.14, 0.32)
	for i in 24:
		var y := size.y * 0.7 * i / 24.0
		draw_rect(Rect2(0, y, size.x, size.y * 0.7 / 24.0 + 1), top.lerp(bottom, float(i) / 23.0))
	for s in _stars:
		if s.y < size.y * 0.55:
			draw_circle(Vector2(s.x, s.y), s.z * 0.8, Color(0.85, 0.9, 1.0, 0.45))
	# 遠山
	var hills := PackedVector2Array([Vector2(0, 1120), Vector2(160, 1010), Vector2(330, 1080), Vector2(520, 980), Vector2(720, 1070), Vector2(900, 990), Vector2(1080, 1060), Vector2(1080, 1300), Vector2(0, 1300)])
	draw_colored_polygon(hills, Color(0.1, 0.12, 0.26))
	# 雷達塔
	draw_rect(Rect2(870, 900, 16, 160), Color(0.08, 0.1, 0.2))
	draw_arc(Vector2(878, 900), 40, PI, TAU, 16, Color(0.08, 0.1, 0.2), 10.0)
	draw_circle(Vector2(878, 880), 6, Color(1.0, 0.4, 0.4))
	# 地面
	draw_rect(Rect2(0, 1180, size.x, size.y - 1180), Color(0.1, 0.18, 0.16))
	# 圓形草地平台
	var c := Vector2(size.x * 0.5, 1350)
	draw_set_transform(c, 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, 430, Color(0.05, 0.1, 0.09))
	draw_circle(Vector2(0, -24), 420, Color(0.22, 0.46, 0.28))
	draw_circle(Vector2(0, -24), 360, Color(0.27, 0.55, 0.32))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 路燈
	for x in [180.0, 900.0]:
		draw_rect(Rect2(x - 5, 1200, 10, 110), Color(0.08, 0.1, 0.18))
		draw_circle(Vector2(x, 1196), 16, Color(1.0, 0.9, 0.55, 0.9))
		draw_circle(Vector2(x, 1196), 40, Color(1.0, 0.9, 0.55, 0.12))
