extends SceneTree
## 全遊戲逐頁逐動作拍照（REN 2026-12-24：每一頁、每個動作都拍一張，看字太多、破圖、沒置中、特效沒出現）。
##
## 和 ui_tour.gd（固定 74 張）、ui_audit.gd（驗功能）不同：這支照「頁面 × 存檔狀態」和「每個動作連拍」走，
## 每張都記標題、分類，並順便量版面：字被縮小、字太長、超出畫面、缺圖。結果寫在 out/manifest_<part>.json。
##
##   xvfb-run -a -s "-screen 0 1080x1920x24" godot --path . --resolution 1080x1920 --rendering-driver opengl3 --fixed-fps 60 \
##       --script res://tools/testing/visual_review.gd -- part=new out=/tmp/review [only=開頭,開頭]
##
## part：boot（啟動、登入、讀取）、new（新帳號）、mid（中期）、late（後期全滿）、broke（沒錢沒體力）、grow（養成動作連拍）、
##       revive（失敗復活）、shop（購買、抽獎、領獎連拍）、battle（戰鬥動作）、weapons（50 把武器命中）、skills（主動技能）、pets（寵物技能）、
##       kinds（怪物、關主、副本、巨獸）、cards（每種卡）、stages（第 from～to 關的大廳、讀取、詳情、戰鬥）、online（要先開 server/app.py 並設 EARTH_DEFENSE_SERVER）、popups（獲得彈窗）。

var out := "/tmp/review"
var part := "new"
var only := ""
var from_i := 0
var to_i := 9999
var log_list: Array = []
var pd
var acc
var flow
var st
var i18n
var lobby


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).split("=", true, 1)
		if kv.size() < 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"part": part = kv[1]
			"only": only = kv[1]
			"from": from_i = int(kv[1])
			"to": to_i = int(kv[1])
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	pd = root.get_node("PlayerData")
	acc = root.get_node("AccountService")
	flow = root.get_node("GameFlow")
	st = root.get_node("Settings")
	i18n = root.get_node("I18n")
	i18n.set_locale("zh_TW")
	pd.persist = false
	pd.reset()
	match part:
		"boot": await _boot()
		"new": await _new()
		"mid": await _pages("mid", "中期")
		"late": await _pages("late", "後期全滿")
		"broke": await _broke()
		"grow": await _grow()
		"shop": await _shop()
		"popups": await _popups()
		"battle": await _battle()
		"clear": await _clear()
		"weapons": await _weapons()
		"skills": await _skills()
		"pets": await _pets()
		"kinds": await _kinds()
		"cards": await _cards()
		"stages": await _stages()
		"revive": await _revive()
		"online": await _online()
	var f := FileAccess.open("%s/manifest_%s%s.json" % [out, part, "" if from_i == 0 else "_%d" % from_i], FileAccess.WRITE)
	f.store_string(JSON.stringify(log_list, " "))
	f.close()
	print("[review] DONE ", part, " ", log_list.size())
	quit()


# --- 工具 -------------------------------------------------------------------

func T(key: String, params := {}) -> String:
	return i18n.t(key, params)


## 這些元件的腳本會用到自動載入的單例，測試腳本編譯時單例還沒註冊，所以用檔名認。
static func is_script(n: Node, file: String) -> bool:
	return n.get_script() != null and String(n.get_script().resource_path).ends_with(file)


func fr(n: int) -> void:
	for i in n:
		await process_frame


func want(id: String) -> bool:
	if only == "":
		return true
	for o in only.split(","):
		if id.begins_with(o):
			return true
	return false


## 拍一張。kind：page（頁面或彈窗）、state（同一頁的不同狀態）、action（動作後）、fx（特效連拍）。
func shot(id: String, title: String, kind := "page", wait := 14, crop := Rect2()) -> void:
	if not want(id):
		return
	await fr(wait)
	var was := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = true
	if not was:
		await fr(2)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if crop.size.x > 0.0:
		var r := Rect2i(crop)
		r.position.x = clampi(r.position.x, 0, 1080 - r.size.x)
		r.position.y = clampi(r.position.y, 0, 1920 - r.size.y)
		img = img.get_region(r)
	img.save_png("%s/%s.png" % [out, id])
	RenderingServer.render_loop_enabled = was
	log_list.append({"id": id, "title": title, "kind": kind, "part": part, "lint": _lint() if crop.size.x <= 0.0 else []})
	print("[shot] ", id)


## 連拍：做完動作後在這幾個影格（60 格＝1 秒）各拍一張，看特效有沒有出現。
func burst(id: String, title: String, frames: Array) -> void:
	var at := 0
	for k in frames.size():
		var f := int(frames[k])
		await shot("%s_%d" % [id, k + 1], "%s（%.2f 秒）" % [title, f / 60.0], "fx", maxi(0, f - at))
		at = f


func _btns(node: Node, list: Array) -> void:
	for c in node.get_children():
		if c is Button and not c.is_queued_for_deletion() and (c as Button).is_visible_in_tree():
			list.append(c)
		_btns(c, list)


static func btn_text(b: Button) -> String:
	var l := b.get_node_or_null("Text") as Label
	var t := l.text if l else b.text
	return t if t != "" else b.accessibility_name


func find_btn(text: String, host: Node = null, contains := false) -> Button:
	var all: Array = []
	_btns(host if host else root, all)
	for b in all:
		var t := btn_text(b)
		if t == text or (contains and t.find(text) >= 0):
			return b
	return null


## 用真的點擊按按鈕（按下、放開），沒收到就記一筆問題。
func tap(b: Button, what := "") -> void:
	if b == null or not is_instance_valid(b):
		log_list.append({"id": "tap", "title": what, "kind": "miss", "part": part, "lint": ["找不到按鈕：" + what]})
		print("[miss] ", what)
		return
	if b.disabled:
		log_list.append({"id": "tap", "title": what, "kind": "miss", "part": part, "lint": ["按鈕停用：" + what]})
		print("[disabled] ", what)
		return
	var fired := [false]
	var cb := func() -> void: fired[0] = true
	b.pressed.connect(cb, CONNECT_ONE_SHOT)
	await tap_at(b.get_global_rect().get_center())
	if not fired[0]:
		log_list.append({"id": "tap", "title": what, "kind": "miss", "part": part, "lint": ["按了沒反應：" + what]})
		print("[nofire] ", what)


func tap_at(p: Vector2) -> void:
	var pos: Vector2 = root.get_final_transform() * p
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await process_frame


func popup() -> Node:
	for c in root.find_children("*", "", true, false):
		if c is RewardPopup and not c.is_queued_for_deletion():
			return c
	return null


func close_popup() -> void:
	for i in 5:
		if popup() == null:
			return
		await tap_at(Vector2(540, 1820))
		await fr(3)


func close_info() -> void:
	for c in root.find_children("*", "", true, false):
		if is_script(c, "info_popup.gd"):
			c.get_parent().queue_free()
	await fr(2)


## 版面量測：只看最上面那一層（整頁視窗或彈窗蓋住的不算）。
func _lint() -> Array:
	var items: Array = []
	_walk(root, items, 1.0)
	var bad: Array = []
	for o in items:
		if o["covered"]:
			continue
		var t := String(o["t"])
		if o["kind"] == "icon":
			bad.append("缺圖 " + t)
			continue
		var r: Rect2 = o["r"]
		if float(o["fs"]) < 26.0:
			bad.append("字太小 %.0f「%s」" % [o["fs"], t.left(16)])
		elif float(o["fs"]) < float(o["base"]) * 0.8:
			bad.append("字被縮小 %d→%.0f「%s」" % [o["base"], o["fs"], t.left(16)])
		if r.position.x < -2 or r.end.x > 1082 or r.position.y < -2 or r.end.y > 1922:
			bad.append("超出畫面「%s」" % t.left(16))
		for line in t.split("\n"):
			if line.length() > 14:
				bad.append("字太長 %d「%s」" % [line.length(), line])
		if int(o["vis"]) < int(o["lines"]):
			bad.append("字被切掉「%s」" % t.left(16))
	return bad


func _walk(n: Node, items: Array, alpha: float) -> void:
	if n is CanvasItem:
		if not (n as CanvasItem).visible:
			return
		alpha *= (n as CanvasItem).modulate.a
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	if n is Control:
		var c := n as Control
		var r := c.get_global_rect()
		if c.mouse_filter == Control.MOUSE_FILTER_STOP and r.size.x >= 1000 and r.size.y >= 1700 and not (n is Button):
			for o in items:
				o["covered"] = true
		if n is Label and (n as Label).text.strip_edges() != "" and alpha > 0.05:
			var l := n as Label
			items.append({"kind": "text", "t": l.text, "base": l.get_theme_font_size("font_size"), "fs": l.get_rendered_font_size() * l.get_global_transform().get_scale().x,
				"r": _text_rect(l), "lines": l.get_line_count(), "vis": l.get_visible_line_count(), "covered": false})
		elif n is IconView and Art.texture((n as IconView).art_id) == null and (n as IconView).art_id != "":
			items.append({"kind": "icon", "t": (n as IconView).art_id, "covered": false})
	for ch in n.get_children():
		_walk(ch, items, alpha)


