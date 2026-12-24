class_name Battle
extends Node2D
## 戰鬥畫面：打一關。關卡、難度、武器、砲台與武器等級由 GameFlow 帶進來。
## 流程：怪物鏈進場 → 打寶箱怪抽卡（遊戲暫停）→ 全部打光過關／任一條鏈的鏈頭到防線失敗
##       → 回報結果（線上由伺服器算獎勵；開發模式在本機算；離線練習沒有獎勵）→ 結算畫面。
## 卡牌只在這一場有效，下一場重新開始。
##
## 打擊感：命中火花、受擊閃白與放大、傷害數字（暴擊黃色大字）、死亡爆散、畫面震動、音效，
## 擊倒關主時短暫停格。震動與傷害數字可以在設定關掉。

signal finished(cleared: bool)

## DOWN：怪物走到終點，停下來問玩家要不要復活。
enum State { PLAYING, CLEARED, GAME_OVER, DOWN }

## 目前正在進行的戰鬥（給特效呼叫畫面震動用）。
static var current: Battle = null

@onready var chain: Chain = $Chain
@onready var player: Player = $Player
@onready var projectiles: Node2D = $Projectiles
@onready var effects: Node2D = $Effects
@onready var hud: Hud = $HUD
@onready var picker: CardPicker = $CardPicker

var stage := 1
var difficulty := "normal"
var params: Dictionary = {}
## 0.12：卡綁定武器，{武器: {卡: 等級}}、{武器: {卡: 累積數值}}。
var skill_levels: Dictionary = {}
var skill_values: Dictionary = {}
## 這場上陣的武器：gunners[0] 是主角（主武器），後面是副武器（跟著主角移動）。
var gunners: Array[Player] = []
var state := State.PLAYING
var cards_drawn := 0
var elapsed := 0.0
## 自動測試：抽卡時呼叫這個 Callable(options) 回傳要選第幾張；沒設就等玩家點。
var auto_pick: Callable
## 這場的結算結果（AccountService.report_battle 的回傳值），結算後才有。
var result: Dictionary = {}
## 每日挑戰時是挑戰內容，一般關卡是空字典。
var challenge: Dictionary = {}
## 團隊討伐時是討伐內容，其他時候是空字典。討伐固定打 attempt_seconds 秒，算總傷害。
var raid: Dictionary = {}
var damage_total := 0
var raid_seconds := 90.0
## 0.12.6 討伐巨獸下一次放招式的時間（畫面特效，第十二批 F 的招式圖）。
var _next_skill := 6.0
var commander_skill: CommanderSkill
## 0.13：主動技能打出的傷害（平衡模擬用）。
var skill_damage_total := 0
var _elem_fx_budget := 6.0
## 復活：這場用了幾次、走到終點幾次。
var revives_used := 0
var breaches := 0
## 平衡模擬用：輸了自動復活幾次（不花錢）、退回到路線的幾成。
var sim_revives := 0
var sim_retreat_to := -1.0

var numbers: DamageNumbers
var _camera: Camera2D
var _trauma := 0.0
var _pending_picks := 0
var _user_paused := false
var _spark_budget := 0.0


## 0.12.6 副本鏈身的顏色：金幣副本偏金、碎片副本是水晶藍、裝備副本偏鐵灰。
const DUNGEON_TINTS := {"gold": Color(1.0, 0.93, 0.62), "shard": Color(0.72, 0.86, 1.0), "gear": Color(0.86, 0.87, 0.92)}


