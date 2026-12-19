class_name RankingSheet
extends ColorRect
## 大廳的「排行榜」：普通／困難／地獄最高關（全服、好友、公會），以及公會榜（打倒討伐的次數）。要連上伺服器。

const BOARDS := ["normal", "hard", "hell", "guild"]
const SCOPES := ["global", "friends", "guild"]

var board := "normal"
var scope := "global"
var _body: Control
var _message: Label
var _data: Dictionary = {}
var _token := 0


func _ready() -> void:
	color = Color(0.02, 0.03, 0.08, 0.96)
	size = GameConfig.SCREEN_SIZE
	UiKit.label(self, I18n.t("ranking.title"), Rect2(40, 130, 1000, 100), 68, HORIZONTAL_ALIGNMENT_CENTER)
	for i in BOARDS.size():
		var b := UiKit.button(self, I18n.t("ranking.board_" + BOARDS[i]), Rect2(40 + i * 252, 240, 244, 80), 30, "secondary")
		b.name = "Board_" + BOARDS[i]
		b.pressed.connect(func() -> void:
			board = BOARDS[i]
			reload())
	for i in SCOPES.size():
		var b := UiKit.button(self, I18n.t("ranking.scope_" + SCOPES[i]), Rect2(40 + i * 336, 330, 328, 70), 28, "secondary")
		b.name = "Scope_" + SCOPES[i]
		b.pressed.connect(func() -> void:
			scope = SCOPES[i]
			reload())
	_message = UiKit.label(self, "", Rect2(40, 1620, 1000, 70), 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1700, 400, 130), 44, "secondary")
	close.pressed.connect(queue_free)
	_body = Control.new()
	_body.size = GameConfig.SCREEN_SIZE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	reload()


func reload() -> void:
	for b in BOARDS:
		UiKit.set_button_style(get_node("Board_" + b) as Button, "selected" if b == board else "secondary")
	for sc in SCOPES:
		var btn := get_node("Scope_" + sc) as Button
		btn.visible = board != "guild"
		UiKit.set_button_style(btn, "selected" if sc == scope else "secondary")
	_data = {}
	_redraw()
	if not AccountService.is_online():
		return
	_token += 1
	var mine := _token
	var out: Dictionary = await AccountService.ranking(board, "global" if board == "guild" else scope)
	if not is_inside_tree() or mine != _token:
		return
	_data = out
	_message.text = "" if String(out.get("error", "")) == "" else I18n.t("error." + String(out["error"]))
	_redraw()


func _redraw() -> void:
	for c in _body.get_children():
		c.queue_free()
	if not AccountService.is_online():
		UiKit.label(_body, I18n.t("ranking.needs_server"), Rect2(80, 460, 920, 200), 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8), true)
		return
	if _data.is_empty():
		UiKit.label(_body, I18n.t("social.loading"), Rect2(80, 460, 920, 80), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6))
		return
	var top: Array = _data.get("top", [])
	if top.is_empty():
		UiKit.label(_body, I18n.t("ranking.empty"), Rect2(80, 460, 920, 120), 32, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
	var y := 418.0
	for e in top:
		if y > 1440:
			break
		_row(e, y)
		y += 74.0
	var me = _data.get("me")
	var line := UiKit.panel(_body, Rect2(40, 1480, 1000, 120))
	if typeof(me) == TYPE_DICTIONARY:
		UiKit.label(line, I18n.t("ranking.my_rank", {"rank": int(me["rank"]), "total": int(_data.get("total", 0))}), Rect2(24, 8, 600, 52), 32, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_GEM)
		UiKit.label(line, _value_text(me), Rect2(24, 62, 950, 48), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8))
	else:
		UiKit.label(line, I18n.t("ranking.not_ranked_guild" if board == "guild" else "ranking.not_ranked"), Rect2(24, 8, 950, 104), 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7), true)


func _value_text(e: Dictionary) -> String:
	if board == "guild":
		return I18n.t("ranking.guild_value", {"n": int(e["value"]), "members": int(e.get("members", 0))})
	return I18n.t("stage.title", {"n": int(e["value"])})


func _row(e: Dictionary, y: float) -> void:
	var me := bool(e.get("me", false))
	var row := UiKit.panel(_body, Rect2(40, y, 1000, 68))
	if me:
		row.modulate = Color(1.2, 1.15, 0.8)
	var rank := int(e["rank"])
	var rank_color := UiKit.COLOR_GOLD if rank == 1 else (Color(0.85, 0.9, 1.0) if rank <= 3 else Color(1, 1, 1, 0.7))
	UiKit.label(row, str(rank), Rect2(10, 4, 100, 60), 34, HORIZONTAL_ALIGNMENT_CENTER, rank_color)
	var name := String(e.get("nickname", ""))
	UiKit.label(row, name if name != "" else I18n.t("common.default_nickname"), Rect2(120, 4, 520, 60), 30)
	UiKit.label(row, _value_text(e), Rect2(640, 4, 340, 60), 28, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GOLD)
