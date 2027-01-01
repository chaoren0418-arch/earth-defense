extends Node
## 帳號與連線（自動載入的單例，名稱 AccountService）。
##
## 三種模式：
## - online：有設定伺服器網址且連得上。用訪客帳號（裝置 ID）登入，
##   開戰前先跟伺服器拿「開戰憑證」，金幣、碎片、過關、升級、商店都由伺服器計算後回傳，本機只是快取。
## - dev（開發模式）：沒設定伺服器（目前的測試版）。所有計算在本機用同一套規則（Rules），存在 user://profile.json。
## - offline：有設定伺服器但連不上。防作弊：只能重打已經過的關當練習，沒有獎勵，
##   也不能升級、買東西；新進度一定要連上伺服器才算。
##
## 伺服器網址：專案設定 earth_defense/server_url（預設空白 = 開發模式）。
## 也可以用環境變數 EARTH_DEFENSE_SERVER 覆蓋（自動測試用）。
## 狀態文字存成翻譯 key（status_key、status_args），顯示時才翻譯。

signal status_changed

const DEVICE_ID_PATH := "user://device_id"

var mode := "offline"
var status_key := "account.not_logged_in"
var status_args: Dictionary = {}
var logged_in := false
var api: ApiClient
## 伺服器發的開戰憑證（線上模式）；開發模式是本機產生的編號，復活費用它認是哪一場。
var _battle_id := ""
## 登入時退還的復活費 {gold, gems}（上一場付了錢卻沒打完），大廳顯示過就清掉。
var revive_refund: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	api = ApiClient.new()
	add_child(api)


func server_url() -> String:
	var env := OS.get_environment("EARTH_DEFENSE_SERVER")
	if env != "":
		return env
	return String(ProjectSettings.get_setting("earth_defense/server_url", ""))


func is_online() -> bool:
	return mode == "online"


func is_dev() -> bool:
	return mode == "dev"


## 能不能改變進度（升級、購買、拿獎勵）：離線練習時不行。
func can_progress() -> bool:
	return mode == "online" or mode == "dev"


func status_text() -> String:
	return I18n.t(status_key, status_args)


## 登入。有伺服器就用訪客帳號登入；沒設定伺服器就進開發模式；連不上就進離線練習。
func login(nickname: String) -> void:
	api.base_url = server_url()
	api.token = ""
	if api.base_url == "":
		if not PlayerData.has_profile():
			PlayerData.create_local(nickname)
		logged_in = true
		Rules.day_offset_hours = 0.0
		if PlayerData.profile.has("revive"):
			_take_refund(Meta.revive_refund(PlayerData.profile))
			PlayerData.save_local()
		_set_status("dev", "account.dev_mode", {})
		return
	_set_status("online", "account.connecting", {})
	var res := await api.post_json("/api/v1/auth/guest", {
		"device_id": device_id(),
		"nickname": nickname,
	})
	if not res["ok"]:
		var code := String(res["data"].get("error", "")) if not res["network_error"] else ""
		if code == "banned" or code == "rate_limited":
			# 停權或登入太頻繁：不進離線模式，留在登入畫面顯示原因
			logged_in = false
			_set_status("offline", "error." + code, {})
			return
		_login_offline(nickname, "account.offline_unreachable" if res["network_error"] else "account.offline_server_error",
			{} if res["network_error"] else {"code": str(res["status"])})
		return
	var data: Dictionary = res["data"]
	api.token = String(data.get("token", ""))
	PlayerData.replace(data.get("profile", {}))
	_take_refund(data.get("revive_refund", {}))
	_apply_region(data)
	logged_in = true
	_set_status("online", "account.online", {})


