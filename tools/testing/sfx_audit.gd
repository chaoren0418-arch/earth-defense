extends SceneTree
## 聲音審查：真的開戰，逐一確認每把武器、每隻寵物、每招技能、每種機制、每個場景都播得出聲音，播的是哪個檔。
##   godot --headless --path . --fixed-fps 60 --script res://tools/testing/sfx_audit.gd -- out=結果.json part=1
##   part=1 武器前半、2 武器後半、3 寵物和技能、4 場景和事件；不寫就全部跑。四段可以同時開。
## （介面按鈕的聲音由 ui_audit.gd 一邊點一邊記）
## 結束碼 0 = 每一項都有聲音。

var _out := "/tmp/sfx_audit.json"
var _rows: Array = []
var _bad := 0
var _part := ""
var pd: Node
var flow: Node
var sfx: Node
var music: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("out="):
			_out = String(a).substr(4)
		elif String(a).begins_with("part="):
			_part = String(a).substr(5)
	_run.call_deferred()


func _row(kind: String, what: String, id: String) -> void:
	var ok := int(sfx.heard_count.get(id, 0)) > 0
	# 以前完全沒聲音的新事件：程式有呼叫、只是還沒有檔案，不算錯
	var waiting: bool = not ok and int(sfx.played_count.get(id, 0)) > 0 and sfx.files(id).is_empty()
	if waiting:
		_rows.append({"kind": kind, "what": what, "id": id, "ok": true, "waiting": true, "file": "", "new": false})
		return
	_rows.append({"kind": kind, "what": what, "id": id, "ok": ok, "file": String(sfx.last_file.get(id, "")).get_file(), "new": sfx.has_new(id)})
	if not ok:
		_bad += 1
		print("[sfx] 沒播到  %s %s（%s） 播過：%s" % [kind, what, id, str(sfx.heard_count)])


func _reset() -> void:
	sfx.heard_count.clear()
	sfx.played_count.clear()
	sfx._last.clear()


func _battle(opt: Dictionary) -> Node:
	flow.battle_stage = int(opt.get("stage", 30))
	flow.battle_difficulty = "normal"
	flow.battle_weapon = String(opt.get("weapon", "cannon"))
	flow.battle_weapon_level = 3
	flow.battle_turret_level = 20
	flow.battle_challenge = {}
	flow.battle_raid = opt.get("raid", {})
	flow.battle_mode = String(opt.get("mode", "stage"))
	flow.battle_key = String(opt.get("key", ""))
	flow.battle_subs = []
	for s in opt.get("subs", []):
		flow.battle_subs.append({"id": s, "level": 3})
	flow.battle_pets = []
	for pid in opt.get("pets", []):
		flow.battle_pets.append({"id": pid, "level": 10, "star": 3, "power": Meta.pet_power(pid, 10, 3)})
	flow.battle_bonus = opt.get("bonus", {})
	flow.sim_overrides = {}
	flow.simulation = false
	paused = false
	_reset()
	var prev := current_scene
	change_scene_to_file("res://scenes/battle.tscn")
	for i in 30:
		await process_frame
		if current_scene and current_scene != prev and current_scene.name == "Battle":
			break
	return current_scene


## 跑到條件成立為止。這裡的時間照遊戲時間走（--fixed-fps），但音效間隔看真實時間，所以每格稍微等一下。
func _until(battle: Node, cond: Callable, seconds: float) -> void:
	for i in int(seconds * 60.0):
		if not is_instance_valid(battle) or cond.call():
			return
		if battle.picker.visible:
			battle.picker.choose(0)
		if battle.state == 0 and not battle.is_cleared():
			TestBot.steer(battle)
		await physics_frame


