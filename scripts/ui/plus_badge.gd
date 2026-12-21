class_name PlusBadge
extends Control
## 頂部資源膠囊右邊的綠色「＋」（0.12.2）。有 Muse 的 assets/art/ui_plus.png 就畫圖，沒有就程式畫。

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var tex := Art.texture("ui_plus")
	if tex:
		draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
		return
	var r := s * 0.48
	draw_circle(c + Vector2(0, s * 0.04), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, Color(0.08, 0.2, 0.06))
	draw_circle(c, r * 0.86, Color(0.3, 0.72, 0.22))
	draw_circle(c + Vector2(0, -r * 0.1), r * 0.72, Color(0.45, 0.88, 0.3))
	var w := r * 0.2
	var l := r * 0.56
	draw_rect(Rect2(c.x - l, c.y - w, l * 2.0, w * 2.0), Color.WHITE)
	draw_rect(Rect2(c.x - w, c.y - l, w * 2.0, l * 2.0), Color.WHITE)
