extends Node
## 玩家存檔（自動載入的單例，名稱 PlayerData）。
##
## 存檔內容就是一份 profile 字典，本機存在 user://profile.json：
##   gold、gems、turret_level
##   progress：{normal, hard, hell} 各難度通過的最高關（每個難度要依序過關；困難要先過普通、地獄要先過困難）
##   weapons：{武器: {"level": 0=還沒擁有, "shards": 持有碎片}}，集滿碎片得到武器、用碎片升級
##   selected_weapon、shop（今天買過哪幾格）、stats
##
## 誰說了算（見 AccountService）：
## - 連線：伺服器回傳的 profile 為準，本機只是快取。
## - 開發模式（沒設定伺服器，目前的測試版）：在本機用同一套規則計算（本檔的 *_local 函式，和 server/app.py 對應）。
## - 離線（有設定伺服器但連不上）：只能重打已過的關當練習，不給獎勵、不能升級或購買。

signal changed

const SAVE_PATH := "user://profile.json"
const SAVE_VERSION := 2

var profile: Dictionary = {}
## 測試用：不要讀寫本機檔案。
var persist := true


func _ready() -> void:
	load_local()


static func default_profile() -> Dictionary:
	return Rules.default_profile(SAVE_VERSION)


func has_profile() -> bool:
	return String(profile.get("player_id", "")) != ""


func load_local() -> void:
	profile = default_profile()
	if not persist or not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Save file is corrupt; starting a new profile")
		return
	_merge_into_default(data.get("profile", {}))


func save_local() -> void:
	if not persist:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write save file: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify({"profile": profile}, "  "))


## 建立新的本機存檔（開發模式第一次進遊戲）。
func create_local(nickname: String) -> void:
	profile = default_profile()
	profile["player_id"] = "local-" + _random_id()
	profile["nickname"] = _clean_nickname(nickname)
	save_local()
	changed.emit()


## 用伺服器回傳的 profile 覆蓋本機。
func replace(server_profile: Dictionary) -> void:
	_merge_into_default(server_profile)
	save_local()
	changed.emit()


func reset() -> void:
	profile = default_profile()
	if persist and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	changed.emit()


func _merge_into_default(saved: Dictionary) -> void:
	profile = default_profile()
	for key in saved:
		if key == "weapons" or key == "progress":
			continue
		profile[key] = saved[key]
	var progress: Dictionary = profile["progress"]
	var saved_progress = saved.get("progress", {})
	if typeof(saved_progress) == TYPE_DICTIONARY:
		for d in progress:
			progress[d] = int(saved_progress.get(d, 0))
	# 第一版存檔只有 highest_cleared：當成普通難度的進度，已經過的新武器入手關直接給武器。
	if int(saved.get("version", 1)) < 2:
		progress["normal"] = int(saved.get("highest_cleared", 0))
	var saved_weapons = saved.get("weapons", {})
	if typeof(saved_weapons) == TYPE_DICTIONARY:
		for id in profile["weapons"]:
			if saved_weapons.has(id) and typeof(saved_weapons[id]) == TYPE_DICTIONARY:
				profile["weapons"][id] = {
					"level": int(saved_weapons[id].get("level", 0)),
					"shards": int(saved_weapons[id].get("shards", 0)),
				}
	if int(saved.get("version", 1)) < 2:
		for id in profile["weapons"]:
			if Balance.weapon_unlock_stage(id) <= int(progress["normal"]) and profile["weapons"][id]["level"] <= 0:
				profile["weapons"][id]["level"] = 1
	profile["version"] = SAVE_VERSION
	profile.erase("highest_cleared")
	_sanitize()


# --- 讀取 ---

## 沒取名字時顯示目前語系的預設稱呼。
func nickname() -> String:
	var n := String(profile.get("nickname", ""))
	return n if n != "" else I18n.t("common.default_nickname")


func gold() -> int:
	return int(profile.get("gold", 0))


func gems() -> int:
	return int(profile.get("gems", 0))


func turret_level() -> int:
	return int(profile.get("turret_level", 1))


## 某個難度通過的最高關。
func highest(difficulty := "normal") -> int:
	return int((profile.get("progress", {}) as Dictionary).get(difficulty, 0))


## 舊介面：普通難度通過的最高關。
func highest_cleared() -> int:
	return highest("normal")


func selected_weapon() -> String:
	return String(profile.get("selected_weapon", "cannon"))


## 0.12：副武器兩格（空字串 = 空格；還沒開放的格子也是空字串）。
func loadout() -> Array:
	var l: Variant = profile.get("loadout", [])
	var out: Array = []
	for i in 2:
		out.append(String(l[i]) if typeof(l) == TYPE_ARRAY and i < (l as Array).size() else "")
	return out