func _ready() -> void:
	current = self
	stage = GameFlow.battle_stage
	difficulty = GameFlow.battle_difficulty
	challenge = GameFlow.battle_challenge
	raid = GameFlow.battle_raid
	if not raid.is_empty():
		params = Balance.raid_params(raid)
		raid_seconds = float(Balance.raid_config()["attempt_seconds"])
	elif GameFlow.battle_mode == "dungeon":
		params = Meta.dungeon_params(PlayerData.profile, GameFlow.battle_key)
	elif GameFlow.battle_mode == "hall":
		params = Meta.hall_params(PlayerData.profile, GameFlow.battle_key, Meta.week_of(Rules.today()))
	elif challenge.is_empty():
		params = Balance.stage_params(stage, difficulty)
	else:
		params = Balance.challenge_params(challenge)
	if GameFlow.simulation and not GameFlow.sim_overrides.is_empty():
		_apply_sim_overrides(GameFlow.sim_overrides)
	_camera = Camera2D.new()
	_camera.position = GameConfig.SCREEN_SIZE * 0.5
	add_child(_camera)
	_camera.make_current()
	numbers = DamageNumbers.new()
	numbers.enabled = Settings.damage_numbers
	numbers.z_index = 10
	effects.add_child(numbers)

	player.projectile_parent = projectiles
	player.effects_parent = effects
	player.chain = chain
	if not GameFlow.battle_bonus.is_empty():
		player.meta = GameFlow.battle_bonus.duplicate()
	player.skin = GameFlow.battle_skin
	player.setup(GameFlow.battle_weapon, GameFlow.battle_turret_level, GameFlow.battle_weapon_level, stage)
	gunners = [player]
	var subs: Array = GameFlow.battle_subs
	var offsets := [-104.0, 104.0]
	for i in mini(subs.size(), 2):
		var sid := String(subs[i].get("id", ""))
		if sid == "" or sid == player.weapon_id or not WeaponDB.ORDER.has(sid):
			continue
		var g := Player.new()
		g.support = true
		g.leader = player
		g.follow_offset = offsets[gunners.size() - 1]
		g.loadout_x = float(Balance.config()["weapon_slots"]["sub_damage_x"])
		g.projectile_parent = projectiles
		g.effects_parent = effects
		g.chain = chain
		g.meta = player.meta.duplicate()
		g.skin = player.skin
		g.position = player.position + Vector2(g.follow_offset, 0)
		player.add_sibling(g)
		g.setup(sid, GameFlow.battle_turret_level, int(subs[i].get("level", 1)), stage)
		gunners.append(g)
	for g in gunners:
		skill_levels[g.weapon_id] = {}
		skill_values[g.weapon_id] = {}
	_spawn_pets()
	_setup_commander_skill()
	var bg := get_node_or_null("Background")
	if bg and "biome" in bg:
		bg.biome = Meta.biome(stage)
		bg.art_id = String(params.get("bg_art", ""))
		bg.queue_redraw()
	chain.cell_died.connect(_on_cell_died)
	chain.cell_damaged.connect(_on_cell_damaged)
	chain.chest_opened.connect(_on_chest_opened)
	chain.reached_end.connect(_on_reached_end)
	chain.cleared.connect(_on_cleared)
	chain.mechanic_triggered.connect(_on_mechanic)
	picker.card_chosen.connect(_on_card_chosen)
	hud.lobby_requested.connect(_on_lobby)
	hud.revive_requested.connect(_on_revive_requested)
	hud.give_up_requested.connect(_on_give_up)
	hud.next_requested.connect(_on_next)
	hud.retry_requested.connect(_on_retry)
	hud.pause_requested.connect(_on_pause)
	hud.resume_requested.connect(_on_resume)
	# 0.12 加速按鈕：1／2／3 倍（模擬和自動測試固定 1 倍）
	hud.speed_changed.connect(_set_speed)
	_set_speed(1 if GameFlow.simulation else Settings.battle_speed)
	if raid.is_empty() and challenge.is_empty() and GameFlow.battle_mode != "dungeon" and GameFlow.battle_mode != "hall":
		chain.theme_stage = stage
	elif not raid.is_empty() or GameFlow.battle_mode == "dungeon":
		# 0.12.6：副本、討伐的鏈身也套那一章的怪物（原本是通用的粉紅鏈身），鏈頭是專屬關主／巨獸
		chain.theme_stage = int(params.get("stage", stage))
	chain.boss_art = String(params.get("boss_art", ""))
	chain.boss_radius = float(params.get("boss_radius", 0.0))
	chain.cell_tint = DUNGEON_TINTS.get(String(params.get("dungeon", "")), Color.WHITE)
	ChainCell.counter_bonus = player.meta.get("counter_x", {})
	chain.start(params)
	# 武器等級夠高：開場就自帶 1 級專屬卡（啟用專長加成）
	for g in gunners:
		if g.starts_with_signature():
			skill_levels[g.weapon_id][SkillDB.signature_for(g.weapon_id)] = 1
		g.apply_cards(skill_levels[g.weapon_id], skill_values[g.weapon_id])
	_sync_chain()
	hud.set_stage(stage, difficulty, bool(params["checkpoint"]), GameFlow.battle_weapon, GameFlow.battle_turret_level, GameFlow.battle_weapon_level)
	if not challenge.is_empty():
		hud.set_challenge(stage)
	if GameFlow.battle_mode == "dungeon":
		hud.set_mode_title(I18n.t("dungeon.%s.name" % GameFlow.battle_key))
	if not raid.is_empty():
		hud.set_raid(int(raid["level"]), int(raid.get("phase", 1)), String(params.get("raid_boss", "")))
	hud.set_mechanics(params["mechanics"])
	hud.set_skills(weapon_ids(), skill_levels)
	var banner := I18n.t("stage.title", {"n": stage}) if challenge.is_empty() else I18n.t("challenge.title")
	if GameFlow.battle_mode == "dungeon":
		banner = I18n.t("dungeon.%s.name" % GameFlow.battle_key)
	elif GameFlow.battle_mode == "hall":
		banner = I18n.t("hall.title") + " " + I18n.t("hall.tier_%s" % GameFlow.battle_key)
	if not raid.is_empty():
		banner = I18n.t("raid.boss.%s.name" % String(params["raid_boss"])) if params.has("raid_boss") else I18n.t("raid.title")
	if bool(params["boss"]):
		banner = I18n.t("battle.boss_incoming")
	hud.show_banner(banner)
	if GameFlow.battle_mode == "dungeon" and not GameFlow.simulation:
		get_tree().create_timer(1.8).timeout.connect(func():
			if is_inside_tree():
				hud.show_banner(I18n.t("dungeon.%s.rule" % GameFlow.battle_key), Color(1.0, 0.85, 0.4)))
	_refresh_hud()
	if not GameFlow.simulation:
		var is_boss := bool(params["boss"]) or not raid.is_empty()
		Music.play_scene(Music.battle_scene(Meta.biome(int(params.get("stage", stage))), is_boss, GameFlow.battle_mode == "dungeon",
			String(params.get("raid_boss", "")), not raid.is_empty()))
		_warm_sounds()
		Sfx.play("boss_warn" if is_boss else "battle_start")
	if _wants_tutorial():
		_run_tutorial()