func _text_rect(l: Label) -> Rect2:
	var r := l.get_global_rect()
	var sc := l.get_global_transform().get_scale().x
	var w := 0.0
	for line in l.text.split("\n"):
		w = maxf(w, l.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_rendered_font_size()).x * sc)
	w = minf(w, r.size.x)
	var x := r.position.x
	if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) * 0.5
	elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	return Rect2(x, r.get_center().y - 10, w, 20)


# --- 存檔 -------------------------------------------------------------------

func save_new() -> void:
	pd.reset()
	pd.create_local("新玩家")
	st.tutorial = []
	acc.logged_in = true
	acc.mode = "dev"


func save_mid() -> void:
	pd.reset()
	pd.create_local("測試員")
	var p: Dictionary = pd.profile
	seed(7)
	p["progress"] = {"normal": 63, "hard": 21, "hell": 0}
	p["turret_level"] = 41
	p["gold"] = 128500
	p["gems"] = 5185
	p["tickets"] = 900
	for w in p["weapons"]:
		if Balance.weapon_unlock_stage(w) <= 63:
			p["weapons"][w] = {"level": 3, "shards": 5}
	p["weapons"]["cannon"] = {"level": 5, "shards": 60}
	p["selected_weapon"] = "cannon"
	Meta.ensure(p)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	p["items"] = {"egg_rare": 6}
	for k in 6:
		Meta.hatch(p, "egg_rare", rng, Rules.today())
	p["items"] = {"chest_common": 3, "chest_rare": 1, "chest_epic": 1, "egg_common": 2, "egg_rare": 1, "gear_box": 2, "gear_box_epic": 1}
	for i in [0, 1, 0]:
		Meta.learn_skill(p, "thunder", i)
	Meta.set_active_skill(p, "thunder")
	for slot in ["helmet", "armor", "gloves", "gloves", "gloves"]:
		Meta.gear_add(p, slot, "green")
	Meta.gear_add(p, "boots", "purple")["level"] = 5
	Meta.gear_add(p, "armor", "gold")["level"] = 3
	p["stage_best"] = {"64": 60, "63": 100}
	p["stage_claims"] = {"64": [25]}
	p["loadout"] = ["arc", "hunter"]
	acc.logged_in = true
	acc.mode = "dev"
	_tips_seen()


func _tips_seen() -> void:
	for t in ["lobby_start", "lobby_upgrade", "lobby_missions", "lobby_weapons", "lobby_events", "battle_basics"]:
		st.mark_tutorial(t)


## 後期：全部打完、全部滿級、超長數字。
func save_late() -> void:
	save_mid()
	pd.profile["nickname"] = "地球最強的守護者指揮官"
	var p: Dictionary = pd.profile
	p["progress"] = {"normal": 200, "hard": 200, "hell": 199}
	p["turret_level"] = Balance.turret_level_max()
	p["gold"] = 987654321
	p["gems"] = 1234567
	p["tickets"] = 98765
	for w in p["weapons"]:
		p["weapons"][w] = {"level": Balance.weapon_level_max(), "shards": 999}
	p["character"]["crit"] = Balance.training_max()
	p["character"]["haste"] = Balance.training_max()
	p["character"]["skins"] = (Balance.config()["skins"] as Dictionary).keys()
	for id in Meta.pet_ids():
		p["pets"]["owned"][id] = {"level": int(Balance.config()["pets"]["level_max"]), "star": int(Balance.config()["pets"]["star_max"]), "copies": 99}
	p["loadout"] = ["zantetsu", "glacier"]
	for e in Balance.elements():
		for i in [0, 0, 0, 1, 2, 2, 2, 3, 3, 4, 4, 5]:
			Meta.learn_skill(p, e, i)
	p["gear"] = {"next_id": 1, "bag": [], "equipped": {}}
	for slot in ["helmet", "armor", "gloves", "boots"]:
		var it := Meta.gear_add(p, slot, "gold")
		it["level"] = Meta.gear_level_max("gold")
		p["gear"]["equipped"][slot] = int(it["uid"])
	p["shop2"] = {"pulls": 9999, "day": Rules.today(), "week": Meta.week_of(Rules.today()), "limited": ["l1", "l2", "l3"], "refills": 99}
	p["items"] = {"chest_common": 999, "chest_rare": 999, "chest_epic": 999, "egg_common": 999, "egg_rare": 999, "gear_box": 999, "gear_box_epic": 999}


func open_lobby() -> void:
	change_scene_to_file("res://scenes/lobby.tscn")
	await fr(30)
	lobby = current_scene


# --- 啟動、登入、讀取 -------------------------------------------------------

func _boot() -> void:
	# 引擎的啟動圖（還沒跑程式前），用同樣的縮放方式排出來
	var bg := ColorRect.new()
	bg.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	bg.size = Vector2(1080, 1920)
	root.add_child(bg)
	var tr := TextureRect.new()
	tr.texture = load(ProjectSettings.get_setting("application/boot_splash/image"))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size = Vector2(1080, 1920)
	bg.add_child(tr)
	await shot("boot_01_splash", "遊戲啟動圖（登入前）")
	bg.queue_free()
	change_scene_to_file("res://scenes/login.tscn")
	await fr(20)
	await shot("boot_02_login", "登入頁")
	var login := current_scene
	await tap(find_btn(i18n.locale_info()["native"]), "語言")
	await shot("boot_03_language", "登入頁：語言選單")
	await tap(find_btn(T("common.close")), "關閉語言")
	await tap(find_btn(T("login.google")), "Google 登入")
	await shot("boot_04_google", "登入頁：按 Google 登入（這個平台不能用）", "action")
	(login._name_edit as LineEdit).text = "一二三四五六七八九十十二"
	login._status.text = T("login.signing_in")
	await shot("boot_05_signing", "登入頁：12 個字的名字、登入中", "state")
	login._status.text = ""
	await tap(find_btn(T("login.start")), "開始遊戲")
	await burst("boot_06_to_lobby", "開始遊戲 → 讀取 → 大廳", [2, 20, 40, 62, 90])
	for job in [["battle", {"stage": 1, "difficulty": "normal"}, "讀取：第 1 關"], ["battle", {"stage": 80, "difficulty": "hard"}, "讀取：困難第 80 關（關主）"], ["battle", {"stage": 200, "difficulty": "hell"}, "讀取：地獄第 200 關"], ["lobby", {}, "讀取：回大廳"], ["login", {}, "讀取：回登入"]]:
		var s = load("res://scripts/ui/loading_screen.gd").new()
		s.setup(String(job[0]), job[1])
		var layer := CanvasLayer.new()
		layer.layer = 50
		root.add_child(layer)
		layer.add_child(s)
		s.progress = 0.55
		await shot("boot_07_loading_%s_%d" % [job[0], int((job[1] as Dictionary).get("stage", 0))], String(job[2]), "page", 40)
		layer.queue_free()
		await fr(2)


# --- 頁面 -------------------------------------------------------------------

func _new() -> void:
	save_new()
	await open_lobby()
	await shot("new_01_lobby", "新帳號大廳（手指提示）")
	await _all_pages("new", "新帳號")
	# 新手提示：每一種手指提示
	for job in [[1, "過第 1 關：提示升級"], [2, "過第 2 關：提示任務"], [3, "過第 3 關：提示武器"], [5, "過第 5 關：提示活動"]]:
		save_new()
		pd.profile["progress"]["normal"] = int(job[0])
		pd.profile["gold"] = 300
		pd.profile["weapons"]["scatter"] = {"level": 1, "shards": 0}
		var ids := ["lobby_start", "lobby_upgrade", "lobby_missions", "lobby_weapons", "lobby_events"]
		for k in ids.size():
			if k < {1: 1, 2: 2, 3: 3, 5: 4}[int(job[0])]:
				st.tutorial.append(ids[k])
		await open_lobby()
		await shot("new_tip_%d" % int(job[0]), "大廳新手提示：%s" % job[1], "state")


