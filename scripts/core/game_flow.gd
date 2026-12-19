extends Node
## 畫面流程（自動載入的單例，名稱 GameFlow）：登入 → 大廳 → 戰鬥 → 回大廳。
## 也負責把「這場要打第幾關、用什麼武器」交給戰鬥畫面。

const LOGIN_SCENE := "res://scenes/login.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"

var battle_stage := 1
var battle_weapon := "cannon"
var battle_turret_level := 1
var battle_weapon_level := 1
var battle_difficulty := "normal"
## 每日挑戰時是挑戰內容（Balance.challenge_info），一般關卡是空字典。
var battle_challenge: Dictionary = {}
## 團隊討伐時是討伐內容（伺服器給的 raid_id、seed、level、phase 等），其他時候是空字典。
var battle_raid: Dictionary = {}
## 模擬／自動測試時設成 true：戰鬥結束不回報伺服器、不改存檔。
var simulation := false
## 只給平衡模擬用：強制換路線（layout）、換機制（mechanics）、血量倍率（hp_x）、去掉關主（no_boss），用來單獨校準每個因素。
var sim_overrides: Dictionary = {}


func goto_login() -> void:
	_change(LOGIN_SCENE)


func goto_lobby() -> void:
	_change(LOBBY_SCENE)


## 用玩家目前的存檔（選的武器、砲台與武器等級）進入第 stage 關的某個難度。
func start_battle(stage: int, difficulty := "normal") -> void:
	battle_stage = clampi(stage, 1, Balance.max_stage())
	battle_difficulty = difficulty if Balance.difficulties().has(difficulty) else "normal"
	battle_weapon = PlayerData.selected_weapon()
	battle_turret_level = PlayerData.turret_level()
	battle_weapon_level = PlayerData.weapon_level(battle_weapon)
	battle_challenge = {}
	battle_raid = {}
	simulation = false
	_change(BATTLE_SCENE)


## 團隊討伐：info 來自 AccountService.begin_raid()。
func start_raid(info: Dictionary) -> void:
	start_battle(int(info["level"]), "normal")
	battle_raid = info


func request_raid(raid_id: String, use_gems := false) -> String:
	var res: Dictionary = await AccountService.begin_raid(raid_id, PlayerData.selected_weapon(), use_gems)
	if not bool(res.get("ok", false)):
		return String(res.get("error", "server"))
	start_raid(res["raid"])
	return ""


## 每日挑戰：info 來自 AccountService.begin_challenge()。
func start_challenge(info: Dictionary) -> void:
	start_battle(int(info["stage"]), "normal")
	battle_challenge = info


## 先跟帳號服務要開戰（連線時拿伺服器的開戰憑證），成功才換到戰鬥畫面。回傳錯誤代碼，成功是空字串。
func request_battle(stage: int, difficulty := "normal") -> String:
	var res: Dictionary = await AccountService.begin_battle(stage, difficulty, PlayerData.selected_weapon())
	if not bool(res.get("ok", false)):
		return String(res.get("error", "server"))
	start_battle(stage, difficulty)
	return ""


func request_challenge() -> String:
	var res: Dictionary = await AccountService.begin_challenge(PlayerData.selected_weapon())
	if not bool(res.get("ok", false)):
		return String(res.get("error", "server"))
	start_challenge(res["challenge"])
	return ""


func _change(path: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(path)
