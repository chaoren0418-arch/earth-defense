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


func _draw() -> void:
	var feet_y := size.y - 10.0
	var cx := size.x * 0.5
	var pets: Array = Meta.battle_pets(PlayerData.profile)
	var slots: Array = PlayerData.profile.get("pets", {}).get("slots", ["", ""])
	var open := Meta.pet_slots_open(PlayerData.profile)
	var gap := 200.0 if compact else 250.0
	var pet_h := 150.0 if compact else 200.0
	var xs := [cx - gap, cx + gap]
	for i in 2:
		var id := String(slots[i]) if i < slots.size() else ""
		if id != "" and i < open and PlayerData.profile["pets"]["owned"].has(id):
			CharacterArt.draw_pet(self, id, Vector2(xs[i], feet_y), pet_h, _t * 3.0 + i)
		else:
			draw_circle(Vector2(xs[i], feet_y - 70), 54, Color(1, 1, 1, 0.08))
			draw_arc(Vector2(xs[i], feet_y - 70), 54, 0.0, TAU, 32, Color(1, 1, 1, 0.25), 4.0)
	var skin := String(PlayerData.character().get("skin", "commander"))
	CharacterArt.draw_commander(self, skin, Vector2(cx, feet_y - absf(sin(_t * 2.0)) * 6.0), 300.0 if compact else 430.0)
