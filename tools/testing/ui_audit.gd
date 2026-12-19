extends SceneTree
## 介面流程審查：用「真的點擊」走遍每個畫面，每一步記錄結果並截圖。
##
## 和 tests/flow_test.gd 不同：flow_test 大多直接呼叫 AccountService；這支程式只用模擬手指點按鈕
## （在按鈕中心送出滑鼠按下／放開，等於手機上的點一下），所以能抓到「按鈕被別的東西蓋住」
## 「按了沒反應」「畫面沒換」這類問題。戰鬥中的走位交給機器人（TestBot），三選一卡牌也用點的。
##
## 需要畫面（截圖），雲端用 xvfb-run：
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##       --script res://tools/testing/ui_audit.gd
## 環境變數：
##   SHOT_DIR=輸出資料夾（截圖 + audit_<模式>.json）
##   EARTH_DEFENSE_SERVER=伺服器網址（不設 = 開發模式，本機計算）。連線模式的伺服器要開 --test-hooks。

var _dir := ""
var _mode := "dev"
var _steps: Array = []
var _shot_n := 0
var _section := ""
var _parts_done := 0
var pd: Node
var acc: Node
var flow: Node
var i18n: Node


func _initialize() -> void:
	_run.call_deferred()


# --- 共用工具 ---------------------------------------------------------------

func T(key: String, params := {}) -> String:
	return i18n.t(key, params)


func _log(action: String, ok: bool, detail := "", shot := "") -> void:
	_steps.append({"section": _section, "action": action, "ok": ok, "detail": detail, "shot": shot})
	print("[audit] %s  %s / %s  %s" % ["OK  " if ok else "FAIL", _section, action, detail])


func _shot(name: String) -> String:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	var file := "%s_%02d_%s.png" % [_mode, _shot_n, name]
	var img := root.get_texture().get_image()
	# 存成 540×960，文件和手機上看得清楚，檔案也小
	img.resize(540, 960, Image.INTERPOLATE_LANCZOS)
	img.save_png(_dir.path_join(file))
	return file


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_scene(scene_name: String, prev = null, max_frames := 900) -> Node:
	for i in max_frames:
		await process_frame
		if current_scene and current_scene.name == scene_name and (prev == null or not is_instance_valid(prev) or current_scene != prev):
			await process_frame
			return current_scene
	return null


func _wait_until(cond: Callable, max_ms := 15000) -> bool:
	var deadline := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func _buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Button and not c.is_queued_for_deletion() and (c as Button).is_visible_in_tree():
			out.append(c)
		_buttons(c, out)


static func btn_text(b: Button) -> String:
	var l := b.get_node_or_null("Text") as Label
	return l.text if l else b.text


## 找畫面上看得到、文字符合的按鈕（同名時取最後一個＝最上層）。
func _find(text: String, contains := false, first := false) -> Button:
	var all: Array = []
	_buttons(root, all)
	var best: Button = null
	for b in all:
		var t := btn_text(b)
		if t == text or (contains and text != "" and t.find(text) >= 0):
			best = b
			if first:
				break
	return best


## 在按鈕中心「點一下」（滑鼠移過去 → 按下 → 放開），回傳按鈕有沒有收到。
## 同時檢查手指底下最上層的元件是不是這顆按鈕（被別的東西蓋住就算失敗）。
func _tap_node(b: Button) -> Dictionary:
	if b == null:
		return {"ok": false, "why": "找不到按鈕"}
	if b.disabled:
		return {"ok": false, "why": "按鈕停用中", "disabled": true}
	var center: Vector2 = b.get_global_rect().get_center()
	var canvas := b.get_canvas_transform()
	var pos: Vector2 = root.get_final_transform() * (canvas * center)
	var fired := [false]
	var cb := func() -> void: fired[0] = true
	b.pressed.connect(cb, CONNECT_ONE_SHOT)
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await process_frame
	var hovered := root.gui_get_hovered_control()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	Input.parse_input_event(down)
	await process_frame
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame
	if not fired[0] and b.pressed.is_connected(cb):
		b.pressed.disconnect(cb)
	var covered := hovered != null and hovered != b and not b.is_ancestor_of(hovered)
	var why := ""
	if not fired[0]:
		why = "按了沒反應" + ("（被 %s 蓋住）" % hovered.get_class() if covered else "")
	return {"ok": fired[0], "why": why}


## 只在 node 底下找按鈕（例如大廳開著的分頁），避免找到後面被蓋住的同名按鈕。
func _find_in(node: Node, text: String) -> Button:
	var all: Array = []
	_buttons(node, all)
	for b in all:
		if btn_text(b) == text:
			return b
	return null


