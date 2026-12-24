extends Node
## 音效（自動載入的單例，名稱 Sfx）。
##
## Sfx.play("kill") 依序找：
##   1. 新音效的變化版 assets/sfx/kill_1.wav、kill_2.wav…（每次換一個，不連續播同一個）
##   2. 沒有新檔時，播 data/audio.json 裡寫的舊檔（fb），所以新音效可以一批一批放進來，不會出錯
##   3. 都沒有就安靜略過
## 每種聲音的音量、最短間隔、類別都在 data/audio.json（由 tools/sfx/audio_spec.py 產生）。
## - 同一種聲音 gap 秒內只播一次；同一類（命中、武器、寵物…）最多同時 max 個，超過就停掉同類最舊的。
##   這樣打怪再熱鬧，也不會搶掉寶箱、關主登場這些重要的聲音。
## - 所有按鈕按下去都會自動有聲音（見 _on_node_added）。要換成別的：Sfx.tag(按鈕, "ui_tab")；不要聲音：Sfx.tag(按鈕, "")。

const SFX_DIR := "res://assets/sfx/"
const CONFIG := "res://data/audio.json"
const VOICES := 20
const MAX_VARIANTS := 9
const TAG := &"sfx"
const DEFAULT := {"db": -8.0, "gap": 0.045, "cat": "ui", "fb": ""}
## 舊檔的峰值大多在 −6 到 −12 dBFS，新檔都對齊到 −3 dBFS：舊檔頂著用的時候補一點音量。
const OLD_DB := 4.0

var config: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _cats: Array[String] = []
var _started: Array[int] = []
var _cache: Dictionary = {}
var _last: Dictionary = {}
var _last_variant: Dictionary = {}
## 測試用：記錄要求播放、實際播出的次數，和最後一次播的是哪個檔（不影響播放）。
var played_count: Dictionary = {}
var heard_count: Dictionary = {}
var last_file: Dictionary = {}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	config = load_config()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
		_cats.append("")
		_started.append(0)
	get_tree().node_added.connect(_on_node_added)


static func load_config() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return d if d is Dictionary else {}


func info(id: String) -> Dictionary:
	return (config.get("sfx", {}) as Dictionary).get(id, DEFAULT)


# --- 找檔案 -----------------------------------------------------------------

static func _file(name: String) -> String:
	for ext in [".wav", ".ogg"]:
		if ResourceLoader.exists(SFX_DIR + name + ext):
			return SFX_DIR + name + ext
	return ""


## 這個聲音會用到的檔案（新檔的全部變化版，或一個舊檔）；空陣列 = 沒有聲音。
func files(id: String) -> Array:
	if _cache.has(id):
		return _cache[id]
	var out: Array = []
	for i in range(1, MAX_VARIANTS + 1):
		var f := _file("%s_%d" % [id, i])
		if f == "":
			break
		out.append(f)
	if out.is_empty():
		var known: bool = (config.get("sfx", {}) as Dictionary).has(id)
		var old := _file(String(info(id)["fb"]) if known else id)
		if old != "":
			out.append(old)
	_cache[id] = out
	return out


## 有沒有新音效（不是用舊檔頂著）。
func has_new(id: String) -> bool:
	return _file(id + "_1") != ""


## 先把等一下會用到的聲音讀進來，第一次播才不會卡一下（進戰鬥時呼叫）。
func warm(ids: Array) -> void:
	for id in ids:
		for f in files(String(id)):
			load(f)


# --- 播放 -------------------------------------------------------------------

## volume_db：在設定的音量之外再加減；pitch_jitter：每次隨機改變一點音高。回傳有沒有真的播出來。
## variant：指定第幾個變化版（0 起算，超過就停在最後一個），獎勵連續跳出時用來排成一句旋律；-1 = 隨機。
func play(id: String, volume_db := 0.0, pitch_jitter := 0.04, variant := -1) -> bool:
	if id == "":
		return false
	var cfg := info(id)
	# 用真實時間：戰鬥加速 3 倍時聲音不會跟著變成三倍密
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -100000)) < int(float(cfg["gap"]) * 1000.0):
		return false
	_last[id] = now
	played_count[id] = int(played_count.get(id, 0)) + 1
	var list := files(id)
	if list.is_empty():
		return false
	last_file[id] = _pick(id, list) if variant < 0 else String(list[mini(variant, list.size() - 1)])
	var settings := get_node_or_null("/root/Settings")
	var vol: float = settings.sfx_volume if settings else 0.8
	if vol <= 0.0:
		return false
	var s := load(String(last_file[id])) as AudioStream
	if s == null:
		return false
	var i := _voice(String(cfg["cat"]))
	var p := _players[i]
	_cats[i] = String(cfg["cat"])
	_started[i] = Time.get_ticks_usec()
	p.stream = s
	p.volume_db = float(cfg["db"]) + volume_db + (0.0 if has_new(id) else OLD_DB) + linear_to_db(vol)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
	heard_count[id] = int(heard_count.get(id, 0)) + 1
	return true


## 武器出手：50 把武器對應到 33 種聲音（data/audio.json 的 weapons）。
## 想讓某一把有自己的聲音，放 assets/sfx/w_<武器代號>_1.wav 就會優先用它。
func play_weapon(weapon: String, volume_db := 0.0) -> bool:
	return play(weapon_sound(weapon), volume_db)


func weapon_sound(weapon: String) -> String:
	if has_new("w_" + weapon):
		return "w_" + weapon
	return String((config.get("weapons", {}) as Dictionary).get(weapon, "w_bow_light"))


## 變化版：不連續兩次播同一個。
func _pick(id: String, list: Array) -> String:
	if list.size() == 1:
		return list[0]
	var k := randi() % list.size()
	if k == int(_last_variant.get(id, -1)):
		k = (k + 1 + randi() % (list.size() - 1)) % list.size()
	_last_variant[id] = k
	return list[k]


## 找一個播放器：同類還沒滿就用空的；滿了停掉同類最舊的；全部都在忙才搶全場最舊的。
func _voice(cat: String) -> int:
	var same := 0
	var free := -1
	var oldest_same := -1
	var oldest := 0
	for i in _players.size():
		if not _players[i].playing:
			if free < 0:
				free = i
			continue
		if _started[i] < _started[oldest] or not _players[oldest].playing:
			oldest = i
		if _cats[i] == cat:
			same += 1
			if oldest_same < 0 or _started[i] < _started[oldest_same]:
				oldest_same = i
	if same >= int((config.get("max", {}) as Dictionary).get(cat, 4)) and oldest_same >= 0:
		return oldest_same
	return free if free >= 0 else oldest


# --- 按鈕 -------------------------------------------------------------------

## 指定這顆按鈕按下去的聲音（"" = 不要聲音，因為按下去以後會播別的）。
static func tag(b: Node, id: String) -> void:
	b.set_meta(TAG, id)


## 任何按鈕加進畫面就自動接上點擊聲，新做的按鈕不會忘記。
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta(&"sfx_wired"):
		n.set_meta(&"sfx_wired", true)
		(n as BaseButton).pressed.connect(_on_button.bind(n.get_instance_id()))


func _on_button(button_id: int) -> void:
	var b := instance_from_id(button_id) as BaseButton
	if b and is_instance_valid(b):
		play(String(b.get_meta(TAG, "ui_tap")))
