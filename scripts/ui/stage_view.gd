class_name StageView
extends Control
## 首頁中央：指揮官（目前造型）站在草地平台上，左右是兩隻出戰寵物，會輕輕上下動。

var _t := 0.0
## 首頁第十一階段：中間放大怪物，指揮官和寵物縮小放下面
var compact := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


## 寵物位的 x（相對於這個元件），首頁用來在下面放「第 N 關開放」的字。
func slot_x(i: int) -> float:
	var gap := 210.0 if compact else 250.0
	return size.x * 0.5 + (gap if i == 1 else -gap)


func _draw() -> void:
	var feet_y := size.y - 10.0
	var cx := size.x * 0.5
	var slots: Array = PlayerData.profile.get("pets", {}).get("slots", ["", ""])
	var open := Meta.pet_slots_open(PlayerData.profile)
	var pet_h := 150.0 if compact else 200.0
	for i in 2:
		var x := slot_x(i)
		var id := String(slots[i]) if i < slots.size() else ""
		if id != "" and i < open and PlayerData.profile["pets"]["owned"].has(id):
			CharacterArt.draw_pet(self, id, Vector2(x, feet_y), pet_h, _t * 3.0 + i)
		else:
			# 沒有寵物：畫一個看得懂的位置（未開放是鎖頭，開放了是「＋」），下面的字由首頁放
			var c := Vector2(x, feet_y - 110)
			draw_circle(c, 50, Color(0.05, 0.07, 0.15, 0.6))
			draw_arc(c, 50, 0.0, TAU, 32, Color(1, 1, 1, 0.45), 4.0)
			if i >= open:
				draw_arc(c + Vector2(0, -8), 15, PI, TAU, 16, Color(1, 0.85, 0.4), 6.0)
				draw_rect(Rect2(c + Vector2(-20, -8), Vector2(40, 32)), Color(1, 0.85, 0.4))
				draw_circle(c + Vector2(0, 6), 5, Color(0.3, 0.2, 0.05))
			else:
				draw_rect(Rect2(c + Vector2(-22, -4), Vector2(44, 8)), Color(0.6, 1.0, 0.6))
				draw_rect(Rect2(c + Vector2(-4, -22), Vector2(8, 44)), Color(0.6, 1.0, 0.6))
	var skin := String(PlayerData.character().get("skin", "commander"))
	CharacterArt.draw_commander(self, skin, Vector2(cx, feet_y - absf(sin(_t * 2.0)) * 6.0), 230.0 if compact else 430.0)