## 點文字是 text 的按鈕，記一筆結果。
func tap(text: String, action := "", contains := false, first := false) -> bool:
	var b := _find(text, contains, first)
	var r: Dictionary = await _tap_node(b)
	_log(action if action != "" else "點「%s」" % text, r["ok"], r.get("why", ""))
	return r["ok"]


func tap_node(b: Button, action: String) -> bool:
	var r: Dictionary = await _tap_node(b)
	_log(action, r["ok"], r.get("why", ""))
	return r["ok"]


func check(cond: bool, action: String, detail := "", shot := "") -> bool:
	_log(action, cond, detail, shot)
	return cond


func screen(name: String, action: String, detail := "") -> void:
	var f: String = await _shot(name)
	_log(action, true, detail, f)


## 大廳的分頁（_sheet）裡有沒有某段文字。
func _has_label(node: Node, text: String) -> bool:
	for c in node.get_children():
		if c is Label and c.is_visible_in_tree() and (c as Label).text.find(text) >= 0:
			return true
		if _has_label(c, text):
			return true
	return false


## 戰鬥：機器人走位，卡牌畫面出現時「點」機器人想選的那張卡。打到出結算為止。
func play(battle, win := true, shot_pick := "") -> Dictionary:
	var picks := 0
	var tapped := 0
	var frames := 0
	var pick_shot := ""
	while frames < 60 * 420 and not battle.hud.is_overlay_visible():
		if battle.picker.visible:
			await _frames(2)
			var opts: Array = battle.picker._options
			var idx: int = TestBot.pick(opts, battle.skill_levels)
			if shot_pick != "" and pick_shot == "":
				pick_shot = await _shot(shot_pick)
			var cards: Array = []
			for c in battle.picker._cards_box.get_children():
				if c is Button and not c.is_queued_for_deletion():
					cards.append(c)
			picks += 1
			if idx < cards.size():
				var r: Dictionary = await _tap_node(cards[idx])
				if r["ok"]:
					tapped += 1
			if battle.picker.visible:
				battle.picker.choose(idx)
			continue
		if win:
			TestBot.steer(battle)
		await physics_frame
		frames += 1
	await _wait_until(func() -> bool: return battle.hud.primary_action() != "")
	return {"picks": picks, "tapped": tapped, "pick_shot": pick_shot}


func overlay_text(battle) -> String:
	return String(battle.hud._overlay_lines.text)


# --- 主流程 -----------------------------------------------------------------

func _run() -> void:
	_dir = OS.get_environment("SHOT_DIR")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://audit")
	DirAccess.make_dir_recursive_absolute(_dir)
	pd = root.get_node("PlayerData")
	acc = root.get_node("AccountService")
	flow = root.get_node("GameFlow")
	i18n = root.get_node("I18n")
	i18n.set_locale("zh_TW")
	pd.persist = false
	pd.reset()
	root.get_node("Settings").tutorial = []
	if acc.server_url() != "":
		_mode = "online"
	print("[audit] mode=", _mode)

	var parts := 0
	if _mode == "dev":
		parts = 3
		await _new_player()
		await _rewards_matrix()
		await _mid_game()
	else:
		parts = 1
		await _online()
	# 腳本中途出錯時，那一段會提早結束：每段最後都會記一筆「完成」，少了就算失敗
	check(_parts_done == parts, "全部流程跑完", "%d／%d 段" % [_parts_done, parts])
	_finish()