## 這一場會用到的聲音先讀進來，第一箭、第一次打倒才不會卡一下。
func _warm_sounds() -> void:
	var ids: Array = ["hit_crit", "kill", "kill_chest", "explode", "card_open", "card_pick"]
	for g in gunners:
		ids.append(Sfx.weapon_sound(g.weapon_id))
		ids.append(_hit_sound(g.weapon_id))
	for p in GameFlow.battle_pets:
		ids.append("pet_" + String(Meta.pet_info(String(p["id"])).get("element", "earth")))
	Sfx.warm(ids)


## 命中聲看是什麼東西打中的：箭和暗器、刀劍和長兵、法術（技能和寵物也算法術）。
static func _hit_sound(weapon: String) -> String:
	match String(Balance.config()["weapons"].get(weapon, {}).get("category", "")):
		"bow", "thrown":
			return "hit_pierce"
		"sword", "polearm":
			return "hit_slash"
	return "hit_magic"


## 出戰寵物：左邊第 1 隻、右邊第 2 隻，跟著指揮官移動。
func _spawn_pets() -> void:
	var sides := [-1.0, 1.0]
	for i in mini(2, GameFlow.battle_pets.size()):
		var pet := PetUnit.new()
		pet.setup(GameFlow.battle_pets[i], sides[i])
		pet.player = player
		pet.chain = chain
		pet.projectile_parent = projectiles
		pet.effects_parent = effects
		add_child(pet)


func is_mode() -> bool:
	return GameFlow.battle_mode == "dungeon" or GameFlow.battle_mode == "hall"


