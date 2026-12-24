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
				# 後面墊寵物的圖，看得出鎖的是寵物位（只有鎖頭時不知道鎖的是什麼）
				Art.draw_centered(self, "tab_pets", Vector2(96, 96), Color(0.62, 0.66, 0.8, 0.85), c)
				Art.draw_centered(self, "ui_lock", Vector2(54, 54), Color.WHITE, c + Vector2(32, 30))
			else:
				Art.draw_centered(self, "ui_plus", Vector2(60, 60), Color.WHITE, c)
	var skin := String(PlayerData.character().get("skin", "commander"))
	CharacterArt.draw_commander(self, skin, Vector2(cx, feet_y - absf(sin(_t * 2.0)) * 6.0), 208.0 if compact else 430.0)
