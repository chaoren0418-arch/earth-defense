class_name ChainCell
extends Area2D
## 怪物鏈上的一隻怪物。頭上顯示剩餘血量。
## 種類 kind：
##   normal   一般怪
##   armored  裝甲怪：動能傷害減半
##   shielded 護盾怪：能量傷害減半
##   chest    寶箱怪：打倒可抽卡
##   boss     關主：每 10 關在鏈頭，體型大、血很多
##   splitter 分裂怪：打倒會裂成 2 隻小怪（分裂機制的關卡才有）
##   mini     分裂出來的小怪

signal died(cell: ChainCell)
## 每次受到傷害（含暴擊旗標），給傷害數字與音效用。
signal damaged(cell: ChainCell, amount: int, crit: bool)

## 0.12（REN：怪物畫大一點）：50 → 60。
const RADIUS := 60.0
const ART_IDS := {
	"normal": "enemy_cell",
	"armored": "enemy_armored",
	"shielded": "enemy_shielded",
	"chest": "enemy_chest",
	"boss": "enemy_boss",
	"splitter": "enemy_splitter",
	"mini": "enemy_mini",
}
const SIZES := {"boss": 92.0, "mini": 42.0}
## 一隻怪的鏈身畫幾圈（0.12.1 起 3 圈，血量數字只有一個）。
const RINGS := 3
const DOT_COLORS := {"poison": Color(0.5, 1.0, 0.35, 0.85), "bleed": Color(1.0, 0.3, 0.35, 0.85), "burn": Color(1.0, 0.6, 0.2, 0.85)}

## 0.12.6：副本關主、討伐巨獸的專屬圖（空字串 = 照一般關主）。
var boss_art := ""
## true：血量數字交給 Chain 的文字層畫（見 draw_label）。
var labels_by_chain := false
## 最近一次受傷實際扣掉的血（不含溢出），團隊討伐用來算總傷害。
var last_effective := 0
var max_hp := 1
var hp := 1
var kind := "normal"
## 第十階段：一般怪依地區、關主依章節有自己的造型（theme_id），Muse 交圖前用主題色染色暫代。
var theme_id := ""
var theme_tint := Color.WHITE
## 0.12 鏈身（一圈一圈的節點）：顏色跟這區一般怪的主題色；is_head = 這條鏈最前面那隻（畫妖怪頭）；facing = 前進方向。
var body_tint := Color(0.92, 0.72, 0.5)
var body_art := ""
## 0.12.1：鏈頭一律畫這區的妖怪（裝甲、護盾等特殊怪當頭時，用外圈特效表示種類）。
var head_theme := ""
var is_head := false
## 0.12.1：大廳、圖鑑等預覽圖用（MonsterIcon）：一般怪也畫整隻妖怪，不畫鏈身節點。
var portrait := false
var facing := 0.0
## 鏈身節點沿路線的厚度（Chain 依間距設定），畫出來剛好一節接一節。
var seg_len := 100.0
var radius := RADIUS
## 抗性屬性受到的傷害倍率（例：0.5 = 減半）。
var resist_multiplier := 0.5
## 屬於哪一條鏈（Chain.tracks 的索引）。
var track := 0
## 與鏈頭的距離（像素）。鏈子前進時，這隻怪的位置 = 鏈頭進度 - offset。
var offset := 0.0
## 畫面上沿路線的位置（像素）。平常等於 progress；前段退回補位時會慢慢滑回去。
var vis_d := -99999.0
## 是否已經進到路線上（還沒進場的不能被打）。
var on_path := false
## 沿路線走了多遠（由 Chain 每格更新），用來判斷誰在最前面。
var progress := 0.0
## progress ÷ 這條路線總長（0～1），比較不同路線上的怪誰比較危險用。
var danger := 0.0
## 再生機制：每秒回復最大血量的比例（0 = 不再生），以及受傷後要等幾秒才開始回。
var regen_per_sec := 0.0
var regen_delay := 2.0
## 電弧砲專長「感電」：這段時間內受到的所有傷害提高。
var shock_until := 0.0
var shock_bonus := 0.0
## 最後一擊的來源資料（飛彈專長「誘爆」用）。
var last_source: Dictionary = {}
## 0.13：這隻怪的屬性（整條長龍同一種）；last_counter＝最後一下是被剋的。
var element := ""
var last_counter := false
## 0.13：技能樹「屬性效果」：{攻擊方屬性: 額外剋制倍率}（整場戰鬥共用）。
static var counter_bonus: Dictionary = {}
## 自己的時鐘（秒），感電計時用。
var clock := 0.0
## 持續傷害（流血、中毒、灼燒）：[{"dps": 每秒傷害, "until": 結束時間, "type": 屬性, "tag": 種類, "src": 來源}]。
var dots: Array = []
## 中毒層數（毒液槍）。
var poison_stacks := 0