func _broke() -> void:
	save_mid()
	pd.profile["gold"] = 0
	pd.profile["gems"] = 0
	pd.profile["tickets"] = 0
	pd.profile["items"] = {}
	pd.profile["energy"] = {"value": 0, "at": acc.now_unix()}
	pd.profile["pets"] = {"owned": {}, "slots": ["", ""]}
	pd.profile["gear"] = {"next_id": 1, "bag": [], "equipped": {}}
	pd.profile["skills"] = {}
	pd.profile["loadout"] = ["", ""]
	Meta.ensure(pd.profile)
	await open_lobby()
	await _all_pages("broke", "沒錢沒體力")
	lobby.show_tab("battle")
	await fr(5)
	await tap(lobby._page._start, "體力不足按開始戰鬥")
	await shot("broke_90_no_energy", "體力 0 按「開始戰鬥」：跳出補充體力", "action")
	lobby.close_sheet()
	# 離線：畫面顯示什麼
	acc.mode = "offline"
	lobby.show_tab("battle")
	await shot("broke_91_offline_lobby", "斷線時的大廳（沒過的關不能打）", "state")
	lobby.show_error("offline")
	await shot("broke_92_error", "斷線錯誤訊息", "state")
	for s in ["dungeons", "daily"]:
		lobby.show_tab("events")
		lobby._page.sub = s
		lobby._page.refresh()
		await shot("broke_93_offline_" + s, "斷線時的活動：" + s, "state")
	acc.mode = "dev"
	# 每一種錯誤訊息都放得下嗎
	lobby.show_tab("battle")
	for code in ["not_enough_energy", "not_enough_gold", "not_enough_gems", "offline_new_stage", "google_unavailable", "server"]:
		lobby.show_error(code)
		await shot("broke_94_err_" + code, "錯誤訊息：" + code, "state", 4)


func _pages(tag: String, name: String) -> void:
	if tag == "late":
		save_late()
	else:
		save_mid()
	await open_lobby()
	await _all_pages(tag, name)


func info_buttons(host: Node, id: String, title: String) -> void:
	var k := 0
	var all: Array = []
	_btns(host, all)
	for b in all:
		var is_info := false
		for c in b.get_children():
			if c is IconView and (c as IconView).art_id == "ui_info":
				is_info = true
		if is_info:
			await tap(b, title + "的 i")
			await shot("%s_i%d" % [id, k], title + "：「i」說明")
			await close_info()
			k += 1


## 大廳的每一頁、每個分頁、每個整頁視窗。
func _all_pages(tag: String, name: String) -> void:
	lobby.show_tab("battle")
	var bp = lobby._page
	await shot(tag + "_10_home", name + "：首頁")
	await tap(bp._diff_pill, "難度")
	await shot(tag + "_11_diff", name + "：難度選單")
	bp._set_diff_menu(false)
	for d in ["hard", "hell"]:
		if pd.max_playable_stage(d) >= 1:
			bp._on_difficulty(d)
			await shot(tag + "_12_home_" + d, name + "：首頁（%s）" % T("difficulty." + d), "state")
	bp._on_difficulty("normal")
	await tap(bp._details_btn, "詳情")
	await shot(tag + "_13_details", name + "：關卡詳情")
	lobby.close_sheet()
	if tag == "mid" or tag == "late":
		for s in ([10, 20, 30, 45, 60] if tag == "mid" else [81, 100, 120, 137, 150, 164, 180, 200]):
			bp.stage = s
			bp.refresh()
			await shot("%s_14_home_s%03d" % [tag, s], name + "：首頁第 %d 關" % s, "state", 20)
			bp._open_details()
			await shot("%s_14_details_s%03d" % [tag, s], name + "：第 %d 關詳情" % s, "state")
			lobby.close_sheet()
	bp._open_stage_list()
	await shot(tag + "_15_stage_list", name + "：選關")
	lobby.close_sheet()
	lobby.open_energy()
	await shot(tag + "_16_energy", name + "：補充體力")
	await info_buttons(lobby._sheet, tag + "_16_energy", name + "：補充體力")
	lobby.close_sheet()
	lobby.open_settings()
	await shot(tag + "_17_settings", name + "：設定")
	if tag == "mid":
		lobby._confirm_delete(1)
		await shot("mid_18_delete1", "刪除帳號第一次確認")
		lobby._confirm_delete(2)
		await shot("mid_18_delete2", "刪除帳號第二次確認")
		lobby.close_sheet()
		lobby.handle_back()
		await shot("mid_19_quit", "離開遊戲確認（手機返回鍵）")
	lobby.close_sheet()
	lobby.open_missions()
	await fr(8)
	await shot(tag + "_20_missions", name + "：每日任務")
	lobby._sheet.tab = "achievements"
	lobby._sheet._redraw()
	await shot(tag + "_21_achievements", name + "：成就")
	lobby.close_sheet()
	if tag == "new" or tag == "mid":
		lobby.open_mail()
		await shot(tag + "_22_mail_off", name + "：信箱（沒連線）")
		lobby.close_sheet()
		lobby.open_social()
		await shot(tag + "_23_social_off", name + "：社交（沒連線）")
		lobby.close_sheet()
		lobby.open_ranking()
		await shot(tag + "_24_ranking_off", name + "：排行榜（沒連線）")
		lobby.close_sheet()
	for s in ["deals", "gacha", "limited", "exchange", "topup"]:
		lobby.open_shop(s)
		await shot(tag + "_30_shop_" + s, name + "：商城 " + T("shop.tab_" + s))
		await info_buttons(lobby._page, tag + "_30_shop_" + s, name + "：商城 " + T("shop.tab_" + s))
	lobby.show_tab("character")
	var cp = lobby._page
	for t in ["skins", "skills", "gear", "bag"]:
		cp.tab = t
		cp.refresh()
		await shot(tag + "_40_char_" + t, name + "：角色 " + T("character.tab_" + t))
	if tag == "mid" or tag == "late":
		cp.tab = "skins"
		cp._skin_page = 1
		cp.refresh()
		await shot(tag + "_41_skins_p2", name + "：造型第 2 頁")
	lobby.open_skill_tree()
	await shot(tag + "_42_tree", name + "：技能樹", "page", 20)
	var tree = lobby._sheet
	for i in 6:
		tree.sel_element = ["fire", "water", "wind", "thunder", "earth", "thunder"][i]
		tree.sel_node = i
		tree._rebuild()
		await shot("%s_42_tree_n%d" % [tag, i], name + "：技能樹第 %d 格說明" % (i + 1), "state")
	lobby.close_sheet()
	lobby.show_tab("pets")
	await shot(tag + "_50_pets", name + "：寵物")
	var pp = lobby._page
	var owned: Dictionary = pd.profile["pets"]["owned"]
	var ids: Array = Meta.pet_ids()
	var shown := {"own": false, "lock": false}
	for id in ids:
		var k := "own" if owned.has(id) else "lock"
		if (tag == "late" and k == "own") or not shown[k]:
			shown[k] = true
			pp._open_detail(id)
			await shot("%s_51_pet_%s" % [tag, id], name + "：寵物詳情 " + T("pet.%s.name" % id) + ("" if k == "own" else "（未擁有）"))
	lobby.close_sheet()
	lobby.show_tab("weapons")
	var wp = lobby._page
	for c in WeaponDB.CATEGORIES:
		wp._on_category(c)
		await shot("%s_60_weapons_%s" % [tag, c], name + "：武器 " + T("weaponcat." + String(c)))
	var n := 0
	for id in WeaponDB.ORDER:
		n += 1
		if tag == "late" or (tag == "mid" and n % 8 == 1) or (tag != "mid" and n in [1, 2, 30]):
			wp._open_detail(id)
			await shot("%s_61_weapon_%s" % [tag, id], name + "：武器詳情 " + T(WeaponDB.name_key(id)), "page", 8)
			if n == 1 or id == "iaido":  # iaido 的說明最長
				await info_buttons(lobby._sheet, "%s_61_weapon_%s" % [tag, id], name + "：武器詳情")
	lobby.close_sheet()
	lobby.show_tab("events")
	var ep = lobby._page
	for s in ["dungeons", "hall", "daily", "raid"]:
		ep.sub = s
		ep.refresh()
		await shot(tag + "_70_events_" + s, name + "：活動 " + T("events.tab_" + s))
		if tag == "mid":
			await info_buttons(ep, tag + "_70_events_" + s, name + "：活動 " + T("events.tab_" + s))


# --- 養成動作（按下去之後有沒有回饋） ----------------------------------------

