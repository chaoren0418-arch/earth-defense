class_name ChainPath
extends RefCounted
## 產生怪物鏈走的路線（Curve2D）。路線資料在 data/layouts.json，一條 track 有兩種寫法：
##   snake：自動產生 S 形蛇行，參數 rows、x0、x1、y0、y1、entry
##          entry = top_left（左上進場）、top_right（右上）、side_left（從左側邊進場）、side_right（右側）
##   points：照座標點連線，轉角用 radius 修成圓弧
## 每條路線最後都往下走到防線 GameConfig.PATH_END_Y。


## 第一階段的寫法，保留給舊程式與測試用：左上進場、滿版寬度的 S 形。
static func build(rows: int) -> Curve2D:
	return build_track({
		"shape": "snake", "rows": rows, "x0": GameConfig.PATH_SIDE_MARGIN,
		"x1": GameConfig.SCREEN_SIZE.x - GameConfig.PATH_SIDE_MARGIN,
		"y0": GameConfig.PATH_TOP_Y, "y1": GameConfig.PATH_BOTTOM_Y, "entry": "top_left",
	}, rows)


static func build_track(track: Dictionary, stage_rows: int) -> Curve2D:
	var pts: PackedVector2Array
	if String(track.get("shape", "snake")) == "points":
		pts = _fillet(_to_points(track["points"]), float(track.get("radius", 80.0)))
	else:
		var rows = track.get("rows", "stage")
		pts = _snake(
			stage_rows if typeof(rows) == TYPE_STRING else int(rows),
			float(track.get("x0", 30.0)), float(track.get("x1", 1050.0)),
			float(track.get("y0", GameConfig.PATH_TOP_Y)), float(track.get("y1", GameConfig.PATH_BOTTOM_Y)),
			String(track.get("entry", "top_left")))
	var curve := Curve2D.new()
	curve.bake_interval = 6.0
	for p in pts:
		curve.add_point(p)
	return curve


static func _to_points(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _snake(rows: int, x0: float, x1: float, top: float, bottom: float, entry: String) -> PackedVector2Array:
	rows = maxi(rows, 2)
	var gap := (bottom - top) / float(rows - 1)
	var r := gap * 0.5
	var left := x0 + r
	var right := x1 - r
	var start_right := entry.ends_with("right")
	var pts := PackedVector2Array()
	var first_x := right if start_right else left
	if entry.begins_with("side"):
		# 從畫面側邊橫著進場：第一排直接從畫面外接進來
		pts.append(Vector2(GameConfig.SCREEN_SIZE.x + 160.0 if start_right else -160.0, top))
	else:
		pts.append(Vector2(first_x, -160.0))
	for k in rows:
		var y := top + gap * k
		var going_right := (k % 2 == 0) != start_right
		var x_from := left if going_right else right
		var x_to := right if going_right else left
		if not (k == 0 and entry.begins_with("side")):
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
	return pts


## 把折線的每個轉角換成半徑 radius 的圓弧（半徑會自動縮小到放得下）。
static func _fillet(src: PackedVector2Array, radius: float) -> PackedVector2Array:
	if src.size() < 3:
		return src
	var out := PackedVector2Array([src[0]])
	for i in range(1, src.size() - 1):
		var p := src[i]
		var da := src[i - 1] - p
		var db := src[i + 1] - p
		var la := da.length()
		var lb := db.length()
		if la < 1.0 or lb < 1.0:
			out.append(p)
			continue
		da /= la
		db /= lb
		var half := absf(da.angle_to(db)) * 0.5
		if half < 0.01 or half > PI * 0.5 - 0.001:
			out.append(p)
			continue
		var t := minf(radius / tan(half), minf(la, lb) * 0.5)
		var r := t * tan(half)
		var p1 := p + da * t
		var p2 := p + db * t
		var center := p + (da + db).normalized() * (r / sin(half))
		var a1 := (p1 - center).angle()
		var sweep := wrapf((p2 - center).angle() - a1, -PI, PI)
		var steps := maxi(4, int(absf(sweep) / 0.12))
		for s in range(steps + 1):
			out.append(center + Vector2.RIGHT.rotated(a1 + sweep * s / float(steps)) * r)
	out.append(src[src.size() - 1])
	return out
