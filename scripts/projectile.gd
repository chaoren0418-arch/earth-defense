class_name Projectile
extends Area2D
## 玩家的攻擊（主武器子彈、迴旋刃、僚機子彈、彈片）。只偵測怪物層，打到怪物就扣血。
## 岩石會擋住子彈（ignore_rocks 的例外：磁軌砲、僚機）。
## 武器專長需要的資料放在 source（傳給 ChainCell.take_damage）與 player（命中後回呼）。

@export var radius := 10.0
## 對應 assets/art/<art_id>.png；沒有圖時畫佔位圖形。
@export var art_id := "bullet"
@export var art_size := Vector2(32, 56)
@export var color := Color(1.0, 0.96, 0.6)
## 每秒旋轉幾弧度（迴旋刃用）。
@export var spin_speed := 0.0
## 佔位圖形：0 = 子彈，1 = 刀刃。
@export var placeholder_shape := 0

var velocity := Vector2.UP * 1900.0
var damage := 1.0
var damage_type := "kinetic"
## 還能再穿透幾隻怪物；-1 表示無限穿透。
var pierce := 0
## 命中時的範圍傷害（飛彈莢艙）。
var splash_radius := 0.0
var splash_ratio := 0.0
## 爆裂彈頭技能附加的小爆炸（爆炸屬性）。
var burst_radius := 0.0
var burst_ratio := 0.0
## 追蹤目標（僚機子彈）。
var homing_target: ChainCell = null
## 需要範圍傷害時用來找周圍的怪、放特效。
var chain: Chain
var effects_parent: Node
var is_crit := false
## 0.12.4：寵物的子彈命中時播那隻寵物的特效（PetFx），取代一般的命中火花。
var hit_fx_pet := ""
var ignore_rocks := false
## 主武器的子彈會帶武器 ID 與射手，命中後由 Player 處理專長（集火、擊退、凍結…）。
var weapon_id := ""
var player: Player
## 光束砲過載：每穿過一隻，之後的傷害乘上 (1 + overcharge × 已穿過數)。
var overcharge := 0.0
## 附加在 source 的其他資料（磁軌砲的 armor_pierce 等）。
var extra_source: Dictionary = {}
## 光矛「助跑」：每飛 100 像素傷害 +dist_bonus。
var dist_bonus := 0.0
## 飛輪「迴旋」：飛出 return_after 像素後折返飛回 return_to（砲台），回程傷害乘 back_x，回程可以再打中同一隻。
var return_after := 0.0
var return_to: Node2D = null
var back_x := 1.0
## 稜鏡分出來的光不再分裂。
var can_split := true
## 不是零就換成這個大小的碰撞框（劍氣、飛輪比一般子彈寬）。
var hit_size := Vector2.ZERO
## 第九階段：飛鏢碰到畫面左右邊反彈幾次、每次反彈傷害 +bounce_gain。
var wall_bounces := 0
var bounce_gain := 0.0
## 霰彈槍「近距離」：怪越靠近防線傷害越高（最多 +near_bonus）。
var near_bonus := 0.0
## 「射程延伸」卡：打越遠的怪傷害越高（最多 +far_bonus）。
var far_bonus := 0.0
## 0.12.3：卡牌加的穿透：第 card_pierce_from 次（從 0 算）以後的命中傷害 × card_pierce_x。
var card_pierce_from := 999
## 過載（光束弓）加成上限（0.12.3：覺醒後無限貫穿，急彎路線上一箭穿 20 隻會疊到 ×10）。
var overcharge_cap := INF
var card_pierce_x := 1.0
## 近戰刀光的射程（飛超過就消失）；0 = 不限。
var max_travel := 0.0
const TINTED_ART := ["proj_slash", "proj_crescent", "proj_thrust", "proj_magic"]
## 拖尾：飛行時在後面畫一條漸淡的光（特效加強）。
var trail := true
var _trail_pts: Array[Vector2] = []

var _start := Vector2.ZERO
var _traveled := 0.0
var _returning := false