var is_chest: bool:
	get:
		return kind == "chest"

var _flash := 0.0
var _punch := 0.0
var _since_hit := 99.0
var _dying := false
var _regen_accum := 0.0


## 依關卡套用主題造型（一般怪、關主）。
func apply_theme(stage: int) -> void:
	var th := Balance.monster_theme(stage, kind)
	theme_id = String(th["id"])
	var t: Array = th["tint"]
	theme_tint = Color(float(t[0]), float(t[1]), float(t[2]))
	var body := Balance.monster_theme(stage, "normal")
	var bt: Array = body["tint"]
	body_tint = Color(float(bt[0]), float(bt[1]), float(bt[2])) if String(body["id"]) != "" else Color(0.92, 0.72, 0.5)
	body_art = "chain_seg_" + String(body["id"]) if String(body["id"]) != "" else ""
	head_theme = String(body["id"])


func setup(hp_value: int, cell_kind: String, chain_offset: float, resist: float) -> void:
	max_hp = maxi(1, hp_value)
	hp = max_hp
	kind = cell_kind
	offset = chain_offset
	resist_multiplier = resist
	radius = float(SIZES.get(kind, RADIUS))
	visible = false


func _ready() -> void:
	# 0.12.1：一隻怪變成 3 圈、間距變大，打擊範圍跟著蓋滿自己那一段（相鄰的怪之間沒有空隙）
	var want := radius * 1.2
	if kind != "boss" and kind != "mini":
		want = maxf(want, seg_len * 0.5)
	if not is_equal_approx(want, 72.0):
		var shape := $CollisionShape2D as CollisionShape2D
		var circle := CircleShape2D.new()
		circle.radius = want
		shape.shape = circle


func is_targetable() -> bool:
	return on_path and not _dying


func set_on_path(value: bool) -> void:
	if on_path == value:
		return
	on_path = value
	visible = value


func is_shocked() -> bool:
	return clock < shock_until


## 這種怪對某屬性的傷害倍率。
## source 可帶：armor_pierce（磁軌砲對裝甲的倍率，取代減半）、vs_elite（對關主與寶箱怪的倍率）。
func damage_multiplier(damage_type: String, source: Dictionary = {}) -> float:
	var m := 1.0
	if kind == "armored" and damage_type == "kinetic":
		m = float(source["armor_pierce"]) if source.has("armor_pierce") else resist_multiplier
	elif kind == "shielded" and damage_type == "energy":
		m = resist_multiplier
	if is_shocked():
		m *= 1.0 + shock_bonus
	if kind == "boss" or kind == "chest":
		m *= float(source.get("vs_elite", 1.0))
	if kind == "chest":
		m *= float(source.get("vs_chest", 1.0))
	# 0.13 屬性相剋：攻擊方的屬性剋這隻怪 → 傷害 × counter_x（＋技能樹加成）
	var ae := String(source.get("elem", ""))
	if ae == "" and source.has("weapon"):
		ae = Balance.weapon_element(String(source["weapon"]))
	if element != "" and Balance.element_beats(ae, element):
		m *= float(Balance.config()["elements"]["counter_x"]) + float(counter_bonus.get(ae, 0.0))
	return m


## 這一下會不會剋到（傷害數字變色、屬性命中特效用）。
func is_countered_by(source: Dictionary) -> bool:
	var ae := String(source.get("elem", ""))
	if ae == "" and source.has("weapon"):
		ae = Balance.weapon_element(String(source["weapon"]))
	return element != "" and Balance.element_beats(ae, element)


