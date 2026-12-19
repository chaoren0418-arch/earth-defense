class_name PetUnit
extends Node2D
## 戰鬥中跟在指揮官旁邊的寵物：每隔幾秒用自己的技能攻擊（資料在 data/balance.json 的 pets）。
## 傷害 = 指揮官的技能基礎傷害（隨砲台等級成長）× 寵物戰力（稀有度 × 等級 × 星級）× 技能係數 × PET_SCALE。
## 被動型（霹靂貓的暴擊、雲朵羊的射速、尋寶犬的寶箱傷害、寶石鼠的金幣、金蛋雞的掉蛋）在 Meta.battle_bonus／after_battle 處理，
## 牠們在戰場上也會用基本攻擊幫忙。

const BULLET_SCENE := preload("res://scenes/player_bullet.tscn")
## 寵物整體的傷害比例（讓兩隻寵物合計大約是指揮官的兩到三成）。
const PET_SCALE := 0.25

var pet_id := ""
var level := 1
var star := 1
var power := 1.0
var side := -1.0
var player: Player
var chain: Chain
var projectile_parent: Node
var effects_parent: Node

var _info: Dictionary = {}
var _stats: Dictionary = {}
var _timer := 0.6
var _bob := 0.0
var _color := Color.WHITE


func setup(data: Dictionary, which_side: float) -> void:
	pet_id = String(data["id"])
	level = int(data["level"])
	star = int(data["star"])
	power = float(data["power"])
	side = which_side
	_info = Meta.pet_info(pet_id)
	_stats = _info.get("stats", {})
	_color = CharacterArt.element_color(pet_id)
	_timer = 0.4 + 0.3 * (1.0 if side > 0 else 0.0)


func damage_type() -> String:
	return String(Meta.cfg("pets")["element_type"].get(String(_info.get("element", "earth")), "kinetic"))


func base_damage() -> float:
	if player == null:
		return 1.0
	return player.skill_base * power * float(_stats.get("damage", 2.0)) * PET_SCALE


func _physics_process(delta: float) -> void:
	if player == null:
		return
	position = player.position + Vector2(side * 150.0, 30.0)
	_bob += delta * 6.0
	queue_redraw()
	if not player.firing_enabled or chain == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer += float(_stats.get("every", 1.0))
		_act()


func _front() -> ChainCell:
	var list := chain.cells_from_front()
	return list[0] if not list.is_empty() else null


func _act() -> void:
	var role := String(_info.get("role", "bolt"))
	var target := _front()
	if target == null:
		return
	match role:
		"slow":
			chain.add_chill(target.track, float(_stats["chill"]) * (1.0 + 0.05 * (star - 1)), float(_stats["cap"]))
			_shoot(target, 0.6)
		"burn":
			var r := float(_stats["radius"])
			for c in chain.cells_near(target.position, r):
				c.add_dot("burn", player.skill_base * power * float(_stats["dps"]) * PET_SCALE * 3.0, float(_stats["time"]), "explosive", {"weapon": "pet"})
			_fx(target.position, r)
		"knock":
			target.take_damage(base_damage(), damage_type(), {"weapon": "pet"})
			chain.knock_back(target.track, float(_stats["px"]))
			_fx(target.position, 60.0)
		"stun":
			target.take_damage(base_damage(), damage_type(), {"weapon": "pet"})
			chain.freeze(target.track, float(_stats["time"]))
			_zap([position + Vector2(0, -40), target.position])
		"chain":
			var hit: Array[ChainCell] = [target]
			var cur := target
			for k in int(_stats["jumps"]):
				var best: ChainCell = null
				for c in chain.cells_near(cur.position, 200.0):
					if not hit.has(c) and (best == null or c.position.distance_squared_to(cur.position) < best.position.distance_squared_to(cur.position)):
						best = c
				if best == null:
					break
				hit.append(best)
				cur = best
			var pts := PackedVector2Array([position + Vector2(0, -40)])
			for k in hit.size():
				pts.append(hit[k].position)
				hit[k].take_damage(base_damage() * pow(0.85, k), "energy", {"weapon": "pet"})
			_zap(pts)
		"pierce", "beam":
			var b := _bullet(Vector2.UP * 1600.0, 1.0)
			b.pierce = -1
			if role == "beam":
				b.hit_size = Vector2(46, 80)
				b.art_size = Vector2(40, 120)
		"splash":
			var shell := MortarShell.new()
			shell.start = position + Vector2(0, -40)
			shell.target = target.position
			shell.flight = 0.5
			shell.color = _color
			shell.art_px = 34.0
			shell.art_id = "bullet_pet_fire"
			shell.landed.connect(_on_splash)
			effects_parent.add_child(shell)
		"chest":
			var tgt := target
			for c in chain.cells_from_front():
				if c.is_chest:
					tgt = c
					break
			_shoot(tgt, 1.0)
		_:
			# bolt、rapid、gold、egg、crit、rate：基本攻擊
			_shoot(target, 1.0)


func _on_splash(shell: MortarShell) -> void:
	if chain == null:
		return
	for c in chain.cells_near(shell.position, float(_stats["radius"])):
		c.take_damage(base_damage(), "explosive", {"weapon": "pet"})
	_fx(shell.position, float(_stats["radius"]))


func _bullet(velocity: Vector2, ratio: float) -> Projectile:
	var b := BULLET_SCENE.instantiate() as Projectile
	b.position = position + Vector2(0, -50)
	b.velocity = velocity
	b.damage = base_damage() * ratio
	b.damage_type = damage_type()
	b.radius = 7.0
	b.art_id = "bullet_pet_" + String(_info.get("element", "earth"))
	b.art_size = Vector2(26, 44)
	b.color = _color
	b.chain = chain
	b.effects_parent = effects_parent
	projectile_parent.add_child(b)
	return b


func _shoot(target: ChainCell, ratio: float) -> void:
	var b := _bullet((target.position - position).normalized() * 1500.0, ratio)
	b.homing_target = target
	b.ignore_rocks = true


func _fx(at: Vector2, r: float) -> void:
	if effects_parent == null:
		return
	var fx := Explosion.new()
	fx.position = at
	fx.max_radius = r
	fx.color = _color
	effects_parent.add_child.call_deferred(fx)


func _zap(pts: PackedVector2Array) -> void:
	if effects_parent == null:
		return
	var fx := LightningFx.new()
	fx.points = pts
	fx.color = _color
	effects_parent.add_child(fx)


func _draw() -> void:
	CharacterArt.draw_pet(self, pet_id, Vector2(0, 50), 120.0, _bob)
