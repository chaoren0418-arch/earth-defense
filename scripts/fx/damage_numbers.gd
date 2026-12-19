class_name DamageNumbers
extends Node2D
## 傷害數字：一個節點畫全部的數字（比每個數字一個節點省效能）。
## 同一隻怪在 0.12 秒內連續受傷會合併成一個數字，畫面才不會被數字蓋滿。
## 暴擊用黃色大字；最多同時 MAX 個，超過就丟掉最舊的。

const MAX := 70
const LIFE := 0.75
const MERGE_WINDOW := 0.12

var enabled := true
var _items: Array[Dictionary] = []


func add(pos: Vector2, amount: int, crit: bool, key: int, color := Color.WHITE) -> void:
	if not enabled:
		return
	for it in _items:
		if it["key"] == key and it["age"] < MERGE_WINDOW and bool(it["crit"]) == crit:
			it["value"] += amount
			it["age"] = 0.0
			return
	if _items.size() >= MAX:
		_items.pop_front()
	_items.append({"pos": pos + Vector2(randf_range(-18, 18), -30), "value": amount, "crit": crit,
		"age": 0.0, "key": key, "color": color})


func _process(delta: float) -> void:
	if _items.is_empty():
		return
	var keep: Array[Dictionary] = []
	for it in _items:
		it["age"] += delta
		it["pos"].y -= 70.0 * delta
		if it["age"] < LIFE:
			keep.append(it)
	_items = keep
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for it in _items:
		var k: float = float(it["age"]) / LIFE
		var crit: bool = it["crit"]
		var base := 46 if crit else 32
		# 剛出現時放大一下再縮回來
		var pop := 1.0 + 0.5 * maxf(0.0, 1.0 - float(it["age"]) / 0.1)
		var fs := int(base * pop)
		var c: Color = Color(1.0, 0.85, 0.2) if crit else it["color"]
		c.a = 1.0 - maxf(0.0, (k - 0.6) / 0.4)
		var text := Art.format_number(int(it["value"]))
		var p: Vector2 = it["pos"] - Vector2(150, 0)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 300, fs, 7, Color(0, 0, 0, c.a * 0.9))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 300, fs, c)