## 加上一段持續傷害。同一種 tag 只留一段：新的覆蓋舊的（取較高的每秒傷害、時間重算）。
func add_dot(tag: String, dps: float, duration: float, damage_type: String, source: Dictionary = {}) -> void:
	for d in dots:
		if d["tag"] == tag:
			d["dps"] = maxf(float(d["dps"]), dps)
			d["until"] = clock + duration
			return
	dots.append({"tag": tag, "dps": dps, "until": clock + duration, "type": damage_type, "src": source, "acc": 0.0})


func has_dot(tag: String) -> bool:
	for d in dots:
		if d["tag"] == tag and clock < float(d["until"]):
			return true
	return false


func _tick_dots(delta: float) -> void:
	var i := dots.size() - 1
	while i >= 0:
		var d: Dictionary = dots[i]
		if clock >= float(d["until"]):
			dots.remove_at(i)
			if d["tag"] == "poison":
				poison_stacks = 0
		else:
			d["acc"] = float(d["acc"]) + float(d["dps"]) * delta
			# 每 0.25 秒結算一次，避免每格跳一個小數字
			if float(d["acc"]) >= maxf(1.0, float(d["dps"]) * 0.25):
				var amt := float(d["acc"])
				d["acc"] = 0.0
				var src: Dictionary = d["src"].duplicate()
				src["dot"] = true
				take_damage(amt, String(d["type"]), src)
				if _dying:
					return
		i -= 1


## source：攻擊者附帶的資料，例如 {"weapon": "missile", "crit": true, "detonate": 120.0}。
func take_damage(amount: float, damage_type: String, source: Dictionary = {}) -> void:
	if not is_targetable():
		return
	var dealt := maxi(1, roundi(amount * damage_multiplier(damage_type, source)))
	last_effective = mini(dealt, hp)
	hp -= dealt
	_flash = 0.07
	_punch = 1.0
	_since_hit = 0.0
	last_source = source
	last_counter = is_countered_by(source)
	damaged.emit(self, dealt, bool(source.get("crit", false)))
	queue_redraw()
	if hp <= 0:
		_dying = true
		died.emit(self)
		queue_free()


## 進化機制：存活的怪物血量上限與目前血量都提高。
func evolve(ratio: float) -> void:
	var gain := maxi(1, roundi(max_hp * ratio))
	max_hp += gain
	hp += gain
	_punch = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	clock += delta
	_since_hit += delta
	var redraw := false
	if not dots.is_empty() and on_path and not _dying:
		_tick_dots(delta)
		if _dying:
			return
		redraw = true
	if _flash > 0.0:
		_flash -= delta
		redraw = true
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta * 9.0)
		scale = Vector2.ONE * (1.0 + 0.14 * _punch)
	if regen_per_sec > 0.0 and _since_hit >= regen_delay and hp < max_hp and on_path:
		_regen_accum += max_hp * regen_per_sec * delta
		if _regen_accum >= 1.0:
			var add := int(_regen_accum)
			_regen_accum -= add
			hp = mini(max_hp, hp + add)
			redraw = true
	if shock_until > 0.0 and clock < shock_until + 0.1:
		redraw = true
	if redraw:
		queue_redraw()


