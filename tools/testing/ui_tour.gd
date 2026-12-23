extends SceneTree
## 畫面巡覽：走遍每一頁、每個面板和彈窗，各存一張截圖（PNG）和一份畫面上文字的清單（JSON：內容、實際畫出來的字級、位置）。
## 用來前後對照、找太小的字。只看畫面，不檢查功能（功能用 ui_audit.gd）。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --resolution 1080x1920 --rendering-driver opengl3 \
##       --script res://tools/testing/ui_tour.gd -- part=lobby|battle|online out=資料夾 only=名稱開頭,名稱開頭
## part=online 要先開 server/app.py（--trust-client-time --test-hooks）並設 EARTH_DEFENSE_SERVER。
var out := "/tmp/ui_tour"
var only := ""
var part := "lobby"
var pd
var acc
var flow
var lobby
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		if a.begins_with("only="): only = a.substr(5)
		if a.begins_with("part="): part = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()
func fr(n: int) -> void:
	for i in n: await process_frame
func want(n: String) -> bool:
	if only == "": return true
	for o in only.split(","):
		if n.begins_with(o): return true
	return false
func shot(n: String, f := 12) -> void:
	if not want(n): return
	await fr(f)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	load("res://tools/testing/ui_text_dump.gd").dump(root, "%s/%s.json" % [out, n])
	print("[shot] ", n)
func profile() -> void:
	pd.persist = false
	pd.reset()
	pd.create_local("測試員")
	var p: Dictionary = pd.profile
	p["player_id"] = "demo-1"
	seed(7)
	p["progress"]["normal"] = 80
	p["progress"]["hard"] = 40
	p["gold"] = 123456
	p["gems"] = 2345
	p["tickets"] = 260
	for w in p["weapons"]:
		if Balance.weapon_unlock_stage(w) <= 80:
			p["weapons"][w]["level"] = maxi(4, int(p["weapons"][w]["level"]))
			p["weapons"][w]["shards"] = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	p["items"]["egg_rare"] = 6
	for k in 6: Meta.hatch(p, "egg_rare", rng, Rules.today())
	p["items"]["egg_rare"] = 1
	p["items"]["egg_common"] = 2
	p["items"]["chest_common"] = 3
	p["items"]["chest_rare"] = 1
	p["items"]["gear_box"] = 2
	p["items"]["gear_box_epic"] = 1
	for i in [0, 1, 0, 0, 2, 2]: Meta.learn_skill(p, "thunder", i)
	for e in ["fire", "water"]:
		Meta.learn_skill(p, e, 0)
		Meta.learn_skill(p, e, 1)
	Meta.set_active_skill(p, "thunder")
	for slot in ["helmet", "armor", "gloves", "boots"]: Meta.gear_add(p, slot, "green")
	var ex := {"gold": "armor", "purple": "gloves", "red": "boots", "blue": "helmet"}
	for r in ex: Meta.gear_add(p, String(ex[r]), String(r))["level"] = 5
	p["stage_best"] = {"81": 60, "80": 100}
	p["stage_claims"] = {"81": [25]}
func popups() -> void:
	for c in root.find_children("*", "", true, false):
		if c is RewardPopup: c.get_parent().queue_free()
	await fr(3)
func _run() -> void:
	pd = root.get_node("PlayerData"); acc = root.get_node("AccountService"); flow = root.get_node("GameFlow")
	DirAccess.make_dir_recursive_absolute(out)
	match part:
		"lobby": await _lobby()
		"battle": await _battle()
		"online": await _online()
	quit()
