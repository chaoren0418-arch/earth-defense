extends Node
## 玩家存檔（自動載入的單例，名稱 PlayerData）。
##
## 存檔內容就是一份 profile 字典，本機存在 user://profile.json。
## 線上模式時，伺服器回傳的 profile 為準（金幣、進度由伺服器計算）；
## 離線模式時在本機用同一套公式（Balance）計算，下次連上線再同步。

signal changed

const SAVE_PATH := "user://profile.json"
const SAVE_VERSION := 1

var profile: Dictionary = {}
## 離線時有進度還沒傳到伺服器。
var pending_sync := false
## 測試用：不要讀寫本機檔案。
var persist := true


func _ready() -> void:
	load_local()


static func default_profile() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"player_id": "",
		"nickname": "",
		"gold": 0,
		"turret_level": 1,
		"highest_cleared": 0,
		"selected_weapon": "cannon",
		"stats": {"battles": 0, "clears": 0},
		"revision": 0,
	}


func has_profile() -> bool:
	return String(profile.get("player_id", "")) != ""


func load_local() -> void:
	profile = default_profile()
	pending_sync = false
	if not persist or not FileAccess.file_exists(SAVE_PATH):
		return
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Save file is corrupt; starting a new profile")
		return
	var saved: Dictionary = data.get("profile", {})
	for key in saved:
		profile[key] = saved[key]
	pending_sync = bool(data.get("pending_sync", false))
	_sanitize()


func save_local() -> void:
	if not persist:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write save file: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify({"profile": profile, "pending_sync": pending_sync}, "  "))


## 建立新的本機存檔（離線第一次進遊戲）。
func create_local(nickname: String) -> void:
	profile = default_profile()
	profile["player_id"] = "local-" + _random_id()
	profile["nickname"] = _clean_nickname(nickname)
	pending_sync = false
	save_local()
	changed.emit()


## 用伺服器回傳的 profile 覆蓋本機。
func replace(server_profile: Dictionary) -> void:
	profile = default_profile()
	for key in server_profile:
		profile[key] = server_profile[key]
	_sanitize()
	pending_sync = false
	save_local()
	changed.emit()


func reset() -> void:
	profile = default_profile()
	pending_sync = false
	if persist and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	changed.emit()


# --- 讀取 ---

## 沒取名字時顯示目前語系的預設稱呼。
func nickname() -> String:
	var n := String(profile.get("nickname", ""))
	return n if n != "" else I18n.t("common.default_nickname")


func gold() -> int:
	return int(profile.get("gold", 0))


func turret_level() -> int:
	return int(profile.get("turret_level", 1))


func highest_cleared() -> int:
	return int(profile.get("highest_cleared", 0))


func selected_weapon() -> String:
	return String(profile.get("selected_weapon", "cannon"))


## 可以挑戰的最高關（已過關的下一關）。
func max_playable_stage() -> int:
	return mini(highest_cleared() + 1, Balance.max_stage())


# --- 離線（本機）計算，規則和伺服器相同 ---

func apply_battle_result_local(stage: int, cleared: bool) -> Dictionary:
	var first_clear := cleared and stage > highest_cleared()
	var reward := Balance.battle_reward(stage, cleared, first_clear)
	profile["gold"] = gold() + reward
	if cleared and stage > highest_cleared():
		profile["highest_cleared"] = stage
	var stats: Dictionary = profile.get("stats", {})
	stats["battles"] = int(stats.get("battles", 0)) + 1
	if cleared:
		stats["clears"] = int(stats.get("clears", 0)) + 1
	profile["stats"] = stats
	_touch()
	return {"reward": reward, "first_clear": first_clear}


func upgrade_turret_local() -> bool:
	var level := turret_level()
	if level >= Balance.turret_level_max():
		return false
	var cost := Balance.upgrade_cost(level)
	if gold() < cost:
		return false
	profile["gold"] = gold() - cost
	profile["turret_level"] = level + 1
	_touch()
	return true


func select_weapon_local(weapon_id: String) -> bool:
	if not WeaponDB.WEAPONS.has(weapon_id):
		return false
	if not Balance.weapon_unlocked(weapon_id, highest_cleared()):
		return false
	profile["selected_weapon"] = weapon_id
	_touch()
	return true


func _touch() -> void:
	save_local()
	changed.emit()


func _sanitize() -> void:
	profile["gold"] = maxi(0, int(profile.get("gold", 0)))
	profile["turret_level"] = clampi(int(profile.get("turret_level", 1)), 1, Balance.turret_level_max())
	profile["highest_cleared"] = clampi(int(profile.get("highest_cleared", 0)), 0, Balance.max_stage())
	if not WeaponDB.WEAPONS.has(selected_weapon()) or not Balance.weapon_unlocked(selected_weapon(), highest_cleared()):
		profile["selected_weapon"] = "cannon"


static func _clean_nickname(nickname: String) -> String:
	return nickname.strip_edges().substr(0, 12)


static func _random_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(12)
	return bytes.hex_encode()