## Google 登入。還沒登入時：用 Google 帳號登入（第一次會建新帳號）。
## 已經用訪客帳號連線時：把 Google 綁到目前的帳號，換手機時用 Google 登入就能拿回進度。
## 回傳錯誤代碼，成功是空字串。
func login_google(nickname: String) -> String:
	if server_url() == "":
		return "needs_server"
	var got: Dictionary = await GoogleSignIn.get_id_token()
	if not bool(got.get("ok", false)):
		return String(got.get("error", "google_failed"))
	var linking := logged_in and mode == "online"
	if not linking:
		api.base_url = server_url()
		api.token = ""
	var res := await api.post_json("/api/v1/auth/google", {"id_token": got["token"], "nickname": nickname})
	if not res["ok"]:
		if res["network_error"]:
			return "offline"
		return String(res["data"].get("error", "server"))
	var data: Dictionary = res["data"]
	api.token = String(data.get("token", ""))
	PlayerData.replace(data.get("profile", {}))
	_take_refund(data.get("revive_refund", {}))
	_apply_region(data)
	logged_in = true
	_set_status("online", "account.online_google", {})
	return ""


## 離線（有設定伺服器但連不上）時試著重新連線；成功就回到連線模式並用伺服器的存檔。
## 離線時只能練習、不會改到進度，所以直接用伺服器的存檔不會蓋掉任何東西。
func reconnect() -> bool:
	if mode != "offline" or not logged_in or server_url() == "" or _reconnecting:
		return false
	_reconnecting = true
	var res := await api.post_json("/api/v1/auth/guest", {"device_id": device_id(), "nickname": String(PlayerData.profile.get("nickname", ""))})
	_reconnecting = false
	if not res["ok"]:
		return false
	api.token = String(res["data"].get("token", ""))
	PlayerData.replace(res["data"].get("profile", {}))
	_take_refund(res["data"].get("revive_refund", {}))
	_apply_region(res["data"])
	_set_status("online", "account.online", {})
	return true


var _reconnecting := false


func google_linked() -> bool:
	return bool(PlayerData.profile.get("linked", {}).get("google", false))


func logout() -> void:
	logged_in = false
	api.token = ""
	_set_status("offline", "account.not_logged_in", {})


## 開戰前呼叫。回傳 {"ok": bool, "error": 錯誤代碼, "practice": 是否為離線練習}。
func begin_battle(stage: int, difficulty: String, weapon_id: String) -> Dictionary:
	_battle_id = _local_battle_id()
	battle_mode = "stage"
	if mode == "offline":
		if PlayerData.is_cleared(stage, difficulty):
			return {"ok": true, "practice": true}
		return {"ok": false, "error": "offline_new_stage"}
	if not PlayerData.can_play(stage, difficulty):
		return {"ok": false, "error": "stage_locked"}
	if PlayerData.energy() < Meta.stage_energy_cost(stage, difficulty):
		return {"ok": false, "error": "not_enough_energy"}
	if mode == "online":
		var res := await api.post_json("/api/v1/battles/start", {"stage": stage, "difficulty": difficulty, "weapon": weapon_id})
		if res["ok"]:
			_battle_id = String(res["data"].get("battle_id", ""))
			if res["data"].has("profile"):
				PlayerData.replace(res["data"]["profile"])
			return {"ok": true}
		if res["network_error"]:
			_go_offline_after_failure()
			return await begin_battle(stage, difficulty, weapon_id)
		return {"ok": false, "error": String(res["data"].get("error", "server"))}
	var err := Meta.energy_spend(PlayerData.profile, now_unix(), Meta.stage_energy_cost(stage, difficulty))
	if err != "":
		return {"ok": false, "error": err}
	PlayerData.save_local()
	PlayerData.changed.emit()
	return {"ok": true}


## 現在的 Unix 秒數（體力回復用）。
func now_unix() -> int:
	return int(Time.get_unix_time_from_system())


## 副本或挑戰大廳開戰。kind = "dungeon"（key = 副本）或 "hall"（key = 難度 t1～t4）。不花體力。
## 回傳 {"ok", "error"}。離線不能打（獎勵要伺服器發）。
var battle_key := ""