func weapon_level(id: String) -> int:
	return int((profile.get("weapons", {}) as Dictionary).get(id, {}).get("level", 0))


func weapon_shards(id: String) -> int:
	return int((profile.get("weapons", {}) as Dictionary).get(id, {}).get("shards", 0))


## 背包裡的道具：{道具: 數量}（例：寶箱）。
func items() -> Dictionary:
	return profile.get("items", {})


func owns(id: String) -> bool:
	return weapon_level(id) > 0


func owned_weapons() -> Array:
	var out: Array = []
	for id in Balance.weapon_ids():
		if owns(String(id)):
			out.append(String(id))
	return out


## 某個難度可以挑戰的最高關：普通 = 過的下一關；困難、地獄還要先過前一個難度的同一關。
func max_playable_stage(difficulty := "normal") -> int:
	return Rules.max_playable(profile, difficulty)


func can_play(stage: int, difficulty := "normal") -> bool:
	return stage >= 1 and stage <= max_playable_stage(difficulty)


func is_cleared(stage: int, difficulty := "normal") -> bool:
	return stage <= highest(difficulty)


## 商店今天的品項（用玩家 ID + 今天日期決定）與已買次數。
func shop_today() -> Array:
	var day := Rules.today()
	var key := Meta.shop_key(profile, day)
	var offers := Balance.shop_offers(String(profile.get("player_id", "")), key, highest(), owned_weapons())
	var shop: Dictionary = profile.get("shop", {})
	var bought: Dictionary = shop.get("bought", {}) if String(shop.get("day", "")) == key else {}
	for o in offers:
		o["bought"] = int(bought.get(o["slot"], 0))
	return offers


# --- 開發模式（本機）計算，規則和伺服器相同 ---

## 今天的每日挑戰（沒解鎖回傳空字典）。
func challenge_today() -> Dictionary:
	return Rules.challenge_today(profile, Rules.today())


func challenge_done_today() -> bool:
	return Rules.challenge_done(profile, Rules.today())


func apply_challenge_local(day: String, cleared: bool, kills := 0) -> Dictionary:
	var result := Rules.apply_challenge(profile, day, cleared, kills, Rules.today())
	_touch()
	return result


func apply_battle_result_local(stage: int, difficulty: String, cleared: bool, weapon_id: String, kills := 0) -> Dictionary:
	var result := Rules.apply_battle(profile, stage, difficulty, cleared, weapon_id, kills, "", AccountService.now_unix())
	_touch()
	return result


func upgrade_turret_local() -> bool:
	var ok := Rules.upgrade_turret(profile) == ""
	if ok:
		_touch()
	return ok


func upgrade_weapon_local(weapon_id: String, use_gold: bool) -> bool:
	var ok := Rules.upgrade_weapon(profile, weapon_id, use_gold) == ""
	if ok:
		_touch()
	return ok


func buy_shop_local(slot: String) -> Dictionary:
	var result := Rules.buy(profile, slot, Rules.today())
	if String(result.get("error", "")) == "":
		_touch()
	return result


func select_weapon_local(weapon_id: String) -> bool:
	if not owns(weapon_id):
		return false
	profile["selected_weapon"] = weapon_id
	Meta.drop_from_loadout(profile, weapon_id)
	_touch()
	return true


## 第七階段：體力、挑戰券、指揮官。
func energy() -> int:
	return Meta.energy_now(profile, AccountService.now_unix())


func tickets() -> int:
	return int(profile.get("tickets", 0))


func character() -> Dictionary:
	Meta.ensure(profile)
	return profile["character"]


func _touch() -> void:
	save_local()
	changed.emit()


func _sanitize() -> void:
	profile["gold"] = maxi(0, int(profile.get("gold", 0)))
	profile["gems"] = maxi(0, int(profile.get("gems", 0)))
	if typeof(profile.get("items")) != TYPE_DICTIONARY:
		profile["items"] = {}
	if typeof(profile.get("challenge")) != TYPE_DICTIONARY:
		profile["challenge"] = {"day": "", "cleared": false}
	# 0.13.8 滿級從 400 改成 300：以前練超過的保留，不砍等級
	profile["turret_level"] = clampi(int(profile.get("turret_level", 1)), 1, int(Balance.config()["training"]["legacy_attack_max"]))
	var progress: Dictionary = profile["progress"]
	for d in progress:
		progress[d] = clampi(int(progress[d]), 0, Balance.max_stage())
	if not owns(selected_weapon()):
		profile["selected_weapon"] = "cannon"
	Meta.ensure(profile)


static func _clean_nickname(nickname: String) -> String:
	return nickname.strip_edges().substr(0, 12)


static func _random_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(12)
	return bytes.hex_encode()