## 新手教學：第一次打普通第 1 關時，依序提示操作、輸的條件、寶箱怪。看過就不再出現（存在本機設定）。
func _wants_tutorial() -> bool:
	if GameFlow.simulation or not challenge.is_empty() or not raid.is_empty():
		return false
	return stage == 1 and difficulty == "normal" and PlayerData.highest_cleared() < 1 and not Settings.tutorial_seen("battle_basics")


func _run_tutorial() -> void:
	var start_x := player.position.x
	hud.show_tip(I18n.t("tutorial.move"))
	var t := 0.0
	while t < 8.0 and absf(player.position.x - start_x) < 140.0 and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
	if not is_inside_tree() or state != State.PLAYING:
		hud.show_tip("")
		return
	hud.show_tip(I18n.t("tutorial.defense_line"))
	await get_tree().create_timer(4.5, false).timeout
	if not is_inside_tree():
		return
	hud.show_tip(I18n.t("tutorial.chest"))
	await get_tree().create_timer(4.5, false).timeout
	if not is_inside_tree():
		return
	hud.show_tip("")
	Settings.mark_tutorial("battle_basics")


## 平衡模擬的校準用：單獨改一個因素（路線、機制、血量、有無關主），其他維持原樣。
func _apply_sim_overrides(o: Dictionary) -> void:
	if o.has("layout"):
		params["layout"] = String(o["layout"])
	if o.has("mechanics"):
		params["mechanics"] = Array(o["mechanics"])
	var hps: Array = params["hps"]
	var kinds: Array = params["kinds"]
	if bool(o.get("no_boss", false)) and kinds.size() > 1 and kinds[0] == "boss":
		kinds[0] = "normal"
		hps[0] = hps[1]
		params["boss"] = false
	var x := float(o.get("hp_x", 1.0))
	for i in hps.size():
		hps[i] = maxi(1, roundi(hps[i] * x))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if current == self:
		current = null


func is_cleared() -> bool:
	return state == State.CLEARED


func is_game_over() -> bool:
	return state == State.GAME_OVER


## 畫面震動（trauma 模型：疊加、快速衰減，震幅 = trauma²）。設定可關閉。
func shake(amount: float) -> void:
	if not Settings.screen_shake:
		return
	_trauma = minf(1.0, _trauma + amount / 20.0)


static func shake_current(amount: float) -> void:
	if current and is_instance_valid(current):
		current.shake(amount)


func _physics_process(delta: float) -> void:
	if player:
		hud.dim_mechanics(player.position.x)
	if state == State.PLAYING:
		elapsed += delta
		_warn_danger()
		if not raid.is_empty() and elapsed >= raid_seconds:
			_end_raid()
		elif not raid.is_empty() and elapsed >= _next_skill:
			_next_skill = elapsed + float(Balance.raid_config().get("skill_every", 9.0))
			_raid_skill()
		if commander_skill:
			commander_skill.tick(delta)
	_spark_budget = minf(40.0, _spark_budget + delta * 40.0)
	_elem_fx_budget = minf(8.0, _elem_fx_budget + delta * 8.0)


## 妖怪快到防線時的心跳鼓聲（重複的間隔在 data/audio.json 的 danger.gap）。
const DANGER_AT := 0.86


func _warn_danger() -> void:
	if not GameFlow.simulation and chain.danger_ratio() >= DANGER_AT:
		Sfx.play("danger", 0.0, 0.0)


## 0.13 指揮官主動技能：技能樹解鎖、身上裝的那一招；右下按鈕＋自動開關。
func _setup_commander_skill() -> void:
	if String(player.meta.get("skill", "")) == "":
		return
	commander_skill = CommanderSkill.new()
	add_child(commander_skill)
	commander_skill.setup(self, player.meta)
	commander_skill.auto = Settings.skill_auto or GameFlow.simulation
	commander_skill.cast.connect(func(e: String) -> void:
		if not GameFlow.simulation:
			# 寒潮的冰浪是淺藍色，招式名稱用白字才看得清楚
			hud.show_banner(I18n.t("cskill.%s.name" % e), Color(1, 1, 0.98) if e == "water" else CommanderSkill.color_of(e)))
	hud.set_commander_skill(commander_skill)


