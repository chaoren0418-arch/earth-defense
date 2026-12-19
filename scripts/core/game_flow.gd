extends Node
## 畫面流程（自動載入的單例，名稱 GameFlow）：登入 → 大廳 → 戰鬥 → 回大廳。
## 也負責把「這場要打第幾關、用什麼武器」交給戰鬥畫面。

const LOGIN_SCENE := "res://scenes/login.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const BATTLE_SCENE := "res://scenes/battle.tscn"

var battle_stage := 1
var battle_weapon := "cannon"
var battle_turret_level := 1
## 模擬／自動測試時設成 true：戰鬥結束不回報伺服器、不改存檔。
var simulation := false


func goto_login() -> void:
	_change(LOGIN_SCENE)


func goto_lobby() -> void:
	_change(LOBBY_SCENE)


## 用玩家目前的存檔（選的武器、砲台等級）進入第 stage 關。
func start_battle(stage: int) -> void:
	battle_stage = clampi(stage, 1, Balance.max_stage())
	battle_weapon = PlayerData.selected_weapon()
	battle_turret_level = PlayerData.turret_level()
	simulation = false
	_change(BATTLE_SCENE)


func _change(path: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(path)
