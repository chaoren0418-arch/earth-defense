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
## 每次點擊播了哪些聲音；沒有任何聲音的按鈕記在 _silent（最後列為一個檢查項目）
var _taps := 0
var _silent: Array = []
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
	var drawing := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	var file := "%s_%02d_%s.png" % [_mode, _shot_n, name]
	var img := root.get_texture().get_image()
	# 存成 540×960，文件和手機上看得清楚，檔案也小
	img.resize(540, 960, Image.INTERPOLATE_LANCZOS)
	img.save_png(_dir.path_join(file))
	RenderingServer.render_loop_enabled = drawing
	return file


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_scene(scene_name: String, prev = null, max_frames := 900) -> Node:
	for i in max_frames:
		await process_frame
		if current_scene and current_scene.name == scene_name and (prev == null or not is_instance_valid(prev) or current_scene != prev):
			# 0.12.4：換場有讀取畫面，等它淡出再繼續（截圖不會拍到讀取畫面）
			var loading := root.get_node_or_null("Loading")
			for k in 120:
				if loading == null or not loading.busy:
					break
				await process_frame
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
	var t := l.text if l else b.text
	# 只有圖示和數字的按鈕（InfoKit.face）：完整說法放在無障礙名稱裡
	return t if t != "" else b.accessibility_name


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
	await _close_popup()
	if b == null or not is_instance_valid(b):
		return {"ok": false, "why": "找不到按鈕"}
	if b.disabled:
		return {"ok": false, "why": "按鈕停用中", "disabled": true}
	var center: Vector2 = b.get_global_rect().get_center()
	var canvas := b.get_canvas_transform()
	var pos: Vector2 = root.get_final_transform() * (canvas * center)
	var sfx := root.get_node("Sfx")
	sfx._last.clear()
	sfx.played_count.clear()
	var tap_name := btn_text(b) if btn_text(b) != "" else String(b.name)
	var picking := b.has_meta(&"sfx") and String(b.get_meta(&"sfx")) == ""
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
	if fired[0]:
		_taps += 1
		if sfx.played_count.is_empty() and not picking:
			_silent.append(tap_name)
		print("[sfx-tap] %s -> %s" % [tap_name, ",".join(sfx.played_count.keys())])
	var covered := hovered != null and hovered != b and not b.is_ancestor_of(hovered)
	var why := ""
	if not fired[0]:
		why = "按了沒反應" + ("（被 %s 蓋住）" % hovered.get_class() if covered else "")
	return {"ok": fired[0], "why": why}


## 獲得獎勵彈窗蓋在最上面時，像玩家一樣點一下關掉（演出中點一下會先跳到最後，所以最多點 4 次）。
func _close_popup() -> void:
	for i in 4:
		var p := _popup(root)
		if p == null:
			return
		var pos: Vector2 = root.get_final_transform() * (p.get_canvas_transform() * p.get_global_rect().get_center())
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = pos
			e.global_position = pos
			Input.parse_input_event(e)
			await process_frame
		await _frames(3)
	check(_popup(root) == null, "點一下關掉獲得獎勵彈窗")


func _popup(node: Node) -> RewardPopup:
	for c in node.get_children():
		if c is RewardPopup and not c.is_queued_for_deletion():
			return c
		var x := _popup(c)
		if x:
			return x
	return null


## 只在 node 底下找按鈕（例如大廳開著的分頁），避免找到後面被蓋住的同名按鈕。
func _find_in(node: Node, text: String) -> Button:
	var all: Array = []
	_buttons(node, all)
	for b in all:
		if btn_text(b) == text:
			return b
	return null


## 找按鈕裡面有某個文字標籤的按鈕（按鈕本身沒有文字、內容是好幾個標籤時用，例如選關列表、武器卡）。
func _find_with_label(node: Node, text: String) -> Button:
	var all: Array = []
	_buttons(node, all)
	for b in all:
		for c in b.get_children():
			if c is Label and (c as Label).text == text:
				return b
	return null


## 點文字是 text 的按鈕，記一筆結果。
func tap(text: String, action := "", contains := false, first := false) -> bool:
	await _close_popup()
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


func _real_ms(ms: int) -> void:
	var t := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < t:
		await process_frame


## 等結算畫面出來（線上要等伺服器回應，用真實時間計時）。
func _until_result(battle) -> void:
	var end := Time.get_ticks_msec() + 15000
	while (battle.hud.is_reviving() or battle.hud.primary_action() == "") and Time.get_ticks_msec() < end:
		await process_frame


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
	# 打的過程不用畫出來（要截圖時 _shot 會自己打開），沒有顯示卡的機器快很多；規則和點擊照跑
	RenderingServer.render_loop_enabled = false
	while frames < 60 * 420 and not battle.hud.is_overlay_visible():
		if battle.picker.visible:
			await _frames(2)
			var opts: Array = battle.picker._options
			var idx: int = TestBot.pick(opts, battle.skill_levels)
			if shot_pick != "" and pick_shot == "":
				# 卡片有彈出動畫（第九階段），等動畫跑完再截圖
				for k in 40:
					await process_frame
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
	RenderingServer.render_loop_enabled = true
	await _wait_until(func() -> bool: return battle.hud.primary_action() != "")
	return {"picks": picks, "tapped": tapped, "pick_shot": pick_shot}


