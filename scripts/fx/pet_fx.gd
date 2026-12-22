class_name PetFx
extends Node2D
## 寵物技能特效（0.12.4，REN：請 Muse 補寵物特效）。
##
## 有 Muse 第九批 F 區的 pet_fx_<寵物>.png（一列 4 格）就播圖；沒有就依寵物畫程式代替圖。
## 規則（不擋血量數字）：特效集中在外圈，中間直徑約 90 很淡；z_index 0，怪物血量數字的圖層在上面。
## loop = true 的（雲朵羊的風環、偵察犬的瞄準框）一直循環，跟著 follow 節點走，follow 消失就結束。

## 每隻寵物的代替圖樣式和大小（遊戲內像素）。
const STYLE := {
	"mud_pig": ["splat", 187.5], "ember_pig": ["firering", 287.5], "rush_ox": ["ram", 212.5],
	"thunder_ox": ["bolt", 212.5], "cloud_sheep": ["aura", 250.0], "frost_sheep": ["frost", 200.0],
	"scout_dog": ["mark", 187.5], "flame_dog": ["spark", 137.5], "spark_mouse": ["zap", 162.5],
	"gem_mouse": ["coins", 175.0], "bolt_cat": ["claw", 187.5], "ninja_cat": ["cross", 187.5],
	"moon_rabbit": ["moon", 162.5], "rocket_rabbit": ["boom", 287.5], "peck_chick": ["feather", 137.5],
	"egg_hen": ["egg", 162.5],
}
const DURATION := 0.5

var pet_id := ""
var color := Color.WHITE
var loop := false
var follow: Node2D = null
var follow_offset := Vector2.ZERO
var size_x := 1.0

var _t := 0.0


func _ready() -> void:
	z_index = 0


func _process(delta: float) -> void:
	_t += delta
	if follow != null:
		if not is_instance_valid(follow) or (follow is ChainCell and not (follow as ChainCell).is_targetable()):
			queue_free()
			return
		position = follow.position + follow_offset
	if not loop and _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var st: Array = STYLE.get(pet_id, ["spark", 150.0])
	var px: float = float(st[1]) * size_x
	var tex := Art.texture("pet_fx_" + pet_id)
	var frame := int(_t / DURATION * 4.0) % 4 if loop else mini(3, int(_t / DURATION * 4.0))
	if tex:
		var fw := float(tex.get_width()) / 4.0
		var fh := float(tex.get_height())
		var h := px * fh / fw
		# 直的（雷角牛 1024×512）：底部 3/4 的位置對準目標
		var y0 := -h * 0.75 if fh > fw * 1.5 else -h * 0.5
		draw_texture_rect_region(tex, Rect2(Vector2(-px * 0.5, y0), Vector2(px, h)), Rect2(frame * fw, 0, fw, fh))
		return
	var k := clampf(_t / DURATION, 0.0, 1.0) if not loop else fmod(_t, 0.8) / 0.8
	# 前半段幾乎不透明，後半段才淡出（0.12.4 第一版淡得太快，截圖幾乎看不到）
	var a := 1.0 - k * k if not loop else 0.85
	var style := String(st[0])
	if not loop and style != "bolt" and style != "claw":
		_glow_ring(px * 0.5, k, a)
	_placeholder(style, px * 0.5, k, a)


## 外圈一圈淡淡的屬性色光環（中間留空，不蓋血量數字）
func _glow_ring(r: float, k: float, a: float) -> void:
	var rr := r * (0.62 + 0.3 * k)
	draw_arc(Vector2.ZERO, rr, 0, TAU, 48, Color(color, 0.42 * a), r * 0.28)
	draw_arc(Vector2.ZERO, rr + r * 0.14, 0, TAU, 48, Color(1, 1, 1, 0.5 * a), 3.0)


