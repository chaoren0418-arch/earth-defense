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
## 一隻怪的鏈身畫幾顆圓形節點（血量數字只有一個）。節點間距約是直徑的 1/3，一顆壓一顆，看起來是一條圓管。
const NODES := 4
## 節點本體的半徑 = radius × 這個數；兩側的毛、角、鰭可以再突出到本體的 1.24 倍。
const NODE_R := 1.04
## 節點圖：256×256，本體是正中間半徑 100 的圓（docs/ART_ROUND_NODES.md）。
const NODE_ART_R := 100.0 / 256.0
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
## 0.12 鏈身節點：顏色跟這區一般怪的主題色；is_head = 這條鏈最前面那隻（畫妖怪頭）；facing = 前進方向。
var body_tint := Color(0.92, 0.72, 0.5)
var body_art := ""
## 0.12.1：鏈頭一律畫這區的妖怪（裝甲、護盾等特殊怪當頭時，用外圈特效表示種類）。
var head_theme := ""
var is_head := false
## 0.12.1：大廳、圖鑑等預覽圖用（MonsterIcon）：一般怪也畫整隻妖怪，不畫鏈身節點。
var portrait := false
var facing := 0.0
## 一隻怪在路線上佔的長度（Chain 依間距設定），節點平均排在這段長度裡。
var seg_len := 100.0
## 走的路線（Chain 設定）。每顆節點都放在路線上自己的位置、朝自己的方向，轉彎時才會是一條順的線；沒有路線就排成直線（預覽圖用）。
var path: Curve2D
## 妖怪頭、寶箱的圖畫在這個子節點（高一層），見 _draw_whole。
var _top: Node2D
var _drawn_front := Vector2.INF
var _drawn_back := Vector2.INF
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
	body_art = "chain_node_" + String(body["id"]) if String(body["id"]) != "" else ""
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
	# 0.12.1：一隻怪佔一段身體、間距變大，打擊範圍跟著蓋滿自己那一段（相鄰的怪之間沒有空隙）
	var want := radius * 1.2
	if kind != "boss" and kind != "mini":
		want = maxf(want, seg_len * 0.5)
	if not is_equal_approx(want, 72.0):
		var shape := $CollisionShape2D as CollisionShape2D
		var circle := CircleShape2D.new()
		circle.radius = want
		shape.shape = circle


	if not portrait and (kind == "chest" or kind == "boss" or is_head):
		_make_top()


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
	# 0.12：鏈頭、關主、寶箱畫整隻（妖怪頭、寶箱圖）；其他是圓形的鏈身節點
	var whole := portrait or is_head or kind == "boss" or kind == "chest"
	if not portrait:
		if is_head and kind != "chest":
			_draw_collar()
		elif kind != "boss":
			_draw_segment()
	if _top:
		_top.queue_redraw()
	elif whole:
		_draw_whole(self)
	if not labels_by_chain:
		draw_marks(self)
		draw_label(self, Vector2.ZERO)


## 整隻的圖（妖怪頭、關主、寶箱）。戰鬥裡畫在 _top（高一層）：旁邊的身體節點和交叉的長龍都不會切到它。
func _draw_whole(c: CanvasItem) -> void:
	var head := is_head and kind != "chest" and not portrait
	# 0.12.1（REN：鏈頭怪怪的）：鏈頭明顯比節點大（4.0R），稍微往前、往前進方向歪頭，往左走時左右翻面
	var art_id := _art_id(head)
	var tint := Color(2.2, 2.2, 2.2) if _flash > 0.0 else Color.WHITE
	if art_id == String(ART_IDS.get(kind, "enemy_cell")) and theme_id != "" and kind != "boss":
		tint *= theme_tint
	# 討伐巨獸的圖是正面朝下（面向指揮官），不歪頭、不左右翻面
	var xf := _art_xform(head)
	if xf != Transform2D.IDENTITY:
		c.draw_set_transform_matrix(xf)
	if not Art.draw_centered(c, art_id, _art_size(head), tint):
		_draw_placeholder(c)
	elif _flash > 0.0 and kind != "chest":
		c.draw_circle(Vector2.ZERO, radius * 0.95, Color(1, 1, 1, 0.45))
	c.draw_set_transform(Vector2.ZERO)
	if head:
		var hc := Vector2.RIGHT.rotated(facing) * seg_len * 0.12
		if kind == "shielded":
			c.draw_arc(hc, radius * 1.75, 0.0, TAU, 40, Color(0.6, 0.85, 1.0, 0.9), 8.0)
			c.draw_arc(hc, radius * 1.75, PI * 1.15, PI * 1.6, 12, Color(1, 1, 1, 0.8), 5.0)
		elif kind == "armored":
			for j in 8:
				c.draw_circle(hc + Vector2.RIGHT.rotated(TAU * (j + 0.5) / 8.0) * radius * 1.7, 11.0, Color(0.88, 0.9, 0.95))
		elif kind == "splitter":
			c.draw_arc(hc, radius * 1.75, 0.0, TAU, 40, Color(1.0, 0.6, 0.25, 0.9), 7.0)