func _draw() -> void:
	var tint := Color(2.2, 2.2, 2.2) if _flash > 0.0 else Color.WHITE
	# 0.12：鏈頭、關主、寶箱畫整隻（妖怪頭、寶箱圖）；其他是一圈一圈的鏈身節點
	var whole := portrait or is_head or kind == "boss" or kind == "chest"
	if not whole:
		_draw_segment()
	else:
		if kind == "chest" and not portrait:
			_draw_segment()
		var head := is_head and kind != "chest" and not portrait
		var fwd := Vector2.RIGHT.rotated(facing)
		if head:
			_draw_collar()
		# 0.12.1（REN：鏈頭怪怪的）：鏈頭明顯比節點大（4.0R），稍微往前、往前進方向歪頭，往左走時左右翻面
		var art_size := _art_size(head)
		var art_id := _art_id(head)
		if art_id == String(ART_IDS.get(kind, "enemy_cell")) and theme_id != "" and kind != "boss":
			tint *= theme_tint
		# 討伐巨獸的圖是正面朝下（面向指揮官），不歪頭、不左右翻面
		var xf := _art_xform(head)
		if xf != Transform2D.IDENTITY:
			draw_set_transform_matrix(xf)
		if not Art.draw_centered(self, art_id, art_size, tint):
			_draw_placeholder()
		elif _flash > 0.0:
			draw_circle(Vector2.ZERO, radius * 0.95, Color(1, 1, 1, 0.45))
		draw_set_transform(Vector2.ZERO)
		if head:
			var hc := fwd * seg_len * 0.12
			if kind == "shielded":
				draw_arc(hc, radius * 1.75, 0.0, TAU, 40, Color(0.6, 0.85, 1.0, 0.9), 8.0)
				draw_arc(hc, radius * 1.75, PI * 1.15, PI * 1.6, 12, Color(1, 1, 1, 0.8), 5.0)
			elif kind == "armored":
				for j in 8:
					draw_circle(hc + Vector2.RIGHT.rotated(TAU * (j + 0.5) / 8.0) * radius * 1.7, 11.0, Color(0.88, 0.9, 0.95))
			elif kind == "splitter":
				draw_arc(hc, radius * 1.75, 0.0, TAU, 40, Color(1.0, 0.6, 0.25, 0.9), 7.0)
	for d in dots:
		var dc: Color = DOT_COLORS.get(d["tag"], Color(1, 0.5, 0.3))
		draw_arc(Vector2.ZERO, radius + 3, 0.0, TAU, 24, dc, 3.0)
	if is_shocked():
		draw_arc(Vector2.ZERO, radius + 6, 0.0, TAU, 24, Color(0.55, 0.9, 1.0, 0.8), 4.0)
	if regen_per_sec > 0.0 and _since_hit >= regen_delay and hp < max_hp:
		draw_arc(Vector2.ZERO, radius + 4, -PI * 0.5, -PI * 0.5 + TAU * float(hp) / max_hp, 24, Color(0.4, 1.0, 0.5, 0.9), 4.0)
	if not labels_by_chain:
		draw_label(self, Vector2.ZERO)


## 整隻畫的圖（鏈頭、關主、寶箱）用哪一張。
func _art_id(head: bool) -> String:
	var art_id := String(ART_IDS.get(kind, "enemy_cell"))
	if kind == "boss" and boss_art != "" and Art.texture(boss_art):
		art_id = boss_art
	elif head and kind != "boss" and head_theme != "" and Art.texture("monster_" + head_theme):
		art_id = "monster_" + head_theme
	elif theme_id != "" and Art.texture("monster_" + theme_id):
		art_id = "monster_" + theme_id
	return art_id


func _art_size(head: bool) -> Vector2:
	# 0.12.1（REN：鏈頭怪怪的）：鏈頭明顯比節點大（4.0R）
	return Vector2(radius, radius) * (2.7 if kind == "chest" else (4.0 if head and kind != "boss" else 3.1))


## 整隻畫的圖的位移：鏈頭稍微往前、往前進方向歪頭，往左走時左右翻面。
## 討伐巨獸的圖是正面朝下（面向指揮官），不歪頭、不左右翻面。
func _art_xform(head: bool) -> Transform2D:
	if not head or boss_art.begins_with("raid_boss_"):
		return Transform2D.IDENTITY
	var lean := deg_to_rad(22.0) * cos(facing)
	var flip := -1.0 if cos(facing) < -0.2 else 1.0
	return Transform2D(lean, Vector2(flip, 1.0), 0.0, Vector2.RIGHT.rotated(facing) * seg_len * 0.12)


## 鏈頭下面的「領圈」：比身體節點大一號的兩圈，接在頭後面，讓頭和身體自然接起來。
func _draw_collar() -> void:
	var fwd := Vector2.RIGHT.rotated(facing)
	var rot := facing + PI * 0.5
	var across := radius * 1.4
	var along := seg_len * 0.26
	var col := body_tint
	var tex: Texture2D = Art.texture(body_art) if body_art != "" else null
	if tex == null:
		tex = Art.texture("chain_seg")
	for k in 2:
		var c := -fwd * seg_len * (0.42 if k == 0 else 0.2)
		var a := across * (0.92 if k == 0 else 1.0)
		if tex:
			draw_set_transform(c, rot, Vector2.ONE)
			draw_texture_rect(tex, Rect2(-a, -along, a * 2.0, along * 2.0), false, Color(2.0, 2.0, 2.0) if _flash > 0.0 else Color.WHITE)
			continue
		var squash := Vector2(1.0, along / a)
		draw_set_transform(c + Vector2(6, 10), rot, squash)
		draw_circle(Vector2.ZERO, a, Color(0, 0, 0, 0.22))
		draw_set_transform(c, rot, squash)
		draw_circle(Vector2.ZERO, a, col.darkened(0.65))
		draw_circle(Vector2.ZERO, a - 7.0, col.darkened(0.3))
		draw_circle(Vector2(0, -a * 0.14), a - 15.0, col.darkened(0.05))
		draw_arc(Vector2(0, -a * 0.08), a - 13.0, PI * 1.1, PI * 1.9, 20, col.lightened(0.5), 10.0)
	draw_set_transform(Vector2.ZERO)
	# 頭底下的影子
	draw_set_transform(fwd * seg_len * 0.12 + Vector2(10, radius * 1.45), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, radius * 1.45, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO)