## 討伐巨獸放招式：橫幅、震動、招式圖（火雨、冰潮、刀羽風暴、雷鼓震、地裂）。純演出，傷害規則不變。
func _raid_skill() -> void:
	var bid := String(params.get("raid_boss", ""))
	if bid == "" or GameFlow.simulation:
		return
	# 只喊招式名：巨獸的名字上面已經有，整句寫出來字會頂到畫面兩邊
	hud.show_banner(I18n.t("raid.skill_cast", {"skill": I18n.t("raid.boss.%s.skill" % bid)}), Color(1.0, 0.92, 0.35))
	Sfx.play("raid_" + bid)
	shake(8.0)
	var fx := SheetFx.spawn(effects, "raid_skill_" + bid, Vector2(540, 760), 1000.0, 0.9)
	if fx:
		fx.z_index = 5


func _process(delta: float) -> void:
	_refresh_hud()
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - delta * 1.8)
		var mag := _trauma * _trauma * 26.0
		_camera.offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
	elif _camera.offset != Vector2.ZERO:
		_camera.offset = Vector2.ZERO


func _refresh_hud() -> void:
	hud.update_status(chain.remaining(), chain.total_cells, chain.danger_ratio())
	if not raid.is_empty():
		hud.update_raid(maxf(0.0, raid_seconds - elapsed), damage_total)


## 討伐時間到：這場結束，傷害照算（輸掉也一樣算已經打出的傷害）。
func _end_raid() -> void:
	if state != State.PLAYING:
		return
	state = State.CLEARED
	_pending_picks = 0
	picker.visible = false
	_finish(true)


func _on_pause() -> void:
	if state != State.PLAYING or picker.visible:
		return
	_user_paused = true
	get_tree().paused = true
	hud.show_pause()


## 返回鍵：選卡時不理會（一定要選）；戰鬥中暫停；暫停畫面時繼續；結算畫面回大廳。
func handle_back() -> void:
	if picker.visible:
		return
	if state == State.DOWN:
		# 復活畫面：確認花寶石那一步可以退回去；其他時候不理會，免得誤按就輸掉
		hud.revive_back()
		return
	if state == State.PLAYING and not _user_paused:
		_on_pause()
	elif _user_paused:
		hud.press_primary()
	elif hud.primary_action() != "":
		GameFlow.goto_lobby()


## 切到背景時自動暫停，回來時玩家按「繼續」才繼續。
func handle_app_paused() -> void:
	if state == State.PLAYING and not _user_paused and not GameFlow.simulation:
		_on_pause()


func _on_resume() -> void:
	_user_paused = false
	get_tree().paused = false


func _on_cell_damaged(cell: ChainCell, amount: int, crit: bool) -> void:
	damage_total += cell.last_effective
	if String(cell.last_source.get("weapon", "")) == "skill":
		skill_damage_total += cell.last_effective
	numbers.add(cell.position, amount, crit, cell.get_instance_id())
	if _spark_budget >= 1.0:
		_spark_budget -= 1.0
		var fx := HitSpark.new()
		fx.position = cell.position + Vector2(0, cell.radius * 0.5)
		fx.color = Color(1.0, 0.85, 0.3) if crit else WeaponDB.info(player.weapon_id)["color"]
		effects.add_child.call_deferred(fx)
	Sfx.play("hit_crit" if crit else _hit_sound(String(cell.last_source.get("weapon", ""))), 0.0, 0.12)
	# 0.13：剋到屬性時冒出那個屬性的命中特效（有上限，避免滿畫面）
	if cell.last_counter and _elem_fx_budget >= 1.0:
		_elem_fx_budget -= 1.0
		var ae := String(cell.last_source.get("elem", Balance.weapon_element(String(cell.last_source.get("weapon", "")))))
		var hf := SheetFx.spawn(effects, "hit_" + ae, cell.position, 150.0, 0.3)
		if hf:
			hf.z_index = 3


