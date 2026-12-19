class_name Battle
extends Node2D
## 戰鬥畫面：打一關。關卡、武器、砲台等級由 GameFlow 帶進來。
## 流程：怪物鏈進場 → 打寶箱怪抽卡（遊戲暫停）→ 全部打光過關／鏈頭到防線失敗
##       → 回報結果（線上由伺服器算獎勵，離線在本機算）→ 結算畫面。
## 卡牌只在這一場有效，下一場重新開始。

signal finished(cleared: bool)

enum State { PLAYING, CLEARED, GAME_OVER }

@onready var chain: Chain = $Chain
@onready var player: Player = $Player
@onready var projectiles: Node2D = $Projectiles
@onready var effects: Node2D = $Effects
@onready var hud: Hud = $HUD
@onready var picker: CardPicker = $CardPicker

var stage := 1
var params: Dictionary = {}
var skill_levels: Dictionary = {}
var state := State.PLAYING
var cards_drawn := 0
var elapsed := 0.0
## 自動測試：抽卡時呼叫這個 Callable(options) 回傳要選第幾張；沒設就等玩家點。
var auto_pick: Callable

var _pending_picks := 0
var _user_paused := false


func _ready() -> void:
	stage = GameFlow.battle_stage
	params = Balance.stage_params(stage)
	player.projectile_parent = projectiles
	player.effects_parent = effects
	player.chain = chain
	player.setup(GameFlow.battle_weapon, GameFlow.battle_turret_level)
	chain.cell_died.connect(_on_cell_died)
	chain.chest_opened.connect(_on_chest_opened)
	chain.reached_end.connect(_on_reached_end)
	chain.cleared.connect(_on_cleared)
	picker.card_chosen.connect(_on_card_chosen)
	hud.lobby_requested.connect(GameFlow.goto_lobby)
	hud.next_requested.connect(func() -> void: GameFlow.start_battle(stage + 1))
	hud.retry_requested.connect(func() -> void: GameFlow.start_battle(stage))
	hud.pause_requested.connect(_on_pause)
	hud.resume_requested.connect(_on_resume)
	hud.set_stage(stage, bool(params["checkpoint"]), GameFlow.battle_weapon, GameFlow.battle_turret_level)
	hud.set_skills(skill_levels)
	chain.start(params)
	hud.show_banner(I18n.t("stage.title", {"n": stage}))
	_refresh_hud()


func is_cleared() -> bool:
	return state == State.CLEARED


func is_game_over() -> bool:
	return state == State.GAME_OVER


func _physics_process(delta: float) -> void:
	if state == State.PLAYING:
		elapsed += delta


func _process(_delta: float) -> void:
	_refresh_hud()


func _refresh_hud() -> void:
	hud.update_status(chain.remaining(), chain.total_cells, chain.danger_ratio())


func _on_pause() -> void:
	if state != State.PLAYING or picker.visible:
		return
	_user_paused = true
	get_tree().paused = true
	hud.show_pause()


func _on_resume() -> void:
	_user_paused = false
	get_tree().paused = false


func _on_cell_died(cell: ChainCell) -> void:
	_refresh_hud()
	var fx := Explosion.new()
	fx.position = cell.global_position
	if cell.is_chest:
		fx.max_radius = 110.0
		fx.color = Color(1.0, 0.85, 0.3)
	effects.add_child.call_deferred(fx)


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
	if auto_pick.is_valid():
		picker.choose(int(auto_pick.call(options)))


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
	elif not _user_paused:
		get_tree().paused = false


func _on_cleared() -> void:
	state = State.CLEARED
	_show_clear_if_ready.call_deferred()


## 最後一隻剛好是寶箱怪時，先讓玩家選完卡再結算。
func _show_clear_if_ready() -> void:
	if state != State.CLEARED or picker.visible or _pending_picks > 0:
		return
	_finish(true)


func _on_reached_end() -> void:
	if state != State.PLAYING:
		return
	state = State.GAME_OVER
	_pending_picks = 0
	picker.visible = false
	_finish(false)


func _finish(cleared: bool) -> void:
	get_tree().paused = true
	finished.emit(cleared)
	if GameFlow.simulation:
		return
	hud.show_waiting(cleared)
	var result := await AccountService.report_battle(stage, cleared, elapsed)
	hud.show_result(cleared, stage, result, cleared and stage < Balance.max_stage())