var _hit_ids: Dictionary = {}
var _hits := 0
var _spent := false


func _ready() -> void:
	_start = position
	area_entered.connect(_on_area_entered)
	if hit_size != Vector2.ZERO:
		var rect := RectangleShape2D.new()
		rect.size = hit_size
		($CollisionShape2D as CollisionShape2D).shape = rect
	if is_crit:
		scale = Vector2(1.5, 1.5)


func _physics_process(delta: float) -> void:
	if homing_target != null:
		if is_instance_valid(homing_target) and homing_target.is_targetable():
			velocity = (homing_target.position - position).normalized() * velocity.length()
		else:
			homing_target = null
	position += velocity * delta
	_traveled += velocity.length() * delta
	if max_travel > 0.0 and _traveled >= max_travel and return_after <= 0.0:
		if effects_parent:
			var fx := HitSpark.new()
			fx.position = position
			fx.color = Color(color.r, color.g, color.b, 0.6)
			effects_parent.add_child(fx)
		queue_free()
		return
	if wall_bounces > 0 and ((position.x < 18.0 and velocity.x < 0.0) or (position.x > GameConfig.SCREEN_SIZE.x - 18.0 and velocity.x > 0.0)):
		velocity.x = -velocity.x
		wall_bounces -= 1
		damage *= 1.0 + bounce_gain
		_hit_ids.clear()
		rotation = velocity.angle() + PI * 0.5
		if effects_parent:
			var fx := HitSpark.new()
			fx.position = position
			fx.color = color
			effects_parent.add_child(fx)
	if trail:
		_trail_pts.push_front(position)
		if _trail_pts.size() > 6:
			_trail_pts.pop_back()
		queue_redraw()
	if return_after > 0.0:
		if not _returning and _traveled >= return_after:
			_returning = true
			_hit_ids.clear()
			damage *= back_x
		if _returning and is_instance_valid(return_to):
			var to := return_to.global_position + Vector2(0, -60)
			velocity = (to - position).normalized() * velocity.length()
			if position.distance_to(to) < 50.0:
				queue_free()
				return
	if spin_speed != 0.0:
		rotation += spin_speed * delta
	elif homing_target != null:
		rotation = velocity.angle() + PI * 0.5
	if not ignore_rocks and chain and not chain.rocks.is_empty() and chain.rock_at(position):
		_hit_rock()
		return
	if position.y < -80.0 or position.y > GameConfig.SCREEN_SIZE.y + 80.0 \
			or position.x < -80.0 or position.x > GameConfig.SCREEN_SIZE.x + 80.0:
		queue_free()


func _hit_rock() -> void:
	_spent = true
	if effects_parent:
		var fx := HitSpark.new()
		fx.position = position
		fx.color = Color(0.75, 0.72, 0.8)
		effects_parent.add_child(fx)
	Sfx.play("hit_rock", -8.0)
	queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _spent:
		return
	var cell := area as ChainCell
	if cell == null or not cell.is_targetable():
		return
	var id := cell.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	var hit_pos := cell.position
	var amount := damage * (1.0 + minf(overcharge * _hits, overcharge_cap)) * (1.0 + dist_bonus * _traveled / 100.0)
	if player and weapon_id != "":
		amount *= player.focus_multiplier(cell)
	if near_bonus > 0.0:
		amount *= 1.0 + near_bonus * clampf(1.0 - (GameConfig.PLAYER_Y - hit_pos.y) / 1400.0, 0.0, 1.0)
	if far_bonus > 0.0:
		amount *= 1.0 + far_bonus * clampf((GameConfig.PLAYER_Y - hit_pos.y) / 1400.0, 0.0, 1.0)
	if _hits >= card_pierce_from:
		amount *= card_pierce_x
	var source := {"weapon": weapon_id, "crit": is_crit}
	source.merge(extra_source, true)
	cell.take_damage(amount, damage_type, source)
	_hits += 1
	# 0.12.3：卡牌多穿透的那幾隻不會再爆炸（飛彈、重力井疊穿透會變成好幾倍）
	if splash_radius > 0.0 and _hits < card_pierce_from:
		_splash(hit_pos, cell, splash_radius, amount * splash_ratio, damage_type, Color(1.0, 0.6, 0.3), source)
	if burst_radius > 0.0:
		_splash(hit_pos, cell, burst_radius, amount * burst_ratio, "explosive", Color(1.0, 0.45, 0.2), {"weapon": weapon_id})
	if player and weapon_id != "":
		player.on_projectile_hit(cell, self)
	if effects_parent and hit_fx_pet != "":
		var pfx := PetFx.new()
		pfx.pet_id = hit_fx_pet
		pfx.color = color
		pfx.position = hit_pos
		effects_parent.add_child(pfx)
	elif effects_parent:
		if is_crit and weapon_id != "":
			PetUnit.crit_flash(effects_parent, hit_pos)
		# 特效加強：每一發都有命中火花，暴擊的更大
		var fx := HitSpark.new()
		fx.position = hit_pos + Vector2(0, cell.radius * 0.5)
		fx.color = color
		if is_crit:
			fx.count = 10
			fx.length = 44.0
		effects_parent.add_child(fx)
	if pierce == 0:
		_spent = true
		queue_free()
	elif pierce > 0:
		pierce -= 1


