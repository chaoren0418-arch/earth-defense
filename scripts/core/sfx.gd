extends Node
## 音效（自動載入的單例，名稱 Sfx）。
##
## Sfx.play("hit") 播放 res://assets/sfx/hit.wav。檔案不存在就安靜略過，
## 所以之後換成正式音效只要放同名檔案，不用改程式。
## 目前的音效由 tools/sfx/make_sfx.py 用程式合成（佔位用，沒有版權問題）。
## - 同時最多 VOICES 個聲音，超過就搶最舊的那個。
## - 同一種音效 MIN_GAP 秒內只播一次（機砲一秒五發，命中聲不會疊成噪音）。

const SFX_DIR := "res://assets/sfx/"
const VOICES := 14
const MIN_GAP := 0.045

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _cache: Dictionary = {}
var _last: Dictionary = {}
var _clock := 0.0
## 測試用：記錄播過哪些音效（不影響播放）。
var played_count: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)


func _process(delta: float) -> void:
	_clock += delta


func stream(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var s: AudioStream = null
	var path := SFX_DIR + id + ".wav"
	if ResourceLoader.exists(path):
		s = load(path) as AudioStream
	_cache[id] = s
	return s


## volume_db：相對音量；pitch_jitter：每次隨機改變一點音高，聽起來比較不機械。
func play(id: String, volume_db := 0.0, pitch_jitter := 0.0) -> void:
	if _clock - float(_last.get(id, -1.0)) < MIN_GAP:
		return
	_last[id] = _clock
	played_count[id] = int(played_count.get(id, 0)) + 1
	var s := stream(id)
	var settings := get_node_or_null("/root/Settings")
	var vol: float = settings.sfx_volume if settings else 0.8
	if s == null or vol <= 0.0:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.volume_db = volume_db + linear_to_db(vol)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
