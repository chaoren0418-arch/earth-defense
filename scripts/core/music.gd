extends Node
## 背景音樂（自動載入的單例，名稱 Music）。
##
## Music.play("battle") 播放 res://assets/music/battle.ogg 並一直循環；換曲時淡出淡入。
## 檔案不存在就安靜略過，之後換正式音樂只要放同名 .ogg。
## 目前的音樂由 tools/music/make_music.py 用程式合成（佔位用，沒有版權問題）。
## 音量跟著 Settings.music_volume；0 就停掉。

const MUSIC_DIR := "res://assets/music/"
const FADE := 0.6
const BASE_DB := -6.0

var current := ""
var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		p.bus = "Master"
		add_child(p)
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.changed.connect(_apply_volume)


func _volume() -> float:
	var settings := get_node_or_null("/root/Settings")
	return float(settings.music_volume) if settings else 0.5


func _target_db() -> float:
	var v := _volume()
	return -80.0 if v <= 0.0 else BASE_DB + linear_to_db(v)


func play(id: String) -> void:
	if id == current:
		return
	current = id
	var path := MUSIC_DIR + id + ".ogg"
	var stream: AudioStream = null
	if id != "" and ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	var old := _a
	_a = _b
	_b = old
	if old.playing:
		_tween.tween_property(old, "volume_db", -60.0, FADE)
		_tween.chain().tween_callback(old.stop)
	if stream == null or _volume() <= 0.0:
		return
	_a.stream = stream
	_a.volume_db = -60.0
	_a.play()
	_tween.tween_property(_a, "volume_db", _target_db(), FADE)


func stop() -> void:
	play("")


func _apply_volume() -> void:
	if _volume() <= 0.0:
		_a.stop()
		_b.stop()
		return
	if not _a.playing and current != "":
		var id := current
		current = ""
		play(id)
		return
	_a.volume_db = _target_db()