func _splash(center: Vector2, hit: ChainCell, radius_px: float, amount: float, type: String, fx_color: Color, source: Dictionary) -> void:
	if chain:
		for other in chain.cells_near(center, radius_px):
			if other != hit:
				other.take_damage(amount, type, source)
	if effects_parent:
		var fx := Explosion.new()
		fx.position = center
		fx.max_radius = radius_px
		fx.color = fx_color
		fx.use_art = type == "explosive"
		effects_parent.add_child.call_deferred(fx)


func _draw() -> void:
	_draw_trail()
	# 刀光、槍芒、魔法光球用白色系畫，程式依武器染色
	var mod := color.lightened(0.35) if TINTED_ART.has(art_id) else Color.WHITE
	if Art.draw_centered(self, art_id, art_size, mod):
		return
	# 第十階段：冷兵器與法杖的暫代外形（Muse 交圖前）
	if placeholder_shape == 5:
		# 箭：箭桿 + 三角箭頭 + 羽毛
		var L := maxf(art_size.y, radius * 5.0) * 0.5
		draw_line(Vector2(0, L * 0.9), Vector2(0, -L * 0.6), Color(0.6, 0.42, 0.25), maxf(3.0, radius * 0.35))
		draw_colored_polygon(PackedVector2Array([Vector2(0, -L), Vector2(radius * 0.7, -L * 0.55), Vector2(-radius * 0.7, -L * 0.55)]), color)
		draw_colored_polygon(PackedVector2Array([Vector2(0, L * 0.55), Vector2(radius * 0.6, L), Vector2(0, L * 0.8), Vector2(-radius * 0.6, L)]), color.lightened(0.4))
		return
	if placeholder_shape == 7:
		# 法術球：外圈光暈 + 亮心
		draw_circle(Vector2.ZERO, radius * 1.6, Color(color.r, color.g, color.b, 0.35))
		draw_circle(Vector2.ZERO, radius, color)
		draw_circle(Vector2(-radius * 0.25, -radius * 0.25), radius * 0.45, Color(1, 1, 1, 0.85))
		return
	if placeholder_shape == 8:
		# 長兵刺出的光：細長尖三角
		var L := maxf(art_size.y, radius * 6.0) * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(0, -L), Vector2(radius * 0.8, L * 0.6), Vector2(0, L), Vector2(-radius * 0.8, L * 0.6)]), Color(color.r, color.g, color.b, 0.85))
		draw_line(Vector2(0, -L * 0.9), Vector2(0, L * 0.7), Color(1, 1, 1, 0.8), 2.0)
		return
	if placeholder_shape == 9:
		# 斧刃：半月刃 + 短柄
		draw_arc(Vector2.ZERO, radius * 1.2, -PI * 0.75, PI * 0.25, 16, color, radius * 0.7)
		draw_line(Vector2(-radius * 0.9, radius * 0.9), Vector2(radius * 0.3, -radius * 0.3), Color(0.55, 0.35, 0.2), 4.0)
		return
	if placeholder_shape == 2:
		# 月牙刀光（劍氣）：寬寬的弧形，凸面朝上
		var w := art_size.x * 0.5
		var pts := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			pts.append(Vector2(cos(a) * w, sin(a) * w * 0.38))
		for i in 13:
			var a := TAU - PI * i / 12.0
			pts.append(Vector2(cos(a) * w * 0.8, sin(a) * w * 0.18 + 6.0))
		draw_colored_polygon(pts, Color(color.r, color.g, color.b, 0.75))
		draw_polyline(pts.slice(0, 13), Color(1, 1, 1, 0.95), 3.0)
		return
	if placeholder_shape == 3:
		# 飛刀
		draw_colored_polygon(PackedVector2Array([Vector2(0, -radius * 2.4), Vector2(radius * 0.6, 0), Vector2(0, radius * 0.6), Vector2(-radius * 0.6, 0)]), color)
		draw_rect(Rect2(-radius * 0.35, radius * 0.5, radius * 0.7, radius * 1.4), Color(0.55, 0.35, 0.2))
		return
	if placeholder_shape == 4:
		# 飛輪：圓環 + 刃
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, color, 7.0)
		for i in 6:
			var d := Vector2.RIGHT.rotated(TAU * i / 6.0)
			draw_colored_polygon(PackedVector2Array([d * radius, d.rotated(0.5) * (radius + 14.0), d.rotated(0.2) * (radius - 2.0)]), Color(1, 1, 1, 0.9))
		return
	if placeholder_shape == 1:
		# 四角星形刀刃
		var pts := PackedVector2Array()
		for i in 8:
			var r := radius if i % 2 == 0 else radius * 0.35
			pts.append(Vector2.RIGHT.rotated(TAU * i / 8.0) * r)
		draw_colored_polygon(pts, color)
		draw_circle(Vector2.ZERO, radius * 0.2, Color.WHITE)
	else:
		draw_rect(Rect2(-radius * 0.6, -radius * 1.6, radius * 1.2, radius * 3.2), color)
		draw_circle(Vector2(0, -radius * 1.6), radius * 0.6, Color.WHITE)


