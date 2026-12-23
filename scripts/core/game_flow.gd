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
## 0.12：副武器 [{"id", "level"}]（Meta.battle_subs），主武器之外最多 2 把。
var battle_subs: Array = []
var battle_difficulty := "normal"
## 每日挑戰時是挑戰內容（Balance.challenge_info），一般關卡是空字典。
var battle_challenge: Dictionary = {}
## 團隊討伐時是討伐內容（伺服器給的 raid_id、seed、level、phase 等），其他時候是空字典。
var battle_raid: Dictionary = {}
## 這場是一般關卡（stage）、副本（dungeon）還是挑戰大廳（hall）；battle_key 是副本或難度。
var battle_mode := "stage"
var battle_key := ""
## 指揮官能力、造型、裝備、寵物被動的加成（Meta.battle_bonus），出戰寵物（Meta.battle_pets），造型。
var battle_bonus: Dictionary = {}
var battle_pets: Array = []
var battle_skin := "commander"
## 模擬／自動測試時設成 true：戰鬥結束不回報伺服器、不改存檔。
var simulation := false
## 只給平衡模擬用：強制換路線（layout）、換機制（mechanics）、血量倍率（hp_x）、去掉關主（no_boss），用來單獨校準每個因素。
var sim_overrides: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Android 的返回鍵（電腦上是 Esc）：交給目前畫面的 handle_back() 處理（戰鬥中暫停、大廳關掉分頁或問要不要離開）。
## 切到背景（接電話、回桌面）時，交給 handle_app_paused()（戰鬥中自動暫停）。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			var scene := get_tree().current_scene if get_tree() else null
			if scene and scene.has_method("handle_app_paused"):
				scene.handle_app_paused()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not simulation:
		back()
		get_viewport().set_input_as_handled()


func back() -> void:
	var scene := get_tree().current_scene
	if scene and scene.has_method("handle_back"):
		scene.handle_back()


func goto_login() -> void:
	_change(LOGIN_SCENE)


## 回大廳時直接打開哪個分頁（失敗結算的「升級」「帶寵物」「換武器」用），開過就清掉。
var lobby_tab := ""


func goto_lobby() -> void:
	_change(LOBBY_SCENE)


## 用玩家目前的存檔（選的武器、砲台與武器等級）進入第 stage 關的某個難度。
func start_battle(stage: int, difficulty := "normal") -> void:
	battle_stage = clampi(stage, 1, Balance.max_stage())
	battle_difficulty = difficulty if Balance.difficulties().has(difficulty) else "normal"
	battle_weapon = PlayerData.selected_weapon()
	battle_turret_level = PlayerData.turret_level()
	battle_weapon_level = PlayerData.weapon_level(battle_weapon)
	battle_subs = Meta.battle_subs(PlayerData.profile)
	battle_challenge = {}
	battle_raid = {}
	battle_mode = "stage"
	battle_key = ""
	battle_bonus = Meta.battle_bonus(PlayerData.profile)
	battle_pets = Meta.battle_pets(PlayerData.profile)
	battle_skin = String(PlayerData.character().get("skin", "commander"))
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


## 副本（kind = "dungeon"）或挑戰大廳（kind = "hall"）。先跟帳號服務要開戰憑證，成功才進戰鬥。
func request_mode(kind: String, key: String) -> String:
	var res: Dictionary = await AccountService.begin_mode(kind, key, PlayerData.selected_weapon())
	if not bool(res.get("ok", false)):
		return String(res.get("error", "server"))
	start_battle(Meta.dungeon_stage(PlayerData.profile), "normal")
	battle_mode = kind
	battle_key = key
	return ""


func _change(path: String) -> void:
	get_tree().paused = false
	# 0.12.4：換場先蓋讀取畫面（Loading 單例），讀好新場景再換過去。
	var kind := "battle" if path == BATTLE_SCENE else ("lobby" if path == LOBBY_SCENE else "login")
	var loading := get_node_or_null("/root/Loading")
	if loading and not simulation:
		loading.go(path, kind, {"stage": battle_stage, "difficulty": battle_difficulty})
		return
	get_tree().change_scene_to_file.call_deferred(path)
