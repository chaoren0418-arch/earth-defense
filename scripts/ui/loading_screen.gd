class_name LoadingScreen
extends Control
## 換場讀取畫面（0.12.4）。由 Loading 單例蓋在最上層，progress 由它更新。
##
## 版面：背景 → 中間偏上「這一關的章節關主」大圖（回大廳時是一顆大地球）→ 關卡名稱 →
## 進度條（上面一個小指揮官跟著進度往右跑）→ 最下面一行小提示＋右下角自轉的小地球。
## Muse 第九批 C、E 區的圖（loading_bg、loading_runner、loading_bar_frame、loading_bar_fill、
## loading_tip_icon、loading_globe）到了就自動換上，沒有就用程式畫的代替圖。

const TIP_COUNT := 14
## 這幾則講的東西還沒開放時不出現（以前第一場還沒打，就在講專屬卡覺醒、副本次數）。
const TIP_FROM_STAGE := {3: 5, 5: 10, 6: 10, 7: 5, 8: 5, 10: 10, 11: 3, 14: 3}
const BAR := Rect2(100, 1470, 880, 72)
const BOSS_SIZE := 560.0

var progress := 0.0
var kind := "battle"
var info: Dictionary = {}

var _t := 0.0
var _boss_id := ""
var _leaving := false
var _skin := "commander"
var _stars: Array[Vector3] = []


func setup(which: String, data: Dictionary) -> void:
	kind = which
	info = data


func _ready() -> void:
	position = Vector2.ZERO
	size = GameConfig.SCREEN_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	for i in 90:
		_stars.append(Vector3(rng.randf() * size.x, rng.randf() * size.y * 0.75, rng.randf_range(0.8, 2.6)))
	if PlayerData.has_profile():
		_skin = String(PlayerData.character().get("skin", "commander"))
	var stage := int(info.get("stage", 0))
	if kind == "battle" and stage > 0:
		# 主角和大廳橫幅同一隻：關主關是關主，其他是這一區的小妖怪（以前一律畫關主，第 1 關會寫成九尾燈狐）
		var lead := "boss" if Balance.has_boss(stage) else "normal"
		_boss_id = String(Balance.monster_theme(stage, lead).get("id", ""))
		var title := I18n.t("home.banner", {"n": stage, "boss": I18n.t(Balance.monster_name_key(stage, lead))}) if _boss_id != "" else I18n.t("stage.title", {"n": stage})
		UiKit.label(self, title, Rect2(40, 1130, 1000, 120), 64, HORIZONTAL_ALIGNMENT_CENTER)
		var diff := String(info.get("difficulty", "normal"))
		UiKit.label(self, I18n.t("difficulty." + diff), Rect2(340, 1250, 400, 70), 40, HORIZONTAL_ALIGNMENT_CENTER, UiKit.difficulty_color(diff))
	else:
		var key := "loading.to_lobby" if kind == "lobby" else "loading.to_login"
		UiKit.label(self, I18n.t(key), Rect2(40, 1180, 1000, 120), 60, HORIZONTAL_ALIGNMENT_CENTER)
	# 小提示：每次隨機一則
	var tip := I18n.t("loading.tip.%d" % _pick_tip())
	UiKit.label(self, tip, Rect2(60, 1610, 960, 140), 46, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)


func _pick_tip() -> int:
	var reached := PlayerData.max_playable_stage() if PlayerData.has_profile() else 1
	var list: Array[int] = []
	for i in range(1, TIP_COUNT + 1):
		if reached >= int(TIP_FROM_STAGE.get(i, 1)):
			list.append(i)
	return list[randi() % list.size()]


## 換好場景、開始淡出：字和進度條先收掉，不然會和下面畫面的字疊在一起。
func hide_text() -> void:
	_leaving = true
	for c in get_children():
		if c is Label:
			(c as Label).visible = false


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	_draw_bg()
	if kind == "battle" and _boss_id != "":
		_draw_boss(Vector2(540, 720), BOSS_SIZE)
	else:
		_draw_globe(Vector2(540, 760), 420.0, _t * 0.25)
	if _leaving:
		return
	_draw_bar()
	# 角落的小地球只有進戰鬥時才畫；回大廳、回登入的畫面中間已經有一顆大的
	if kind == "battle" and _boss_id != "":
		_draw_globe(Vector2(985, 1830), 110.0, _t * 1.6)


