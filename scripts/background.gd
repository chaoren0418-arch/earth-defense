extends Node2D
## 戰鬥背景：地球景色，每 25 關換一個（Meta.biome）。
## 有 Muse 的圖 assets/art/bg_<景色>.png 就用圖；沒有就用程式畫一個偏暗、低對比的俯視地面（細節集中在邊緣），
## 不搶怪物和路線的顏色。

var biome := "grassland"
## 0.12.6：副本、團隊討伐有自己的場地圖（bg_dungeon_<副本>、raid_bg_<巨獸>），有設就優先用。
var art_id := ""
const OVERSCAN := 32.0

## 每種景色：底色、深一點的斑塊色、點綴色、點綴的形狀。
const BIOMES := {
	"grassland": {"base": Color(0.11, 0.2, 0.13), "patch": Color(0.09, 0.17, 0.11), "deco": Color(0.3, 0.5, 0.28), "kind": "tuft", "accent": Color(0.85, 0.75, 0.4)},
	"forest": {"base": Color(0.09, 0.15, 0.1), "patch": Color(0.07, 0.12, 0.08), "deco": Color(0.12, 0.3, 0.16), "kind": "canopy", "accent": Color(0.55, 0.35, 0.2)},
	"beach": {"base": Color(0.27, 0.24, 0.17), "patch": Color(0.23, 0.2, 0.14), "deco": Color(0.1, 0.22, 0.38), "kind": "waves", "accent": Color(0.9, 0.6, 0.55)},
	"desert": {"base": Color(0.27, 0.2, 0.12), "patch": Color(0.24, 0.17, 0.1), "deco": Color(0.3, 0.42, 0.25), "kind": "dune", "accent": Color(0.55, 0.25, 0.18)},
	"waterfall": {"base": Color(0.13, 0.16, 0.18), "patch": Color(0.1, 0.13, 0.15), "deco": Color(0.2, 0.36, 0.45), "kind": "falls", "accent": Color(0.25, 0.45, 0.3)},
	"snow": {"base": Color(0.3, 0.34, 0.4), "patch": Color(0.27, 0.31, 0.37), "deco": Color(0.2, 0.33, 0.3), "kind": "pine", "accent": Color(0.6, 0.78, 0.9)},
	"volcano": {"base": Color(0.09, 0.07, 0.08), "patch": Color(0.07, 0.05, 0.06), "deco": Color(0.45, 0.12, 0.06), "kind": "cracks", "accent": Color(0.6, 0.2, 0.08)},
	"city": {"base": Color(0.14, 0.15, 0.19), "patch": Color(0.12, 0.13, 0.17), "deco": Color(0.22, 0.24, 0.3), "kind": "roofs", "accent": Color(0.2, 0.36, 0.24)},
}


func _draw() -> void:
	var size := GameConfig.SCREEN_SIZE
	var tex: Texture2D = Art.texture(art_id) if art_id != "" else null
	if tex == null:
		tex = Art.texture("bg_" + biome)
	if tex == null:
		tex = Art.texture("background")
	if tex:
		# 0.12.6：往外多畫一圈（畫面震動時鏡頭會偏移，兩側才不會露出底色）
		draw_texture_rect(tex, Rect2(Vector2(-OVERSCAN, -OVERSCAN), size + Vector2(OVERSCAN, OVERSCAN) * 2.0), false)
	else:
		_draw_biome(size)
	# 下方的防線區
	var zone_top := GameConfig.PATH_END_Y + 40.0
	draw_rect(Rect2(0, zone_top, size.x, size.y - zone_top), Color(0.04, 0.06, 0.14, 0.82))
	draw_line(Vector2(0, zone_top), Vector2(size.x, zone_top), Color(0.4, 0.85, 1.0, 0.8), 4.0)