func begin_mode(kind: String, key: String, weapon_id: String) -> Dictionary:
	_battle_id = _local_battle_id()
	battle_mode = kind
	battle_key = key
	if mode == "offline":
		return {"ok": false, "error": "offline_challenge"}
	if kind == "dungeon":
		var e := Meta.check_dungeon_start(PlayerData.profile, key, Rules.today())
		if e != "":
			return {"ok": false, "error": e}
	elif not Meta.hall_unlocked(PlayerData.profile) or Meta.hall_tier(key).is_empty():
		return {"ok": false, "error": "locked"}
	if mode == "online":
		var body := {"mode": kind, "weapon": weapon_id}
		body["dungeon" if kind == "dungeon" else "tier"] = key
		var res := await api.post_json("/api/v1/battles/start", body)
		if res["ok"]:
			_battle_id = String(res["data"].get("battle_id", ""))
			return {"ok": true}
		if res["network_error"]:
			_go_offline_after_failure()
			return {"ok": false, "error": "offline_challenge"}
		return {"ok": false, "error": String(res["data"].get("error", "server"))}
	return {"ok": true}


## 養成動作（寵物、裝備、造型、能力、商店、關卡寶箱、挑戰大廳領獎、買體力）：線上送伺服器、開發模式在本機算。
## 回傳錯誤代碼（成功是空字串）；結果放在 last_meta。
var last_meta: Dictionary = {}


func meta(action: String, args: Dictionary = {}) -> String:
	last_meta = {}
	if mode == "online":
		var res := await api.post_json("/api/v1/meta", {"action": action, "args": args})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			last_meta = res["data"].get("result", {})
			return ""
		if res["network_error"]:
			_go_offline_after_failure()
			return "offline"
		if res["data"].has("profile"):
			PlayerData.replace(res["data"]["profile"])
		return String(res["data"].get("error", "server"))
	# 換副武器和換主武器一樣不算進度，離線也可以換（練習用）。
	if mode == "dev" or action == "weapon_slot":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		last_meta = Meta.dispatch(PlayerData.profile, action, args, now_unix(), Rules.today(), rng)
		var err := String(last_meta.get("error", ""))
		PlayerData.save_local()
		PlayerData.changed.emit()
		return err
	return "offline"


## 這場是一般關卡（stage）還是每日挑戰（challenge）。
var battle_mode := "stage"
## 這場每日挑戰的內容（Balance.challenge_info），連線時以伺服器給的為準。
var challenge: Dictionary = {}


## 每日挑戰開戰前呼叫。回傳 {"ok", "error", "challenge": 內容}。離線不能打（獎勵要伺服器發）。
func begin_challenge(weapon_id: String) -> Dictionary:
	_battle_id = _local_battle_id()
	battle_mode = "challenge"
	challenge = {}
	if mode == "offline":
		return {"ok": false, "error": "offline_challenge"}
	var info := PlayerData.challenge_today()
	if info.is_empty():
		return {"ok": false, "error": "challenge_locked"}
	if PlayerData.challenge_done_today():
		return {"ok": false, "error": "challenge_done"}
	if mode == "online":
		var res := await api.post_json("/api/v1/battles/start", {"mode": "challenge", "weapon": weapon_id})
		if res["ok"]:
			_battle_id = String(res["data"].get("battle_id", ""))
			info = res["data"].get("challenge", info)
		elif res["network_error"]:
			_go_offline_after_failure()
			return {"ok": false, "error": "offline_challenge"}
		else:
			return {"ok": false, "error": String(res["data"].get("error", "server"))}
	challenge = info
	return {"ok": true, "challenge": info}


# --- 復活（規則在 Meta.revive_*、server/meta.py）---------------------

static func _new_battle_id() -> String:
	return "local-" + Crypto.new().generate_random_bytes(8).hex_encode()


func _local_battle_id() -> String:
	return _new_battle_id() if mode == "dev" else ""


func _take_refund(r: Dictionary) -> void:
	if int(r.get("gold", 0)) > 0 or int(r.get("gems", 0)) > 0:
		revive_refund = {"gold": int(r.get("gold", 0)), "gems": int(r.get("gems", 0))}


## 這場能不能復活（模式允許、不是離線練習）。
func can_revive() -> bool:
	return can_progress() and _battle_id != "" and (Balance.config()["revive"]["modes"] as Array).has(battle_mode)