func _grow() -> void:
	save_mid()
	pd.profile["gold"] = 9000000
	pd.profile["progress"]["normal"] = 90
	await open_lobby()
	lobby.show_tab("character")
	var cp = lobby._page
	await fr(6)
	for stat in ["attack", "crit", "haste"]:
		await tap(cp._stat_rows[stat][2], "升級 " + stat)
		await burst("grow_01_stat_" + stat, "角色：升級 " + stat, [2, 12, 30])
	await fr(20)
	cp.view_skin = "samurai"
	cp.refresh()
	await shot("grow_02_skin_view", "造型：看武士（可以買）", "state")
	await tap(find_btn(T("character.buy_gems", {"n": int(Balance.config()["skins"]["samurai"]["price"]["gems"])})), "買武士")
	await burst("grow_03_skin_buy", "造型：買下武士", [3, 25, 60])
	await close_popup()
	await tap(find_btn(T("character.wear"), cp._body), "換上武士")
	await burst("grow_04_skin_wear", "造型：換上武士", [3, 25])
	cp.view_skin = "ninja"
	cp.refresh()
	await shot("grow_05_skin_ticket", "造型：挑戰券換的造型", "state")
	# 技能樹
	lobby.open_skill_tree()
	await fr(12)
	var tree = lobby._sheet
	tree.sel_element = "fire"
	tree.sel_node = 0
	tree._rebuild()
	await fr(3)
	await tap(tree._detail.find_child("Learn", true, false), "學習火焰武器")
	await burst("grow_06_learn", "技能樹：學習一格", [3, 20, 45])
	tree.sel_node = 1
	tree._rebuild()
	await fr(3)
	await tap(tree._detail.find_child("Learn", true, false), "學習烈焰彈")
	await burst("grow_07_learn_active", "技能樹：學會主動技能", [3, 20, 45])
	var eq := find_btn(T("skilltree.equip"), tree)
	await tap(eq, "裝上烈焰彈")
	await burst("grow_08_equip_skill", "技能樹：裝上主動技能", [3, 20])
	tree._zoom = 1.3
	tree._apply_transform()
	await shot("grow_09_tree_zoom", "技能樹：放大", "state")
	tree._zoom = 0.62
	tree._apply_transform()
	await tap(tree.find_child("Respec", true, false), "重置技能")
	await burst("grow_10_respec", "技能樹：重置", [3, 25])
	lobby.close_sheet()
	# 裝備
	lobby.show_tab("character")
	cp = lobby._page
	cp.tab = "gear"
	cp.refresh()
	await fr(6)
	await tap(find_btn(T("gear.equip"), cp._body), "穿上裝備")
	await burst("grow_11_gear_equip", "裝備：穿上", [3, 25])
	var ups: Array = []
	_btns(cp._body, ups)
	for b in ups:
		if absf(b.size.x - 230.0) < 1.0 and not b.disabled:
			await tap(b, "升級裝備")
			break
	await burst("grow_12_gear_up", "裝備：升級", [3, 25])
	await tap(find_btn(T("gear.merge"), cp._body), "合成裝備")
	await burst("grow_13_gear_merge", "裝備：3 件合成", [3, 25, 60])
	await close_popup()
	await fr(4)
	for k in 2:
		cp._bag_page = 1
		cp.refresh()
		await fr(3)
		var sv: Button = null
		var bs: Array = []
		_btns(cp._body, bs)
		for b in bs:
			if absf(b.size.x - 180.0) < 1.0 and not b.disabled:
				sv = b
				break
		await tap(sv, "分解裝備 %d" % (k + 1))
		await burst("grow_14_salvage%d" % (k + 1), "裝備：分解" + ("（確認）" if k == 0 else "（完成）"), [3, 25])
		await close_popup()
	# 背包：每種都開
	for it in ["chest_common", "chest_rare", "chest_epic", "egg_common", "egg_rare", "gear_box", "gear_box_epic"]:
		pd.profile["items"] = {it: 3}
		cp.tab = "bag"
		cp.refresh()
		await fr(6)
		await tap(find_btn(T("pets.hatch") if it.begins_with("egg") else T("backpack.open"), cp._body), "開 " + it)
		await burst("grow_15_open_" + it, "背包：打開 " + T("item.%s.name" % it), [10, 40, 66, 84, 110, 200])
		await close_popup()
	# 寵物
	pd.profile["items"] = {"egg_common": 2}
	lobby.show_tab("pets")
	var pp = lobby._page
	await fr(6)
	await tap(find_btn(T("pets.hatch"), pp._hatch_box), "寵物頁孵蛋")
	await burst("grow_16_hatch", "寵物：孵蛋", [40, 80, 200])
	await close_popup()
	await fr(10)
	await shot("grow_17_hatched_detail", "寵物：孵完打開詳情", "action")
	var pid := String((pd.profile["pets"]["owned"] as Dictionary).keys()[0])
	pd.profile["pets"]["owned"][pid]["copies"] = 50
	pp._open_detail(pid)
	await fr(6)
	await tap(find_btn(T("pets.level_up", {"cost": Art.format_price(Meta.pet_level_cost(int(pd.profile["pets"]["owned"][pid]["level"])))})), "寵物升級")
	await burst("grow_18_pet_up", "寵物：升級", [3, 25])
	await tap(find_btn("★", lobby._sheet, true) if find_btn("★", lobby._sheet, true) else _by_say(lobby._sheet, "50"), "寵物升星")
	await burst("grow_19_pet_star", "寵物：升星", [3, 25])
	for i in 2:
		var b := find_btn(T("pets.to_slot", {"n": i + 1}), lobby._sheet)
		if b and not b.disabled:
			await tap(b, "放進出戰位置")
			await shot("grow_20_pet_slot%d" % (i + 1), "寵物：放進出戰位置 %d" % (i + 1), "action", 8)
	lobby.close_sheet()
	# 武器
	lobby.show_tab("weapons")
	var wp = lobby._page
	pd.profile["weapons"]["cannon"] = {"level": 2, "shards": 500}
	wp._open_detail("cannon")
	await fr(6)
	await tap(_by_say(lobby._sheet, T("lobby.weapon_upgrade", {"need": Balance.weapon_upgrade_shards("cannon", 2)})), "武器碎片升級")
	await burst("grow_21_weapon_up", "武器：碎片升級", [3, 25])
	pd.profile["weapons"]["cannon"]["shards"] = 0
	wp._open_detail("cannon")
	await shot("grow_22_weapon_short", "武器：碎片不夠（金幣補）", "state")
	var gold_btn: Button = null
	var wb: Array = []
	_btns(lobby._sheet, wb)
	for b in wb:
		if b.position.x > 540 and b.position.y > 1430 and b.position.y < 1450:
			gold_btn = b
	await tap(gold_btn, "金幣補碎片升級")
	await burst("grow_23_weapon_gold", "武器：金幣補碎片升級", [3, 25])
	wp._open_detail("hunter")
	await fr(6)
	await tap(find_btn(T("weapons.equip"), lobby._sheet), "設為主武器")
	await shot("grow_24_weapon_main", "武器：設為主武器", "action", 8)
	wp._open_detail("scatter")
	await fr(6)
	await tap(find_btn(T("weapons.set_sub", {"n": 1}), lobby._sheet), "放副武器 1")
	await shot("grow_25_weapon_sub", "武器：放進副武器", "action", 8)
	await tap(find_btn(T("weapons.unequip_sub"), lobby._sheet), "卸下副武器")
	await shot("grow_26_weapon_unsub", "武器：卸下副武器", "action", 8)
	lobby.close_sheet()
	await fr(4)
	await tap(lobby._page._hero.find_child("SubSlot0", true, false), "點空的副武器格")
	await shot("grow_27_sub_hint", "武器：點空的副武器格（提示）", "action", 8)


func _by_say(host: Node, say: String) -> Button:
	var all: Array = []
	_btns(host, all)
	for b in all:
		if b.accessibility_name == say or (say.length() < 4 and b.accessibility_name.find(say) >= 0):
			return b
	return null


# --- 商城、領獎 -------------------------------------------------------------