func _lobby() -> void:
	var st = root.get_node("Settings")
	pd.persist = false
	pd.reset()
	if want("login"):
		change_scene_to_file("res://scenes/login.tscn")
		await fr(20)
		await shot("login")
	pd.create_local("新玩家")
	st.tutorial = []
	acc.logged_in = true; acc.mode = "dev"
	change_scene_to_file("res://scenes/lobby.tscn")
	await fr(30); lobby = current_scene
	await shot("lobby_new")
	profile()
	for t in ["lobby_start", "lobby_upgrade", "lobby_missions", "lobby_weapons", "lobby_events"]: st.mark_tutorial(t)
	change_scene_to_file("res://scenes/lobby.tscn")
	await fr(30); lobby = current_scene
	var bp = lobby.get("_page")
	bp.stage = 81; bp.refresh()
	await shot("lobby")
	bp._toggle_diff_menu(); await shot("lobby_diff"); bp._toggle_diff_menu()
	bp._open_details(); await shot("stage_details")
	bp.stage = 80; bp.refresh(); bp._open_details(); await shot("stage_details_boss")
	lobby.close_sheet()
	bp.stage = 81; bp.refresh()
	bp._open_stage_list(); await shot("stage_list")
	lobby.open_energy(); await shot("energy")
	lobby.open_settings(); await shot("settings")
	lobby._confirm_delete(1); await shot("delete1")
	lobby._confirm_delete(2); await shot("delete2")
	lobby.close_sheet(); lobby.handle_back(); await shot("quit"); lobby.close_sheet()
	lobby.open_missions(); await fr(10); await shot("missions_daily")
	lobby._sheet.tab = "achievements"; lobby._sheet._redraw(); await shot("missions_achievements")
	lobby.close_sheet()
	lobby.open_mail(); await shot("mail_offline"); lobby.close_sheet()
	lobby.open_social(); await shot("social_offline"); lobby.close_sheet()
	lobby.open_ranking(); await shot("ranking_offline"); lobby.close_sheet()
	lobby.show_error("offline"); await shot("lobby_error"); lobby.show_error("")
	for s in ["deals", "gacha", "limited", "exchange", "topup"]:
		lobby.open_shop(s); await shot("shop_" + s)
	lobby.show_tab("character")
	var cp = lobby.get("_page")
	for t in ["skins", "skills", "gear", "bag"]:
		cp.tab = t; cp.refresh(); await shot("char_" + t)
	lobby.open_skill_tree(); await shot("skilltree", 20); lobby.close_sheet()
	lobby.show_tab("pets"); await shot("pets")
	var pp = lobby.get("_page")
	pp._open_detail(String((pd.profile["pets"]["owned"] as Dictionary).keys()[0])); await shot("pet_detail")
	for id in Meta.pet_ids():
		if not (pd.profile["pets"]["owned"] as Dictionary).has(id):
			pp._open_detail(id); await shot("pet_detail_locked"); break
	lobby.close_sheet()
	lobby.show_tab("weapons"); await shot("weapons")
	var wp = lobby.get("_page")
	for c in ["thrown", "sword", "polearm", "staff"]:
		wp._on_category(c); await shot("weapons_" + c)
	wp._open_detail("arc"); await shot("weapon_detail")
	wp._open_detail("missile"); await shot("weapon_detail_staff")
	wp._open_detail("glacier"); await shot("weapon_detail_locked")
	lobby.close_sheet()
	lobby.show_tab("events")
	var ep = lobby.get("_page")
	for s in ["dungeons", "hall", "daily", "raid"]:
		ep.sub = s; ep.refresh(); await shot("events_" + s)
	if want("reward"):
		RewardPopup.open(lobby, {"gold": 1200, "gems": 30, "shards": {"arc": 4, "missile": 3}, "items": {"chest_rare": 1}, "gear": [{"slot": "armor", "rarity": "purple"}]}, "")
		await shot("reward", 200); await popups()
func _battle_open(cfg: Dictionary) -> Node:
	flow.battle_stage = int(cfg.get("stage", 81)); flow.battle_difficulty = "normal"
	flow.battle_weapon = "cannon"; flow.battle_weapon_level = 5; flow.battle_turret_level = 40
	flow.battle_challenge = {}; flow.battle_raid = cfg.get("raid", {}); flow.battle_mode = cfg.get("mode", "stage"); flow.battle_key = cfg.get("key", "")
	flow.battle_subs = [] if cfg.has("solo") else [{"id": "arc", "level": 4}, {"id": "missile", "level": 4}]
	flow.battle_pets = [{"id": "ember_pig", "level": 10, "star": 3, "power": Meta.pet_power("ember_pig", 10, 3)}]
	flow.simulation = false
	flow.battle_bonus = {"attack_x": 1.0, "crit": 0.0, "rate_x": 1.0, "elite_x": 1.0, "chest_x": 1.0, "skill": "thunder", "skill_evolved": false, "cd_x": 1.0, "skill_x": 1.0}
	change_scene_to_file("res://scenes/battle.tscn")
	await fr(20)
	return current_scene
