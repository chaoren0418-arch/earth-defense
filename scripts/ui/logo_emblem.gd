class_name LogoEmblem
extends Control
## 登入畫面的標題牌（0.12.4）。Muse 第九批 B 區的 logo_emblem（960×420）到了就畫圖，
## 沒有就程式畫一個代替：上方一顆自轉小地球（ui_globe_spin）、中間米白到淺金的橫幅、左右金色翅膀、下方兩條紅緞帶。
## 遊戲名稱由登入畫面另外寫在橫幅上（圖裡不放字）。

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var tex := Art.texture("logo_emblem")
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	var sx := size.x / 960.0
	var sy := size.y / 420.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))
	var dark := Color(0.25, 0.12, 0.05)
	var gold := Color(1.0, 0.78, 0.3)
	# 緞帶尾巴
	for side in [-1.0, 1.0]:
		var x0: float = 480.0 + side * 250.0
		draw_colored_polygon(PackedVector2Array([Vector2(x0 - 60, 330), Vector2(x0 + 60, 330), Vector2(x0 + 60 + side * 40, 410), Vector2(x0 + side * 20, 385), Vector2(x0 - 60 + side * 40, 410)]), Color(0.85, 0.2, 0.22))
	# 翅膀
	for side in [-1.0, 1.0]:
		for k in 4:
			var c := Vector2(480.0 + side * (390.0 + k * 22.0), 180.0 + k * 34.0)
			draw_circle(c, 46.0 - k * 6.0, gold.darkened(0.1 * k))
			draw_arc(c, 46.0 - k * 6.0, 0, TAU, 24, dark, 5.0)
	# 橫幅
	var banner := Rect2(100, 110, 760, 240)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.95, 0.82)
	sb.border_color = dark
	sb.set_border_width_all(10)
	sb.set_corner_radius_all(48)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 8)
	draw_style_box(sb, banner)
	draw_rect(Rect2(130, 125, 700, 26), Color(1, 1, 1, 0.45))
	draw_rect(Rect2(110, 300, 740, 40), Color(1.0, 0.82, 0.45, 0.45))
	# 頂上的小地球（慢慢轉）：用自轉地球分段圖，沒有圖才用圓形代替
	var c := Vector2(480, 82)
	if not Art.draw_globe(self, c, 140.0, _t / 12.0):
		draw_circle(c, 80, Color(0.45, 0.8, 1.0, 0.3))
		draw_circle(c, 70, Color(0.16, 0.45, 0.85))
		for k in 3:
			var lon := _t * 0.6 + k * 2.1
			var z := cos(lon)
			if z > -0.1:
				draw_circle(c + Vector2(sin(lon) * 40.0, (k - 1) * 22.0), 18.0 * (0.6 + 0.4 * z), Color(0.3, 0.75, 0.35))
		draw_arc(c, 70, 0, TAU, 40, dark, 7.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
