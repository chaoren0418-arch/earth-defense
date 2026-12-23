class_name CharacterArt
extends RefCounted
## 指揮官造型與寵物的圖：有 Muse 的圖（assets/art/skin_<造型>.png、pet_<寵物>.png）就畫圖，
## 沒有就用程式畫一個 Q 版的佔位造型（圓頭、大眼、每套造型／每種動物有自己的帽子、耳朵、配色）。
## 首頁、角色頁、寵物頁、戰鬥都用這裡畫，所以 Muse 交圖後全部地方一起換掉。

const SKINS := {
	"commander": {"hair": Color(0.36, 0.22, 0.12), "outfit": Color(0.24, 0.55, 1.0), "trim": Color(1, 1, 1), "hat": "spiky"},
	"commander_f": {"hair": Color(0.55, 0.28, 0.16), "outfit": Color(0.44, 0.71, 1.0), "trim": Color(1.0, 0.6, 0.8), "hat": "bob"},
	"cadet": {"hair": Color(1.0, 0.65, 0.25), "outfit": Color(1.0, 0.78, 0.24), "trim": Color(0.9, 0.25, 0.25), "hat": "hood"},
	"samurai": {"hair": Color(0.1, 0.1, 0.12), "outfit": Color(0.84, 0.27, 0.24), "trim": Color(1.0, 0.82, 0.3), "hat": "kabuto"},
	"pirate": {"hair": Color(0.55, 0.12, 0.2), "outfit": Color(0.17, 0.29, 0.54), "trim": Color(1.0, 0.82, 0.3), "hat": "tricorn"},
	"viking": {"hair": Color(1.0, 0.85, 0.4), "outfit": Color(0.55, 0.4, 0.28), "trim": Color(0.35, 0.6, 1.0), "hat": "round"},
	"knight": {"hair": Color(0.45, 0.3, 0.2), "outfit": Color(0.78, 0.82, 0.88), "trim": Color(0.25, 0.45, 0.95), "hat": "visor"},
	"centurion": {"hair": Color(0.15, 0.12, 0.1), "outfit": Color(0.84, 0.27, 0.24), "trim": Color(0.85, 0.6, 0.25), "hat": "crest"},
	"archer": {"hair": Color(0.1, 0.1, 0.12), "outfit": Color(0.2, 0.64, 0.42), "trim": Color(0.6, 0.42, 0.25), "hat": "furcap"},
	"musketeer": {"hair": Color(1.0, 0.82, 0.4), "outfit": Color(0.21, 0.32, 0.79), "trim": Color(1.0, 0.82, 0.3), "hat": "plume"},
	# 第九階段新增 10 套（Muse 交圖前的暫代剪影）
	"ninja": {"hair": Color(0.12, 0.1, 0.14), "outfit": Color(0.2, 0.18, 0.3), "trim": Color(0.85, 0.2, 0.3), "hat": "hood"},
	"spartan": {"hair": Color(0.3, 0.2, 0.12), "outfit": Color(0.78, 0.2, 0.18), "trim": Color(0.85, 0.62, 0.3), "hat": "crest"},
	"persian": {"hair": Color(0.1, 0.1, 0.12), "outfit": Color(0.25, 0.45, 0.75), "trim": Color(0.95, 0.75, 0.3), "hat": "furcap"},
	"general": {"hair": Color(0.1, 0.1, 0.12), "outfit": Color(0.2, 0.5, 0.35), "trim": Color(0.95, 0.8, 0.3), "hat": "kabuto"},
	"pharaoh_guard": {"hair": Color(0.1, 0.1, 0.12), "outfit": Color(0.95, 0.9, 0.75), "trim": Color(0.2, 0.45, 0.9), "hat": "hood"},
	"aztec": {"hair": Color(0.12, 0.1, 0.1), "outfit": Color(0.2, 0.62, 0.45), "trim": Color(1.0, 0.78, 0.25), "hat": "plume"},
	"highlander": {"hair": Color(0.8, 0.4, 0.2), "outfit": Color(0.2, 0.42, 0.3), "trim": Color(0.8, 0.2, 0.2), "hat": "round"},
	"hwarang": {"hair": Color(0.12, 0.1, 0.12), "outfit": Color(0.95, 0.6, 0.7), "trim": Color(0.35, 0.55, 0.9), "hat": "bob"},
	"cossack": {"hair": Color(0.45, 0.3, 0.2), "outfit": Color(0.55, 0.15, 0.2), "trim": Color(0.9, 0.85, 0.7), "hat": "furcap"},
	"valkyrie": {"hair": Color(1.0, 0.85, 0.45), "outfit": Color(0.7, 0.78, 0.9), "trim": Color(0.35, 0.6, 1.0), "hat": "visor"},
}