func _battle() -> void:
	profile()
	acc.logged_in = true; acc.mode = "dev"
	var b = await _battle_open({})
	var picker = b.get_node("CardPicker")
	var ws: Array = b.weapon_ids()
	for x in [["power", 0], ["rapid", 0], ["pierce", 1], ["area", 2]]:
		if SkillDB.applies(x[0], ws[x[1]]): picker.card_chosen.emit(x[0], "blue", ws[x[1]])
	await fr(260)
	await shot("battle")
	paused = true
	picker.open([{"id": "power", "rarity": "purple", "weapon": ws[0]}, {"id": "spread", "rarity": "blue", "weapon": ws[0]}, {"id": "elite", "rarity": "gold", "weapon": ws[2]}], b.skill_levels, b.skill_values, ws)
	await shot("cards", 40)
	picker.open([{"id": SkillDB.signature_for("arc"), "rarity": "gold", "weapon": "arc"}, {"id": "range", "rarity": "red", "weapon": "arc"}, {"id": "velocity", "rarity": "green", "weapon": "cannon"}], b.skill_levels, b.skill_values, ws)
	await shot("cards_sig", 40)
	picker.visible = false
	b.hud.show_pause(); await shot("pause")
	b.hud.show_result(true, 81, "normal", {"gold": 2116, "shards": {"laser": 4}, "gems": 0, "new_weapons": [], "first_clear": true}, true); await shot("result_win")
	b.hud.show_result(true, 80, "normal", {"gold": 940, "shards": {"laser": 1}, "new_weapons": [], "first_clear": false}, true); await shot("result_replay")
	b.hud.show_result(false, 81, "normal", {"gold": 210, "shards": {}}, true); await shot("result_lose")
	b.hud.show_result(false, 81, "normal", {"rejected": true}, true); await shot("result_rejected")
	b.hud.show_mode_result("dungeon", "gear", {"percent": 100, "gold": 500, "gear": [{"slot": "armor", "rarity": "blue"}, {"slot": "boots", "rarity": "green"}]}); await shot("result_dungeon")
	b.hud.show_mode_result("hall", "t1", {"percent": 64, "best": 64}); await shot("result_hall")
	b.hud.show_raid_result(123456, {"accepted": 123456, "raid": {"hp_left": 700, "hp_max": 1000}, "attempts_left": 2}); await shot("result_raid")
	b.hud.hide_overlay()
	b.hud.show_banner(root.get_node("I18n").t("mechanic.regen.banner"), Color(1, 0.6, 0.5)); await shot("battle_banner")
	for t in ["move", "defense_line", "chest"]:
		b.hud.show_tip(root.get_node("I18n").t("tutorial." + t)); await shot("battle_tip_" + t, 80 if t == "move" else 6)
	b.hud.show_tip("")
	paused = false
	if want("battle_raid"):
		b = await _battle_open({"raid": Balance.raid_info("abc", 5, 1)})
		await fr(200); await shot("battle_raid")
	if want("battle_dungeon"):
		b = await _battle_open({"mode": "dungeon", "key": "shard"})
		await fr(60); await shot("battle_dungeon")
	if want("loading"):
		for job in [["battle", {"stage": 81, "difficulty": "normal"}, "loading_battle"], ["lobby", {}, "loading_lobby"]]:
			var s = load("res://scripts/ui/loading_screen.gd").new()
			s.setup(String(job[0]), job[1])
			var layer := CanvasLayer.new(); layer.layer = 50
			root.add_child(layer); layer.add_child(s)
			await shot(job[2], 40)
			layer.queue_free(); await fr(2)
func post(path: String, body: Dictionary, token := "") -> Dictionary:
	var h := HTTPRequest.new(); root.add_child(h)
	var hd := ["Content-Type: application/json"]
	if token != "": hd.append("Authorization: Bearer " + token)
	h.request(OS.get_environment("EARTH_DEFENSE_SERVER") + path, hd, HTTPClient.METHOD_POST, JSON.stringify(body))
	var r = await h.request_completed
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	print("[http] ", path, " ", r[1])
	return d if d is Dictionary else {}
func _online() -> void:
	pd.persist = false; pd.reset()
	await acc.login("測試員")
	print("mode ", acc.mode)
	var hook: Dictionary = await acc.api.post_json("/api/v1/test/progress", {"normal": 40})
	pd.replace(hook["data"].get("profile", {}))
	var st = root.get_node("Settings")
	for t in ["lobby_start", "lobby_upgrade", "lobby_missions", "lobby_weapons", "lobby_events"]: st.mark_tutorial(t)
	change_scene_to_file("res://scenes/lobby.tscn"); await fr(60); lobby = current_scene
	lobby.open_mail(); await fr(120); await shot("mail")
	for c in lobby._sheet.find_children("*", "Button", true, false):
		if c.get_node_or_null("Text") and c.get_node("Text").text == root.get_node("I18n").t("mail.open"): c.pressed.emit(); break
	await shot("mail_open"); lobby.close_sheet()
	lobby.open_social(); await fr(120); await shot("social_friends_empty")
	lobby._sheet.tab = "guild"; lobby._sheet._redraw() if lobby._sheet.has_method("_redraw") else null; await shot("social_guild_none")
	lobby._sheet.tab = "party"; lobby._sheet._redraw() if lobby._sheet.has_method("_redraw") else null; await shot("social_party_none")
	await acc.social_action("/api/v1/parties/create", {})
	await acc.refresh_social()
	var code := String(acc.social["party"]["code"])
	var bd := await post("/api/v1/auth/guest", {"device_id": "audit-buddy-000001", "nickname": "隊友小明"})
	var bt := String(bd.get("token", ""))
	await post("/api/v1/test/progress", {"normal": 40}, bt)
	await post("/api/v1/parties/join", {"code": code}, bt)
	await post("/api/v1/friends/add", {"code": String(acc.social["me"]["code"])}, bt)
	lobby.open_social(); await fr(120); await shot("social_friends")
	lobby._sheet.tab = "party"; lobby._sheet._redraw() if lobby._sheet.has_method("_redraw") else null; await shot("social_party"); lobby.close_sheet()
	lobby.show_tab("events"); var ep = lobby.get("_page"); ep.sub = "raid"; ep.refresh(); await fr(90); await shot("raid_start")
	await acc.social_action("/api/v1/raids/start", {"group": "party"}); ep.refresh(); await fr(90); await shot("raid_card")
	lobby.open_ranking(); await fr(90); await shot("ranking"); lobby.close_sheet()
	lobby.open_settings(); await shot("settings_online")
