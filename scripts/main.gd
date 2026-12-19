class_name Game
extends Node2D
## 遊戲主流程：開關卡、寶箱抽卡、過關、失敗。
## 技能（卡牌）在同一局內會一路保留到下一關；失敗重來就清空。

enum State { PLAYING, CLEARED, GAME_OVER }

@onready var chain: Chain = $Chain
@onready var player: Player = $Player
@onready var projectiles: Node2D = $Projectiles
@onready var effects: Node2D = $Effects
@onready var hud: Hud = $HUD
@onready var picker: CardPicker = $CardPicker

var stage_index := 0
var skill_levels: Dictionary = {}
var state := State.PLAYING
var cards_drawn := 0

var _pending_picks := 0


func _ready() -> void:
	player.projectile_parent = projectiles
	chain.cell_died.connect(_on_cell_died)
	chain.chest_opened.connect(_on_chest_opened)
	chain.reached_end.connect(_on_reached_end)
	chain.cleared.connect(_on_cleared)
	picker.card_chosen.connect(_on_card_chosen)
	hud.next_stage_requested.connect(_next_stage)
	hud.restart_requested.connect(_restart)
	player.apply_skills(skill_levels)
	hud.set_skills(skill_levels)
	_start_stage()


func _process(_delta: float) -> void:
	_refresh_hud()


func _refresh_hud() -> void:
	hud.update_status(chain.remaining(), chain.total_cells, chain.danger_ratio())


func _start_stage() -> void:
	for p in projectiles.get_children():
		p.queue_free()
	state = State.PLAYING
	_pending_picks = 0
	get_tree().paused = false
	chain.start(StageData.get_stage(stage_index))
	hud.set_stage(stage_index + 1)
	hud.show_banner("第 %d 關" % (stage_index + 1))


func _on_cell_died(cell: ChainCell) -> void:
	_refresh_hud()
	var fx := Explosion.new()
	fx.position = cell.global_position
	if cell.is_chest:
		fx.max_radius = 110.0
		fx.color = Color(1.0, 0.85, 0.3)
	effects.add_child(fx)


func _on_chest_opened(_cell: ChainCell) -> void:
	_pending_picks += 1
	_open_next_pick.call_deferred()


func _open_next_pick() -> void:
	if state == State.GAME_OVER or picker.visible or _pending_picks <= 0:
		return
	var options := SkillDB.offer(skill_levels, 3)
	if options.is_empty():
		# 技能都滿級了，沒卡可抽。
		_pending_picks = 0
		_show_clear_if_ready()
		return
	_pending_picks -= 1
	get_tree().paused = true
	picker.open(options, skill_levels)


func _on_card_chosen(skill_id: String) -> void:
	skill_levels[skill_id] = int(skill_levels.get(skill_id, 0)) + 1
	cards_drawn += 1
	player.apply_skills(skill_levels)
	hud.set_skills(skill_levels)
	if _pending_picks > 0:
		_open_next_pick.call_deferred()
		return
	if state == State.CLEARED:
		_show_clear_if_ready()
	else:
		get_tree().paused = false


func _on_cleared() -> void:
	state = State.CLEARED
	_show_clear_if_ready.call_deferred()


## 最後一隻剛好是寶箱怪時，先讓玩家選完卡再顯示過關。
func _show_clear_if_ready() -> void:
	if state != State.CLEARED or picker.visible or _pending_picks > 0:
		return
	get_tree().paused = true
	hud.show_stage_clear(stage_index + 1)


func _on_reached_end() -> void:
	if state != State.PLAYING:
		return
	state = State.GAME_OVER
	_pending_picks = 0
	get_tree().paused = true
	hud.show_game_over(stage_index + 1)


func _next_stage() -> void:
	stage_index += 1
	_start_stage()


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