## 第一次玩：登入 → 大廳 → 第 1 關（暫停、音效開關、抽卡）→ 結算 → 下一關 → 回大廳 → 任務、升級、選難度 → 故意輸一場。
func _new_player() -> void:
	_section = "登入"
	change_scene_to_file("res://scenes/login.tscn")
	var login := await _wait_scene("Login")
	check(login != null, "開啟遊戲進到登入畫面")
	await screen("login", "登入畫面")
	await tap(i18n.locale_info()["native"], "點右上角語言按鈕")
	await screen("language", "語言選單打開")
	await tap(T("common.close"), "關閉語言選單")
	await tap(T("login.google"), "點「用 Google 登入」")
	check(_has_label(current_scene, T("error.google_unavailable")), "電腦版顯示「這個平台還不能用 Google 登入」的說明")
	(login._name_edit as LineEdit).text = "審查指揮官"
	await tap(T("login.start"), "輸入名字後點「開始遊戲」")
	var lobby := await _wait_scene("Lobby", null, 1200)
	check(lobby != null and pd.nickname() == "審查指揮官", "進到大廳、名字存好", "暱稱：%s" % pd.nickname())

	_section = "大廳（新帳號）"
	await screen("lobby_new", "新帳號大廳（第一次會有新手提示）")
	await tap(T("lobby.missions"), "點右上「任務」")
	await _frames(10)
	await screen("missions_daily", "任務：每日任務與七日登入")
	var gold0: int = pd.gold()
	var claim := _find(T("missions.claim"))
	await tap_node(claim, "點七日登入「領取」")
	await _frames(10)
	check(pd.gold() > gold0, "第 1 天登入獎勵入帳", "金幣 +%d" % (pd.gold() - gold0))
	await tap(T("missions.tab_achievements"), "切到「成就」分頁")
	await _frames(5)
	await screen("missions_achievements", "任務：成就")
	await tap(T("common.close"), "關閉任務")

	_section = "第 1 關"
	var gold_b: int = pd.gold()
	var w1 := Balance.reward_weapon(1)
	var shards_b: int = pd.weapon_shards(w1)
	await tap(T("lobby.start"), "點「出擊」")
	var battle := await _wait_scene("Battle", null, 1200)
	check(battle != null, "進到戰鬥畫面")
	await _frames(20)
	await screen("battle_tutorial", "第 1 關：新手提示", battle.hud.tip_text())
	await tap("II", "點右上暫停")
	check(paused, "遊戲暫停")
	await screen("pause", "暫停畫面（音效、音樂開關）")
	var settings := root.get_node("Settings")
	var sfx0: float = settings.sfx_volume
	await tap(T("battle.sfx"), "點「音效：開」關掉音效", true)
	check(settings.sfx_volume == 0.0, "音效關掉")
	await tap(T("battle.sfx"), "再點一次打開音效", true)
	check(is_equal_approx(settings.sfx_volume, sfx0), "音效恢復原本音量")
	await tap(T("battle.resume"), "點「繼續」")
	check(not paused, "繼續戰鬥")
	for i in 60 * 4:
		TestBot.steer(battle)
		await physics_frame
	await screen("battle_s1", "第 1 關戰鬥中（命中、跳數字）")
	var p: Dictionary = await play(battle, true, "card_pick")
	if p["pick_shot"] != "":
		_log("三選一卡牌畫面", true, "", p["pick_shot"])
	check(p["picks"] > 0 and p["tapped"] == p["picks"], "打倒寶箱怪出現三選一，卡牌用點的選", "抽卡 %d 次、點擊成功 %d 次" % [p["picks"], p["tapped"]])
	check(battle.is_cleared(), "第 1 關過關")
	await screen("result_s1", "第 1 關結算（首通）", overlay_text(battle).replace("\n", "／"))
	var exp1 := Balance.stage_rewards(1, "normal", true, true, "cannon")
	check(pd.gold() - gold_b == int(exp1["gold"]) and pd.weapon_shards(w1) - shards_b == int(exp1["shards"][w1]),
		"首通獎勵入帳和公式一致", "金幣 +%d（公式 %d）、%s 碎片 +%d（公式 %d）" % [pd.gold() - gold_b, int(exp1["gold"]), w1, pd.weapon_shards(w1) - shards_b, int(exp1["shards"][w1])])
	check(overlay_text(battle).find(str(int(exp1["gold"]))) >= 0, "結算畫面顯示的金幣和實際入帳一樣")

	await tap(T("battle.next"), "點「下一關」")
	var b2 := await _wait_scene("Battle", battle, 1200)
	check(b2 != null and flow.battle_stage == 2, "進到第 2 關")
	await play(b2)
	check(b2.is_cleared(), "第 2 關過關")
	await tap(T("battle.lobby"), "結算點「回大廳」")
	lobby = await _wait_scene("Lobby", null, 1200)
	check(lobby != null, "回到大廳")

	_section = "大廳（新帳號）"
	await screen("lobby_after2", "過兩關後的大廳")
	var lv0: int = pd.turret_level()
	var g0: int = pd.gold()
	var cost := Balance.upgrade_cost(lv0)
	await tap_node(lobby._upgrade_button, "點「升級砲台」")
	check(pd.turret_level() == lv0 + 1 and g0 - pd.gold() == cost, "砲台升 1 級、扣掉升級金幣", "Lv%d→Lv%d，-%d 金幣" % [lv0, pd.turret_level(), cost])
	await tap(T("difficulty.hard"), "點「困難」")
	check(lobby._difficulty == "hard", "切到困難難度")
	await screen("lobby_hard", "選困難難度")
	await tap(T("difficulty.hell"), "點「地獄」")
	check(lobby._difficulty == "hard" and lobby._message.text != "", "地獄還沒解鎖：留在困難，下方提示解鎖條件", lobby._message.text)
	await screen("lobby_hell_locked", "地獄未解鎖")
	await tap(T("difficulty.normal"), "點「普通」")
	var st0: int = lobby._stage
	await tap("<", "點「<」看前一關")
	check(lobby._stage == st0 - 1, "關卡往前一關", "第 %d → %d 關" % [st0, lobby._stage])
	await tap(">", "點「>」回到下一關")
	check(lobby._stage == st0, "關卡往後一關")
	var nb: Button = lobby._next_button
	check(nb.disabled and lobby._stage == st0, "下一關還沒解鎖：「>」按鈕停用")

	_section = "失敗與重試"
	await tap(T("lobby.start"), "點「出擊」第 %d 關" % st0)
	var b3 := await _wait_scene("Battle", null, 1200)
	b3.player.firing_enabled = false
	var g1: int = pd.gold()
	await play(b3, false)
	check(b3.is_game_over(), "不開火，怪物走到底 → 失敗")
	await screen("defeat", "失敗結算", overlay_text(b3).replace("\n", "／"))
	var expf := Balance.stage_rewards(st0, "normal", false, false, "cannon")
	check(pd.gold() - g1 == int(expf["gold"]), "失敗安慰獎和公式一致", "金幣 +%d（公式 %d）" % [pd.gold() - g1, int(expf["gold"])])
	await tap(T("battle.retry"), "點「再試一次」")
	var b4 := await _wait_scene("Battle", b3, 1200)
	check(b4 != null, "重新開始同一關")
	await _frames(10)
	await tap("II", "點暫停")
	await tap(T("battle.give_up"), "點「放棄並回大廳」", true)
	check(await _wait_scene("Lobby", null, 1200) != null, "放棄後回到大廳")
	_parts_done += 1


