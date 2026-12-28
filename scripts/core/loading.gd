extends CanvasLayer
## 換場讀取畫面（自動載入的單例，名稱 Loading）。0.12.4：REN 要求要有登入、載入、讀取畫面。
##
## GameFlow 換場時呼叫 Loading.go(path)：先蓋上讀取畫面，畫面出來後的下一格才讀新場景，
## 讀好、而且至少顯示 MIN_SECONDS 之後才換場，換好再淡出。
## 不用執行緒讀取：Godot 在別的執行緒讀已經被主執行緒用到的腳本時會讀壞（子彈場景找不到 projectile.gd），
## 所以在主執行緒讀，讀的那一格畫面會停一下，但讀取畫面已經蓋好了。
## 讀取畫面的內容在 scripts/ui/loading_screen.gd（Muse 第九批 C 區的圖到了按檔名自動換上）。

const MIN_SECONDS := {"battle": 0.9, "lobby": 0.6, "login": 0.4}
const FADE_OUT := 0.25
## 讀場景會讓主執行緒停住，先等讀取配樂淡入完再開始讀（畫面最少也會顯示 0.4 秒以上，不會變慢）。
const MUSIC_LEAD := 0.25

## 測試可以關掉（直接換場）。
var enabled := true
## 換場中（還沒淡出完）。
var busy := false

var _screen: LoadingScreen
var _path := ""
var _kind := ""
var _elapsed := 0.0
var _min := 0.5
var _packed: PackedScene = null
var _frames := 0
var _changed := false
var _fade := 0.0
var _lead := 0.0


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS


## kind：battle（大廳 → 戰鬥）、lobby（→ 大廳）、login。info 給讀取畫面看（關卡、難度）。
func go(path: String, kind: String, info := {}) -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file.call_deferred(path)
		return
	if _screen and is_instance_valid(_screen):
		_screen.queue_free()
	_path = path
	_kind = kind
	_elapsed = 0.0
	_fade = 0.0
	_changed = false
	_min = float(MIN_SECONDS.get(kind, 0.5))
	busy = true
	_lead = MUSIC_LEAD if get_node("/root/Music").play_loading(kind != "battle") else 0.0
	_screen = LoadingScreen.new()
	_screen.setup(kind, info)
	add_child(_screen)
	_packed = null
	_frames = 0


func _process(delta: float) -> void:
	if not busy or _screen == null or not is_instance_valid(_screen):
		return
	_elapsed += delta
	if _changed:
		_fade += delta
		_screen.modulate.a = clampf(1.0 - _fade / FADE_OUT, 0.0, 1.0)
		if _fade >= FADE_OUT:
			_screen.queue_free()
			_screen = null
			busy = false
		return
	_frames += 1
	var real := 0.0
	if _packed == null and _frames >= 3 and _elapsed >= _lead:
		_packed = load(_path) as PackedScene
	if _packed != null:
		real = 1.0
	# 進度條：實際讀取進度和「最短顯示時間」取比較慢的那個，讓條子一路走到底不會一閃就滿。
	var shown := minf(real, _elapsed / _min)
	_screen.progress = maxf(_screen.progress, shown)
	if _elapsed < _min or _packed == null:
		return
	_screen.progress = 1.0
	_changed = true
	_screen.hide_text()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	get_tree().change_scene_to_packed(_packed)
	_packed = null