## 鏈身節點（一圈一圈）：垂直於前進方向的扁圓環，深色描邊、主題色、上緣亮邊。
## 有 Muse 的 chain_seg_<主題>.png（或通用的 chain_seg.png）就用圖，圖的「前進方向」朝上，程式會轉到路線方向。
func _draw_segment() -> void:
	var across := radius * 1.2
	# 沿路線的厚度比間距大：一節壓著一節（鏈頭那側畫在上面），看起來是一條一圈一圈的身體
	# 0.12.1：一隻怪 = 前、中、後三圈（間距 1/3），只有中間那圈上面顯示一個血量數字
	var along := seg_len * 0.24
	var col := body_tint
	if _flash > 0.0:
		col = col.lerp(Color.WHITE, 0.7)
	# REN 12/23：特殊怪不再整節換成固定顏色的圖，而是「這隻妖怪自己的身體」上面疊一層（鐵甲、護盾、裂紋）。
	# 有 Muse 的 seg_overlay_<種類> 就用圖，沒有就用程式畫的代替。
	var tex: Texture2D = null
	if body_art != "":
		tex = Art.texture(body_art)
	if tex == null:
		tex = Art.texture("chain_seg")
	var rot := facing + PI * 0.5
	if tex:
		var fw := Vector2.RIGHT.rotated(facing)
		var mod := Color(2.0, 2.0, 2.0) if _flash > 0.0 else Color.WHITE
		var sc := 0.86 if kind == "mini" else 1.0
		var over: Texture2D = Art.texture("seg_overlay_" + kind) if kind in ["armored", "shielded", "splitter"] else null
		for k in RINGS:
			draw_set_transform(fw * seg_len * _ring_at(k), rot, Vector2(sc, sc))
			draw_texture_rect(tex, Rect2(-across, -along, across * 2.0, along * 2.0), false, mod)
			if over:
				draw_texture_rect(over, Rect2(-across, -along, across * 2.0, along * 2.0), false)
			elif kind in ["armored", "shielded", "splitter"]:
				_draw_overlay(across, along, k)
		draw_set_transform(Vector2.ZERO)
		return
	var squash := Vector2(1.0, along / across)
	var ol := col.darkened(0.65)
	var fwd := Vector2.RIGHT.rotated(facing)
	for k in RINGS:
		var c := fwd * seg_len * _ring_at(k)
		var shade := col.darkened(0.08 * (RINGS - 1 - k))
		# 影子、深色外圈、本體、前緣的亮邊（朝鏈頭方向）、後緣的暗紋
		draw_set_transform(c + Vector2(6, 10), rot, squash)
		draw_circle(Vector2.ZERO, across, Color(0, 0, 0, 0.22))
		draw_set_transform(c, rot, squash)
		draw_circle(Vector2.ZERO, across, ol)
		draw_circle(Vector2.ZERO, across - 7.0, shade.darkened(0.25))
		draw_circle(Vector2(0, -across * 0.14), across - 15.0, shade)
		draw_arc(Vector2(0, -across * 0.08), across - 13.0, PI * 1.1, PI * 1.9, 20, shade.lightened(0.5), 10.0)
		if kind == "armored":
			for j in 5:
				draw_circle(Vector2.RIGHT.rotated(PI + PI * (j + 0.5) / 5.0) * across * 0.8, 8.0, Color(0.88, 0.9, 0.95))
		elif kind == "shielded":
			draw_arc(Vector2.ZERO, across + 5.0, 0.0, TAU, 32, Color(0.6, 0.85, 1.0, 0.95), 7.0)
		elif kind == "splitter" and k == RINGS - 1:
			draw_line(Vector2(-across * 0.45, -across * 0.3), Vector2(across * 0.05, across * 0.25), col.darkened(0.6), 7.0)
			draw_line(Vector2(across * 0.05, across * 0.25), Vector2(across * 0.4, -across * 0.05), col.darkened(0.6), 7.0)
	draw_set_transform(Vector2.ZERO)