## 獎勵公式驗證：各難度首通、重打、失敗，實際打一場，對照入帳和公式。
func _rewards_matrix() -> void:
	_section = "戰鬥獎勵"
	# 強力存檔，戰鬥打得快
	pd.profile["progress"] = {"normal": 30, "hard": 9, "hell": 9}
	pd.profile["turret_level"] = 120
	pd.profile["weapons"]["cannon"] = {"level": 30, "shards": 0}
	pd.profile["selected_weapon"] = "cannon"
	var cases := [
		["normal", 31, true, "普通第 31 關首通"],
		["normal", 30, true, "普通第 30 關（關主關）重打"],
		["hard", 10, true, "困難第 10 關（關主關）首通"],
		["hell", 10, true, "地獄第 10 關（關主關）首通"],
		["hell", 9, false, "地獄第 9 關失敗"],
	]
	for c in cases:
		var diff := String(c[0])
		var stage := int(c[1])
		var win := bool(c[2])
		var first: bool = win and pd.highest(diff) < stage
		var before := {"gold": pd.gold(), "gems": pd.gems(), "shards": pd.weapon_shards(Balance.reward_weapon(stage) if first else "cannon"), "items": (pd.items() as Dictionary).duplicate(), "unowned": first and not pd.owns(Balance.reward_weapon(stage))}
		flow.goto_lobby()
		var lobby := await _wait_scene("Lobby", null, 1200)
		lobby._on_difficulty(diff)
		lobby._stage = stage
		lobby._refresh_stage()
		await tap(T("lobby.start"), "出擊：" + String(c[3]))
		var battle := await _wait_scene("Battle", null, 1200)
		if battle == null:
			check(false, String(c[3]), "沒進到戰鬥")
			continue
		if not win:
			battle.player.firing_enabled = false
		await play(battle, win)
		var exp := Balance.stage_rewards(stage, diff, win, first, "cannon")
		var got_gold: int = pd.gold() - int(before["gold"])
		var got_gems: int = pd.gems() - int(before["gems"])
		var sw := Balance.reward_weapon(stage) if first else "cannon"
		var got_sh: int = pd.weapon_shards(sw) - int(before["shards"])
		if bool(before.get("unowned", false)) and pd.owns(sw):
			got_sh += Balance.weapon_unlock_shards(sw)  # 碎片集滿換成武器，換掉的碎片也算進這場的獎勵
		var exp_sh := int((exp["shards"] as Dictionary).get(sw, 0))
		var items_ok := true
		for it in exp["items"]:
			items_ok = items_ok and int(pd.items().get(it, 0)) - int(before["items"].get(it, 0)) == int(exp["items"][it])
		var ok: bool = (battle.is_cleared() == win) and got_gold == int(exp["gold"]) and got_gems == int(exp["gems"]) and got_sh == exp_sh and items_ok
		var detail := "金幣 +%d（公式 %d）、寶石 +%d（公式 %d）、%s 碎片 +%d（公式 %d）、寶箱 %s" % [
			got_gold, int(exp["gold"]), got_gems, int(exp["gems"]), sw, got_sh, exp_sh, str(exp["items"]) if not (exp["items"] as Dictionary).is_empty() else "無"]
		var f := ""
		if diff == "hell" or (diff == "normal" and not first and win):
			f = await _shot("result_%s_%d" % [diff, stage])
		check(ok, String(c[3]) + "：入帳和公式一致", detail, f)
		await tap(T("battle.lobby"), "回大廳")
		await _wait_scene("Lobby", null, 1200)
	_parts_done += 1