func _on_cell_died(cell: ChainCell) -> void:
	_refresh_hud()
	# 0.13：怪物消失時播自己屬性的消失特效
	if cell.element != "" and _elem_fx_budget >= 1.0:
		_elem_fx_budget -= 1.0
		var df := SheetFx.spawn(effects, "death_" + cell.element, cell.global_position, cell.radius * 3.4, 0.45)
		if df:
			df.z_index = 3
	var fx := Explosion.new()
	fx.position = cell.global_position
	fx.debris = 8
	fx.max_radius = cell.radius * 1.4
	fx.color = Color(0.95, 0.4, 0.65)
	match cell.kind:
		"chest":
			fx.max_radius = 110.0
			fx.color = Color(1.0, 0.85, 0.3)
			fx.debris = 14
			Sfx.play("kill_chest")
			shake(6.0)
			Settings.vibrate(40)
		"boss":
			fx.max_radius = 220.0
			fx.duration = 0.6
			fx.color = Color(1.0, 0.45, 0.2)
			fx.debris = 24
			Sfx.play("boss_kill")
			shake(16.0)
			Settings.vibrate(150)
			_hitstop(0.12)
		"mini":
			fx.max_radius = 50.0
			fx.debris = 4
			Sfx.play("kill", -4.0, 0.15)
		_:
			Sfx.play("kill", 0.0, 0.12)
			shake(1.2)
	effects.add_child.call_deferred(fx)
	# 0.12.6：戰鬥中寶箱怪被打開的爆光（第十二批 B）；金幣副本每節噴金幣
	if cell.kind == "chest":
		_sheet_fx.call_deferred("fx_chest_monster_burst", cell.global_position, 220.0, 0.5)
	elif String(params.get("dungeon", "")) == "gold" and cell.kind != "mini":
		_sheet_fx.call_deferred("fx_coin_burst", cell.global_position + Vector2(0, -30), 170.0, 0.55)


func _sheet_fx(id: String, pos: Vector2, w: float, dur: float) -> SheetFx:
	if GameFlow.simulation:
		return null
	return SheetFx.spawn(effects, id, pos, w, dur)


## 停格：極短時間把遊戲時間放慢，強調重擊。自動測試與模擬時不做。
func _hitstop(seconds: float) -> void:
	if GameFlow.simulation:
		return
	Engine.time_scale = 0.08
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0


func _on_mechanic(id: String) -> void:
	hud.show_banner(I18n.t("mechanic.%s.banner" % id), Color(1.0, 0.45, 0.35))
	Sfx.play(id)
	if id == "enrage":
		shake(8.0)


func _on_chest_opened(_cell: ChainCell) -> void:
	_pending_picks += 1
	_open_next_pick.call_deferred()


func _open_next_pick() -> void:
	# 開寶箱的同一刻離開戰鬥：下一格才跑到這裡，畫面已經不在了
	if not is_inside_tree() or state == State.GAME_OVER or state == State.DOWN or picker.visible or _pending_picks <= 0:
		return
	var options := SkillDB.offer(skill_levels, 3, weapon_ids(), stage, bool(params["boss"]))
	if options.is_empty():
		# 卡都滿級了，沒卡可抽。
		_pending_picks = 0
		_show_clear_if_ready()
		return
	_pending_picks -= 1
	get_tree().paused = true
	Sfx.play("card_open")
	picker.open(options, skill_levels, skill_values, weapon_ids())
	if auto_pick.is_valid():
		picker.choose(int(auto_pick.call(options)))


func _on_card_chosen(skill_id: String, rarity: String, weapon: String) -> void:
	var g := gunner(weapon)
	if g == null:
		g = player
	var lv: Dictionary = skill_levels.get(g.weapon_id, {})
	var vals: Dictionary = skill_values.get(g.weapon_id, {})
	lv[skill_id] = int(lv.get(skill_id, 0)) + 1
	vals[skill_id] = float(vals.get(skill_id, 0.0)) + SkillDB.value_of(skill_id, rarity)
	skill_levels[g.weapon_id] = lv
	skill_values[g.weapon_id] = vals
	cards_drawn += 1
	g.apply_cards(lv, vals)
	_sync_chain()
	hud.set_skills(weapon_ids(), skill_levels)
	Sfx.play("card_pick")
	if _pending_picks > 0:
		_open_next_pick.call_deferred()
		return
	if state == State.CLEARED:
		_show_clear_if_ready()
	elif not _user_paused:
		get_tree().paused = false


