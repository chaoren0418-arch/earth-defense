class_name DetRng
extends RefCounted
## 一致性測試用的亂數：32 位元 xorshift，和 server/meta.py 的 DetRng 同一套算法。
## 介面和 RandomNumberGenerator 一樣用 randi_range(a, b)，所以 Meta 的函式兩種都能吃。

var s := 12345


func _init(seed_value := 12345) -> void:
	s = seed_value & 0xFFFFFFFF
	if s == 0:
		s = 1


func _next() -> int:
	var x := s
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	s = x & 0xFFFFFFFF
	return s


func randi_range(a: int, b: int) -> int:
	return a + _next() % (b - a + 1)