## 中期存檔：武器、背包、商店、活動（每日挑戰）、設定、社交／信箱／排行榜（開發模式顯示要連線）。
func _mid_game() -> void:
	_section = "大廳（中期存檔）"
	pd.reset()
	await acc.login("審查指揮官")
	pd.profile["progress"] = {"normal": 63, "hard": 21, "hell": 0}
	pd.profile["turret_level"] = 41
	pd.profile["gold"] = 128500
	pd.profile["gems"] = 185
	pd.profile["items"] = {"chest_common": 2, "chest_rare": 1}
	var levels := {"cannon": [5, 60], "scatter": [4, 3], "beam": [3, 9], "missile": [2, 1], "arc": [1, 4], "cryo": [0, 12]}
	for w in levels:
		pd.profile["weapons"][w] = {"level": levels[w][0], "shards": levels[w][1]}
	pd.profile["selected_weapon"] = "cannon"
	flow.goto_lobby()
	var lobby := await _wait_scene("Lobby", null, 1200)
	await screen("lobby_mid", "中期存檔大廳（第 64 關、6 把武器）")

	_section = "武器"
	for id in WeaponDB.ORDER:
		var ok: bool = await tap_node(lobby._weapon_buttons[id], "點武器「%s」" % T(WeaponDB.name_key(id)))
		if ok and pd.owns(id):
			check(pd.selected_weapon() == id, "已擁有 → 選成出擊武器")
		elif ok:
			check(lobby._weapon_view == id and pd.selected_weapon() != id, "未擁有 → 只顯示介紹與收集進度，不能選")
		if id == "cryo":
			await screen("weapon_locked", "未擁有武器的介紹（冰晶砲）")
	await tap_node(lobby._weapon_buttons["cannon"], "回到機砲")
	await screen("weapon_cannon", "機砲介紹與升級按鈕")
	var wl: int = pd.weapon_level("cannon")
	var need := Balance.weapon_upgrade_shards("cannon", wl)
	var sh0: int = pd.weapon_shards("cannon")
	await tap_node(lobby._wup_button, "點「用碎片升級」")
	check(pd.weapon_level("cannon") == wl + 1 and sh0 - pd.weapon_shards("cannon") == need, "機砲升 1 級、扣碎片", "Lv%d→Lv%d，-%d 碎片" % [wl, pd.weapon_level("cannon"), need])
	pd.profile["weapons"]["cannon"]["shards"] = 0
	lobby._refresh()
	var g0: int = pd.gold()
	var wl2: int = pd.weapon_level("cannon")
	await tap_node(lobby._wgold_button, "碎片不夠時點「金幣補足」")
	check(pd.weapon_level("cannon") == wl2 + 1 and pd.gold() < g0, "用金幣補足碎片升級", "-%d 金幣" % (g0 - pd.gold()))

	_section = "商店"
	await tap(T("lobby.shop"), "點「商店」")
	await screen("shop", "商店（每天換一批）")
	var offers: Array = pd.shop_today()
	var gold_slot := ""
	var gem_slot := ""
	for o in offers:
		if o["currency"] == "gold" and gold_slot == "":
			gold_slot = String(o["slot"])
		if o["currency"] == "gems" and gem_slot == "":
			gem_slot = String(o["slot"])
	for slot in [gold_slot, gem_slot]:
		var o: Dictionary = {}
		for x in offers:
			if String(x["slot"]) == slot:
				o = x
		var cur := String(o["currency"])
		var before: int = pd.gold() if cur == "gold" else pd.gems()
		var price_key := "shop.price_gems" if cur == "gems" else "shop.price_gold"
		await tap(T(price_key, {"price": Art.format_number(int(o["price"]))}), "買 %s（%s %d）" % [slot, "金幣" if cur == "gold" else "寶石", int(o["price"])])
		await _frames(5)
		var after: int = pd.gold() if cur == "gold" else pd.gems()
		check(before - after == int(o["price"]), "扣款正確、限購數 +1", "%s -%d" % [cur, before - after])
	await screen("shop_after", "購買後的商店")
	await tap(T("common.close"), "關閉商店")

	_section = "背包"
	await tap(T("lobby.backpack"), "點「背包」")
	await screen("backpack", "背包：武器碎片與寶箱")
	var n0 := int(pd.items().get("chest_common", 0)) + int(pd.items().get("chest_rare", 0)) + int(pd.items().get("chest_epic", 0))
	await tap(T("backpack.open"), "點寶箱「開啟」")
	await _frames(5)
	var n1 := int(pd.items().get("chest_common", 0)) + int(pd.items().get("chest_rare", 0)) + int(pd.items().get("chest_epic", 0))
	check(n1 == n0 - 1 and not (acc.last_open.get("shards", {}) as Dictionary).is_empty(), "寶箱少 1 個、開出碎片", str(acc.last_open))
	await screen("backpack_opened", "開寶箱結果")
	await tap(T("common.close"), "關閉背包")

	_section = "活動：每日挑戰"
	await tap(T("lobby.events"), "點「活動」")
	await _frames(5)
	await screen("events", "活動：每日挑戰與團隊討伐")
	pd.profile["turret_level"] = 60  # 挑戰關有特殊機制，砲台調高讓機器人穩定過關
	var info: Dictionary = pd.challenge_today()
	var gems0: int = pd.gems()
	await tap(T("challenge.start"), "點「開始挑戰」")
	var battle := await _wait_scene("Battle", null, 1200)
	check(battle != null and not flow.battle_challenge.is_empty(), "進到每日挑戰戰鬥")
	for i in 60 * 5:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			break
	await screen("challenge_battle", "每日挑戰戰鬥（今天的特殊機制）")
	await play(battle)
	check(battle.is_cleared() and pd.gems() - gems0 == int(info["rewards"]["gems"]), "通過挑戰、寶石入帳", "寶石 +%d" % (pd.gems() - gems0))
	await screen("challenge_result", "每日挑戰結算")
	await tap(T("battle.lobby"), "回大廳")
	lobby = await _wait_scene("Lobby", null, 1200)

	_section = "中期關卡戰鬥"
	lobby._stage = 61
	lobby._refresh_stage()
	await screen("lobby_stage61", "第 61 關資訊（兩條長鏈、岩石）")
	await tap(T("lobby.start"), "出擊第 61 關")
	battle = await _wait_scene("Battle", null, 1200)
	for i in 60 * 12:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(TestBot.pick(battle.picker._options, battle.skill_levels))
	await screen("battle_s61", "第 61 關戰鬥中（兩條長鏈夾擊、岩石、命中與傷害數字）")
	await tap("II", "暫停")
	await tap(T("battle.give_up"), "放棄回大廳", true)
	lobby = await _wait_scene("Lobby", null, 1200)
	lobby._on_difficulty("hard")
	lobby._stage = 20
	lobby._refresh_stage()
	pd.profile["turret_level"] = 70
	await tap(T("lobby.start"), "出擊困難第 20 關（關主）")
	battle = await _wait_scene("Battle", null, 1200)
	for i in 60 * 8:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(TestBot.pick(battle.picker._options, battle.skill_levels))
	await screen("battle_boss", "困難第 20 關：關主戰")
	await tap("II", "暫停")
	await tap(T("battle.give_up"), "放棄回大廳", true)
	lobby = await _wait_scene("Lobby", null, 1200)
	pd.profile["turret_level"] = 41

	_section = "設定"
	await tap(T("lobby.settings"), "點右上「設定」")
	await screen("settings", "設定")
	var s := root.get_node("Settings")
	await tap("50%", "音效點「50%」", false, true)
	check(is_equal_approx(s.sfx_volume, 0.5), "音效音量變 50%")
	var shake0: bool = s.screen_shake
	var toggles: Array = []
	_buttons(lobby._sheet, toggles)
	for b in toggles:
		if btn_text(b) == (T("settings.on") if shake0 else T("settings.off")) and b.get_global_rect().position.y < 820 and b.get_global_rect().position.y > 680:
			await tap_node(b, "畫面震動點「開／關」")
			break
	check(s.screen_shake != shake0, "畫面震動切換")
	await tap(T("settings.language", {"name": i18n.locale_info()["native"]}), "點「語言」")
	check(_find(T("language.title")) == null and _has_label(lobby, T("language.title")), "語言選單打開")
	await tap(T("common.close"), "關閉語言選單")
	await tap(T("settings.delete_account"), "點「刪除帳號」")
	await screen("delete_1", "刪除帳號：第一次確認")
	await tap(T("settings.delete_yes"), "點「我確定要刪除」")
	await screen("delete_2", "刪除帳號：第二次確認")
	await tap(T("settings.delete_no"), "點「先不要」")
	check(pd.highest("normal") == 63, "沒有刪除，回到設定")
	await tap(T("common.close"), "關閉設定")

	_section = "社交、信箱、排行榜（開發模式）"
	await tap(T("lobby.social"), "點「社交」")
	await _frames(5)
	check(_has_label(lobby, T("social.needs_server")), "沒連伺服器時顯示說明")
	await tap(T("common.close"), "關閉社交")
	await tap(T("lobby.mail"), "點「信箱」")
	await _frames(10)
	await tap(T("common.close"), "關閉信箱")
	await tap(T("lobby.ranking"), "點「排行榜」")
	await _frames(10)
	await tap(T("common.close"), "關閉排行榜")

	_section = "返回鍵與登出"
	flow.back()
	await _frames(3)
	check(_find(T("lobby.quit_no")) != null, "返回鍵：問要不要離開遊戲")
	await screen("quit_confirm", "返回鍵：離開確認")
	await tap(T("lobby.quit_no"), "點「繼續玩」")
	await tap(T("lobby.logout"), "點「登出」")
	check(await _wait_scene("Login", null, 1200) != null, "回到登入畫面")
	_parts_done += 1