func _shop() -> void:
	save_mid()
	pd.profile["gold"] = 90000000
	pd.profile["gems"] = 99999
	pd.profile["tickets"] = 9999
	await open_lobby()
	lobby.open_shop("deals")
	await fr(8)
	var page = lobby._page
	var n := 0
	for k in 10:
		var bs: Array = []
		_btns(page._box, bs)
		var cards := bs.filter(func(b): return absf(b.size.x - 232.0) < 1.0)
		if k >= cards.size():
			break
		if (cards[k] as Button).disabled:
			continue
		n += 1
		var what: String = btn_text(cards[k])
		await tap(cards[k], "特惠第 %d 格" % (k + 1))
		await burst("shop_01_buy%d" % (k + 1), "特惠：買第 %d 格（%s）" % [k + 1, what], [10, 40, 120])
		await close_popup()
		await fr(3)
	await shot("shop_02_sold", "特惠：全部買過", "state")
	await tap(_by_say(page._box, T("shop.refresh", {"n": Meta.shop_refresh_cost(pd.profile, Rules.today())})), "刷新特惠")
	await burst("shop_03_refresh", "特惠：刷新", [3, 25])
	lobby.open_shop("gacha")
	page = lobby._page
	await fr(8)
	await tap(_by_say(page._box, T("shop.gacha_one", {"n": 60})), "抽 1 次")
	await burst("shop_04_gacha1", "寶箱：抽 1 次", [10, 40, 66, 120])
	await close_popup()
	await tap(_by_say(page._box, T("shop.gacha_ten", {"n": 540})), "抽 10 次")
	await burst("shop_05_gacha10", "寶箱：抽 10 次", [40, 80, 120, 240])
	await close_popup()
	await shot("shop_06_gacha_after", "寶箱：抽完", "state")
	lobby.open_shop("limited")
	page = lobby._page
	await fr(8)
	for p in Meta.limited_offers():
		await tap(_by_say(page._box, T("shop.price_gems", {"price": int(p["gems"])})), "限時 " + String(p["id"]))
		await burst("shop_07_limited_" + String(p["id"]), "限時禮包：" + T("shop.pack_%s" % p["id"]), [30, 120])
		await close_popup()
		await fr(3)
	await shot("shop_08_limited_done", "限時：全部買過", "state")
	lobby.open_shop("exchange")
	page = lobby._page
	await fr(8)
	for o in Balance.config()["shop2"]["exchange"]:
		var b: Button = null
		var bs: Array = []
		_btns(page._box, bs)
		var idx := (Balance.config()["shop2"]["exchange"] as Array).find(o)
		var cs := bs.filter(func(x): return absf(x.size.x - 296.0) < 1.0)
		if idx < cs.size():
			b = cs[idx]
		await tap(b, "兌換 " + String(o["id"]))
		await burst("shop_09_ex_" + String(o["id"]), "兌換：" + String(o["id"]), [20, 100])
		await close_popup()
		await fr(3)
	await shot("shop_10_ex_done", "兌換：換過的造型", "state")
	# 體力
	pd.profile["energy"] = {"value": 5, "at": acc.now_unix()}
	lobby.open_energy()
	await fr(5)
	var all: Array = []
	_btns(lobby._sheet, all)
	for b in all:
		if absf(b.size.y - 180.0) < 1.0:
			await tap(b, "買體力")
			break
	await burst("shop_11_energy", "補充體力：用寶石買", [3, 25])
	lobby.close_sheet()
	# 進度寶箱
	lobby.show_tab("battle")
	var bp = lobby._page
	bp.stage = 63
	bp.refresh()
	await shot("shop_12_progress_ready", "首頁：4 個進度寶箱都可以領", "state")
	for m in [25, 50, 75, 100]:
		await tap(bp._chest_buttons[m], "領進度寶箱 %d%%" % m)
		await burst("shop_13_progress_%d" % m, "進度寶箱 %d%%" % m, [30, 66, 90, 200] if m == 25 or m == 100 else [200])
		await close_popup()
	await shot("shop_14_progress_done", "首頁：進度寶箱都領過", "state")
	# 任務
	Progression.track(pd.profile, "battles", 99, Rules.today())
	for k in ["clears", "kills", "boss_clears", "upgrades", "chests", "shop_buys", "challenge_clears", "raid_attempts", "raid_kills"]:
		Progression.track(pd.profile, k, 300, Rules.today())
	lobby.open_missions()
	await fr(8)
	await shot("shop_15_missions_ready", "任務：可以領", "state")
	var ms = lobby._sheet
	for k in 3:
		var b := find_btn(T("missions.claim"), ms._body)
		if b == null:
			break
		await tap(b, "領任務")
		await burst("shop_16_claim%d" % (k + 1), "任務：領第 %d 個" % (k + 1), [20, 120])
		await close_popup()
		await fr(3)
	for k in 12:
		var b := find_btn(T("missions.claim"), ms._body)
		if b == null:
			break
		await tap(b, "領任務")
		await close_popup()
		await fr(3)
	await shot("shop_17_missions_done", "任務：都領過", "state")
	ms.tab = "achievements"
	ms._redraw()
	await shot("shop_18_ach_ready", "成就：可以領", "state")
	await tap(find_btn(T("missions.claim"), ms._body), "領成就")
	await burst("shop_19_ach", "成就：領一個", [20, 120])
	await close_popup()
	lobby.close_sheet()
	# 挑戰大廳領獎
	var h := Meta.hall_state(pd.profile, Meta.week_of(Rules.today()))
	h["best"] = {"t1": 100, "t2": 60}
	lobby.show_tab("events")
	lobby._page.sub = "hall"
	lobby._page.refresh()
	await shot("shop_20_hall_ready", "挑戰大廳：可以領", "state")
	await tap(find_btn("20%", lobby._page._box), "領挑戰大廳 20%")
	await burst("shop_21_hall", "挑戰大廳：領 20%", [20, 120])
	await close_popup()
	await shot("shop_22_hall_after", "挑戰大廳：領過", "state")


## 獲得彈窗的極端情況：很多格、很長的字、大數字。
func _popups() -> void:
	save_mid()
	await open_lobby()
	var shards := {}
	for w in ["arc", "missile", "cannon", "hunter", "knives", "lance", "glacier", "zantetsu"]:
		shards[w] = 12
	var jobs := [
		["max", {"gold": 987654321, "gems": 12345, "tickets": 999, "energy": 60, "shards": shards, "items": {"chest_epic": 3}}, "gacha", "獲得彈窗：13 格、大數字"],
		["new", {"shards": {"iaido": 6}, "new_weapons": ["iaido"]}, "", "獲得彈窗：新武器"],
		["gear", {"gear": [{"slot": "helmet", "rarity": "gold", "seed": 5, "uid": 1, "level": 1}, {"slot": "boots", "rarity": "green", "seed": 8, "uid": 2, "level": 1}]}, "chest_epic", "獲得彈窗：裝備"],
		["pet", {"pet": "moon_rabbit"}, "egg_rare", "獲得彈窗：寵物"],
	]
	for j in jobs:
		RewardPopup.open(lobby, j[1], j[2], T("pets.hatched_new", {"pet": T("pet.moon_rabbit.name")}) if j[0] == "pet" else "")
		await shot("popup_" + String(j[0]), j[3], "page", 260)
		await close_popup()


# --- 戰鬥 -------------------------------------------------------------------

func open_battle(cfg: Dictionary) -> Node:
	flow.battle_stage = int(cfg.get("stage", 81))
	flow.battle_difficulty = String(cfg.get("difficulty", "normal"))
	flow.battle_weapon = String(cfg.get("weapon", "cannon"))
	flow.battle_weapon_level = int(cfg.get("wlv", 5))
	flow.battle_turret_level = int(cfg.get("tlv", 40))
	flow.battle_challenge = cfg.get("challenge", {})
	flow.battle_raid = cfg.get("raid", {})
	flow.battle_mode = String(cfg.get("mode", "stage"))
	flow.battle_key = String(cfg.get("key", ""))
	flow.battle_subs = cfg.get("subs", [])
	flow.battle_pets = []
	for pid in cfg.get("pets", []):
		flow.battle_pets.append({"id": pid, "level": 10, "star": 3, "power": Meta.pet_power(pid, 10, 3)})
	flow.battle_skin = String(cfg.get("skin", "commander"))
	flow.simulation = false
	flow.sim_overrides = {}
	flow.battle_bonus = {"attack_x": 1.0, "crit": float(cfg.get("crit", 0.0)), "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0, "skill": String(cfg.get("skill", "")),
		"skill_evolved": bool(cfg.get("evo", false)), "cd_x": 1.0, "skill_x": 1.0}
	st.battle_speed = 1
	st.skill_auto = false
	paused = false
	# 復活要有開戰編號才能付錢（和真的開戰一樣）
	if acc.mode == "dev":
		acc._battle_id = acc._new_battle_id()
	acc.battle_key = flow.battle_key
	acc.battle_mode = "challenge" if not flow.battle_challenge.is_empty() else ("raid" if not flow.battle_raid.is_empty() else flow.battle_mode)
	change_scene_to_file("res://scenes/battle.tscn")
	await fr(12)
	return current_scene


## 不畫畫面往前跑（快很多），到要拍的時候再畫。
func run_sim(battle, frames: int, stop: Callable = Callable(), steer := true) -> bool:
	RenderingServer.render_loop_enabled = false
	var hit := false
	for i in frames:
		if not is_instance_valid(battle):
			break
		if battle.picker.visible and not stop.is_valid():
			battle.picker.choose(0)
		if steer:
			TestBot.steer(battle)
		await physics_frame
		if stop.is_valid() and stop.call():
			hit = true
			break
	RenderingServer.render_loop_enabled = true
	return hit


## 打倒最後一隻（不是寶箱怪）到結算：看爆炸有沒有先播完。
func _clear() -> void:
	save_mid()
	for stage in [3, 12, 24, 35]:
		var b = await open_battle({"stage": stage, "tlv": 60})
		var last := [""]
		b.chain.cell_died.connect(func(c): last[0] = String(c.kind))
		await run_sim(b, 60 * 200, func():
			if b.picker.visible: b.picker.choose(0)
			return b.get("_clearing") == true or b.hud.primary_action() != "")
		if last[0] != "chest":
			await burst("battle_07_last_kill", "打倒最後一隻到結算", [1, 6, 14, 26, 60])
			return
	print("[miss] last_kill")


func real_ms(ms: int) -> void:
	var t := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < t:
		await process_frame