## 付第 n 次復活的錢。回傳錯誤代碼，成功是空字串。
## 連不上時不會把這場判成離線：回傳 "offline"，玩家可以再按一次；同一次重送，伺服器不會再扣。
func pay_revive(stage: int, difficulty: String, n: int, price: int) -> String:
	if mode == "online":
		var body := {"battle_id": _battle_id, "n": n, "price": price}
		var res := await api.post_json("/api/v1/battles/revive", body)
		if res["network_error"]:
			res = await api.post_json("/api/v1/battles/revive", body)
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			return ""
		if res["network_error"]:
			return "offline"
		return String(res["data"].get("error", "server"))
	if mode != "dev":
		return "offline"
	var err := String(Meta.revive_pay(PlayerData.profile, _battle_id, stage, difficulty, n)["error"])
	if err == "":
		PlayerData.save_local()
		PlayerData.changed.emit()
	return err


## 前 k 次復活用掉了（又走到終點、或中途放棄），之後不退費。不用等結果，失敗也不影響遊戲。
func use_revives(k: int) -> void:
	if k <= 0 or _battle_id == "":
		return
	if mode == "online":
		await api.post_json("/api/v1/battles/revive", {"battle_id": _battle_id, "done": k})
	elif mode == "dev":
		Meta.revive_done(PlayerData.profile, _battle_id, k)
		PlayerData.save_local()


## 回報戰鬥結果。回傳 {"gold", "gems", "shards": {武器: 數量}, "first_clear", "new_weapons", "practice"}。
## revives：這場真的復活了幾次（付了卻沒復活成的會退還）。
func report_battle(stage: int, difficulty: String, cleared: bool, duration_sec: float, weapon_id: String, kills := 0, revives := 0) -> Dictionary:
	if mode == "online" and _battle_id != "":
		var res := await api.post_json("/api/v1/battles/result", {
			"battle_id": _battle_id,
			"cleared": cleared,
			"duration_sec": duration_sec,
			"kills": kills,
			"revives": revives,
		})
		_battle_id = ""
		if res["ok"]:
			var data: Dictionary = res["data"]
			PlayerData.replace(data.get("profile", {}))
			var out: Dictionary = data.get("result", {})
			return out
		if res["network_error"]:
			# 連線在戰鬥中斷掉：這場不算（防作弊），下次連上再打。
			_go_offline_after_failure()
			return {"gold": 0, "gems": 0, "shards": {}, "first_clear": false, "new_weapons": [], "lost": true}
		push_warning("Server rejected battle result: %s" % str(res["data"]))
		return {"gold": 0, "gems": 0, "shards": {}, "first_clear": false, "new_weapons": [], "rejected": true}
	if mode == "dev":
		Meta.revive_settle(PlayerData.profile, _battle_id, revives)
		_battle_id = ""
		if battle_mode == "challenge":
			return PlayerData.apply_challenge_local(String(challenge.get("day", Rules.today())), cleared, kills)
		if battle_mode == "dungeon" or battle_mode == "hall":
			var p := PlayerData.profile
			var params := Meta.dungeon_params(p, battle_key) if battle_mode == "dungeon" else Meta.hall_params(p, battle_key, Meta.week_of(Rules.today()))
			var pct := 100 if cleared else clampi((maxi(0, kills) * 100) / maxi(1, int(params["cells"])), 0, 99)
			var r := {}
			if battle_mode == "dungeon":
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				r = Meta.apply_dungeon(p, battle_key, pct, Rules.today(), rng)
			else:
				r = Meta.apply_hall(p, battle_key, pct, Meta.week_of(Rules.today()))
			Progression.track(p, "battles", 1, Rules.today())
			r["mode"] = battle_mode
			if not r.has("gold"):
				r["gold"] = 0
			PlayerData.save_local()
			PlayerData.changed.emit()
			return r
		return PlayerData.apply_battle_result_local(stage, difficulty, cleared, weapon_id, kills)
	return {"gold": 0, "gems": 0, "shards": {}, "first_clear": false, "new_weapons": [], "practice": true}


# --- 社交（好友、公會、隊伍）與團隊討伐：全部要連上伺服器 ------------------------

## 最近一次讀到的社交資料（GET /api/v1/social）。
var social: Dictionary = {}


## 讀取好友、公會、隊伍、討伐的最新狀態。回傳錯誤代碼，成功是空字串。
func refresh_social() -> String:
	if mode != "online":
		return "needs_server"
	var res := await api.get_json("/api/v1/social")
	if res["ok"]:
		social = res["data"]
		return ""
	if res["network_error"]:
		_go_offline_after_failure()
		return "offline"
	return String(res["data"].get("error", "server"))