## 打倒最後一隻到跳出結算之間的停頓（秒）。
const CLEAR_BEAT := 0.6
var _clearing := false


func _on_cleared() -> void:
	state = State.CLEARED
	_show_clear_if_ready.call_deferred()


## 最後一隻剛好是寶箱怪時，先讓玩家選完卡再結算。
func _show_clear_if_ready() -> void:
	if state != State.CLEARED or picker.visible or _pending_picks > 0 or _clearing:
		return
	_clearing = true
	if not GameFlow.simulation:
		# 最後一隻爆開的特效先播完，再跳出結算（以前打倒的瞬間畫面就停住，看不到爆炸）
		get_tree().paused = false
		await get_tree().create_timer(CLEAR_BEAT, false, false, true).timeout
		if not is_inside_tree():
			return
	_finish(true)


func _on_reached_end() -> void:
	if state != State.PLAYING:
		return
	breaches += 1
	shake(14.0)
	Settings.vibrate(350)
	if GameFlow.simulation:
		if revives_used < sim_revives:
			state = State.DOWN
			_revive.call_deferred()
		else:
			_lose()
		return
	if _can_revive():
		_ask_revive()
	else:
		_lose()


## 這場還能不能復活：模式允許、有連線（或開發模式）、次數沒用完。
func _can_revive() -> bool:
	return raid.is_empty() and revives_used < Meta.revive_max() and AccountService.can_revive()


## 復活的價格看關卡和難度；副本、每日挑戰用它們對應的關卡、普通難度（和伺服器一樣）。
func _revive_difficulty() -> String:
	return difficulty if GameFlow.battle_mode == "stage" and challenge.is_empty() else "normal"


## 怪物走到終點：先停下來問要不要復活。沒有倒數，接電話回來還在這個畫面。
func _ask_revive() -> void:
	state = State.DOWN
	get_tree().paused = true
	Engine.time_scale = 1.0
	Sfx.play("revive_offer")
	hud.show_tip("")
	# 又走到終點了：上一次復活算用掉，之後關掉遊戲也不會退費
	AccountService.use_revives(revives_used)
	_show_revive("")


func _show_revive(error: String) -> void:
	var total := maxi(1, chain.total_cells)
	hud.show_revive({
		"cost": Meta.revive_price(stage, _revive_difficulty(), revives_used + 1),
		"left": Meta.revive_max() - revives_used,
		"percent": clampi(floori(100.0 * float(total - chain.remaining()) / float(total)), 0, 99),
		# 和場上的鏈頭同一隻：副本是副本關主，每日挑戰沒有主題
		"monster": chain.boss_art if chain.boss_art != "" else "m:%d:%s" % [chain.theme_stage, "boss" if bool(params["boss"]) else "normal"],
		"back_to": float(Balance.config()["revive"]["retreat_to"]),
		"error": error,
	})


var _paying := false


func _on_revive_requested() -> void:
	if state != State.DOWN or _paying:
		return
	_paying = true
	hud.show_revive_busy()
	var cost := Meta.revive_price(stage, _revive_difficulty(), revives_used + 1)
	var err: String = await AccountService.pay_revive(stage, _revive_difficulty(), revives_used + 1, int(cost["price"]))
	if not is_inside_tree():
		return
	_paying = false
	if err != "":
		_show_revive(err)
		return
	hud.hide_overlay()
	_set_speed(Settings.battle_speed)
	_revive()
	_revive_fx()


func _on_give_up() -> void:
	if state == State.DOWN and not _paying:
		_lose()


## 復活的演出：從主角身邊推出一圈衝擊波，怪物往後滑。圖用現有的，正式的圖等 Muse。
func _revive_fx() -> void:
	Sfx.play("revive_ok")
	Settings.vibrate(80)
	shake(12.0)
	hud.show_banner(I18n.t("revive.banner"), Color(1.0, 0.92, 0.35))
	var ring := ReviveWave.new()
	ring.position = player.position
	effects.add_child(ring)