const ELEMENT_COLORS := {
	"fire": Color(1.0, 0.48, 0.24), "thunder": Color(1.0, 0.85, 0.3), "ice": Color(0.56, 0.89, 1.0), "water": Color(0.45, 0.78, 1.0),
	"earth": Color(0.69, 0.48, 0.29), "wind": Color(0.66, 0.94, 0.78),
}
const FAMILY_COLORS := {
	"pig": Color(1.0, 0.72, 0.78), "ox": Color(0.62, 0.45, 0.32), "sheep": Color(0.96, 0.96, 0.98),
	"dog": Color(0.93, 0.8, 0.6), "mouse": Color(0.72, 0.74, 0.8), "cat": Color(0.97, 0.95, 0.9),
	"rabbit": Color(0.98, 0.97, 0.98), "chicken": Color(1.0, 0.88, 0.35),
}
## 各寵物自己的主色（同家族兩隻要分得出來）。
const PET_COLORS := {
	"ember_pig": Color(1.0, 0.62, 0.5), "thunder_ox": Color(0.25, 0.32, 0.6), "frost_sheep": Color(0.7, 0.88, 1.0),
	"flame_dog": Color(1.0, 0.55, 0.35), "spark_mouse": Color(0.82, 0.92, 1.0), "gem_mouse": Color(0.6, 0.55, 0.52),
	"ninja_cat": Color(0.25, 0.25, 0.3), "rocket_rabbit": Color(0.72, 0.5, 0.35), "egg_hen": Color(0.98, 0.97, 0.95),
}

const OUTLINE := Color(0.08, 0.09, 0.18)


## 在 center（腳底中心）畫指揮官，size 是整張圖的邊長。swing > 0 時畫揮刀的刀光。
static func draw_commander(canvas: CanvasItem, skin: String, center: Vector2, size: float, swing := 0.0) -> void:
	var tex := Art.texture("skin_" + skin)
	if tex == null and skin == "commander":
		tex = Art.texture("commander")
	if tex:
		var r := Rect2(center - Vector2(size * 0.5, size * 0.94), Vector2(size, size))
		canvas.draw_texture_rect(tex, r, false)
	else:
		_draw_commander_placeholder(canvas, SKINS.get(skin, SKINS["commander"]), center, size)
	if swing > 0.0:
		var a := swing / 0.18
		var c := Color(0.75, 0.95, 1.0, a)
		var mid := center + Vector2(size * 0.18, -size * 0.55)
		canvas.draw_arc(mid, size * 0.42, -PI * 0.95, -PI * 0.05, 18, c, size * 0.05 * a + 2.0)