## 離開戰鬥：已經打完就按結算的「回大廳」，還在打就暫停後「放棄並回大廳」。
func _leave_battle(battle) -> void:
	# 剛好打倒寶箱怪時，三選一的卡牌會蓋住暫停鍵：先選一張再暫停。
	# 按暫停的那幾格也可能剛好打倒寶箱怪（卡牌蓋住暫停選單），所以找不到「放棄」就再處理一次。
	for attempt in 3:
		if battle.picker.visible:
			var cards: Array = []
			for c in battle.picker._cards_box.get_children():
				if c is Button and not c.is_queued_for_deletion():
					cards.append(c)
			if cards.size() > 0:
				await tap_node(cards[0], "剛好開到寶箱：先選一張卡")
			if battle.picker.visible:
				battle.picker.choose(0)
			await _frames(10)
		if battle.hud.is_overlay_visible():
			await tap(T("battle.lobby"), "已經打完：點「回大廳」")
			return
		if _find(T("battle.give_up"), true, false) == null:
			await tap("II", "暫停")
		await _frames(3)
		if _find(T("battle.give_up"), true, false) != null and not battle.picker.visible:
			break
	await tap(T("battle.give_up"), "放棄回大廳", true)


func overlay_text(battle) -> String:
	return String(battle.hud.result_summary())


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
	var only := OS.get_environment("AUDIT_PART")  # 只跑其中一段：new、rewards、mid（可以同時開三個，比較快）
	if _mode == "dev" and only != "":
		parts = 1
		match only:
			"new": await _new_player()
			"rewards":
				await acc.login("審查指揮官")
				await _rewards_matrix()
			_: await _mid_game()
	elif _mode == "dev":
		parts = 3
		await _new_player()
		await _rewards_matrix()
		await _mid_game()
	else:
		parts = 1
		await _online()
	# 腳本中途出錯時，那一段會提早結束：每段最後都會記一筆「完成」，少了就算失敗
	check(_silent.is_empty(), "點過的 %d 顆按鈕都有聲音" % _taps, "、".join(_silent))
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
	# 0.12.2：頂部只有體力、金幣、鑽石三個資源膠囊，沒有指揮官名稱、大頭貼、挑戰券、設定鍵
	var tops := ["TopEnergy", "TopGold", "TopGems"].map(func(n: String) -> Node: return lobby.get_node_or_null(n))
	check(not tops.has(null), "頂部是體力、金幣、鑽石三個資源")
	check(not _has_label(lobby, pd.nickname()), "頂部不再顯示指揮官名稱")
	await tap_node(lobby.get_node("TopGems") as Button, "點頂部鑽石的「＋」")
	await _frames(5)
	check(lobby.current_tab == "shop" and lobby._page.sub == "topup", "打開商店的「儲值」", "%s/%s" % [lobby.current_tab, lobby._page.get("sub")])
	await tap(T("tab.battle"), "回到戰鬥分頁")
	await _frames(5)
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
	# 0.12.4：出擊後先出現讀取畫面（關卡名稱、章節關主、進度條、小提示）
	var loading_node := root.get_node_or_null("Loading")
	await _frames(12)
	check(loading_node != null and loading_node.busy, "出擊後出現讀取畫面")
	await screen("loading_battle", "讀取畫面（大廳 → 戰鬥）")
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
	await screen("lobby_after2", "過兩關後的大廳（首頁關卡卡片、新手提示）", lobby.message_text())
	await tap(T("tab.character"), "點下方「角色」分頁")
	var cpage = lobby._page
	var lv0: int = pd.turret_level()
	var g0: int = pd.gold()
	var cost := Balance.upgrade_cost(lv0)
	await tap_node(cpage._stat_rows["attack"][2], "點「攻擊」的「升級」")
	check(pd.turret_level() == lv0 + 1 and g0 - pd.gold() == cost, "攻擊（砲台）升 1 級、扣掉升級金幣", "Lv%d→Lv%d，-%d 金幣" % [lv0, pd.turret_level(), cost])
	await screen("character_new", "角色分頁：攻擊、暴擊、急速、造型")
	await tap(T("tab.battle"), "回到「戰鬥」分頁")
	var bpage = lobby._page
	check(not bpage._diff_menu.visible and bpage._diff_pill.get_node("Text").text.begins_with(T("difficulty.normal")), "難度平常只顯示一個「普通 ▼」，選單收著", bpage._diff_pill.get_node("Text").text)
	await tap_node(bpage._diff_pill, "點上方的難度「普通 ▼」")
	check(bpage._diff_menu.visible, "打開難度選單：普通、困難、地獄")
	await screen("lobby_diff_menu", "難度下拉選單")
	await tap(T("difficulty.hard"), "在選單點「困難」")
	check(bpage.difficulty == "hard" and not bpage._diff_menu.visible, "切到困難難度，選單自動收起")
	await screen("lobby_hard", "選困難難度")
	await tap_node(bpage._diff_pill, "再點上方的難度「困難 ▼」")
	await tap(T("difficulty.hell"), "在選單點「地獄」")
	check(bpage.difficulty == "hard" and lobby.message_text() != "", "地獄還沒解鎖：留在困難，下方提示解鎖條件", lobby.message_text())
	await screen("lobby_hell_locked", "地獄未解鎖")
	if bpage._diff_menu.visible:
		bpage._set_diff_menu(false)
	await tap_node(bpage._diff_pill, "點上方的難度打開選單")
	await tap_node(bpage._diff_catch, "點選單外面的空白處")
	check(not bpage._diff_menu.visible and lobby.current_tab == "battle", "點選單外面：選單收起，還在大廳", lobby.current_tab)
	await tap_node(bpage._diff_pill, "點上方的難度打開選單")
	await tap(T("difficulty.normal"), "在選單點「普通」")
	check(bpage.difficulty == "normal", "回到普通難度")
	var st0: int = bpage.stage
	await tap("<", "點「<」看前一關")
	check(bpage.stage == st0 - 1, "關卡往前一關", "第 %d → %d 關" % [st0, bpage.stage])
	await tap(">", "點「>」回到下一關")
	check(bpage.stage == st0, "關卡往後一關")
	check(bpage._next.disabled and bpage.stage == st0, "下一關還沒解鎖：「>」按鈕停用")

	_section = "失敗與重試"
	await tap(T("lobby.start"), "點「出擊」第 %d 關" % st0)
	var b3 := await _wait_scene("Battle", null, 1200)
	b3.player.firing_enabled = false
	var g1: int = pd.gold()
	await play(b3, false)
	# 復活：前 5 關第 1 次免費；第 2 次要寶石，新手沒有寶石就只能看結果
	check(b3.hud.is_reviving() and not b3.is_game_over(), "不開火，怪物走到底 → 問要不要復活")
	await _real_ms(700)
	await screen("revive", "復活畫面")
	await tap(T("revive.do"), "點「復活」（免費）", true)
	check(b3.revives_used == 1 and not b3.hud.is_overlay_visible(), "復活後接著打")
	await play(b3, false)
	await _real_ms(700)
	if b3.hud.primary_action() == "revive":
		await tap(T("revive.give_up"), "點「放棄」")
	else:
		await tap(T("revive.see_result"), "寶石不夠：點「看結果」")
	await _until_result(b3)
	check(b3.is_game_over(), "不再復活 → 失敗")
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
		var bp = lobby._page
		bp._on_difficulty(diff)
		bp.stage = stage
		bp.refresh()
		await tap_node(bp._start, "開始戰鬥：" + String(c[3]))
		var battle := await _wait_scene("Battle", null, 1200)
		if battle == null:
			check(false, String(c[3]), "沒進到戰鬥")
			continue
		if not win:
			battle.player.firing_enabled = false
		await play(battle, win)
		if not win:
			await _real_ms(700)
			await tap(T("revive.give_up"), "不復活：點「放棄」")
			await _until_result(battle)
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