## 鏈頭換人時由 Chain 呼叫。
func set_head(value: bool) -> void:
	if is_head == value:
		return
	is_head = value
	if value and _top == null:
		_make_top()
	queue_redraw()


func _make_top() -> void:
	_top = Node2D.new()
	_top.z_index = 1
	_top.draw.connect(func() -> void:
		if is_head or kind == "boss" or kind == "chest":
			_draw_whole(_top))
	add_child(_top)


## 狀態圈（持續傷害、感電、再生）。平常由 Chain 的文字層畫，才不會被前一隻的節點蓋掉一截。
func draw_marks(c: CanvasItem) -> void:
	for d in dots:
		c.draw_arc(Vector2.ZERO, radius + 3, 0.0, TAU, 24, DOT_COLORS.get(d["tag"], Color(1, 0.5, 0.3)), 3.0)
	if is_shocked():
		c.draw_arc(Vector2.ZERO, radius + 6, 0.0, TAU, 24, Color(0.55, 0.9, 1.0, 0.8), 4.0)
	if regen_per_sec > 0.0 and _since_hit >= regen_delay and hp < max_hp:
		c.draw_arc(Vector2.ZERO, radius + 4, -PI * 0.5, -PI * 0.5 + TAU * float(hp) / max_hp, 24, Color(0.4, 1.0, 0.5, 0.9), 4.0)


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


## 路線上離這隻怪中心 off 像素（正 = 往鏈頭）的地方：相對位置和前進方向。超出路線兩端時沿著端點的方向延伸。
func _path_at(off: float) -> Transform2D:
	if path == null:
		return Transform2D(facing, Vector2.RIGHT.rotated(facing) * off)
	var total := path.get_baked_length()
	var d := vis_d + off
	var c := clampf(d, 0.0, total)
	var here := path.sample_baked(c)
	var dir := (path.sample_baked(minf(c + 12.0, total)) - path.sample_baked(maxf(c - 12.0, 0.0))).normalized()
	return Transform2D(dir.angle(), here + dir * (d - c) - position)


## 第 k 顆節點（0 = 最後面）離這隻怪中心多遠（像素）。相鄰兩隻怪的節點也剛好等距接續。
func _node_off(k: int) -> float:
	return ((k + 0.5) / NODES - 0.5) * seg_len


## Chain 每格呼叫：走在彎道上時節點的相對位置會變，變了才重畫（直線上不用重畫）。
func follow_path() -> void:
	var front := _path_at(seg_len * 0.5).origin
	var back := _path_at(-seg_len * 0.5).origin
	if front.distance_squared_to(_drawn_front) > 1.0 or back.distance_squared_to(_drawn_back) > 1.0:
		_drawn_front = front
		_drawn_back = back
		queue_redraw()


## 一顆節點的繪圖位置：圖的上方轉到前進方向。
func _node_xform(off: float, grow := 1.0) -> Transform2D:
	var at := _path_at(off)
	return Transform2D(at.get_rotation() + PI * 0.5, Vector2(grow, grow), 0.0, at.origin)


func _body_texture() -> Texture2D:
	var tex: Texture2D = Art.texture(body_art) if body_art != "" else null
	return tex if tex else Art.texture("chain_node")


## 在目前的座標轉換裡畫一顆圓形節點（r = 本體半徑）。沒有圖就畫一顆球代替。
func _draw_node(tex: Texture2D, r: float) -> void:
	if tex:
		var half := r * 0.5 / NODE_ART_R
		draw_texture_rect(tex, Rect2(-half, -half, half * 2.0, half * 2.0), false, Color(2.0, 2.0, 2.0) if _flash > 0.0 else Color.WHITE)
		return
	var col := body_tint.lerp(Color.WHITE, 0.7) if _flash > 0.0 else body_tint
	draw_circle(Vector2.ZERO, r, col.darkened(0.65))
	draw_circle(Vector2.ZERO, r - 5.0, col.darkened(0.25))
	draw_circle(Vector2(0, -r * 0.1), r * 0.82, col)
	draw_arc(Vector2.ZERO, r * 0.72, PI * 1.1, PI * 1.9, 20, col.lightened(0.5), 7.0)