func _draw_biome(size: Vector2) -> void:
	var b: Dictionary = BIOMES.get(biome, BIOMES["grassland"])
	draw_rect(Rect2(Vector2.ZERO, size), b["base"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome)
	# 大塊低對比斑塊，讓地面不死板
	for i in 26:
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		draw_circle(p, rng.randf_range(90, 220), b["patch"])
	var deco: Color = b["deco"]
	var accent: Color = b["accent"]
	var patch: Color = b["patch"]
	match String(b["kind"]):
		"tuft":
			for i in 70:
				var p := _edge_point(rng, size)
				for k in 3:
					draw_line(p, p + Vector2(-8 + 8 * k, -18 - rng.randf() * 10), deco, 3.0)
				if i % 6 == 0:
					draw_circle(p + Vector2(10, -22), 5, accent)
		"canopy":
			for i in 22:
				var left := i % 2 == 0
				var p := Vector2((rng.randf() * 140.0) if left else size.x - rng.randf() * 140.0, rng.randf() * size.y)
				draw_circle(p, rng.randf_range(70, 120), deco.darkened(0.2))
				draw_circle(p + Vector2(-14, -14), rng.randf_range(40, 70), deco)
		"waves":
			draw_rect(Rect2(size.x - 120, 0, 120, size.y), deco)
			for y in range(0, int(size.y), 90):
				draw_arc(Vector2(size.x - 120, y), 40, PI * 0.5, PI * 1.5, 12, deco.lightened(0.25), 6.0)
			for i in 20:
				_star(_edge_point(rng, size), 10, accent.darkened(0.2))
		"dune":
			for i in 18:
				var y := rng.randf() * size.y
				draw_arc(Vector2(rng.randf() * size.x, y), rng.randf_range(160, 300), PI * 1.1, PI * 1.9, 20, patch.darkened(0.15), 6.0)
			for i in 16:
				var p := _edge_point(rng, size)
				draw_circle(p, 14, deco)
				draw_circle(p + Vector2(14, -6), 8, deco)
				draw_circle(p + Vector2(-14, -6), 8, deco)
		"falls":
			draw_rect(Rect2(0, 0, size.x, 150), deco.darkened(0.2))
			for x in range(0, int(size.x), 36):
				draw_line(Vector2(x, 0), Vector2(x + 6, 150), deco.lightened(0.2), 4.0)
			for i in 40:
				draw_circle(_edge_point(rng, size), rng.randf_range(8, 18), accent)
		"pine":
			for i in 26:
				var p := _edge_point(rng, size)
				var pts := PackedVector2Array()
				for k in 8:
					var rr := 34.0 if k % 2 == 0 else 16.0
					pts.append(p + Vector2.RIGHT.rotated(TAU * k / 8.0) * rr)
				draw_colored_polygon(pts, deco)
			for i in 30:
				draw_circle(_edge_point(rng, size), 4, accent)
		"cracks":
			for i in 16:
				var p := _edge_point(rng, size)
				var q := p
				for k in 5:
					var n := q + Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
					draw_line(q, n, deco, 5.0)
					q = n
				draw_circle(p, 10, accent)
		"roofs":
			for i in 18:
				var left := i % 2 == 0
				var w := rng.randf_range(90, 150)
				var r := Rect2(Vector2(0.0 if left else size.x - w, rng.randf() * size.y), Vector2(w, rng.randf_range(100, 200)))
				draw_rect(r, deco)
				draw_rect(r.grow(-12), deco.lightened(0.08))
			for i in 14:
				draw_circle(_edge_point(rng, size), 22, accent)
	# 四角壓暗，讓中間的怪物更突出
	for c in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		draw_circle(c, 420, Color(0, 0, 0, 0.18))


## 隨機點，但偏向左右兩邊和上下邊緣（中間留給怪物和路線）。
func _edge_point(rng: RandomNumberGenerator, size: Vector2) -> Vector2:
	var x := rng.randf() * 200.0
	if rng.randf() < 0.5:
		x = size.x - x
	if rng.randf() < 0.3:
		return Vector2(rng.randf() * size.x, rng.randf() * 200.0)
	return Vector2(x, rng.randf() * size.y)


func _star(c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.UP.rotated(TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, color)