## 子彈拖尾：最近幾個位置連成一條由亮到透明的線（畫在子彈自己的座標系，所以要扣掉位置和旋轉）。
func _draw_trail() -> void:
	if not trail or _trail_pts.size() < 2:
		return
	var inv := transform.affine_inverse()
	var w := clampf(art_size.x * 0.35, 4.0, 18.0) * (1.4 if is_crit else 1.0)
	# 一條越後面越細越淡的帶子。以前一段一條粗線，段和段之間粗細不同，看起來像一塊一塊的方塊
	var n := _trail_pts.size()
	var pa: Vector2 = inv * _trail_pts[0]
	var side := (inv * _trail_pts[1] - pa).orthogonal().normalized()
	var la := pa + side * w * 0.5
	var ra := pa - side * w * 0.5
	var ca := Color(color.r, color.g, color.b, 0.6)
	for i in range(1, n):
		var pb: Vector2 = inv * _trail_pts[i]
		var dir := pb - pa
		if dir.length_squared() < 0.25:
			continue
		var k := 1.0 - float(i) / (n - 1)
		side = dir.orthogonal().normalized()
		var lb := pb + side * w * 0.5 * k
		var rb := pb - side * w * 0.5 * k
		var cb := Color(color.r, color.g, color.b, 0.6 * k)
		draw_primitive(PackedVector2Array([la, lb, rb, ra]), PackedColorArray([ca, cb, cb, ca]), PackedVector2Array())
		pa = pb
		la = lb
		ra = rb
		ca = cb