static func _draw_commander_placeholder(canvas: CanvasItem, s: Dictionary, feet: Vector2, size: float) -> void:
	var k := size / 512.0
	var head_c := feet + Vector2(0, -300 * k)
	var skin_tone := Color(1.0, 0.86, 0.74)
	var outfit: Color = s["outfit"]
	var trim: Color = s["trim"]
	var hair: Color = s["hair"]
	# 腳、身體
	canvas.draw_circle(feet + Vector2(-38 * k, -14 * k), 26 * k, OUTLINE)
	canvas.draw_circle(feet + Vector2(38 * k, -14 * k), 26 * k, OUTLINE)
	canvas.draw_circle(feet + Vector2(-38 * k, -16 * k), 21 * k, Color(0.95, 0.95, 1.0))
	canvas.draw_circle(feet + Vector2(38 * k, -16 * k), 21 * k, Color(0.95, 0.95, 1.0))
	var body := Rect2(feet + Vector2(-78 * k, -170 * k), Vector2(156 * k, 150 * k))
	canvas.draw_rect(body.grow(6 * k), OUTLINE)
	canvas.draw_rect(body, outfit)
	canvas.draw_rect(Rect2(body.position + Vector2(body.size.x * 0.45, 0), Vector2(body.size.x * 0.1, body.size.y)), trim)
	# 武器（右手斜向右上）
	var hand := feet + Vector2(92 * k, -110 * k)
	canvas.draw_line(hand, hand + Vector2(90, -110) * k, OUTLINE, 18 * k)
	canvas.draw_line(hand, hand + Vector2(90, -110) * k, Color(0.8, 0.95, 1.0), 10 * k)
	canvas.draw_circle(hand, 16 * k, skin_tone)
	# 頭
	canvas.draw_circle(head_c, 128 * k, OUTLINE)
	canvas.draw_circle(head_c, 120 * k, skin_tone)
	# 頭髮／帽子
	match String(s["hat"]):
		"spiky":
			var pts := PackedVector2Array()
			for i in 9:
				var ang := PI + PI * i / 8.0
				var rr := (150.0 if i % 2 == 0 else 118.0) * k
				pts.append(head_c + Vector2(cos(ang), sin(ang)) * rr)
			pts.append(head_c + Vector2(118 * k, 10 * k))
			pts.append(head_c + Vector2(-118 * k, 10 * k))
			canvas.draw_colored_polygon(pts, hair)
		"bob":
			canvas.draw_circle(head_c + Vector2(0, -20 * k), 130 * k, hair)
			canvas.draw_rect(Rect2(head_c + Vector2(-132 * k, -20 * k), Vector2(40 * k, 120 * k)), hair)
			canvas.draw_rect(Rect2(head_c + Vector2(92 * k, -20 * k), Vector2(40 * k, 120 * k)), hair)
			canvas.draw_circle(head_c + Vector2(0, 40 * k), 100 * k, skin_tone)
			_star(canvas, head_c + Vector2(80 * k, -70 * k), 20 * k, Color(1.0, 0.85, 0.3))
		"hood":
			canvas.draw_circle(head_c + Vector2(0, -10 * k), 140 * k, outfit)
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 104 * k, skin_tone)
			canvas.draw_rect(Rect2(head_c + Vector2(-70 * k, -70 * k), Vector2(140 * k, 50 * k)), hair)
			canvas.draw_line(head_c + Vector2(0, -140 * k), head_c + Vector2(30 * k, -190 * k), hair, 10 * k)
		"kabuto":
			canvas.draw_circle(head_c + Vector2(0, -30 * k), 126 * k, outfit.darkened(0.3))
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 100 * k, skin_tone)
			canvas.draw_arc(head_c + Vector2(0, -160 * k), 70 * k, PI * 0.15, PI * 0.85, 16, trim, 14 * k)
		"tricorn":
			canvas.draw_circle(head_c + Vector2(0, 40 * k), 110 * k, hair)
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 96 * k, skin_tone)
			canvas.draw_colored_polygon(PackedVector2Array([head_c + Vector2(-170, -60) * k, head_c + Vector2(0, -190) * k, head_c + Vector2(170, -60) * k, head_c + Vector2(0, -90) * k]), Color(0.12, 0.12, 0.16))
			canvas.draw_line(head_c + Vector2(40, -150) * k, head_c + Vector2(110, -200) * k, Color.WHITE, 14 * k)
		"round":
			canvas.draw_rect(Rect2(head_c + Vector2(-126 * k, -10 * k), Vector2(36 * k, 200 * k)), hair)
			canvas.draw_rect(Rect2(head_c + Vector2(90 * k, -10 * k), Vector2(36 * k, 200 * k)), hair)
			canvas.draw_circle(head_c + Vector2(0, -50 * k), 118 * k, Color(0.7, 0.72, 0.78))
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 100 * k, skin_tone)
		"visor":
			canvas.draw_circle(head_c, 126 * k, outfit)
			canvas.draw_rect(Rect2(head_c + Vector2(-80 * k, -40 * k), Vector2(160 * k, 120 * k)), skin_tone)
			canvas.draw_rect(Rect2(head_c + Vector2(-90 * k, -80 * k), Vector2(180 * k, 34 * k)), outfit.darkened(0.2))
		"crest":
			canvas.draw_circle(head_c + Vector2(0, -30 * k), 124 * k, trim)
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 100 * k, skin_tone)
			canvas.draw_rect(Rect2(head_c + Vector2(-150 * k, -190 * k), Vector2(300 * k, 50 * k)), outfit)
		"furcap":
			canvas.draw_rect(Rect2(head_c + Vector2(-60 * k, 0), Vector2(36 * k, 180 * k)), hair)
			canvas.draw_circle(head_c + Vector2(0, -60 * k), 112 * k, trim)
			canvas.draw_rect(Rect2(head_c + Vector2(-130 * k, -70 * k), Vector2(260 * k, 50 * k)), Color(0.95, 0.92, 0.85))
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 100 * k, skin_tone)
		"plume":
			canvas.draw_circle(head_c + Vector2(0, 40 * k), 114 * k, hair)
			canvas.draw_circle(head_c + Vector2(0, 30 * k), 96 * k, skin_tone)
			canvas.draw_colored_polygon(PackedVector2Array([head_c + Vector2(-190, -70) * k, head_c + Vector2(190, -70) * k, head_c + Vector2(90, -110) * k, head_c + Vector2(-90, -110) * k]), outfit)
			canvas.draw_circle(head_c + Vector2(0, -130 * k), 70 * k, outfit)
			canvas.draw_line(head_c + Vector2(30, -170) * k, head_c + Vector2(150, -250) * k, Color(1, 1, 1), 22 * k)
	# 臉
	var eye_y := head_c.y + 40 * k
	for sx in [-1.0, 1.0]:
		canvas.draw_circle(Vector2(head_c.x + sx * 42 * k, eye_y), 17 * k, OUTLINE)
		canvas.draw_circle(Vector2(head_c.x + sx * 42 * k - 4 * k, eye_y - 6 * k), 6 * k, Color.WHITE)
	canvas.draw_circle(Vector2(head_c.x - 70 * k, eye_y + 30 * k), 12 * k, Color(1.0, 0.6, 0.6, 0.6))
	canvas.draw_circle(Vector2(head_c.x + 70 * k, eye_y + 30 * k), 12 * k, Color(1.0, 0.6, 0.6, 0.6))
	canvas.draw_arc(Vector2(head_c.x, eye_y + 30 * k), 18 * k, 0.2, PI - 0.2, 10, OUTLINE, 5 * k)


