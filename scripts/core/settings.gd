extends Node
## 玩家設定（自動載入的單例，名稱 Settings）：音效音量、畫面震動、傷害數字。
## 和語言設定存在同一個檔案 user://settings.json（I18n 負責讀寫）。

signal changed

var sfx_volume := 0.8
var screen_shake := true
var damage_numbers := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var d: Dictionary = I18n._load_settings()
	sfx_volume = clampf(float(d.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	screen_shake = bool(d.get("screen_shake", screen_shake))
	damage_numbers = bool(d.get("damage_numbers", damage_numbers))


func set_value(key: String, value) -> void:
	match key:
		"sfx_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
		"screen_shake":
			screen_shake = bool(value)
		"damage_numbers":
			damage_numbers = bool(value)
		_:
			return
	I18n._save_settings({key: value})
	changed.emit()