## 上一次社交動作伺服器回的 data（討伐領獎的 reward 在這裡）。
var last_social: Dictionary = {}


## 社交動作（加好友、建公會、組隊、開討伐……）。成功後會重新讀社交資料。
func social_action(path: String, body: Dictionary = {}) -> String:
	if mode != "online":
		return "needs_server"
	var res := await api.post_json(path, body)
	if res["ok"]:
		last_social = res["data"]
		if res["data"].has("profile"):
			PlayerData.replace(res["data"]["profile"])
		return await refresh_social()
	if res["network_error"]:
		_go_offline_after_failure()
		return "offline"
	return String(res["data"].get("error", "server"))


## 討伐開戰：伺服器給開戰憑證和這場的內容（等級、路線、機制、階段）。
func begin_raid(raid_id: String, weapon_id: String, use_gems := false) -> Dictionary:
	_battle_id = ""
	battle_mode = "raid"
	if mode != "online":
		return {"ok": false, "error": "needs_server"}
	var res := await api.post_json("/api/v1/raids/battle", {"raid_id": raid_id, "weapon": weapon_id, "use_gems": use_gems})
	if res["ok"]:
		_battle_id = String(res["data"].get("battle_id", ""))
		var info: Dictionary = res["data"].get("raid", {})
		info["raid_id"] = raid_id
		if res["data"].has("profile"):
			PlayerData.replace(res["data"]["profile"])
		return {"ok": true, "raid": info}
	if res["network_error"]:
		_go_offline_after_failure()
		return {"ok": false, "error": "offline"}
	return {"ok": false, "error": String(res["data"].get("error", "server"))}


## 回報討伐傷害。伺服器依戰力和經過時間決定承認多少，回傳 {accepted, raid, killed, attempts_left}。
func report_raid(damage: int, duration_sec: float) -> Dictionary:
	if mode != "online" or _battle_id == "":
		return {"error": "needs_server"}
	var res := await api.post_json("/api/v1/raids/result", {"battle_id": _battle_id, "damage": damage, "duration_sec": duration_sec})
	_battle_id = ""
	if res["ok"]:
		if res["data"].has("profile"):
			PlayerData.replace(res["data"]["profile"])
		return res["data"]
	if res["network_error"]:
		_go_offline_after_failure()
		return {"error": "connection_lost"}
	return {"error": String(res["data"].get("error", "server"))}


# --- 每日任務、成就、七日登入 -----------------------------------------------

## 最近一次的任務畫面內容（Progression.view 的格式）。連線時以伺服器為準。
var missions: Dictionary = {}
## 最近一次領到的獎勵 {gold, gems, items}。
var last_claim: Dictionary = {}


## 重新讀任務。連線時問伺服器；開發模式在本機算；離線時顯示本機最後的狀態（不能領）。
func refresh_missions() -> String:
	if mode == "online":
		var res := await api.get_json("/api/v1/missions")
		if res["ok"]:
			missions = res["data"].get("missions", {})
			return ""
		if res["network_error"]:
			_go_offline_after_failure()
		else:
			return String(res["data"].get("error", "server"))
	missions = Progression.view(PlayerData.profile, Rules.today(), mode == "online")
	return ""


## 大廳紅點數字（用最近一次讀到的任務內容；開發模式即時算）。
func missions_badge() -> int:
	if mode == "dev":
		return Progression.count_claimable(PlayerData.profile, Rules.today(), false)
	if missions.is_empty():
		return 0
	var n := 0
	for m in missions.get("daily", []):
		n += 1 if bool(m.get("claimable", false)) else 0
	for a in missions.get("achievements", []):
		n += 1 if bool(a.get("claimable", false)) else 0
	n += 1 if bool(missions.get("bonus", {}).get("claimable", false)) else 0
	n += 0 if bool(missions.get("login", {}).get("claimed_today", true)) else 1
	return n


