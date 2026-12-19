extends SceneTree
## 無畫面的自動冒煙測試，用來在沒有螢幕的環境（例如雲端）確認遊戲能跑。
##
## 用法（在專案資料夾執行）：
##   godot --headless --fixed-fps 60 --script res://tests/smoke_test.gd -- bot
##   godot --headless --fixed-fps 60 --script res://tests/smoke_test.gd -- idle
##
## bot：自動移動砲台去打最前面的怪、自動選第一張卡，要能通過前兩關。
## idle：砲台不開火，鏈子必須走到終點並判定失敗。
## 通過時結束碼為 0，失敗為 1。

const MAX_SECONDS := 900.0

var _main: Game
var _mode := "bot"
var _frames := 0
var _stages_cleared := 0
var _picks := 0
var _game_over := false
var _target_stages := 2


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_mode = args[0]
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Game
	root.add_child(_main)
	print("[smoke] mode=%s" % _mode)


func _process(delta: float) -> bool:
	_frames += 1
	var seconds := _frames / 60.0
	if _frames == 1 and _mode == "idle":
		_main.player.firing_enabled = false

	var picker: CardPicker = _main.picker
	var hud: Hud = _main.hud
	if picker.visible:
		_picks += 1
		picker.choose(0)
	elif hud.is_overlay_visible():
		if _main.state == Game.State.CLEARED:
			_stages_cleared += 1
			print("[smoke] stage %d cleared at %.1fs, cards so far=%d, skills=%s" % [_stages_cleared, seconds, _picks, str(_main.skill_levels)])
			if _stages_cleared >= _target_stages:
				return _finish()
			hud.press_overlay_button()
		elif _main.state == Game.State.GAME_OVER:
			_game_over = true
			print("[smoke] game over at %.1fs on stage %d (remaining %d)" % [seconds, _main.stage_index + 1, _main.chain.remaining()])
			return _finish()
	elif _mode == "bot":
		var front: ChainCell = _main.chain.front_cell()
		if front:
			_main.player.set_target_x(front.global_position.x)

	if seconds > MAX_SECONDS:
		print("[smoke] timeout")
		return _finish()
	return false


func _finish() -> bool:
	var ok := false
	if _mode == "bot":
		ok = _stages_cleared >= _target_stages and _picks > 0 and not _game_over
	else:
		ok = _game_over
	print("[smoke] RESULT %s (mode=%s, cleared=%d, picks=%d, game_over=%s)" % ["PASS" if ok else "FAIL", _mode, _stages_cleared, _picks, str(_game_over)])
	paused = false
	quit(0 if ok else 1)
	return true