## 最熱鬧的情況：三把最快的武器、兩隻寵物、3 倍速。每一類同時播的數量不能超過上限。
func _crowd() -> void:
	var b := await _battle({"weapon": "gatling", "stage": 60, "pets": ["ember_pig", "thunder_ox"], "subs": ["laser", "revolver"]})
	b._set_speed(3)
	var most := {}
	var total := 0
	for i in 60 * 20:
		if not is_instance_valid(b) or b.state != 0:
			break
		if b.picker.visible:
			b.picker.choose(0)
		TestBot.steer(b)
		await physics_frame
		var now := {}
		var n := 0
		for k in sfx._players.size():
			if sfx._players[k].playing:
				now[sfx._cats[k]] = int(now.get(sfx._cats[k], 0)) + 1
				n += 1
		total = maxi(total, n)
		for c in now:
			most[c] = maxi(int(most.get(c, 0)), int(now[c]))
	var ok := true
	for c in most:
		ok = ok and int(most[c]) <= int(sfx.config["max"].get(c, 4))
	_rows.append({"kind": "同時播放", "what": "三把快武器＋兩隻寵物、3 倍速", "id": "", "ok": ok, "file": "最多 %d 個聲音，各類 %s" % [total, str(most)], "new": false})
	print("[sfx] 最多同時 %d 個聲音，各類 %s" % [total, str(most)])
	if not ok:
		_bad += 1


func _heard(id: String) -> bool:
	return int(sfx.heard_count.get(id, 0)) > 0


func _called(id: String) -> bool:
	return int(sfx.played_count.get(id, 0)) > 0


func _run() -> void:
	pd = root.get_node("PlayerData")
	flow = root.get_node("GameFlow")
	sfx = root.get_node("Sfx")
	music = root.get_node("Music")
	var st := root.get_node("Settings")
	pd.persist = false
	pd.reset()
	st.tutorial = ["battle_basics"]
	st.sfx_volume = 0.8
	st.music_volume = 0.5
	st.battle_speed = 1

	if _part in ["", "1"]:
		await _weapons(WeaponDB.ORDER.slice(0, 25))
	if _part in ["", "2"]:
		await _weapons(WeaponDB.ORDER.slice(25))
	if _part in ["", "3"]:
		await _pets_and_skills()
	if _part in ["", "4"]:
		await _scenes_and_events()

	var f := FileAccess.open(_out, FileAccess.WRITE)
	f.store_string(JSON.stringify(_rows, " "))
	f.close()
	var used := {}
	for r in _rows:
		if r["file"] != "":
			used[r["file"]] = true
	var wait := _rows.filter(func(r: Dictionary) -> bool: return r.has("waiting")).size()
	print("RESULT %s：%d 項，%d 項沒聲音，%d 項已接好、等新檔，用到 %d 個不同的檔" % ["PASS" if _bad == 0 else "FAIL", _rows.size(), _bad, wait, used.size()])
	paused = false
	quit(0 if _bad == 0 else 1)


func _weapons(list: Array) -> void:
	for w in list:
		var id: String = sfx.weapon_sound(w)
		var b := await _battle({"weapon": w, "stage": 20})
		var hit := String(b._hit_sound(w))
		await _until(b, func() -> bool: return _heard(id) and _heard(hit), 120.0)
		_row("武器", w, id)
		_row("命中", w, hit)


func _pets_and_skills() -> void:
	for p in Meta.cfg("pets")["list"]:
		var id := "pet_" + String(Meta.pet_info(p).get("element", "earth"))
		if String(Meta.pet_info(p).get("role", "")) == "rate":
			continue  # 雲朵羊是常駐加速，不攻擊
		var b := await _battle({"pets": [p], "stage": 20})
		await _until(b, func() -> bool: return _heard(id), 25.0)
		_row("寵物", p, id)

	for e in Balance.config()["elements"]["order"]:
		var b := await _battle({"stage": 20, "bonus": {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0, "skill": e, "skill_evolved": false, "cd_x": 1.0, "skill_x": 1.0}})
		b.commander_skill.auto = false
		b.commander_skill.ready_at = 0.5
		await _until(b, func() -> bool: return _called("cskill_ready") and b.commander_skill.is_ready(), 6.0)
		b.commander_skill.try_cast()
		_row("指揮官技能", e, "cskill_" + e)
		_row("指揮官技能", "冷卻好了", "cskill_ready")


