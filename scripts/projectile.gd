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
var ignore_rocks := false
## 主武器的子彈會帶武器 ID 與射手，命中後由 Player 處理專長（集火、擊退、凍結…）。
var weapon_id := ""
var player: Player
## 光束砲過載：每穿過一隻，之後的傷害乘上 (1 + overcharge × 已穿過數)。
var overcharge := 0.0
## 附加在 source 的其他資料（磁軌砲的 armor_pierce 等）。
var extra_source: Dictionary = {}

var _hit_ids: Dictionary = {}
var _hits := 0
var _spent := false


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	if is_crit:
		scale = Vector2(1.5, 1.5)


func _physics_process(delta: float) -> void:
	if homing_target != null:
		if is_instance_valid(homing_target) and homing_target.is_targetable():
			velocity = (homing_target.position - position).normalized() * velocity.length()
		else:
			homing_target = null
	position += velocity * delta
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
	var amount := damage * (1.0 + overcharge * _hits)
	if player and weapon_id != "":
		amount *= player.focus_multiplier(cell)
	var source := {"weapon": weapon_id, "crit": is_crit}
	source.merge(extra_source)
	cell.take_damage(amount, damage_type, source)
	_hits += 1
	if splash_radius > 0.0:
		_splash(hit_pos, cell, splash_radius, amount * splash_ratio, damage_type, Color(1.0, 0.6, 0.3), source)
	if burst_radius > 0.0:
		_splash(hit_pos, cell, burst_radius, amount * burst_ratio, "explosive", Color(1.0, 0.45, 0.2), {"weapon": weapon_id})
	if player and weapon_id != "":
		player.on_projectile_hit(cell, self)
	elif effects_parent:
		var fx := HitSpark.new()
		fx.position = hit_pos + Vector2(0, cell.radius * 0.6)
		fx.color = color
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
		effects_parent.add_child.call_deferred(fx)


func _draw() -> void:
	if Art.draw_centered(self, art_id, art_size):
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
