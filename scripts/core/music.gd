extends Node
## 配樂和環境聲（自動載入的單例，名稱 Music）。
##
## 每個場景有自己的配樂（assets/music/battle_forest.ogg…）和環境聲（amb_forest.ogg…），對照表在 data/audio.json 的 scenes。
## 檔案還沒有的時候用清單裡的下一個（例如草原先借用森林的），都沒有就安靜，所以新配樂可以一首一首放進來。
##   Music.play_scene({"music": [...], "amb": [...]})   換場景（同一首不會重播，淡出淡入）
##   Music.jingle("win")                                 通關／失守：配樂收掉，結算音樂從頭播，環境聲繼續
##   Music.play("lobby")                                 只換配樂、關掉環境聲（大廳用 lobby_scene）
## 音量跟著 Settings.music_volume；0 就全部停掉。

const MUSIC_DIR := "res://assets/music/"
const FADE := 0.8
const JINGLE_FADE := 0.35
## 讀取時主執行緒會停住，淡入要在那之前做完，不然整段讀取都聽不到
const LOADING_FADE := 0.2
const BASE_DB := -6.0
## 新環境聲做成 −26 LUFS、配樂 −16 LUFS，本來就差 10 dB，這裡不用再壓低
const AMB_DB := -6.0
const JINGLE_DB := -4.0
const SILENT_DB := -60.0

var current := ""
var current_amb := ""
var current_jingle := ""
var _music := {}
var _amb := {}
var _jingle: AudioStreamPlayer
var _jingle_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _make_pair()
	_amb = _make_pair()
	_jingle = _make_player()
	_jingle.finished.connect(func() -> void: current_jingle = "")
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.changed.connect(_apply_volume)


func _make_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Master"
	add_child(p)
	return p


func _make_pair() -> Dictionary:
	return {"a": _make_player(), "b": _make_player(), "tween": null}


func _volume() -> float:
	var settings := get_node_or_null("/root/Settings")
	return float(settings.music_volume) if settings else 0.5


func _db(base: float) -> float:
	var v := _volume()
	return SILENT_DB if v <= 0.0 else base + linear_to_db(v)


static func has_file(id: String) -> bool:
	return id != "" and ResourceLoader.exists(MUSIC_DIR + id + ".ogg")


## 清單裡第一個有檔案的（都沒有就是空字串）。
static func first(ids: Array) -> String:
	for id in ids:
		if has_file(String(id)):
			return String(id)
	return ""


# --- 換場景 -----------------------------------------------------------------

static func scenes() -> Dictionary:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Sfx").config.get("scenes", {})


static func lobby_scene() -> Dictionary:
	return scenes().get("lobby", {"music": ["lobby"]})


## 戰鬥用哪一組：討伐 > 關主 > 副本 > 一般。關主關保留那個景色的環境聲。
static func battle_scene(biome: String, boss := false, dungeon := false, raid_boss := "", raid := false) -> Dictionary:
	var sc := scenes()
	var base: Dictionary = (sc.get("biome", {}) as Dictionary).get(biome, {"music": ["battle_forest"], "amb": []})
	var out := {"music": base.get("music", ["battle_forest"]), "amb": base.get("amb", [])}
	if raid:
		out["music"] = sc["raid"]["music"]
		var amb := String((sc.get("raid_amb", {}) as Dictionary).get(raid_boss, ""))
		if amb != "":
			out["amb"] = [amb]
	elif dungeon:
		out["music"] = sc["dungeon"]["music"]
		out["amb"] = sc["dungeon"]["amb"]
	elif boss:
		out["music"] = sc["boss"]["music"]
	return out


func play_scene(scene: Dictionary) -> void:
	_stop_jingle()
	_set_music(first(scene.get("music", [])), FADE)
	_set_amb(first(scene.get("amb", [])), FADE)