func _placeholder(style: String, r: float, k: float, a: float) -> void:
	# 顏色調成飽和亮色、每個筆畫外面加一圈深色描邊（怪物多半是深色的，沒描邊會糊在一起）
	var c := Color.from_hsv(color.h, maxf(color.s, 0.8), 1.0, a)
	var dark := Color(0.1, 0.06, 0.04, a * 0.8)
	match style:
		"splat", "frost", "spark", "zap":
			var n := 8 if style != "spark" else 6
			for i in n:
				var ang := TAU * i / n + (0.3 if style == "frost" else 0.0)
				var d0 := r * (0.42 + 0.35 * k)
				var p0 := Vector2(cos(ang), sin(ang)) * d0
				match style:
					"splat":
						_dot(p0, r * 0.15 * (1.0 - k * 0.4), c)
					"frost":
						_ln(p0 * 0.8, p0 * 1.25, c, 9.6)
						_ln(p0 * 1.05 + p0.orthogonal().normalized() * 10, p0 * 1.05 - p0.orthogonal().normalized() * 10, c, 6.4)
					"spark":
						_ln(p0, p0 * 1.4, c, 8.0)
					"zap":
						var mid := p0 * 1.2 + p0.orthogonal().normalized() * 10.0
						_pl(PackedVector2Array([p0, mid, p0 * 1.45]), c, 6.4)
		"firering":
			for i in 14:
				var ang := TAU * i / 14.0
				var base := Vector2(cos(ang), sin(ang)) * r * (0.55 + 0.35 * k)
				draw_colored_polygon(PackedVector2Array([base + base.orthogonal().normalized() * 10, base - base.orthogonal().normalized() * 10, base + Vector2(0, -34 * (1.0 - k))]), c)
			draw_arc(Vector2.ZERO, r * (0.55 + 0.35 * k), 0, TAU, 40, Color(1.0, 0.85, 0.4, a * 0.7), 5.0)
		"ram":
			var y := -r * 0.2 - r * 0.45 * k
			draw_arc(Vector2(0, y + r * 0.45), r * 0.8, PI * 1.12, PI * 1.88, 28, Color(1.0, 0.85, 0.5, a), 18.0)
			draw_arc(Vector2(0, y + r * 0.45), r * 0.8, PI * 1.12, PI * 1.88, 28, Color(1, 1, 1, a), 6.0)
			for sgn in [-1.0, 1.0]:
				_ln(Vector2(sgn * r * 0.45, y + r * 0.1), Vector2(sgn * r * 0.2, y - r * 0.4), Color(1, 1, 1, a), 10.0)
			for i in 6:
				_dot(Vector2((i - 2.5) * r * 0.26, r * 0.62), r * 0.13 * (0.6 + k), Color(0.85, 0.7, 0.45, a * 0.75))
		"bolt":
			var pts := PackedVector2Array()
			for i in 7:
				var yy := -r * 3.2 + r * 3.2 * i / 6.0
				pts.append(Vector2(((i % 2) * 2 - 1) * 22.0 if i > 0 and i < 6 else 0.0, yy))
			if k < 0.75:
				_pl(pts, Color(1, 1, 0.6, a * 0.45), 26.0)
				_pl(pts, Color(1, 0.95, 0.3, a), 13.0)
				_pl(pts, Color(1, 1, 1, a), 5.0)
			# 落地的電花圈（外圈，不蓋中間數字）
			draw_arc(Vector2.ZERO, r * (0.55 + 0.25 * k), 0, TAU, 32, Color(1.0, 0.95, 0.35, a), 7.0)
			for i in 6:
				var ang := TAU * i / 6.0 + 0.3
				var p0 := Vector2(cos(ang), sin(ang)) * r * 0.6
				_ln(p0, p0 * 1.45, Color(1.0, 0.95, 0.4, a), 6.0)
			for i in 3:
				var ang := _t * 8.0 + TAU * i / 3.0
				_star(Vector2(cos(ang) * r * 0.6, -r * 0.85 + sin(ang) * r * 0.2), 14.0, Color(1.0, 0.95, 0.4, a))
		"aura":
			draw_arc(Vector2.ZERO, r * 0.55, 0, TAU, 40, c, 6.0)
			for i in 3:
				var x := (i - 1) * r * 0.35
				var yy := -r * 0.1 - fmod(_t * 80.0 + i * 30.0, r * 0.6)
				_ln(Vector2(x, yy), Vector2(x, yy - 24), Color(color, 1.0), 4.0)
		"mark":
			# 寶箱怪本身是橘棕色，瞄準框用白＋亮黃才看得出來
			var s := r * (0.72 + 0.06 * sin(_t * 6.0))
			for i in 4:
				var sx := 1.0 if i % 2 == 0 else -1.0
				var sy := 1.0 if i < 2 else -1.0
				var corner := Vector2(sx * s, sy * s)
				for pass_i in 2:
					var col := Color(0.1, 0.06, 0.04, a) if pass_i == 0 else Color(1.0, 0.92, 0.35, a)
					var w := 14.0 if pass_i == 0 else 7.0
					_ln(corner, corner - Vector2(sx * s * 0.4, 0), col, w)
					_ln(corner, corner - Vector2(0, sy * s * 0.4), col, w)
			var paw := Vector2(0, -s - 22)
			_dot(paw, 13, Color(0.1, 0.06, 0.04, a))
			_dot(paw, 10, Color(1.0, 0.92, 0.35, a))
			for i in 3:
				_dot(paw + Vector2((i - 1) * 11, -14), 5, Color(1.0, 0.92, 0.35, a))
		"coins":
			for i in 3:
				var ang := -PI * 0.5 + (i - 1) * 0.6
				var p0 := Vector2(cos(ang), sin(ang)) * r * (0.45 + 0.5 * k) + Vector2(0, r * 0.9 * k * k)
				_dot(p0, 12, Color(1.0, 0.85, 0.3, a) if i != 1 else Color(0.4, 0.95, 0.85, a))
				draw_arc(p0, 12, 0, TAU, 16, dark, 3.0)
		"claw":
			for i in 3:
				var x := (i - 1) * 26.0
				var t := clampf(k * 2.0, 0.0, 1.0)
				var p0 := Vector2(x - 30, -r * 0.85)
				var p1 := Vector2(x + 30, -r * 0.35)
				_ln(p0, p0.lerp(p1, t), Color(1.0, 0.95, 0.4, a), 11.2)
		"cross":
			for s in [-1.0, 1.0]:
				var t := clampf(k * 2.0, 0.0, 1.0)
				var p0 := Vector2(-r * 0.75, s * r * 0.75)
				var p1 := Vector2(r * 0.75, -s * r * 0.75)
				_ln(p0, p0.lerp(p1, t), c, 9.6)
		"moon":
			draw_arc(Vector2(0, -r * 0.55), r * 0.35, PI * 0.6, PI * 1.6, 20, Color(0.85, 0.95, 1.0, a), 8.0)
			for i in 3:
				_star(Vector2((i - 1) * r * 0.55, -r * 0.2 - (i % 2) * r * 0.4), 7.0 * (1.0 + k), Color(0.9, 0.95, 1.0, a))
		"boom":
			draw_arc(Vector2.ZERO, r * (0.4 + 0.5 * k), 0, TAU, 40, c, 14.0 * (1.0 - k) + 3.0)
			for i in 10:
				var ang := TAU * i / 10.0
				_dot(Vector2(cos(ang), sin(ang)) * r * (0.5 + 0.45 * k), 9.0 * (1.0 - k) + 2.0, Color(1.0, 0.55, 0.2, a))
		"feather":
			for i in 4:
				var ang := -PI * 0.5 + (i - 1.5) * 0.75
				var p0 := Vector2(cos(ang), sin(ang)) * r * (0.5 + 0.45 * k) + Vector2(0, r * 0.35 * k)
				var dir := Vector2(cos(ang + 0.5), sin(ang + 0.5)) * 22.0
				_ln(p0 - dir, p0 + dir, Color(1.0, 0.95, 0.7, a), 11.0)
				_ln(p0 - dir * 0.6, p0 + dir * 0.9, Color(1.0, 0.8, 0.35, a), 3.0)
		"egg":
			for i in 7:
				var ang := TAU * i / 7.0
				var p0 := Vector2(cos(ang), sin(ang)) * r * (0.5 + 0.4 * k)
				var tri := PackedVector2Array([p0, p0 + Vector2(20, 6).rotated(ang), p0 + Vector2(4, 20).rotated(ang)])
				draw_colored_polygon(PackedVector2Array([tri[0] + (tri[0] - p0).normalized() * 0.0, tri[1] * 1.0, tri[2]]), Color(0.08, 0.05, 0.04, a * 0.85))
				draw_colored_polygon(PackedVector2Array([p0 + Vector2(2, 2).rotated(ang), p0 + Vector2(16, 6).rotated(ang), p0 + Vector2(4, 16).rotated(ang)]), Color(1.0, 0.85, 0.25, a))
			draw_arc(Vector2.ZERO, r * 0.6 * (0.6 + 0.5 * k), 0, TAU, 32, Color(1.0, 0.92, 0.4, a), 8.0)

func _ln(p0: Vector2, p1: Vector2, col: Color, w: float) -> void:
	draw_line(p0, p1, Color(0.08, 0.05, 0.04, col.a * 0.85), w + 6.0)
	draw_line(p0, p1, col, w)


func _pl(pts: PackedVector2Array, col: Color, w: float) -> void:
	draw_polyline(pts, Color(0.08, 0.05, 0.04, col.a * 0.85), w + 6.0)
	draw_polyline(pts, col, w)


func _dot(p0: Vector2, rr: float, col: Color) -> void:
	draw_circle(p0, rr + 3.0, Color(0.08, 0.05, 0.04, col.a * 0.85))
	draw_circle(p0, rr, col)


func _star(c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := s if i % 2 == 0 else s * 0.45
		var ang := -PI * 0.5 + TAU * i / 10.0
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	draw_colored_polygon(pts, col)