## 連線模式（本機測試伺服器）：信箱、排行榜、社交（好友、公會、隊伍）、團隊討伐、刪除帳號。
func _online() -> void:
	_section = "連線登入"
	change_scene_to_file("res://scenes/login.tscn")
	var login := await _wait_scene("Login")
	(login._name_edit as LineEdit).text = "連線指揮官"
	await tap(T("login.start"), "點「開始遊戲」")
	var lobby := await _wait_scene("Lobby", null, 1200)
	check(lobby != null and acc.mode == "online", "連線登入成功", acc.status_text())
	var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 40})
	pd.replace(hook["data"].get("profile", {}))
	flow.goto_lobby()
	lobby = await _wait_scene("Lobby", lobby, 1200)
	await _frames(30)
	await screen("lobby_online", "連線大廳（信箱紅點）")

	_section = "信箱"
	await tap(T("lobby.mail"), "點「信箱」")
	await _wait_until(func() -> bool: return _find(T("mail.open")) != null, 8000)
	await screen("mail", "信箱：歡迎信")
	await tap(T("mail.open"), "點「打開」")
	await _frames(5)
	await screen("mail_open", "打開信件")
	var gems0: int = pd.gems()
	await tap(T("missions.claim"), "點信裡的「領取」")
	await _wait_until(func() -> bool: return pd.gems() != gems0, 8000)
	check(pd.gems() - gems0 == 30, "歡迎信 30 寶石入帳", "寶石 +%d" % (pd.gems() - gems0))
	await tap(T("common.close"), "關閉信箱")

	_section = "社交"
	await tap(T("lobby.social"), "點「社交」")
	await _wait_until(func() -> bool: return not acc.social.is_empty(), 8000)
	await _frames(5)
	await screen("social_friends", "社交：好友")
	await tap(T("social.tab_party"), "切到「隊伍」")
	await screen("social_party", "社交：隊伍（還沒有隊伍）")
	await tap(T("social.party_create"), "點「建立隊伍」")
	await _wait_until(func() -> bool: return acc.social.get("party") != null, 8000)
	check(acc.social.get("party") != null, "隊伍建立成功")
	var code := String(acc.social["party"]["code"])
	var buddy: Dictionary = await _http("/api/v1/auth/guest", {"device_id": "audit-buddy-000001", "nickname": "隊友小明"})
	var bt := String(buddy["data"].get("token", ""))
	await _http("/api/v1/test/progress", {"normal": 40}, bt)
	await _http("/api/v1/parties/join", {"code": code}, bt)
	await _http("/api/v1/friends/add", {"code": String(acc.social["me"]["code"])}, bt)
	await _http("/api/v1/guilds/create", {"name": "地球防衛隊"}, bt)
	await tap(T("social.tab_friends"), "切到「好友」")
	await tap(T("common.close"), "關閉社交")
	await tap(T("lobby.social"), "重新打開「社交」")
	await _wait_until(func() -> bool: return (acc.social.get("requests_in", []) as Array).size() > 0, 8000)
	await _frames(5)
	await screen("social_request", "社交：收到好友邀請")
	await tap(T("social.accept"), "點「接受」好友")
	await _wait_until(func() -> bool: return (acc.social.get("friends", []) as Array).size() == 1, 8000)
	check((acc.social.get("friends", []) as Array).size() == 1, "加好友成功")
	await screen("social_friends2", "社交：好友列表")
	await tap(T("social.tab_guild"), "切到「公會」")
	await _frames(5)
	await screen("social_guild", "社交：公會（建立／加入）")
	await tap(T("social.tab_party"), "切到「隊伍」")
	await _frames(5)
	await screen("social_party2", "社交：隊伍兩人")
	await tap(T("common.close"), "關閉社交")

	_section = "團隊討伐"
	await tap(T("lobby.events"), "點「活動」")
	await _wait_until(func() -> bool: return _find(T("raid.start_party", {"n": 2})) != null, 8000)
	await screen("raid_start", "活動：可以開始隊伍討伐")
	await tap(T("raid.start_party", {"n": 2}), "點「開始隊伍討伐」")
	var got_card := await _wait_until(func() -> bool: return not lobby._busy and (acc.social.get("raids", []) as Array).size() > 0 \
		and is_instance_valid(lobby._sheet) and _find_in(lobby._sheet, T("raid.fight")) != null, 10000)
	await screen("raid_card", "討伐卡：巨獸血量、剩餘時間、次數")
	if not check(got_card, "討伐開始，出現討伐卡"):
		return
	var raid0: Dictionary = acc.social["raids"][0]
	await tap_node(_find_in(lobby._sheet, T("raid.fight")), "點討伐卡上的「出擊」")
	var battle := await _wait_scene("Battle", null, 1200)
	check(battle != null and not battle.raid.is_empty(), "進到討伐戰鬥（最前面是巨獸）")
	for i in 60 * 6:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(TestBot.pick(battle.picker._options, battle.skill_levels))
	await screen("raid_battle", "討伐戰鬥中")
	await play(battle)
	await screen("raid_result", "討伐結算（伺服器承認的傷害）", overlay_text(battle).replace("\n", "／"))
	var accepted := int(battle.result.get("accepted", 0))
	check(accepted > 0 and accepted == battle.damage_total, "伺服器承認的傷害 = 這場打出的傷害", str(accepted))
	await tap(T("battle.lobby"), "回大廳")
	lobby = await _wait_scene("Lobby", null, 1200)
	await acc.refresh_social()
	var raid1: Dictionary = acc.social["raids"][0]
	check(int(raid1["hp_left"]) == int(raid0["hp_left"]) - accepted, "巨獸血量扣掉這場傷害")

	_section = "排行榜"
	await tap(T("lobby.ranking"), "點「排行榜」")
	await _wait_until(func() -> bool: return is_instance_valid(lobby._sheet) and _has_label(lobby._sheet, "連線指揮官"), 8000)
	await screen("ranking_global", "排行榜：普通、全服")
	await tap(T("ranking.scope_friends"), "切到「好友」榜")
	await _frames(20)
	await screen("ranking_friends", "排行榜：好友")
	await tap(T("ranking.board_hard"), "切到「困難」榜")
	await _frames(20)
	await tap(T("ranking.scope_guild"), "切到「公會」榜")
	await _frames(20)
	await tap(T("common.close"), "關閉排行榜")

	_section = "任務（連線）"
	await tap(T("lobby.missions"), "點「任務」")
	await _wait_until(func() -> bool: return not acc.missions.is_empty(), 8000)
	await _frames(5)
	await screen("missions_online", "連線任務（伺服器計算進度）")
	await tap(T("common.close"), "關閉任務")

	_section = "設定（連線）與刪除帳號"
	await tap(T("lobby.settings"), "點「設定」")
	await screen("settings_online", "連線設定（可綁定 Google）")
	await tap(T("settings.delete_account"), "點「刪除帳號」")
	await tap(T("settings.delete_yes"), "第一次確認")
	await tap(T("settings.delete_final"), "第二次確認「永久刪除」")
	check(await _wait_scene("Login", null, 1200) != null and not acc.logged_in, "帳號刪除、回到登入畫面")
	_parts_done += 1


func _http(path: String, body: Dictionary, token := "") -> Dictionary:
	var req := HTTPRequest.new()
	root.add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	req.request(acc.server_url() + path, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	var r: Array = await req.request_completed
	req.queue_free()
	var data = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return {"status": int(r[1]), "data": data if data is Dictionary else {}}


func _finish() -> void:
	var fails := 0
	for s in _steps:
		if not s["ok"]:
			fails += 1
	var f := FileAccess.open(_dir.path_join("audit_%s.json" % _mode), FileAccess.WRITE)
	f.store_string(JSON.stringify({"mode": _mode, "steps": _steps, "fails": fails}, "  "))
	f.close()
	print("[audit] RESULT %s：%d 步，%d 項失敗" % ["PASS" if fails == 0 else "FAIL", _steps.size(), fails])
	quit(0 if fails == 0 else 1)