## 中期存檔：六個分頁全部點一遍（武器、商城、角色、寵物、活動：副本／挑戰大廳／每日挑戰）、設定、社交／信箱／排行榜。
func _mid_game() -> void:
	_section = "大廳（中期存檔）"
	pd.reset()
	await acc.login("審查指揮官")
	pd.profile["progress"] = {"normal": 63, "hard": 21, "hell": 0}
	pd.profile["turret_level"] = 41
	pd.profile["gold"] = 128500
	pd.profile["gems"] = 1185
	pd.profile["tickets"] = 420
	pd.profile["items"] = {"chest_common": 2, "chest_rare": 1, "egg_common": 2, "egg_rare": 1}
	var levels := {"cannon": [5, 60], "scatter": [4, 3], "hunter": [3, 9], "knives": [2, 1], "swordwave": [1, 4], "lance": [0, 12]}
	for w in levels:
		pd.profile["weapons"][w] = {"level": levels[w][0], "shards": levels[w][1]}
	pd.profile["selected_weapon"] = "cannon"
	Meta.ensure(pd.profile)
	Meta.gear_add(pd.profile, "helmet", "blue")
	for i in 3:
		Meta.gear_add(pd.profile, "gloves", "green")
	flow.goto_lobby()
	var lobby := await _wait_scene("Lobby", null, 1200)
	await screen("lobby_mid", "中期存檔首頁（第 64 關：關卡橫幅、本關怪物小圖、中間大怪物、指揮官與兩隻寵物同一排、生存進度與 4 個寶箱、開始戰鬥兩側的挑戰大廳和副本）")
	var bp = lobby._page
	await tap(T("home.details"), "點橫幅下方的「詳情」")
	await _frames(5)
	check(lobby.has_sheet(), "打開本關詳情（每種怪物、長鏈、機制、獎勵）")
	await screen("stage_details", "本關詳情：每種怪物的名字、數量、特色，長鏈數、機制、獎勵")
	await tap(T("common.close"), "關閉詳情")
	await tap(T("events.tab_dungeons"), "點開始戰鬥右邊的「副本」")
	check(lobby.current_tab == "events" and lobby._page.sub == "dungeons", "跳到活動分頁的副本")
	await tap(T("tab.battle"), "回到「戰鬥」分頁")
	bp = lobby._page
	await tap(T("home.stage_list"), "點「選關」")
	await _frames(5)
	await screen("stage_list", "選關列表（每頁 10 關、最佳進度）")
	await tap(T("home.older"), "點「前 10 關」換頁")
	await _frames(3)
	check(_find_with_label(lobby._sheet, T("stage.title", {"n": 54})) != null, "換到前 10 關")
	await tap(T("home.newer"), "點「後 10 關」換回來")
	await _frames(3)
	await tap_node(_find_with_label(lobby._sheet, T("stage.title", {"n": 60})), "選第 60 關（關主關）")
	await _frames(5)
	check(lobby._page.stage == 60, "選關後首頁換成第 60 關", "第 %d 關" % lobby._page.stage)
	await screen("lobby_stage60", "第 60 關（關主關）資訊")

	_section = "武器"
	await tap(T("tab.weapons"), "點下方「武器」分頁")
	var wp = lobby._page
	for cat in WeaponDB.CATEGORIES:
		await tap(T("weaponcat." + String(cat)), "切到「%s」" % T("weaponcat." + String(cat)))
		for id in WeaponDB.ORDER:
			if String(Balance.config()["weapons"][id].get("category", "")) != String(cat):
				continue
			await tap_node(_find_with_label(lobby._page._grid, T(WeaponDB.name_key(id))), "點武器「%s」" % T(WeaponDB.name_key(id)))
			check(wp.view == id and lobby.has_sheet(), "打開「%s」的詳情" % T(WeaponDB.name_key(id)))
			if id == "cannon" or id == "hunter":
				await screen("weapon_detail_" + id, "武器詳情：大圖、介紹、專長、碎片進度、裝上／升級")
			await tap(T("common.close"), "關閉詳情")
		await screen("weapons_" + String(cat), "武器：%s（上方出戰展示台、下方大卡片）" % T("weaponcat." + String(cat)))
	await tap(T("weaponcat.bow"), "回到弓弩")
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.hunter.name")), "點尋寶砲")
	await tap(T("weapons.equip"), "點「裝上」")
	check(pd.selected_weapon() == "hunter", "尋寶砲換成出戰武器")
	await tap(T("common.close"), "關閉詳情")
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.cannon.name")), "點機砲")
	await tap(T("weapons.equip"), "換回機砲")
	var wl: int = pd.weapon_level("cannon")
	var need := Balance.weapon_upgrade_shards("cannon", wl)
	var sh0: int = pd.weapon_shards("cannon")
	await tap(T("lobby.weapon_upgrade", {"need": need}), "點「用碎片升級」")
	check(pd.weapon_level("cannon") == wl + 1 and sh0 - pd.weapon_shards("cannon") == need, "機砲升 1 級、扣碎片", "Lv%d→Lv%d，-%d 碎片" % [wl, pd.weapon_level("cannon"), need])
	pd.profile["weapons"]["cannon"]["shards"] = 0
	lobby.refresh()
	lobby._page._open_detail("cannon")
	await _frames(3)
	var g0: int = pd.gold()
	var wl2: int = pd.weapon_level("cannon")
	var price := Rules.weapon_upgrade_price(pd.profile, "cannon")
	await tap(T("lobby.weapon_upgrade_gold", {"gold": Art.format_price(int(price["gold"])), "n": int(price["missing"])}), "碎片不夠時點「金幣補足」")
	check(pd.weapon_level("cannon") == wl2 + 1 and pd.gold() < g0, "用金幣補足碎片升級", "-%d 金幣" % (g0 - pd.gold()))
	await tap(T("common.close"), "關閉詳情")
	# 0.12 多武器上陣：放兩把副武器
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.hunter.name")), "點尋寶鷹弓")
	await tap(T("weapons.set_sub", {"n": 1}), "點「放副武器 1」")
	check(pd.loadout()[0] == "hunter", "尋寶鷹弓放進副武器 1", str(pd.loadout()))
	await screen("weapon_detail_sub", "武器詳情：設為主武器、放副武器 1／2")
	await tap(T("common.close"), "關閉詳情")
	await tap(T("weaponcat.sword"), "切到刀劍")
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.knives.name")), "點柳葉雙刀")
	await tap(T("weapons.set_sub", {"n": 2}), "點「放副武器 2」")
	check(pd.loadout()[1] == "knives", "柳葉雙刀放進副武器 2", str(pd.loadout()))
	await tap(T("common.close"), "關閉詳情")
	check(Meta.battle_subs(pd.profile).size() == 2, "這場會帶 3 把武器上陣（主＋2 副）", str(Meta.battle_subs(pd.profile)))
	await screen("weapons_loadout", "武器頁：上陣武器（主武器＋兩格副武器）")
	await tap_node(lobby._page._hero.find_child("SubSlot0", true, false), "點副武器 1 的格子")
	check(lobby.has_sheet() and lobby._page.view == "hunter", "打開副武器（尋寶鷹弓）的詳情")
	await tap(T("weapons.unequip_sub"), "點「卸下副武器」")
	check(pd.loadout()[0] == "", "副武器 1 空出來", str(pd.loadout()))
	await tap(T("weapons.set_sub", {"n": 1}), "再點「放副武器 1」放回去")
	await tap(T("weapons.equip"), "把尋寶鷹弓設為主武器")
	check(pd.selected_weapon() == "hunter" and not pd.loadout().has("hunter"), "設為主武器後自動離開副武器格（同一把不會重複）", str(pd.loadout()))
	await tap(T("common.close"), "關閉詳情")
	await tap(T("weaponcat.bow"), "回到弓弩")
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.cannon.name")), "點疾風獵弓")
	await tap(T("weapons.equip"), "疾風獵弓設回主武器")
	await tap(T("common.close"), "關閉詳情")
	await tap_node(_find_with_label(lobby._page._grid, T("weapon.hunter.name")), "點尋寶鷹弓")
	await tap(T("weapons.set_sub", {"n": 1}), "尋寶鷹弓放回副武器 1")
	await tap(T("common.close"), "關閉詳情")
	check(pd.selected_weapon() == "cannon" and pd.loadout() == ["hunter", "knives"], "上陣：疾風獵弓＋尋寶鷹弓＋柳葉雙刀", str(pd.loadout()))

	_section = "商城"
	await tap(T("tab.shop"), "點下方「商城」分頁")
	await screen("shop", "商城：特惠（倒數、刷新、折扣格）")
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
		await tap(T(price_key, {"price": Art.format_price(int(o["price"]))}), "買 %s（%s %d）" % [slot, "金幣" if cur == "gold" else "寶石", int(o["price"])], false, true)
		await _frames(5)
		var after: int = pd.gold() if cur == "gold" else pd.gems()
		check(before - after == int(o["price"]), "扣款正確", "%s -%d" % [cur, before - after])
	var key0 := Meta.shop_key(pd.profile, Rules.today())
	var gm0: int = pd.gems()
	await tap(T("shop.refresh", {"n": Meta.shop_refresh_cost(pd.profile, Rules.today())}), "點「刷新」")
	check(Meta.shop_key(pd.profile, Rules.today()) != key0 and pd.gems() < gm0, "花寶石換一組新商品", "寶石 -%d" % (gm0 - pd.gems()))
	await tap(T("shop.tab_gacha"), "切到「寶箱」")
	gm0 = pd.gems()
	await tap(T("shop.gacha_one", {"n": int(Balance.config()["shop2"]["gacha"]["single"])}), "點「抽 1 次」")
	await _frames(5)
	check(gm0 - pd.gems() == int(Balance.config()["shop2"]["gacha"]["single"]), "抽 1 次扣 60 寶石、顯示開出的東西")
	await _frames(150)
	await screen("shop_gacha", "商城：寶箱抽獎結果")
	await tap(T("shop.tab_limited"), "切到「限時」")
	await screen("shop_limited", "商城：限時禮包")
	var e0 := Meta.energy_now(pd.profile, acc.now_unix())
	await tap(T("shop.price_gems", {"price": 120}), "買體力補給包（120 寶石）")
	check(Meta.energy_now(pd.profile, acc.now_unix()) > e0, "體力增加（可以超過上限）", "%d → %d" % [e0, Meta.energy_now(pd.profile, acc.now_unix())])
	await tap(T("shop.tab_exchange"), "切到「兌換」")
	var t0: int = pd.tickets()
	await tap(T("shop.price_tickets", {"price": 60}), "用 60 挑戰券換寵物蛋")
	check(t0 - pd.tickets() == 60, "挑戰券扣 60")
	await screen("shop_exchange", "商城：兌換（挑戰券）")
	await tap(T("shop.tab_topup"), "切到「儲值」")
	await screen("shop_topup", "商城：儲值（尚未開放）")

	_section = "角色"
	await tap(T("tab.character"), "點下方「角色」分頁")
	var cp = lobby._page
	var gc: int = pd.gold()
	await tap_node(cp._stat_rows["crit"][2], "點「暴擊」的「升級」")
	check(int(pd.character()["crit"]) == 1 and pd.gold() < gc, "暴擊升 1 級、扣金幣")
	await tap_node(cp._amount_btns[10], "點「升 10 級」")
	await tap_node(cp._stat_rows["haste"][2], "點「攻速」的「升 10 級」")
	check(int(pd.character()["haste"]) == 10, "攻速一次升 10 級")
	await tap_node(cp._amount_btns[1], "點「升 1 級」")
	await tap(T("character.collect_count", {"n": 2, "max": 20}), "點「收藏加成」")
	await screen("character_collection", "收藏加成總表")
	check(lobby.has_sheet(), "收藏加成總表打開")
	await tap(T("common.close"), "點「關閉」")
	await tap_node(_find_with_label(lobby._page, T("skin.samurai.name")), "點「武士」造型")
	await screen("character_skin", "角色：造型介紹與加成")
	gm0 = pd.gems()
	await tap(T("character.buy_gems", {"n": 300}), "點「用 300 寶石購買」")
	check((pd.character()["skins"] as Array).has("samurai") and gm0 - pd.gems() == 300, "買到武士造型")
	await tap(T("character.wear"), "點「換上」")
	check(String(pd.character()["skin"]) == "samurai", "穿上武士造型")
	await tap_node(_find_in(lobby._page._body, ">"), "造型第 2 頁（第九階段：共 20 套）")
	check(_find_with_label(lobby._page, T("skin.valkyrie.name")) != null, "第 2 頁看得到女武神")
	await tap_node(_find_with_label(lobby._page, T("skin.valkyrie.name")), "點「女武神」造型")
	await screen("character_skin_p2", "角色：造型第 2 頁（新 10 套歷史戰士）")
	await tap_node(_find_in(lobby._page._body, "<"), "回到造型第 1 頁")
	await tap(T("character.tab_gear"), "切到「裝備」")
	await screen("character_gear", "角色：裝備（4 個部位、背包、合成）")
	var n_gear: int = (pd.profile["gear"]["bag"] as Array).size()
	await tap(T("gear.merge"), "點「3 件合成 1 件更高稀有度」")
	check((pd.profile["gear"]["bag"] as Array).size() == n_gear - 2, "3 件綠手套合成 1 件藍手套", "%d 件 → %d 件" % [n_gear, (pd.profile["gear"]["bag"] as Array).size()])
	await tap(T("character.tab_bag"), "切到「背包」")
	await screen("backpack", "角色：背包（寶箱、寵物蛋）")
	var n0 := int(pd.items().get("chest_common", 0)) + int(pd.items().get("chest_rare", 0)) + int(pd.items().get("chest_epic", 0))
	await tap(T("backpack.open"), "點寶箱「開啟」", false, true)
	await _frames(5)
	var n1 := int(pd.items().get("chest_common", 0)) + int(pd.items().get("chest_rare", 0)) + int(pd.items().get("chest_epic", 0))
	check(n1 == n0 - 1 and not (acc.last_open.get("shards", {}) as Dictionary).is_empty(), "寶箱少 1 個、開出碎片", str(acc.last_open))

	_section = "寵物"
	await tap(T("tab.pets"), "點下方「寵物」分頁")
	var eggs0 := int(pd.items().get("egg_common", 0))
	await tap(T("pets.hatch"), "點寵物蛋「孵化」", false, true)
	await _frames(5)
	var owned: Dictionary = pd.profile["pets"]["owned"]
	check(int(pd.items().get("egg_common", 0)) == eggs0 - 1 and owned.size() >= 1, "孵出寵物、自動放進出戰位置", str(owned.keys()))
	await screen("hatch_popup", "孵蛋：獲得新寵物")
	await _close_popup()
	await _frames(5)
	await screen("pet_detail", "寵物詳情（能力、升級、升星、出戰位置）")
	var pid := String(owned.keys()[0])
	var plv := int(owned[pid]["level"])
	await tap(T("pets.level_up", {"cost": Art.format_price(Meta.pet_level_cost(plv))}), "點「升級」")
	check(int(owned[pid]["level"]) == plv + 1, "寵物升 1 級")
	await tap(T("common.close"), "關閉寵物詳情")
	await screen("pets", "寵物：出戰舞台（兩隻放大）、孵蛋、16 隻圖鑑大卡片")

	_section = "活動：副本、挑戰大廳、每日挑戰"
	await tap(T("tab.events"), "點下方「活動」分頁")
	await screen("events_dungeons", "活動：副本（金幣、碎片、寵物蛋、裝備）")
	pd.profile["turret_level"] = 70  # 副本、挑戰關有特殊機制，砲台調高讓機器人穩定過關
	var gd0: int = pd.gold()
	await tap(T("dungeon.start"), "點金幣副本「挑戰」", false, true)
	var battle := await _wait_scene("Battle", null, 1200)
	check(battle != null and flow.battle_mode == "dungeon", "進到金幣副本")
	await play(battle)
	await screen("dungeon_result", "副本結算（進度與獎勵）", overlay_text(battle).replace("\n", "／"))
	check(pd.gold() > gd0 and Meta.dungeons_left(pd.profile, "gold", Rules.today()) == 1, "副本金幣入帳、今天剩 1 次", "金幣 +%d" % (pd.gold() - gd0))
	await tap(T("battle.lobby"), "回大廳")
	lobby = await _wait_scene("Lobby", null, 1200)
	await tap(T("tab.events"), "點「活動」")
	await tap(T("events.tab_hall"), "切到「挑戰大廳」")
	await screen("events_hall", "挑戰大廳：4 個難度、本週最佳、20～100% 領獎")
	await tap(T("hall.start"), "點「入門」的「挑戰」", false, true)
	battle = await _wait_scene("Battle", null, 1200)
	check(battle != null and flow.battle_mode == "hall", "進到挑戰大廳")
	await play(battle)
	var best := int(Meta.hall_state(pd.profile, Meta.week_of(Rules.today()))["best"].get("t1", 0))
	check(best >= 20, "記錄本週最佳進度", "%d%%" % best)
	await tap(T("battle.lobby"), "回大廳")
	lobby = await _wait_scene("Lobby", null, 1200)
	await tap(T("tab.events"), "點「活動」")
	await tap(T("events.tab_hall"), "切到「挑戰大廳」")
	var tk0: int = pd.tickets()
	await tap("20%", "領 20% 獎勵", false, true)
	check(pd.tickets() - tk0 == 10, "挑戰券 +10")
	await tap(T("events.tab_daily"), "切到「每日挑戰」")
	await screen("events", "活動：每日挑戰")
	var info: Dictionary = pd.challenge_today()
	var gems0: int = pd.gems()
	await tap(T("challenge.start"), "點「開始挑戰」")
	battle = await _wait_scene("Battle", null, 1200)
	check(battle != null and not flow.battle_challenge.is_empty(), "進到每日挑戰戰鬥")
	for i in 60 * 5:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			break
	await screen("challenge_battle", "每日挑戰戰鬥（今天的特殊機制、寵物一起打）")
	await play(battle)
	check(battle.is_cleared() and pd.gems() - gems0 == int(info["rewards"]["gems"]), "通過挑戰、寶石入帳", "寶石 +%d" % (pd.gems() - gems0))
	await screen("challenge_result", "每日挑戰結算")
	await tap(T("battle.lobby"), "回大廳")
	lobby = await _wait_scene("Lobby", null, 1200)

	_section = "中期關卡戰鬥"
	pd.profile["turret_level"] = 41
	var e1 := Meta.energy_now(pd.profile, acc.now_unix())
	lobby._page.stage = 61
	lobby._page.refresh()
	await screen("lobby_stage61", "第 61 關資訊（體力 5）")
	await tap_node(lobby._page._start, "開始戰鬥第 61 關")
	battle = await _wait_scene("Battle", null, 1200)
	check(Meta.energy_now(pd.profile, acc.now_unix()) == e1 - 5, "開戰扣 5 體力", "%d → %d" % [e1, Meta.energy_now(pd.profile, acc.now_unix())])
	check(battle.weapon_ids() == ["cannon", "hunter", "knives"], "主武器和兩把副武器一起上陣", str(battle.weapon_ids()))
	check(battle.hud._remain_label.text.begins_with(T("battle.progress", {"pct": 0}).substr(0, 2)), "上方只顯示關卡、難度、消滅進度", battle.hud._remain_label.text)
	await tap_node(battle.hud.speed_button(), "點左上的加速按鈕")
	check(Engine.time_scale == 2.0 and root.get_node("Settings").battle_speed == 2, "戰鬥加速成 2 倍，按鈕寫「倍速 ×2」", btn_text(battle.hud.speed_button()))
	await tap_node(battle.hud.speed_button(), "再點一次")
	check(Engine.time_scale == 3.0 and btn_text(battle.hud.speed_button()) == T("battle.speed_x", {"n": 3}), "加速成 3 倍")
	await screen("battle_speed3", "加速 3 倍（左上暫停鍵下面的按鈕）")
	await tap_node(battle.hud.speed_button(), "再點一次回到原速")
	check(Engine.time_scale == 1.0 and root.get_node("Settings").battle_speed == 1 and btn_text(battle.hud.speed_button()) == T("battle.speed_normal"), "回到原速（下次開戰會記住選擇）")
	var multi_shot := false
	# 至少打 12 秒；還沒開到寶箱就繼續打（最多 40 秒），一定要驗到三把武器的三選一
	for i in 60 * 40:
		if multi_shot and i >= 60 * 12:
			break
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			if not multi_shot:
				multi_shot = true
				for k in 40:
					await process_frame
				var ws: Array = []
				for o in battle.picker._options:
					ws.append(String(o["weapon"]))
				check(ws.size() == 3 and ws.has("cannon") and ws.has("hunter") and ws.has("knives"), "寶箱三張卡各強化一把上陣武器", str(ws))
				await screen("card_pick_multi", "三把武器上陣時的寶箱三選一：中間圓形是那張卡強化的武器")
				var pick_i: int = TestBot.pick(battle.picker._options, battle.skill_levels)
				var pw := String(battle.picker._options[pick_i]["weapon"])
				var pick_id := String(battle.picker._options[pick_i]["id"])
				var before := int((battle.skill_levels.get(pw, {}) as Dictionary).get(pick_id, 0))
				var cards: Array = []
				for c in battle.picker._cards_box.get_children():
					if c is Button and not c.is_queued_for_deletion():
						cards.append(c)
				await tap_node(cards[pick_i], "點選一張卡")
				if battle.picker.visible:
					battle.picker.choose(pick_i)
				check(int((battle.skill_levels.get(pw, {}) as Dictionary).get(pick_id, 0)) == before + 1, "選的卡只強化那把武器", "%s：%s" % [pw, pick_id])
				continue
			battle.picker.choose(TestBot.pick(battle.picker._options, battle.skill_levels))
	check(multi_shot, "這場有開到寶箱、驗過三把武器的三選一")
	await screen("battle_s61", "第 61 關戰鬥中（指揮官兩旁是副武器，下方是每把武器拿到的卡）")
	await _leave_battle(battle)
	lobby = await _wait_scene("Lobby", null, 1200)
	pd.profile["turret_level"] = 70
	lobby._page._on_difficulty("hard")
	lobby._page.stage = 20
	lobby._page.refresh()
	await tap_node(lobby._page._start, "開始戰鬥困難第 20 關（關主）")
	battle = await _wait_scene("Battle", null, 1200)
	for i in 60 * 8:
		TestBot.steer(battle)
		await physics_frame
		if battle.picker.visible:
			battle.picker.choose(TestBot.pick(battle.picker._options, battle.skill_levels))
	await screen("battle_boss", "困難第 20 關：關主戰")
	await _leave_battle(battle)
	lobby = await _wait_scene("Lobby", null, 1200)
	pd.profile["turret_level"] = 41

	_section = "設定"
	var s := root.get_node("Settings")
	s.sfx_volume = 1.0  # 之前跑過的審查可能把音量存成 50%，先還原，「50%」按鈕才會是可以按的
	await tap(T("lobby.settings"), "點首頁右側的「設定」圖示")
	await screen("settings", "設定")
	await tap_node(_find_in(lobby._sheet, "50"), "音效點「50%」")
	check(is_equal_approx(s.sfx_volume, 0.5), "音效音量變 50%")
	var shake0: bool = s.screen_shake
	var toggles: Array = []
	_buttons(lobby._sheet, toggles)
	for b in toggles:
		if btn_text(b) == (T("settings.on") if shake0 else T("settings.off")) and b.get_global_rect().position.y < 640 and b.get_global_rect().position.y > 530:
			await tap_node(b, "畫面震動點「開／關」")
			break
	check(s.screen_shake != shake0, "畫面震動切換")
	await tap_node(_find_in(lobby._sheet, String(i18n.locale_info()["native"])), "點「語言」右邊的按鈕")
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
	await tap(T("tab.battle"), "點下方「戰鬥」分頁")
	await tap(T("lobby.social"), "點「社交」")
	await _frames(5)
	check(_has_label(lobby, T("common.need_online")), "沒連伺服器時顯示斷線圖和重新連線")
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
	await tap(T("lobby.settings"), "點首頁右側的「設定」圖示")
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
	await tap(T("tab.events"), "點下方「活動」分頁")
	await tap(T("events.tab_raid"), "切到「團隊討伐」")
	await _wait_until(func() -> bool: return _find(T("raid.start_party", {"n": 2})) != null, 8000)
	await screen("raid_start", "活動：可以開始隊伍討伐")
	await tap(T("raid.start_party", {"n": 2}), "點「開始隊伍討伐」")
	var got_card := await _wait_until(func() -> bool: return not lobby.busy and (acc.social.get("raids", []) as Array).size() > 0 \
		and _find(T("raid.fight")) != null, 10000)
	await screen("raid_card", "討伐卡：巨獸血量、剩餘時間、次數")
	if not check(got_card, "討伐開始，出現討伐卡"):
		return
	var raid0: Dictionary = acc.social["raids"][0]
	await tap(T("raid.fight"), "點討伐卡上的「出擊」")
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
	await tap(T("tab.battle"), "點下方「戰鬥」分頁")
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
