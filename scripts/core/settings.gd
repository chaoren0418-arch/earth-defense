extends Node
## 玩家設定（自動載入的單例，名稱 Settings）：音效與音樂音量、畫面震動、傷害數字、手機震動回饋。
## 另外記本機的新手教學進度（tutorial：已看過的提示）。
## 和語言設定存在同一個檔案 user://settings.json（I18n 負責讀寫）。

signal changed

var sfx_volume := 0.8
var screen_shake := true
var damage_numbers := true
var music_volume := 0.5
var vibration := true
## 0.12：戰鬥速度（1／2／3 倍，戰鬥畫面左上的加速按鈕，記住上次的選擇）。
var battle_speed := 1
## 0.13：指揮官主動技能自動施放（戰鬥畫面技能按鈕旁的開關）。
var skill_auto := false
## 已經看過的新手提示 id（只存在這支手機；換手機時，已經過關的玩家不會再看到）。
var tutorial: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var d: Dictionary = I18n._load_settings()
	sfx_volume = clampf(float(d.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	screen_shake = bool(d.get("screen_shake", screen_shake))
	damage_numbers = bool(d.get("damage_numbers", damage_numbers))
	music_volume = clampf(float(d.get("music_volume", music_volume)), 0.0, 1.0)
	vibration = bool(d.get("vibration", vibration))
	battle_speed = clampi(int(d.get("battle_speed", battle_speed)), 1, 3)
	skill_auto = bool(d.get("skill_auto", skill_auto))
	var t = d.get("tutorial", [])
	tutorial = t if typeof(t) == TYPE_ARRAY else []


func set_value(key: String, value) -> void:
	match key:
		"sfx_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
		"screen_shake":
			screen_shake = bool(value)
		"damage_numbers":
			damage_numbers = bool(value)
		"music_volume":
			music_volume = clampf(float(value), 0.0, 1.0)
		"vibration":
			vibration = bool(value)
		"battle_speed":
			battle_speed = clampi(int(value), 1, 3)
		"skill_auto":
			skill_auto = bool(value)
		_:
			return
	I18n._save_settings({key: value})
	changed.emit()


## 手機震動回饋（設定關掉就不震；電腦上沒有效果）。
func vibrate(ms: int) -> void:
	if vibration and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func tutorial_seen(id: String) -> bool:
	return tutorial.has(id)


func mark_tutorial(id: String) -> void:
	if tutorial.has(id):
		return
	tutorial.append(id)
	I18n._save_settings({"tutorial": tutorial})