## 打到怪物走到終點、跳出復活畫面。power：主武器傷害倍率（0 = 不開火）。
func _until_down(b, power := 0.0) -> void:
	for g in b.gunners:
		g.firing_enabled = power > 0.0
	await run_sim(b, 60 * 300, func():
		if b.picker.visible: b.picker.choose(0)
		return b.hud.is_overlay_visible(), power > 0.0)
	await real_ms(700)


## 失敗復活：付費前、復活中、復活後、寶石確認、第二次復活、錢不夠、再次失敗、各種關卡的價格。
func _revive() -> void:
	if acc.mode != "dev":
		await acc.login("測試員")
	save_mid()
	var b = await open_battle({"stage": 64, "tlv": 20, "wlv": 3, "subs": [{"id": "arc", "level": 2}]})
	await _until_down(b, 1.0)
	await burst("rv_01_prompt", "怪物走到終點：第 1 次復活（金幣）", [20, 75])
	await tap(b.hud._btn_primary, "復活")
	await burst("rv_02_retreat", "復活中：衝擊波、妖怪往後退", [2, 10, 24, 48, 80])
	await run_sim(b, 60 * 3)
	await shot("rv_03_after", "復活後 3 秒：接著打", "state", 2)
	await _until_down(b)
	await shot("rv_04_gems", "又走到終點：第 2 次復活（寶石）", "page", 70)
	await tap(b.hud._btn_primary, "復活（寶石）")
	await shot("rv_05_confirm", "花寶石要再確認一次")
	await tap(b.hud._btn_primary, "先不要")
	await tap(b.hud._btn_primary, "復活（寶石）")
	await tap(b.hud._btn_secondary, "確定復活")
	await burst("rv_06_second", "第 2 次復活", [10, 60])
	await _until_down(b)
	await shot("rv_07_lose", "第 3 次走到終點：次數用完直接結算", "page", 60)
	# 錢不夠
	pd.profile["gold"] = 120
	b = await open_battle({"stage": 64, "tlv": 1})
	await _until_down(b)
	await shot("rv_08_poor", "金幣不夠：只能看結果", "page", 70)
	await tap(b.hud._btn_secondary, "看結果")
	await shot("rv_09_poor_result", "看結果 → 結算", "page", 60)
	pd.profile["gold"] = 128500
	pd.profile["gems"] = 5
	b = await open_battle({"stage": 64, "tlv": 1})
	await _until_down(b)
	await tap(b.hud._btn_primary, "復活")
	await _until_down(b)
	await shot("rv_10_poor_gems", "寶石不夠", "page", 70)
	b._show_revive("offline")
	pd.profile["gems"] = 5000
	b._show_revive("offline")
	await shot("rv_11_offline", "扣款時連不上：可以再按一次", "page", 20)
	b.hud.show_revive_busy()
	await shot("rv_12_busy", "扣款中", "state", 20)
	# 免費、大數字、關主、多條鏈、副本、每日挑戰
	pd.profile["gold"] = 45000000
	for c in [["free", {"stage": 3, "tlv": 1}, "第 3 關：免費"], ["late", {"stage": 199, "tlv": 1, "difficulty": "hell"}, "地獄第 199 關：大數字"], ["boss", {"stage": 100, "tlv": 1, "difficulty": "hard"}, "困難第 100 關：關主、多條鏈"],
			["dungeon", {"stage": 63, "tlv": 1, "mode": "dungeon", "key": "gold"}, "金幣副本"], ["daily", {"stage": 64, "tlv": 1, "challenge": pd.challenge_today()}, "每日挑戰"]]:
		if not want("rv_20_" + String(c[0])):
			continue
		b = await open_battle(c[1])
		await _until_down(b)
		await shot("rv_20_" + String(c[0]), String(c[2]), "page", 70)
		await tap(b.hud._btn_primary, "復活")
		await shot("rv_21_" + String(c[0]), String(c[2]) + "：退回後", "state", 80)
	# 挑戰大廳：不能復活，直接結算
	b = await open_battle({"stage": 63, "tlv": 1, "mode": "hall", "key": "t1"})
	await _until_down(b)
	await shot("rv_30_hall", "挑戰大廳不復活：直接結算", "page", 60)
	# 退費通知
	acc.revive_refund = {"gold": 250, "gems": 15}
	flow.goto_lobby()
	await fr(200)
	await shot("rv_40_refund", "上一場沒打完：大廳通知退費", "page", 60)


func _battle() -> void:
	save_new()
	# 第 1 關：教學、暫停、加速、寶箱、過關
	var b = await open_battle({"stage": 1, "tlv": 1, "wlv": 1, "weapon": "cannon"})
	await burst("battle_01_open", "第 1 關開場", [2, 30, 70])
	b.player.firing_enabled = true
	await shot("battle_02_tip_move", "新手提示：拖曳移動", "state", 20)
	b.hud.show_tip(T("tutorial.defense_line"))
	await shot("battle_02_tip_line", "新手提示：別讓怪物碰到", "state", 6)
	b.hud.show_tip(T("tutorial.chest"))
	await shot("battle_02_tip_chest", "新手提示：寶箱怪", "state", 6)
	b.hud.show_tip("")
	st.mark_tutorial("battle_basics")
	b.hud.pause_requested.emit()
	await shot("battle_03_pause", "暫停")
	var snd: Array = []
	_btns(b.hud._sound_row, snd)
	await tap(snd[0], "關音效")
	await shot("battle_03_pause_off", "暫停：音效關掉", "action", 6)
	snd.clear()
	_btns(b.hud._sound_row, snd)
	await tap(snd[0], "開音效")
	await tap(find_btn(T("battle.resume")), "繼續")
	for k in 3:
		await tap(b.hud.speed_button(), "加速")
		await shot("battle_04_speed%d" % (k + 1), "加速按鈕：按第 %d 次" % (k + 1), "action", 6)
	await run_sim(b, 60 * 60, func(): return b.picker.visible)
	await burst("battle_05_pick", "打倒寶箱怪：三選一", [2, 14, 40])
	var cards: Array = []
	_btns(b.picker._cards_box, cards)
	if cards.size() > 0:
		await tap(cards[0], "選第一張卡")
	await burst("battle_06_picked", "選完卡：回到戰鬥", [2, 20])
	await run_sim(b, 60 * 200, func():
		if b.picker.visible:
			b.picker.choose(0)
		# 不能看 primary_action：前面按過暫停，會留著舊值，還沒打完就停下來拍
		return int(b.state) != 0 and b.chain.remaining() == 0)
	await burst("battle_07_clear", "過關：從打倒最後一隻到結算", [2, 30, 90])
	await close_popup()
	await shot("battle_08_result", "過關結算（首通）")
	# 命中、暴擊、擊倒
	save_mid()
	b = await open_battle({"stage": 30, "tlv": 30, "crit": 0.5, "subs": [{"id": "arc", "level": 4}, {"id": "missile", "level": 4}], "pets": ["ember_pig", "bolt_cat"]})
	await run_sim(b, 60 * 7)
	await burst("battle_10_hit", "命中、暴擊、擊倒（連拍）", [2, 6, 10, 14, 20])
	var boss_dead := [false]
	b.chain.cell_died.connect(func(c): 
		if c.kind == "boss": boss_dead[0] = true)
	b.player.main_damage *= 4.0
	await run_sim(b, 60 * 100, func():
		if b.picker.visible: b.picker.choose(0)
		return boss_dead[0] or b.get("_clearing") == true or b.hud.primary_action() != "")
	await burst("battle_11_boss_kill", "打倒關主", [2, 12, 28, 60, 90])
	# 寶箱怪被打開
	b = await open_battle({"stage": 30, "tlv": 60})
	var chest_dead := [false]
	b.chain.cell_died.connect(func(c): 
		if c.kind == "chest": chest_dead[0] = true)
	await run_sim(b, 60 * 60, func(): return chest_dead[0])
	b.picker.visible = false
	paused = false
	await burst("battle_12_chest_burst", "寶箱怪被打開的爆光", [2, 8, 16, 26])
	# 失敗
	b = await open_battle({"stage": 64, "tlv": 1})
	for g in b.gunners:
		g.firing_enabled = false
	await run_sim(b, 60 * 200, func(): return b.hud.is_reviving(), false)
	await real_ms(700)
	b.hud.give_up_requested.emit()
	await burst("battle_13_defeat", "失敗：怪物碰到主角 → 結算", [1, 10, 40, 80])
	await tap(find_btn(T("battle.tip_pets")), "失敗結算：帶寵物")
	await fr(150)
	await shot("battle_14_defeat_to_pets", "失敗結算按「帶寵物」", "action")
	# 各種結算
	b = await open_battle({"stage": 81})
	paused = true
	var rs := [
		["win", true, 81, {"gold": 2116, "shards": {"laser": 4}, "gems": 5, "items": {"chest_rare": 1}, "gear": [{"slot": "armor", "rarity": "blue"}], "first_clear": true}, "過關（5 種獎勵）"],
		["win_big", true, 199, {"gold": 98765432, "shards": {"zantetsu": 40}, "gems": 500, "first_clear": true}, "過關（大數字）"],
		["replay", true, 80, {"gold": 940, "shards": {"laser": 1}, "first_clear": false}, "過關（重打）"],
		["lose", false, 81, {"gold": 210, "shards": {}}, "失敗"],
		["reject", false, 81, {"rejected": true}, "結果沒被接受"],
		["lost", true, 81, {"lost": true}, "連線中斷"],
		["practice", true, 80, {"practice": true}, "離線練習"],
		["chal", true, 60, {"challenge": true, "gems": 30, "gold": 500, "first_clear": true}, "每日挑戰過關"],
	]
	for r in rs:
		b.hud.show_result(r[1], r[2], "normal", r[3], true)
		await shot("battle_15_result_" + String(r[0]), "結算：" + String(r[4]), "state", 44)
	b.hud.show_result(true, 200, "normal", {"gold": 9999, "first_clear": true}, false)
	await shot("battle_15_result_all", "結算：全部過關", "state", 44)
	b.hud.show_waiting(true)
	await shot("battle_15_result_wait", "結算：等伺服器", "state", 44)
	b.hud.show_mode_result("dungeon", "gear", {"percent": 100, "gold": 500, "gear": [{"slot": "armor", "rarity": "blue"}, {"slot": "boots", "rarity": "green"}]})
	await shot("battle_16_mode_dungeon", "結算：副本", "state", 44)
	b.hud.show_mode_result("dungeon", "gold", {"percent": 12})
	await shot("battle_16_mode_dungeon0", "結算：副本沒拿到獎勵", "state", 44)
	b.hud.show_mode_result("hall", "t4", {"percent": 64, "best": 64})
	await shot("battle_16_mode_hall", "結算：挑戰大廳", "state", 44)
	b.hud.show_raid_result(123456, {"accepted": 123456, "raid": {"hp_left": 700, "hp_max": 1000}, "attempts_left": 2})
	await shot("battle_17_raid", "結算：討伐", "state", 44)
	b.hud.show_raid_result(987654321, {"accepted": 98765432, "killed": true, "raid": {"hp_left": 0, "hp_max": 1000}, "attempts_left": 0})
	await shot("battle_17_raid_kill", "結算：討伐打倒", "state", 44)
	b.hud.hide_overlay()
	paused = false
	for m in ["enrage", "regen", "surge", "evolve", "splitter"]:
		b._on_mechanic(m)
		await shot("battle_18_mech_" + m, "機制橫幅：" + m, "action", 8)
	b.hud.set_mechanics(["enrage", "regen", "surge"])
	await shot("battle_19_mech_row", "下方機制列：3 個", "state", 60)