## 特殊節點的疊加層（還沒有 Muse 的圖時用程式畫）：在目前的座標轉換裡、一節的範圍內畫。
func _draw_overlay(across: float, along: float, k: int) -> void:
	match kind:
		"armored":
			# 兩條左右橫跨的鐵箍＋鉚釘
			for yy in [along * 0.4]:
				var band := Rect2(-across * 0.96, yy - along * 0.16, across * 1.92, along * 0.32)
				draw_rect(band.grow(3.0), Color(0.12, 0.13, 0.17))
				draw_rect(band, Color(0.62, 0.66, 0.74))
				draw_rect(Rect2(band.position, Vector2(band.size.x, band.size.y * 0.35)), Color(0.86, 0.89, 0.95))
				for j in 5:
					var x := -across * 0.8 + across * 1.6 * j / 4.0
					draw_circle(Vector2(x, yy), along * 0.12, Color(0.12, 0.13, 0.17))
					draw_circle(Vector2(x, yy), along * 0.08, Color(0.9, 0.92, 0.96))
		"shielded":
			# 沿外形一圈淺藍發光邊＋上方一道反光
			var ring := PackedVector2Array()
			for j in 33:
				var a := TAU * j / 32.0
				ring.append(Vector2(cos(a) * across * 0.97, sin(a) * along * 0.93))
			var fill := PackedVector2Array(ring)
			fill.remove_at(fill.size() - 1)
			draw_colored_polygon(fill, Color(0.45, 0.8, 1.0, 0.18))
			draw_polyline(ring, Color(0.3, 0.7, 1.0, 0.55), 12.0)
			draw_polyline(ring, Color(0.62, 0.9, 1.0, 0.95), 5.0)
			var arc := PackedVector2Array()
			for j in 9:
				var a := PI * 1.15 + PI * 0.45 * j / 8.0
				arc.append(Vector2(cos(a) * across * 0.8, sin(a) * along * 0.72))
			draw_polyline(arc, Color(1, 1, 1, 0.8), 5.0)
		"splitter":
			if k == RINGS - 1:
				var c := Color(1.0, 0.55, 0.15)
				var pts := [Vector2(-across * 0.9, -along * 0.1), Vector2(-across * 0.55, along * 0.25), Vector2(-across * 0.35, -along * 0.05), Vector2(-across * 0.2, along * 0.45)]
				var pts2 := [Vector2(across * 0.92, along * 0.05), Vector2(across * 0.6, -along * 0.3), Vector2(across * 0.4, along * 0.1), Vector2(across * 0.25, -along * 0.4)]
				for pl in [pts, pts2]:
					for i in pl.size() - 1:
						draw_line(pl[i], pl[i + 1], Color(0.2, 0.05, 0.0), 10.0)
						draw_line(pl[i], pl[i + 1], c, 6.0)
						draw_line(pl[i], pl[i + 1], Color(1.0, 0.92, 0.5), 2.0)


## 第 k 圈（0 = 最後面）在沿路線方向的位置，以 seg_len 為單位：-1/3、0、+1/3。
func _ring_at(k: int) -> float:
	return (float(k) - float(RINGS - 1) * 0.5) / float(RINGS)


