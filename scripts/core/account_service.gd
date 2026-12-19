extends Node
## 帳號與連線（自動載入的單例，名稱 AccountService）。
##
## 兩種模式：
## - online：有設定伺服器網址且連得上。用訪客帳號（裝置 ID）登入，
##   金幣、過關、升級都由伺服器計算後回傳，本機只是快取。
## - offline：沒設定伺服器或連不上。所有計算在本機用同一套公式，
##   存在 user://profile.json；之後連上線時把進度送上去合併。
##
## 伺服器網址：專案設定 earth_defense/server_url（預設空白 = 離線）。
## 也可以用環境變數 EARTH_DEFENSE_SERVER 覆蓋（自動測試用）。
## 狀態文字存成翻譯 key（status_key、status_args），顯示時才翻譯。

signal status_changed

const DEVICE_ID_PATH := "user://device_id"

var mode := "offline"
var status_key := "account.not_logged_in"
var status_args: Dictionary = {}
var logged_in := false
var api: ApiClient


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


func status_text() -> String:
	return I18n.t(status_key, status_args)


## 登入。有伺服器就用訪客帳號登入；沒有或失敗就進離線模式。
func login(nickname: String) -> void:
	api.base_url = server_url()
	api.token = ""
	if api.base_url == "":
		_login_offline(nickname, "account.offline_no_server", {})
		return
	_set_status("online", "account.connecting", {})
	var res := await api.post_json("/api/v1/auth/guest", {
		"device_id": device_id(),
		"nickname": nickname,
	})
	if not res["ok"]:
		if res["network_error"]:
			_login_offline(nickname, "account.offline_unreachable", {})
		else:
			_login_offline(nickname, "account.offline_server_error", {"code": str(res["status"])})
		return
	var data: Dictionary = res["data"]
	api.token = String(data.get("token", ""))
	var had_pending: bool = PlayerData.pending_sync
	var local_progress: Dictionary = PlayerData.profile.duplicate(true)
	PlayerData.replace(data.get("profile", {}))
	logged_in = true
	_set_status("online", "account.online", {})
	if had_pending:
		await _push_offline_progress(local_progress)


func logout() -> void:
	logged_in = false
	api.token = ""
	_set_status("offline", "account.not_logged_in", {})


## 回報戰鬥結果。回傳 {"reward": int, "first_clear": bool}。
func report_battle(stage: int, cleared: bool, duration_sec: float) -> Dictionary:
	if is_online():
		var res := await api.post_json("/api/v1/battles/result", {
			"stage": stage,
			"cleared": cleared,
			"duration_sec": duration_sec,
		})
		if res["ok"]:
			var data: Dictionary = res["data"]
			PlayerData.replace(data.get("profile", {}))
			return {"reward": int(data.get("reward", 0)), "first_clear": bool(data.get("first_clear", false))}
		if res["network_error"]:
			_go_offline_after_failure()
		else:
			push_warning("Server rejected battle result: %s" % str(res["data"]))
			return {"reward": 0, "first_clear": false, "rejected": true}
	var result: Dictionary = PlayerData.apply_battle_result_local(stage, cleared)
	_mark_pending()
	return result


func upgrade_turret() -> bool:
	if is_online():
		var res := await api.post_json("/api/v1/turret/upgrade", {})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			return true
		if not res["network_error"]:
			return false
		_go_offline_after_failure()
	var ok: bool = PlayerData.upgrade_turret_local()
	if ok:
		_mark_pending()
	return ok


func select_weapon(weapon_id: String) -> bool:
	if is_online():
		var res := await api.post_json("/api/v1/weapon/select", {"weapon": weapon_id})
		if res["ok"]:
			PlayerData.replace(res["data"].get("profile", {}))
			return true
		if not res["network_error"]:
			return false
		_go_offline_after_failure()
	var ok: bool = PlayerData.select_weapon_local(weapon_id)
	if ok:
		_mark_pending()
	return ok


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


func _login_offline(nickname: String, key: String, args: Dictionary) -> void:
	if not PlayerData.has_profile():
		PlayerData.create_local(nickname)
	logged_in = true
	_set_status("offline", key, args)


func _go_offline_after_failure() -> void:
	_set_status("offline", "account.offline_lost", {})


func _mark_pending() -> void:
	if server_url() != "":
		PlayerData.pending_sync = true
		PlayerData.save_local()


## 把離線時的進度送上伺服器合併（伺服器取較高的進度）。
func _push_offline_progress(local_profile: Dictionary) -> void:
	var res := await api.put_json("/api/v1/profile", {"profile": local_profile})
	if res["ok"]:
		PlayerData.replace(res["data"].get("profile", {}))


func _set_status(new_mode: String, key: String, args: Dictionary) -> void:
	mode = new_mode
	status_key = key
	status_args = args
	status_changed.emit()