## 50 把武器：等第一次命中後連拍 3 張，看招式特效有沒有出現。
func _weapons() -> void:
	save_mid()
	var i := -1
	for id in WeaponDB.ORDER:
		i += 1
		if i < from_i or i >= to_i or not want("wpn_%02d_%s" % [i + 1, id]):
			continue
		var b = await open_battle({"stage": 45, "weapon": id, "wlv": 12, "tlv": 12})
		# 近戰要等長龍走進射程才會出手，所以等到真的打中那一格才連拍
		var last := [0]
		await run_sim(b, 60 * 60, func():
			if b.picker.visible: b.picker.choose(0)
			var hit: bool = b.damage_total > last[0]
			last[0] = b.damage_total
			return hit and b.elapsed > 5.0)
		if b.damage_total == 0:
			log_list.append({"id": "wpn_" + id, "title": T(WeaponDB.name_key(id)), "kind": "miss", "part": part, "lint": ["60 秒內沒打中"]})
			print("[miss] weapon ", id)
		await burst("wpn_%02d_%s" % [i + 1, id], "武器 " + T(WeaponDB.name_key(id)), [2, 8, 16])


func _skills() -> void:
	save_mid()
	for e in Balance.elements():
		for evo in [false, true]:
			var b = await open_battle({"stage": 45, "skill": e, "evo": evo, "tlv": 14, "wlv": 5})
			await run_sim(b, 60 * 12)
			if not evo:
				b.commander_skill.ready_at = b.commander_skill.clock + 6.0
				await shot("skill_%s_cd" % e, "主動技能按鈕冷卻中：" + T("cskill.%s.name" % e), "state", 3)
			b.commander_skill.ready_at = 0.0
			await shot("skill_%s_ready" % e if not evo else "skill_%s_ready2" % e, "主動技能按鈕可以放：" + T("cskill.%s.name" % e), "state", 3)
			var skb = b.hud.get_child(0).find_children("*", "", true, false).filter(func(n): return is_script(n, "skill_button.gd"))[0]
			await tap_at(skb.get_global_rect().get_center())
			await burst("skill_%s%s" % [e, "_evo" if evo else ""], "放技能 " + T("cskill.%s.name" % e) + ("（進化）" if evo else ""), [4, 12, 24, 40])


func _pets() -> void:
	save_mid()
	for pid in Meta.pet_ids():
		if not want("petfx_" + pid):
			continue
		var b = await open_battle({"stage": 45, "pets": [pid], "tlv": 14, "wlv": 3, "crit": 0.4})
		var got := [null]
		var cb := func(n: Node) -> void:
			if got[0] == null and n is PetFx:
				got[0] = n
		b.effects.child_entered_tree.connect(cb)
		await run_sim(b, 60 * 40, func():
			if b.picker.visible: b.picker.choose(0)
			if got[0] != null and not is_instance_valid(got[0]): got[0] = null
			return got[0] != null and b.elapsed > 4.0)
		if got[0] == null:
			log_list.append({"id": "petfx_" + pid, "title": "寵物技能 " + T("pet.%s.name" % pid), "kind": "miss", "part": part, "lint": ["40 秒內沒看到特效"]})
			print("[miss] pet ", pid)
		await burst("petfx_" + pid, "寵物技能 " + T("pet.%s.name" % pid), [4, 12, 22])


## 每一區的戰鬥、關主，副本，每日挑戰，挑戰大廳，5 隻巨獸。
func _kinds() -> void:
	save_mid()
	pd.profile["progress"]["normal"] = 200
	for s in [5, 15, 25, 35, 45, 55, 70, 81, 95, 110, 120, 130, 140, 150, 160, 170, 185, 200]:
		if not want("kind_stage_%03d" % s):
			continue
		var b = await open_battle({"stage": s, "tlv": 20, "wlv": 4})
		for g in b.gunners:
			g.firing_enabled = false
		await run_sim(b, 60 * 10, Callable(), false)
		await shot("kind_stage_%03d" % s, "戰鬥第 %d 關" % s, "page", 4)
	for d in ["gold", "shard", "egg", "gear"]:
		if not want("kind_dun_" + d):
			continue
		var b = await open_battle({"stage": 60, "mode": "dungeon", "key": d, "tlv": 40})
		await burst("kind_dun_" + d, "副本開場 " + T("dungeon.%s.name" % d), [20, 130])
		await run_sim(b, 60 * 8)
		await shot("kind_dun_%s_play" % d, "副本戰鬥 " + T("dungeon.%s.name" % d), "page", 4)
	if want("kind_hall"):
		var b = await open_battle({"stage": 60, "mode": "hall", "key": "t2", "tlv": 40})
		await run_sim(b, 60 * 8)
		await shot("kind_hall", "挑戰大廳戰鬥", "page", 4)
	if want("kind_daily"):
		var b = await open_battle({"stage": 60, "challenge": pd.challenge_today(), "tlv": 60})
		await run_sim(b, 60 * 8)
		await shot("kind_daily", "每日挑戰戰鬥", "page", 4)
	var seen := {}
	for k in 60:
		var info := Balance.raid_info("seed%d" % k, 5, 1)
		var bid := String(Balance.raid_boss("seed%d" % k).get("id", "")) if Balance.raid_boss("seed%d" % k) is Dictionary else ""
		if bid == "" or seen.has(bid):
			continue
		seen[bid] = true
		for ph in [1, 2]:
			if not want("kind_raid_%s_p%d" % [bid, ph]):
				continue
			var b = await open_battle({"stage": 60, "raid": Balance.raid_info("seed%d" % k, 5, ph), "tlv": 40, "subs": [{"id": "arc", "level": 4}]})
			await run_sim(b, 60 * 5)
			await shot("kind_raid_%s_p%d" % [bid, ph], "討伐 %s 第 %d 階段" % [T("raid.boss.%s.name" % bid), ph], "page", 4)
			if ph == 1:
				b._raid_skill()
				await burst("kind_raid_%s_skill" % bid, "巨獸放招 " + T("raid.boss.%s.name" % bid), [6, 20, 40])