## 領獎 kind：daily、bonus、achievement、login。回傳錯誤代碼，成功是空字串（獎勵在 last_claim）。
func claim_mission(kind: String, id := "") -> String:
	last_claim = {}
	if mode == "online":
		var res := await api.post_json("/api/v1/missions/claim", {"kind": kind, "id": id})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			missions = res["data"].get("missions", {})
			last_claim = res["data"].get("claimed", {}).get("reward", {})
			return ""
		if res["network_error"]:
			_go_offline_after_failure()
			return "offline"
		return String(res["data"].get("error", "server"))
	if mode != "dev":
		return "offline"
	var p := PlayerData.profile
	var day := Rules.today()
	var out: Dictionary
	match kind:
		"daily":
			out = Progression.claim_daily(p, id, day, false)
		"bonus":
			out = Progression.claim_bonus(p, day, false)
		"achievement":
			out = Progression.claim_achievement(p, id, false)
		"login":
			out = Progression.claim_login(p, day)
		_:
			out = {"error": "bad_mission"}
	var err := String(out.get("error", ""))
	if err == "":
		last_claim = out.get("reward", {})
		PlayerData.save_local()
		PlayerData.changed.emit()
	missions = Progression.view(p, day, false)
	return err


# --- 信箱、排行榜、刪除帳號 -------------------------------------------------

## 最近一次讀到的信箱 {mails, unread}。信箱要連上伺服器。
var mailbox: Dictionary = {}
var mail_unread := 0


func refresh_mail() -> String:
	if mode != "online":
		mailbox = {}
		mail_unread = 0
		return "needs_server"
	var res := await api.get_json("/api/v1/mail")
	return _take_mail(res)


## action：read、claim、delete。claim 不帶 id 就全部領。
func mail_action(action: String, id := -1) -> String:
	if mode != "online":
		return "needs_server"
	var body := {}
	if action == "claim":
		body = {"ids": [] if id < 0 else [id]}
	else:
		body = {"id": id}
	var res := await api.post_json("/api/v1/mail/" + action, body)
	last_claim = {}
	if res["ok"] and res["data"].has("claimed"):
		last_claim = res["data"]["claimed"].get("reward", {})
	return _take_mail(res)


func _take_mail(res: Dictionary) -> String:
	if res["ok"]:
		mailbox = res["data"]
		mail_unread = int(mailbox.get("unread", 0))
		if mailbox.has("profile"):
			PlayerData.replace(mailbox["profile"])
		return ""
	if res["network_error"]:
		_go_offline_after_failure()
		return "offline"
	return String(res["data"].get("error", "server"))


## 排行榜 board：normal、hard、hell、guild；scope：global、friends、guild。回傳 {"error", 其餘是伺服器的內容}。
func ranking(board: String, scope: String) -> Dictionary:
	if mode != "online":
		return {"error": "needs_server"}
	var res := await api.get_json("/api/v1/ranking?board=%s&scope=%s" % [board.uri_encode(), scope.uri_encode()])
	if res["ok"]:
		var out: Dictionary = res["data"]
		out["error"] = ""
		return out
	if res["network_error"]:
		_go_offline_after_failure()
		return {"error": "offline"}
	return {"error": String(res["data"].get("error", "server"))}


## 刪除帳號。連線時刪掉伺服器上的資料；開發模式刪掉本機存檔。兩種都會登出。
func delete_account() -> String:
	if mode == "online":
		var res := await api.post_json("/api/v1/account/delete", {"confirm": "DELETE"})
		if not res["ok"]:
			if res["network_error"]:
				_go_offline_after_failure()
				return "offline"
			return String(res["data"].get("error", "server"))
	elif mode != "dev":
		return "offline"
	PlayerData.reset()
	if FileAccess.file_exists(DEVICE_ID_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DEVICE_ID_PATH))
	mailbox = {}
	mail_unread = 0
	missions = {}
	logout()
	return ""


func upgrade_turret(count := 1) -> String:
	return await _call_or_local("/api/v1/turret/upgrade", {"count": count}, func() -> String: return Rules.upgrade_turret(PlayerData.profile, count))


func upgrade_weapon(weapon_id: String, use_gold: bool) -> String:
	return await _call_or_local("/api/v1/weapons/upgrade", {"weapon": weapon_id, "use_gold": use_gold},
		func() -> String: return Rules.upgrade_weapon(PlayerData.profile, weapon_id, use_gold))


