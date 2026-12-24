class_name DamageNumbers
extends Node2D
## 傷害數字：一個節點畫全部的數字（比每個數字一個節點省效能）。
## 同一隻怪在 0.12 秒內連續受傷會合併成一個數字，畫面才不會被數字蓋滿。
## 暴擊用黃色大字；最多同時 MAX 個，超過就丟掉最舊的。

const MAX := 70
const LIFE := 0.75
const MERGE_WINDOW := 0.12
## 一般傷害用橘色，跟怪物身上的白色血量分開（以前都是白的，疊在一起分不出哪個是剩下的血）。
const HIT_COLOR := Color(1.0, 0.68, 0.42)

var enabled := true
var _items: Array[Dictionary] = []


func add(pos: Vector2, amount: int, crit: bool, key: int, color := HIT_COLOR) -> void:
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
	var font := Art.number_font()
	for it in _items:
		var k: float = float(it["age"]) / LIFE
		var crit: bool = it["crit"]
		var base := 46 if crit else 32
		# 剛出現時放大一下再縮回來
		var pop := 1.0 + 0.5 * maxf(0.0, 1.0 - float(it["age"]) / 0.1)
		# 字級取 4 的倍數：每種字級＋外框都要各存一份字形，連續變化會一直產生新的
		var fs := int(round(base * pop / 4.0)) * 4
		var c: Color = Color(1.0, 0.85, 0.2) if crit else it["color"]
		c.a = 1.0 - maxf(0.0, (k - 0.6) / 0.4)
		var text := Art.format_number(int(it["value"]))
		var p: Vector2 = it["pos"] - Vector2(150, 0)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 300, fs, maxi(8, fs / 3), Color(0.03, 0.02, 0.05, c.a))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 300, fs, c)