## 每一種卡（一般卡×稀有度、50 張專屬卡、覺醒）。
func _cards() -> void:
	save_mid()
	var b = await open_battle({"stage": 81, "subs": [{"id": "arc", "level": 4}, {"id": "missile", "level": 4}]})
	paused = true
	var ids: Array = SkillDB.SKILLS.keys().filter(func(k): return not SkillDB.RETIRED.has(k))
	var list: Array = []
	var rar := ["green", "blue", "red", "purple", "gold"]
	for k in ids.size():
		if SkillDB.is_signature(String(ids[k])):
			continue
		var w := "cannon" if SkillDB.applies(String(ids[k]), "cannon") else ("arc" if SkillDB.applies(String(ids[k]), "arc") else "missile")
		list.append({"id": String(ids[k]), "rarity": rar[k % 5], "weapon": w})
	for i in range(0, list.size(), 3):
		b.picker.open(list.slice(i, i + 3), b.skill_levels, b.skill_values, b.weapon_ids())
		await shot("card_a%02d" % (i / 3 + 1), "一般卡 " + ", ".join(list.slice(i, i + 3).map(func(o): return T("card.%s.name" % o["id"]))), "page", 40)
	list.clear()
	for w in WeaponDB.ORDER:
		list.append({"id": SkillDB.signature_for(w), "rarity": "gold", "weapon": w})
	for i in range(0, list.size(), 3):
		b.picker.open(list.slice(i, i + 3), {}, {}, ["cannon", "arc", "missile"])
		await shot("card_s%02d" % (i / 3 + 1), "專屬卡 " + ", ".join(list.slice(i, i + 3).map(func(o): return T(WeaponDB.name_key(o["weapon"])))), "page", 40)
		var lv := {}
		for o in list.slice(i, i + 3):
			lv[o["weapon"]] = {o["id"]: SkillDB.SIGNATURE_MAX - 1}
		b.picker.open(list.slice(i, i + 3), lv, {}, ["cannon", "arc", "missile"])
		await shot("card_w%02d" % (i / 3 + 1), "覺醒卡 " + ", ".join(list.slice(i, i + 3).map(func(o): return T(WeaponDB.name_key(o["weapon"])))), "page", 40)


## 每一關的妖怪（0.13.10）：大廳、讀取畫面、關卡詳情、戰鬥，名字和圖要是同一隻。from、to 是關卡。
func _stages() -> void:
	save_late()
	var a := maxi(1, from_i)
	var b := mini(200, to_i)
	await open_lobby()
	var bp = lobby._page
	for s in range(a, b + 1):
		bp.stage = s
		bp.refresh()
		await shot("lobby_%03d" % s, "大廳 第 %d 關" % s, "page", 20)
	for s in range(a, b + 1):
		if want("detail_"):
			bp.stage = s
			bp.refresh()
			bp._open_details()
			await shot("detail_%03d" % s, "詳情 第 %d 關" % s, "page", 20)
			lobby.close_sheet()
			await fr(8)
	for s in range(a, b + 1):
		if want("load_"):
			var ls = load("res://scripts/ui/loading_screen.gd").new()
			ls.setup("battle", {"stage": s, "difficulty": "normal"})
			var layer := CanvasLayer.new()
			layer.layer = 90
			root.add_child(layer)
			layer.add_child(ls)
			await shot("load_%03d" % s, "讀取 第 %d 關" % s, "page", 40)
			layer.queue_free()
			await fr(2)
	for s in range(a, b + 1):
		if want("battle_"):
			var bt = await open_battle({"stage": s, "wlv": 1, "tlv": maxi(1, s / 2)})
			await run_sim(bt, 60 * 5)
			await shot("battle_%03d" % s, "戰鬥 第 %d 關" % s, "page", 4)


# --- 連線 -------------------------------------------------------------------

func post(path: String, body: Dictionary, token := "") -> Dictionary:
	var h := HTTPRequest.new()
	root.add_child(h)
	var hd := ["Content-Type: application/json"]
	if token != "":
		hd.append("Authorization: Bearer " + token)
	h.request(OS.get_environment("EARTH_DEFENSE_SERVER") + path, hd, HTTPClient.METHOD_POST, JSON.stringify(body))
	var r = await h.request_completed
	h.queue_free()
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return d if d is Dictionary else {}


func until(cond: Callable, ms := 6000) -> void:
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end and not cond.call():
		await process_frame


func _tab(t: String) -> void:
	lobby._sheet.tab = t
	lobby._sheet._redraw()


func _online() -> void:
	await acc.login("測試員")
	var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 40})
	pd.replace(hook["data"].get("profile", {}))
	_tips_seen()
	await open_lobby()
	await fr(60)
	await shot("net_01_lobby", "連線大廳（紅點）")
	lobby.open_mail()
	await until(func(): return find_btn(T("mail.open")) != null)
	await shot("net_02_mail", "信箱")
	await tap(find_btn(T("mail.open")), "打開信")
	await until(func(): return find_btn(T("missions.claim")) != null)
	await shot("net_03_mail_open", "信箱：打開信", "action")
	await tap(find_btn(T("missions.claim")), "領信")
	await until(func(): return popup() != null)
	await burst("net_04_mail_claim", "信箱：領獎", [20, 120])
	await close_popup()
	await shot("net_05_mail_done", "信箱：領過", "state")
	await tap(find_btn(T("mail.delete")), "刪除信")
	await fr(40)
	await until(func(): return (acc.mailbox.get("mails", [1]) as Array).is_empty())
	await shot("net_06_mail_empty", "信箱：空的", "state")
	lobby.close_sheet()
	lobby.open_social()
	await until(func(): return not acc.social.is_empty())
	await shot("net_10_friends_empty", "社交：沒有好友")
	_tab("guild")
	await shot("net_11_guild_none", "社交：沒有公會")
	_tab("party")
	await shot("net_12_party_none", "社交：沒有隊伍")
	await tap(find_btn(T("social.party_create")), "建立隊伍")
	await until(func(): return acc.social.get("party") != null)
	await shot("net_13_party_one", "社交：建立隊伍", "action")
	var code := String(acc.social["party"]["code"])
	var names := ["隊友小明", "一二三四五六七八九十十二", "Amy", "阿福"]
	var toks: Array = []
	for k in names.size():
		var bd := await post("/api/v1/auth/guest", {"device_id": "review-buddy-%05d" % k, "nickname": names[k]})
		toks.append(String(bd.get("token", "")))
		await post("/api/v1/test/progress", {"normal": 40 + k * 30}, toks[k])
		await post("/api/v1/friends/add", {"code": String(acc.social["me"]["code"])}, toks[k])
	await post("/api/v1/parties/join", {"code": code}, toks[0])
	await post("/api/v1/parties/join", {"code": code}, toks[1])
	lobby.open_social()
	await until(func(): return (acc.social.get("requests_in", []) as Array).size() >= 4)
	await shot("net_14_requests", "社交：好友邀請")
	await tap(find_btn(T("social.accept")), "接受好友")
	await until(func(): return (acc.social.get("friends", []) as Array).size() >= 1)
	await shot("net_15_friend", "社交：接受好友後", "action")
	await tap(find_btn(T("social.copy")), "複製好友碼")
	await shot("net_16_copy", "社交：按複製", "action", 6)
	_tab("party")
	await shot("net_17_party", "社交：三人隊伍")
	_tab("guild")
	var edits: Array = lobby._sheet.find_children("*", "LineEdit", true, false)
	for ed in edits:
		if not ed.is_queued_for_deletion():
			ed.text = "地球保衛戰最強公會"
			break
	await tap(find_btn(T("social.create")), "建立公會")
	await until(func(): return acc.social.get("guild") != null)
	await shot("net_18_guild", "社交：公會", "action")
	lobby.close_sheet()
	lobby.show_tab("events")
	var ep = lobby._page
	ep.sub = "raid"
	ep.refresh()
	await fr(90)
	await shot("net_20_raid_start", "團隊討伐：可以開始")
	await acc.social_action("/api/v1/raids/start", {"group": "party"})
	ep.refresh()
	await fr(90)
	await shot("net_21_raid_card", "團隊討伐：進行中")
	lobby.open_ranking()
	await fr(90)
	await shot("net_30_ranking", "排行榜：全服")
	for s in ["friends", "guild"]:
		lobby._sheet.scope = s
		lobby._sheet.reload()
		await fr(60)
		await shot("net_31_ranking_" + s, "排行榜：" + s)
	lobby._sheet.board = "hell"
	lobby._sheet.reload()
	await fr(60)
	await shot("net_32_ranking_hell", "排行榜：地獄（沒有人）", "state")
	lobby._sheet.board = "guild"
	lobby._sheet.reload()
	await fr(60)
	await shot("net_33_ranking_guildboard", "排行榜：公會榜", "state")
	lobby.close_sheet()
	lobby.open_settings()
	await shot("net_40_settings", "設定（連線）")
	lobby.close_sheet()