## 每日商店買到的東西（{gold} 或 {item} 或 {weapon, shards, new_weapons}），給獲得彈窗用。
var last_buy: Dictionary = {}
## 上一次成功的請求回的 data（_call_or_local 用）。
var _last_data: Dictionary = {}


func buy(slot: String) -> String:
	last_buy = {}
	var err := await _call_or_local("/api/v1/shop/buy", {"slot": slot, "day": Rules.today()},
		func() -> String:
			var r: Dictionary = Rules.buy(PlayerData.profile, slot, Rules.today())
			last_buy = r
			return String(r.get("error", "")))
	if err == "" and mode == "online":
		last_buy = _last_data.get("bought", {})
	return err


## 開背包裡的寶箱。回傳 {"error", "gold", "shards", "new_weapons"}。
var last_open: Dictionary = {}


func open_item(item_id: String) -> String:
	last_open = {}
	if mode == "online":
		var res := await api.post_json("/api/v1/items/open", {"item": item_id})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			last_open = res["data"].get("opened", {})
			return ""
		if res["network_error"]:
			_go_offline_after_failure()
			return "offline"
		return String(res["data"].get("error", "server"))
	if mode == "dev":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		last_open = Rules.open_chest(PlayerData.profile, item_id, rng)
		var err := String(last_open.get("error", ""))
		if err == "":
			PlayerData.save_local()
			PlayerData.changed.emit()
		return err
	return "offline"


func select_weapon(weapon_id: String) -> bool:
	if not PlayerData.owns(weapon_id):
		return false
	if mode == "online":
		var res := await api.post_json("/api/v1/weapon/select", {"weapon": weapon_id})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			return true
		if not res["network_error"]:
			return false
		_go_offline_after_failure()
	# 選武器不算進度，離線也可以換（練習用）。
	PlayerData.profile["selected_weapon"] = weapon_id
	Meta.drop_from_loadout(PlayerData.profile, weapon_id)
	PlayerData.save_local()
	PlayerData.changed.emit()
	return true


## 會改變進度的操作：線上送伺服器、開發模式在本機算、離線不允許。回傳錯誤代碼（成功是空字串）。
func _call_or_local(path: String, body: Dictionary, local: Callable) -> String:
	if mode == "online":
		var res := await api.post_json(path, body)
		if res["ok"]:
			_last_data = res["data"]
			PlayerData.replace(res["data"].get("profile", {}))
			return ""
		if res["network_error"]:
			_go_offline_after_failure()
			return "offline"
		return String(res["data"].get("error", "server"))
	if mode == "dev":
		var err: String = local.call()
		if err == "":
			PlayerData.save_local()
			PlayerData.changed.emit()
		return err
	return "offline"


func device_id() -> String:
	if FileAccess.file_exists(DEVICE_ID_PATH):
		var saved := FileAccess.get_file_as_string(DEVICE_ID_PATH).strip_edges()
		if saved != "":
			return saved
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var f := FileAccess.open(DEVICE_ID_PATH, FileAccess.WRITE)
	if f:
		f.store_string(id)
	return id


## 伺服器登入回應裡的區域：這一區的每日重置時間（見 data/regions.json、docs/MULTI_REGION.md）。
func _apply_region(data: Dictionary) -> void:
	var region: Variant = data.get("region", null)
	if region is Dictionary:
		Rules.day_offset_hours = float(region.get("day_offset_hours", 0.0))
		server_region = String(region.get("id", ""))


## 連線時這個帳號所在的區域（dev、asia…）；開發模式是空字串。
var server_region := ""


func _login_offline(nickname: String, key: String, args: Dictionary) -> void:
	if not PlayerData.has_profile():
		PlayerData.create_local(nickname)
	logged_in = true
	_set_status("offline", key, args)


func _go_offline_after_failure() -> void:
	_set_status("offline", "account.offline_lost", {})


func _set_status(new_mode: String, key: String, args: Dictionary) -> void:
	mode = new_mode
	status_key = key
	status_args = args
	status_changed.emit()