## 讀取畫面的配樂。to_lobby：要去登入或大廳；大廳的配樂本來就在播的話（登入 → 大廳）就讓它繼續，不要打斷。
## 回傳有沒有換成讀取配樂。
func play_loading(to_lobby: bool) -> bool:
	var id := first((scenes().get("loading", {}) as Dictionary).get("music", []))
	if id == "" or (to_lobby and current != "" and current == first(lobby_scene().get("music", []))):
		return false
	_stop_jingle()
	_set_music(id, LOADING_FADE)
	_set_amb("", LOADING_FADE)
	return true


func play(id: String) -> void:
	_stop_jingle()
	_set_music(id if has_file(id) else "", FADE)
	_set_amb("", FADE)


func stop() -> void:
	play("")


func _set_music(id: String, fade: float) -> void:
	if id == current:
		return
	current = id
	_switch(_music, id, BASE_DB, fade)


func _set_amb(id: String, fade: float) -> void:
	if id == current_amb:
		return
	current_amb = id
	_switch(_amb, id, AMB_DB, fade)


func _switch(ch: Dictionary, id: String, base: float, fade: float) -> void:
	if ch["tween"]:
		(ch["tween"] as Tween).kill()
	var old: AudioStreamPlayer = ch["a"]
	var now: AudioStreamPlayer = ch["b"]
	ch["a"] = now
	ch["b"] = old
	now.stop()
	var start := id != "" and _volume() > 0.0
	if not old.playing and not start:
		return
	# 戰鬥加速、停格會改變遊戲時間，淡出淡入要照真實時間
	var tw := create_tween().set_parallel(true).set_ignore_time_scale(true)
	ch["tween"] = tw
	if old.playing:
		tw.tween_property(old, "volume_db", SILENT_DB, fade)
	if start:
		now.stream = _load(id, true)
		now.volume_db = SILENT_DB
		now.play()
		# 先快後慢：前半段就聽得到，不會有一段空白
		tw.tween_property(now, "volume_db", _db(base), fade).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(old.stop)


func _load(id: String, loop: bool) -> AudioStream:
	var s := load(MUSIC_DIR + id + ".ogg") as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	return s


# --- 結算音樂 ---------------------------------------------------------------

## 通關 "win"、失守 "lose"。沒有結算音樂的檔案，或玩家關掉音樂時，改播短音效。
func jingle(kind: String) -> void:
	var sfx := get_node("/root/Sfx")
	var j: Dictionary = (sfx.config.get("jingles", {}) as Dictionary).get(kind, {})
	_set_music("", JINGLE_FADE)
	var id := String(j.get("file", ""))
	if has_file(id) and _volume() > 0.0:
		current_jingle = id
		if _jingle_tween:
			_jingle_tween.kill()
		_jingle.stream = _load(id, false)
		_jingle.volume_db = _db(JINGLE_DB)
		_jingle.play()
	else:
		sfx.play(String(j.get("fb", "")), 0.0, 0.0)


func _stop_jingle() -> void:
	if not _jingle.playing:
		current_jingle = ""
		return
	current_jingle = ""
	if _jingle_tween:
		_jingle_tween.kill()
	_jingle_tween = create_tween().set_ignore_time_scale(true)
	_jingle_tween.tween_property(_jingle, "volume_db", SILENT_DB, 0.3)
	_jingle_tween.tween_callback(_jingle.stop)


# --- 音量 -------------------------------------------------------------------

func _apply_volume() -> void:
	if _volume() <= 0.0:
		for ch in [_music, _amb]:
			if ch["tween"]:
				(ch["tween"] as Tween).kill()
			ch["a"].stop()
			ch["b"].stop()
		_jingle.stop()
		return
	_resume(_music, current, BASE_DB)
	_resume(_amb, current_amb, AMB_DB)
	if _jingle.playing:
		_jingle.volume_db = _db(JINGLE_DB)


func _resume(ch: Dictionary, id: String, base: float) -> void:
	if id == "":
		return
	if not (ch["a"] as AudioStreamPlayer).playing:
		_switch(ch, id, base, FADE)
	else:
		if ch["tween"]:
			(ch["tween"] as Tween).kill()
			(ch["b"] as AudioStreamPlayer).stop()
		(ch["a"] as AudioStreamPlayer).volume_db = _db(base)