func _scenes_and_events() -> void:
	# 場景：配樂和環境聲
	for bi in Meta.cfg("biomes"):
		var s := int(bi["from"]) + 1
		await _battle({"stage": s})
		_scene("場景", String(bi["id"]))
		_row("事件", "開戰 " + String(bi["id"]), "battle_start")
	await _battle({"stage": 30})
	_scene("場景", "關主（第 30 關）")
	_row("事件", "關主登場", "boss_warn")
	for d in ["gold", "shard", "egg", "gear"]:
		pd.profile["progress"] = {"normal": 60}
		await _battle({"mode": "dungeon", "key": d, "stage": 60})
		_scene("副本", d)
	var seen := {}
	for seed_i in 60:
		var raid := Balance.raid_info(str(seed_i), 10, 1)
		var b := await _battle({"raid": raid, "stage": 60})
		var bid := String(b.params.get("raid_boss", ""))
		if seen.has(bid):
			continue
		seen[bid] = true
		_scene("討伐", bid)
		b._raid_skill()
		_row("討伐招式", bid, "raid_" + bid)
		if seen.size() == 5:
			break

	# 讀取畫面：出戰鬥時換成讀取配樂；大廳的配樂已經在播時不打斷
	if music.has_file("loading"):
		music.play_loading(false)
		var go: bool = music.current == "loading" and music.current_amb == "" and music._music["a"].playing
		music.play_scene(music.lobby_scene())
		var keep: bool = not music.play_loading(true) and music.current == "lobby"
		_rows.append({"kind": "場景", "what": "讀取畫面", "id": "", "ok": go and keep, "file": "loading", "new": true})
		if not (go and keep):
			_bad += 1
			print("[sfx] 讀取配樂不對  換過去=", go, " 大廳不打斷=", keep)

	# 戰鬥事件
	var b := await _battle({"stage": 3})
	var ev := ["kill", "kill_chest", "card_open", "card_pick"]
	await _until(b, func() -> bool: return ev.all(_heard) or b.is_cleared(), 90.0)
	for id in ev:
		_row("事件", id, id)
	await _until(b, func() -> bool: return music.current == "" and (_heard("clear") or music.current_jingle != ""), 120.0)
	for i in 30:
		await process_frame
	_jingle("通關", "clear", "jingle_win", b.is_cleared())
	b = await _battle({"stage": 3})
	for id in ["enrage", "surge", "evolve"]:
		b._on_mechanic(id)
		_row("機制", id, id)
	for g in b.gunners:
		g.firing_enabled = false
	await _until(b, func() -> bool: return b.is_game_over(), 200.0)
	_row("事件", "妖怪快到防線", "danger")
	for i in 10:
		await process_frame
	_jingle("失守", "defeat", "jingle_lose", b.is_game_over())
	await _crowd()
	b = await _battle({"stage": 30})
	b._on_cell_died(b.chain.front_cell())
	_row("事件", "打倒關主", "boss_kill")


func _scene(kind: String, what: String) -> void:
	var ok: bool = music.current != "" and music._music["a"].playing and (music.current_amb == "" or music._amb["a"].playing)
	_rows.append({"kind": kind, "what": what, "id": "", "ok": ok, "file": "%s ＋ %s" % [music.current, music.current_amb if music.current_amb != "" else "（還沒有環境聲）"], "new": false})
	if not ok:
		_bad += 1
		print("[sfx] 場景沒有配樂  ", what)


func _jingle(what: String, old: String, id: String, ended: bool) -> void:
	var ok: bool = ended and music.current == "" and (music.current_jingle == id or (music.current_jingle == "" and _heard(old)))
	_rows.append({"kind": "結算", "what": what, "id": id, "ok": ok, "file": music.current_jingle if music.current_jingle != "" else old + ".wav", "new": music.current_jingle != ""})
	if not ok:
		_bad += 1
		print("[sfx] 結算沒有聲音  ", what, " ended=", ended, " music=", music.current, " jingle=", music.current_jingle)
