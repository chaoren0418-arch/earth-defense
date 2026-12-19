class_name ChainPath
extends RefCounted
## 產生怪物鏈走的 S 形路線：從畫面上方左側進場，
## 一排一排左右來回往下蛇行，最後往下衝向防線終點。


static func build(rows: int) -> Curve2D:
	rows = maxi(rows, 2)
	var top := GameConfig.PATH_TOP_Y
	var bottom := GameConfig.PATH_BOTTOM_Y
	var gap := (bottom - top) / float(rows - 1)
	var r := gap * 0.5
	var left := GameConfig.PATH_SIDE_MARGIN + r
	var right := GameConfig.SCREEN_SIZE.x - GameConfig.PATH_SIDE_MARGIN - r

	var pts := PackedVector2Array()
	pts.append(Vector2(left, -160.0))
	for k in rows:
		var y := top + gap * k
		var going_right := k % 2 == 0
		var x_from := left if going_right else right
		var x_to := right if going_right else left
		pts.append(Vector2(x_from, y))
		pts.append(Vector2(x_to, y))
		if k < rows - 1:
			# 在這一排的盡頭用半圓轉彎，接到下一排。
			var center := Vector2(x_to, y + r)
			var dir := 1.0 if going_right else -1.0
			var steps := 18
			for s in range(1, steps):
				var a := -PI * 0.5 + PI * s / float(steps)
				pts.append(center + Vector2(cos(a) * r * dir, sin(a) * r))
	var last := pts[pts.size() - 1]
	pts.append(Vector2(last.x, GameConfig.PATH_END_Y))

	var curve := Curve2D.new()
	curve.bake_interval = 6.0
	for p in pts:
		curve.add_point(p)
	return curve