## 回大廳。復活過又自己放棄的，那幾次復活算用掉。
func _on_lobby() -> void:
	if state == State.PLAYING:
		AccountService.use_revives(revives_used)
	GameFlow.goto_lobby()


## 不復活（或不能復活）：這場結束，回報結果。
func _lose() -> void:
	state = State.GAME_OVER
	_pending_picks = 0
	picker.visible = false
	_finish(false)


## 復活：怪物退回路線一半，原本的進度、卡、血量都不變，接著打。
func _revive() -> void:
	revives_used += 1
	state = State.PLAYING
	get_tree().paused = false
	var c: Dictionary = Balance.config()["revive"]
	chain.revive(sim_retreat_to if sim_retreat_to >= 0.0 else float(c["retreat_to"]), float(c["retreat_seconds"]), float(c["hold_seconds"]))
	# 走到終點的同一刻打開的寶箱：卡還是要給他選
	if _pending_picks > 0 and state == State.PLAYING:
		_open_next_pick.call_deferred()


## 下一關、再打一次都要先跟伺服器拿開戰憑證；拿不到（例如離線打新關）就回大廳。
func _on_next() -> void:
	if await GameFlow.request_battle(stage + 1, difficulty) != "":
		GameFlow.goto_lobby()


func _on_retry() -> void:
	var err: String
	if is_mode():
		err = await GameFlow.request_mode(GameFlow.battle_mode, GameFlow.battle_key)
	elif not raid.is_empty():
		err = await GameFlow.request_raid(String(raid.get("raid_id", "")))
	elif challenge.is_empty():
		err = await GameFlow.request_battle(stage, difficulty)
	else:
		err = await GameFlow.request_challenge()
	if err != "":
		push_warning("Retry failed: %s" % err)
		GameFlow.goto_lobby()


func _finish(cleared: bool) -> void:
	get_tree().paused = true
	Engine.time_scale = 1.0
	finished.emit(cleared)
	if GameFlow.simulation:
		return
	Music.jingle("win" if cleared else "lose")
	hud.show_tip("")
	hud.show_waiting(cleared)
	if not raid.is_empty():
		result = await AccountService.report_raid(damage_total, elapsed)
		hud.show_raid_result(damage_total, result)
		return
	result = await AccountService.report_battle(stage, difficulty, cleared, elapsed, player.weapon_id, chain.killed, revives_used)
	if is_mode():
		hud.show_mode_result(GameFlow.battle_mode, GameFlow.battle_key, result)
		_reward_popup(result)
		return
	if not (result.get("new_weapons", []) as Array).is_empty():
		Sfx.play("weapon_get")
	hud.show_result(cleared, stage, difficulty, result, cleared and challenge.is_empty() and stage < Balance.max_stage())
	_reward_popup(result)


## 拿到新武器時先蓋一層獲得彈窗慶祝，點掉後是結算框。
## 其他獎勵結算框裡已經有一樣的獎勵格，不再多蓋一層（同樣的東西不用看兩次）。
func _reward_popup(r: Dictionary) -> void:
	if r.has("error") or r.has("rejected") or bool(r.get("practice", false)):
		return
	var news: Array = r.get("new_weapons", [])
	if news.is_empty():
		return
	var shards := {}
	for w in news:
		shards[w] = maxi(1, int((r.get("shards", {}) as Dictionary).get(w, 1)))
	RewardPopup.open(self, {"shards": shards, "new_weapons": news})


## 這場上陣的武器（第一把是主武器）。
func weapon_ids() -> Array:
	var out: Array = []
	for g in gunners:
		out.append(g.weapon_id)
	return out


func gunner(weapon: String) -> Player:
	for g in gunners:
		if g.weapon_id == weapon:
			return g
	return null


## 多把武器時，擊退上限取最大的那把（主角的 _recompute 只知道自己）。
func _sync_chain() -> void:
	var kc := 0.0
	for g in gunners:
		kc = maxf(kc, g.knock_cap)
	chain.knock_cap_per_sec = kc


func _set_speed(x: int) -> void:
	Engine.time_scale = float(clampi(x, 1, 3))