## 血量數字。平常由 Chain 的文字層一次畫完所有怪物的數字（同一張字型貼圖可以合併成少數幾次繪圖呼叫，
## 手機上比每隻怪物各畫一次省很多）；單獨使用時畫在自己身上。
func draw_label(canvas: CanvasItem, at: Vector2) -> void:
	var font := Art.number_font()
	var text := Art.format_number(hp)
	# 鏈頭、關主：數字放在身體上不是臉的地方（data/label_spots.json），跟著圖一起歪頭、翻面（REN 12/23：不要壓在臉上）
	var head := is_head and kind != "chest" and not portrait
	# 第十六批起怪物肚子是淺色（不再有深色底），字要大一點、框要粗，淺底上也一眼讀得到（12/24）
	var base := 38
	if kind == "mini":
		base = 28
	elif kind == "boss":
		base = 54
	elif head:
		base = 46
	var size := base if text.length() <= 3 else (base - 5 if text.length() <= 5 else base - 8)
	# 置中的寬度至少要放得下整串字，不然字放大後最後的 K、M 會被切掉
	# （用字數估寬度，不每幀量字：這個字型的數字和 K、M 大約 0.6～0.67 個字級寬，取 0.7）
	var w := maxf(radius * 2.0, text.length() * size * 0.7 + 8.0)
	var pos := at + Vector2(-w * 0.5, size * 0.35)
	if head or kind == "boss":
		var spot: Variant = Art.label_spot(_art_id(head))
		if spot != null:
			pos += _art_xform(head) * (Vector2(spot) * _art_size(head).x)
	# 粗黑框（字的 0.4 倍粗），淺色肚子上縮到手機大小也看得清楚；MSDF 的 msdf_pixel_range 要夠大才畫得出這麼粗（Art.number_font）
	canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, size, maxi(10, int(size * 0.4)), Color(0.03, 0.02, 0.05))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, size, Color.WHITE)


func _draw_placeholder() -> void:
	if _flash > 0.0:
		draw_circle(Vector2.ZERO, radius, Color(1.0, 0.92, 0.96))
		return
	match kind:
		"chest":
			draw_circle(Vector2.ZERO, radius + 10, Color(1.0, 0.85, 0.2, 0.25))
			var rect := Rect2(-radius, -radius, radius * 2, radius * 2)
			draw_rect(rect, Color(0.95, 0.68, 0.12))
			draw_rect(rect.grow(-8), Color(1.0, 0.82, 0.3))
			draw_rect(Rect2(-radius, -6, radius * 2, 12), Color(0.6, 0.35, 0.08))
		"armored":
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.RIGHT.rotated(TAU * (i + 0.5) / 8.0) * (radius + 2))
			draw_colored_polygon(pts, Color(0.45, 0.48, 0.55))
			draw_circle(Vector2.ZERO, radius - 12, Color(0.62, 0.22, 0.45))
		"shielded":
			draw_circle(Vector2.ZERO, radius, Color(0.3, 0.6, 1.0, 0.35))
			draw_arc(Vector2.ZERO, radius - 2, 0.0, TAU, 32, Color(0.55, 0.85, 1.0), 5.0)
			draw_circle(Vector2.ZERO, radius - 12, Color(0.86, 0.3, 0.58))
		"boss":
			# 關主：外圈尖刺 + 深紅核心
			var spikes := PackedVector2Array()
			for i in 24:
				var rr := radius + (14.0 if i % 2 == 0 else 0.0)
				spikes.append(Vector2.RIGHT.rotated(TAU * i / 24.0) * rr)
			draw_colored_polygon(spikes, Color(0.95, 0.35, 0.2))
			draw_circle(Vector2.ZERO, radius - 4, Color(0.7, 0.12, 0.15))
			draw_circle(Vector2.ZERO, radius - 22, Color(0.25, 0.04, 0.08))
		"splitter":
			draw_circle(Vector2.ZERO, radius, Color(0.75, 0.45, 0.15))
			draw_circle(Vector2.ZERO, radius - 8, Color(0.95, 0.6, 0.25))
			draw_line(Vector2(-radius * 0.7, -radius * 0.7), Vector2(radius * 0.7, radius * 0.7), Color(0.35, 0.15, 0.05), 6.0)
		"mini":
			draw_circle(Vector2.ZERO, radius, Color(0.75, 0.45, 0.15))
			draw_circle(Vector2.ZERO, radius - 5, Color(0.95, 0.6, 0.25))
		_:
			draw_circle(Vector2.ZERO, radius, Color(0.55, 0.15, 0.4))
			draw_circle(Vector2.ZERO, radius - 6, Color(0.86, 0.3, 0.58))
			draw_circle(Vector2(-14, -14), 8, Color(1, 1, 1, 0.35))