## 鏈頭後面的脖子：後半段的兩顆節點，往頭的方向慢慢變大，讓頭和身體自然接起來。
func _draw_collar() -> void:
	# 頭底下的影子
	draw_set_transform(Vector2.RIGHT.rotated(facing) * seg_len * 0.12 + Vector2(10, radius * 1.45), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, radius * 1.45, Color(0, 0, 0, 0.25))
	var tex := _body_texture()
	# 關主、巨獸的頭大很多，脖子跟著粗一點
	var big := clampf(radius / RADIUS, 1.0, 1.6)
	for k in NODES / 2:
		var t := float(k + 1) / (NODES / 2)
		draw_set_transform_matrix(_node_xform(_node_off(k)))
		_draw_node(tex, RADIUS * NODE_R * lerpf(1.0, 1.06 * big, t))
	draw_set_transform(Vector2.ZERO)


## 鏈身：NODES 顆圓形節點沿著路線一顆壓一顆（靠鏈頭的畫在上面），每顆照自己位置的路線方向轉。
## 圖是 chain_node_<主題>（沒有就用通用的 chain_node）。
## 特殊怪（REN 12/23）：這隻妖怪自己的身體，兩側再疊 node_overlay_<種類>（石甲、護片、藍火），一眼認得出來又不打斷配色。
func _draw_segment() -> void:
	var tex := _body_texture()
	var r := RADIUS * NODE_R * (0.74 if kind == "mini" else 1.0)
	for k in NODES:
		draw_set_transform_matrix(_node_xform(_node_off(k)))
		_draw_node(tex, r)
	if kind in ["armored", "shielded", "splitter"]:
		var over: Texture2D = Art.texture("node_overlay_" + kind)
		if over:
			var half := r * 0.5 / NODE_ART_R
			draw_set_transform_matrix(_node_xform(0.0))
			draw_texture_rect(over, Rect2(-half, -half, half * 2.0, half * 2.0), false)
	draw_set_transform(Vector2.ZERO)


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


func _draw_placeholder(c: CanvasItem) -> void:
	if _flash > 0.0:
		c.draw_circle(Vector2.ZERO, radius, Color(1.0, 0.92, 0.96))
		return
	match kind:
		"chest":
			c.draw_circle(Vector2.ZERO, radius + 10, Color(1.0, 0.85, 0.2, 0.25))
			var rect := Rect2(-radius, -radius, radius * 2, radius * 2)
			c.draw_rect(rect, Color(0.95, 0.68, 0.12))
			c.draw_rect(rect.grow(-8), Color(1.0, 0.82, 0.3))
			c.draw_rect(Rect2(-radius, -6, radius * 2, 12), Color(0.6, 0.35, 0.08))
		"armored":
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2.RIGHT.rotated(TAU * (i + 0.5) / 8.0) * (radius + 2))
			c.draw_colored_polygon(pts, Color(0.45, 0.48, 0.55))
			c.draw_circle(Vector2.ZERO, radius - 12, Color(0.62, 0.22, 0.45))
		"shielded":
			c.draw_circle(Vector2.ZERO, radius, Color(0.3, 0.6, 1.0, 0.35))
			c.draw_arc(Vector2.ZERO, radius - 2, 0.0, TAU, 32, Color(0.55, 0.85, 1.0), 5.0)
			c.draw_circle(Vector2.ZERO, radius - 12, Color(0.86, 0.3, 0.58))
		"boss":
			# 關主：外圈尖刺 + 深紅核心
			var spikes := PackedVector2Array()
			for i in 24:
				var rr := radius + (14.0 if i % 2 == 0 else 0.0)
				spikes.append(Vector2.RIGHT.rotated(TAU * i / 24.0) * rr)
			c.draw_colored_polygon(spikes, Color(0.95, 0.35, 0.2))
			c.draw_circle(Vector2.ZERO, radius - 4, Color(0.7, 0.12, 0.15))
			c.draw_circle(Vector2.ZERO, radius - 22, Color(0.25, 0.04, 0.08))
		"splitter":
			c.draw_circle(Vector2.ZERO, radius, Color(0.75, 0.45, 0.15))
			c.draw_circle(Vector2.ZERO, radius - 8, Color(0.95, 0.6, 0.25))
			c.draw_line(Vector2(-radius * 0.7, -radius * 0.7), Vector2(radius * 0.7, radius * 0.7), Color(0.35, 0.15, 0.05), 6.0)
		"mini":
			c.draw_circle(Vector2.ZERO, radius, Color(0.75, 0.45, 0.15))
			c.draw_circle(Vector2.ZERO, radius - 5, Color(0.95, 0.6, 0.25))
		_:
			c.draw_circle(Vector2.ZERO, radius, Color(0.55, 0.15, 0.4))
			c.draw_circle(Vector2.ZERO, radius - 6, Color(0.86, 0.3, 0.58))
			c.draw_circle(Vector2(-14, -14), 8, Color(1, 1, 1, 0.35))