static func _star(canvas: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2.UP.rotated(TAU * i / 10.0) * rr)
	canvas.draw_colored_polygon(pts, color)


## 在 center（腳底中心）畫寵物，size 是整張圖的邊長。
static func draw_pet(canvas: CanvasItem, pet: String, center: Vector2, size: float, bob := 0.0) -> void:
	var tex := Art.texture("pet_" + pet)
	var feet := center + Vector2(0, -absf(sin(bob)) * size * 0.04)
	if tex:
		canvas.draw_texture_rect(tex, Rect2(feet - Vector2(size * 0.5, size * 0.94), Vector2(size, size)), false)
		return
	var info := Meta.pet_info(pet)
	var fam := String(info.get("family", "pig"))
	var el := String(info.get("element", "earth"))
	var base: Color = PET_COLORS.get(pet, FAMILY_COLORS.get(fam, Color.WHITE))
	var elc: Color = ELEMENT_COLORS.get(el, Color.WHITE)
	var k := size / 384.0
	var c := feet + Vector2(0, -150 * k)
	var r := 120 * k
	# 耳朵、角（畫在頭後面）
	match fam:
		"pig", "cat":
			for sx in [-1.0, 1.0]:
				var tri := PackedVector2Array([c + Vector2(sx * 40, -90) * k, c + Vector2(sx * 110, -150) * k, c + Vector2(sx * 110, -60) * k])
				canvas.draw_colored_polygon(tri, OUTLINE)
				canvas.draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(sx * 8, 6) * k, tri[1] + Vector2(-sx * 6, 14) * k, tri[2] + Vector2(-sx * 6, -6) * k]), base)
		"ox":
			for sx in [-1.0, 1.0]:
				canvas.draw_line(c + Vector2(sx * 70, -90) * k, c + Vector2(sx * 130, -150) * k, OUTLINE, 26 * k)
				canvas.draw_line(c + Vector2(sx * 70, -90) * k, c + Vector2(sx * 128, -148) * k, Color(1.0, 0.95, 0.85) if el != "thunder" else elc, 16 * k)
		"mouse":
			for sx in [-1.0, 1.0]:
				canvas.draw_circle(c + Vector2(sx * 95, -95) * k, 62 * k, OUTLINE)
				canvas.draw_circle(c + Vector2(sx * 95, -95) * k, 54 * k, base)
				canvas.draw_circle(c + Vector2(sx * 95, -95) * k, 32 * k, elc.lightened(0.3))
		"rabbit":
			for sx in [-1.0, 1.0]:
				var e := Rect2(c + Vector2(sx * 55 - 24, -250) * k, Vector2(48, 170) * k)
				canvas.draw_rect(e.grow(6 * k), OUTLINE)
				canvas.draw_rect(e, base)
		"dog":
			for sx in [-1.0, 1.0]:
				canvas.draw_circle(c + Vector2(sx * 115, -10) * k, 48 * k, OUTLINE)
				canvas.draw_circle(c + Vector2(sx * 115, -10) * k, 41 * k, base.darkened(0.25) if el != "fire" else elc)
		"chicken":
			canvas.draw_circle(c + Vector2(0, -125) * k, 30 * k, Color(0.95, 0.25, 0.25))
			canvas.draw_circle(c + Vector2(-30, -118) * k, 24 * k, Color(0.95, 0.25, 0.25))
	# 身體（羊是一朵雲）
	if fam == "sheep":
		for off in [Vector2(-80, -20), Vector2(80, -20), Vector2(-50, -90), Vector2(50, -90), Vector2(0, 40), Vector2(-90, 50), Vector2(90, 50)]:
			canvas.draw_circle(c + off * k, 70 * k, OUTLINE)
		for off in [Vector2(-80, -20), Vector2(80, -20), Vector2(-50, -90), Vector2(50, -90), Vector2(0, 40), Vector2(-90, 50), Vector2(90, 50)]:
			canvas.draw_circle(c + off * k, 62 * k, base)
		canvas.draw_circle(c + Vector2(0, 0), 80 * k, Color(0.98, 0.9, 0.85))
	else:
		canvas.draw_circle(c, r + 8 * k, OUTLINE)
		canvas.draw_circle(c, r, base)
	# 屬性小配件：右上角的小光球 + 外圈
	canvas.draw_arc(c, r + 18 * k, -PI * 0.15, PI * 0.15, 10, elc, 8 * k)
	canvas.draw_circle(c + Vector2(105, -105) * k, 26 * k, OUTLINE)
	canvas.draw_circle(c + Vector2(105, -105) * k, 20 * k, elc)
	# 臉
	for sx in [-1.0, 1.0]:
		canvas.draw_circle(c + Vector2(sx * 42, -10) * k, 16 * k, OUTLINE)
		canvas.draw_circle(c + Vector2(sx * 42 - 4, -16) * k, 6 * k, Color.WHITE)
	match fam:
		"pig":
			canvas.draw_circle(c + Vector2(0, 35) * k, 30 * k, base.darkened(0.15))
			canvas.draw_circle(c + Vector2(-10, 35) * k, 6 * k, OUTLINE)
			canvas.draw_circle(c + Vector2(10, 35) * k, 6 * k, OUTLINE)
		"chicken":
			canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-18, 20) * k, c + Vector2(18, 20) * k, c + Vector2(0, 46) * k]), Color(1.0, 0.6, 0.2))
		"cat":
			for sx in [-1.0, 1.0]:
				canvas.draw_line(c + Vector2(sx * 60, 30) * k, c + Vector2(sx * 120, 20) * k, OUTLINE, 4 * k)
			canvas.draw_arc(c + Vector2(0, 28) * k, 14 * k, 0.2, PI - 0.2, 8, OUTLINE, 4 * k)
		_:
			canvas.draw_arc(c + Vector2(0, 28) * k, 14 * k, 0.2, PI - 0.2, 8, OUTLINE, 4 * k)
	canvas.draw_circle(c + Vector2(-72, 25) * k, 12 * k, Color(1.0, 0.55, 0.6, 0.55))
	canvas.draw_circle(c + Vector2(72, 25) * k, 12 * k, Color(1.0, 0.55, 0.6, 0.55))
	# 金色寵物的小光環
	if String(info.get("rarity", "")) == "gold":
		canvas.draw_arc(c + Vector2(0, -150) * k, 50 * k, 0.0, TAU, 20, Color(1.0, 0.85, 0.3, 0.9), 6 * k)


## 寵物的屬性顏色（子彈、技能特效用）。
static func element_color(pet: String) -> Color:
	return ELEMENT_COLORS.get(String(Meta.pet_info(pet).get("element", "earth")), Color.WHITE)