func _draw_bg() -> void:
	var tex := Art.texture("loading_bg")
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		return
	# 代替圖：深藍到深紫的夜空、淡淡的星星、地平線一道光
	var top := Color(0.04, 0.05, 0.14)
	var bottom := Color(0.12, 0.07, 0.2)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	for s in _stars:
		var a := 0.35 + 0.3 * sin(_t * 1.5 + s.x * 0.01)
		draw_circle(Vector2(s.x, s.y), s.z, Color(0.8, 0.85, 1.0, a))
	var hy := 1380.0
	draw_polygon(PackedVector2Array([Vector2(0, hy - 120), Vector2(size.x, hy - 120), Vector2(size.x, hy + 40), Vector2(0, hy + 40)]),
		PackedColorArray([Color(0.4, 0.5, 1.0, 0.0), Color(0.4, 0.5, 1.0, 0.0), Color(0.45, 0.55, 1.0, 0.18), Color(0.45, 0.55, 1.0, 0.18)]))
	draw_polygon(PackedVector2Array([Vector2(0, hy + 40), Vector2(size.x, hy + 40), Vector2(size.x, hy + 200), Vector2(0, hy + 200)]),
		PackedColorArray([Color(0.45, 0.55, 1.0, 0.18), Color(0.45, 0.55, 1.0, 0.18), Color(0.4, 0.5, 1.0, 0.0), Color(0.4, 0.5, 1.0, 0.0)]))
	# 地面慢慢變暗，不是一條直線切過去
	var ground := Color(0.05, 0.04, 0.1, 0.85)
	var clear := Color(0.05, 0.04, 0.1, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, hy - 60), Vector2(size.x, hy - 60), Vector2(size.x, hy + 200), Vector2(0, hy + 200)]), PackedColorArray([clear, clear, ground, ground]))
	draw_rect(Rect2(0, hy + 200, size.x, size.y - hy - 200), ground)


func _draw_boss(c: Vector2, s: float) -> void:
	# 背後一圈呼吸光
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	draw_circle(c, s * 0.52, Color(1.0, 0.45, 0.3, 0.10 + 0.06 * pulse))
	draw_circle(c, s * 0.44, Color(1.0, 0.6, 0.35, 0.08))
	var tex := Art.texture("monster_" + _boss_id)
	var bob := sin(_t * 2.2) * 10.0
	if tex:
		draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5 + Vector2(0, bob), Vector2(s, s)), false)
	else:
		draw_circle(c + Vector2(0, bob), s * 0.35, Color(0.8, 0.4, 0.3))


func _draw_globe(c: Vector2, d: float, angle: float) -> void:
	var tex := Art.texture("loading_globe")
	if tex:
		draw_set_transform(c, angle, Vector2.ONE)
		draw_texture_rect(tex, Rect2(-Vector2(d, d) * 0.5, Vector2(d, d)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# 自轉地球分段圖（angle 換成轉了幾圈）
	if Art.draw_globe(self, c, d, angle / TAU):
		return
	var r := d * 0.5
	draw_circle(c, r * 1.08, Color(0.45, 0.8, 1.0, 0.18))
	draw_circle(c, r, Color(0.16, 0.45, 0.85))
	# 自轉的陸地：幾塊綠色圓，依角度左右移動，出了球面就不畫
	for k in 5:
		var lon := angle + k * 1.26
		var x := sin(lon) * r * 0.62
		var z := cos(lon)
		if z < -0.1:
			continue
		var y := (k % 3 - 1) * r * 0.38
		draw_circle(c + Vector2(x, y), r * (0.18 + 0.05 * (k % 2)) * (0.6 + 0.4 * z), Color(0.3, 0.75, 0.35, 0.9))
	draw_arc(c, r, 0, TAU, 48, Color(0.75, 0.95, 1.0, 0.7), maxf(2.0, d * 0.025))
	draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.16, Color(1, 1, 1, 0.25))


func _draw_bar() -> void:
	var p := clampf(progress, 0.0, 1.0)
	var inner := BAR.grow(-14)
	var frame := Art.texture("loading_bar_frame")
	if frame:
		# 左右各 40px 固定，中間拉長
		var w := float(frame.get_width())
		var h := float(frame.get_height())
		draw_texture_rect_region(frame, Rect2(BAR.position, Vector2(40, BAR.size.y)), Rect2(0, 0, 40, h))
		draw_texture_rect_region(frame, Rect2(BAR.position + Vector2(40, 0), Vector2(BAR.size.x - 80, BAR.size.y)), Rect2(40, 0, w - 80, h))
		draw_texture_rect_region(frame, Rect2(BAR.end - Vector2(40, BAR.size.y), Vector2(40, BAR.size.y)), Rect2(w - 40, 0, 40, h))
	else:
		draw_style_box(_box(Color(0.04, 0.05, 0.12, 0.9), Color(0.85, 0.75, 0.45), 6, 36), BAR)
	if p > 0.0:
		var fill_rect := Rect2(inner.position, Vector2(inner.size.x * p, inner.size.y))
		var fill := Art.texture("loading_bar_fill")
		if fill:
			var tw := float(fill.get_width()) * inner.size.y / float(fill.get_height())
			var x := 0.0
			while x < fill_rect.size.x:
				var w2 := minf(tw, fill_rect.size.x - x)
				draw_texture_rect_region(fill, Rect2(fill_rect.position + Vector2(x, 0), Vector2(w2, inner.size.y)),
					Rect2(0, 0, float(fill.get_width()) * w2 / tw, fill.get_height()))
				x += tw
		else:
			draw_style_box(_box(Color(0.35, 0.86, 0.52), Color(0, 0, 0, 0), 0, 22), fill_rect)
			# 斜條紋往右流動
			var off := fmod(_t * 60.0, 40.0)
			var xx := fill_rect.position.x - 40.0 + off
			while xx < fill_rect.end.x:
				var a := Vector2(maxf(xx, fill_rect.position.x), fill_rect.end.y)
				var b := Vector2(minf(xx + fill_rect.size.y, fill_rect.end.x), fill_rect.position.y)
				if b.x > a.x:
					draw_line(a, b, Color(1, 1, 0.8, 0.28), 10.0)
				xx += 40.0
			draw_rect(Rect2(fill_rect.position + Vector2(10, 4), Vector2(maxf(0.0, fill_rect.size.x - 20), 8)), Color(1, 1, 1, 0.3))
	# 進度條上方的小指揮官，跟著進度往右跑
	var run_x := inner.position.x + inner.size.x * p
	_draw_runner(Vector2(clampf(run_x, inner.position.x + 30, inner.end.x - 30), BAR.position.y - 8))


func _draw_runner(feet: Vector2) -> void:
	# loading_runner 是男版旅行者劍客（預設造型）的跑步四格；換了其他造型的玩家用自己的造型跳著跑
	var sheet: Texture2D = Art.texture("loading_runner") if _skin == "commander" else null
	var s := 120.0
	if sheet:
		var frame := int(_t * 10.0) % 4
		var fw := float(sheet.get_width()) / 4.0
		draw_texture_rect_region(sheet, Rect2(feet - Vector2(s * 0.5, s), Vector2(s, s)), Rect2(frame * fw, 0, fw, sheet.get_height()))
		return
	# 代替圖：指揮官造型的大頭一跳一跳往前
	var hop := absf(sin(_t * 10.0)) * 12.0
	var tex := Art.texture("skin_" + _skin)
	if tex:
		draw_texture_rect(tex, Rect2(feet - Vector2(s * 0.5, s + hop), Vector2(s, s)), false)
	else:
		draw_circle(feet - Vector2(0, 50 + hop), 40, Color(0.4, 0.6, 1.0))


func _box(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	return sb
