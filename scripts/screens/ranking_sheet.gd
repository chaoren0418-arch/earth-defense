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
		var b := UiKit.button(self, I18n.t("ranking.board_" + BOARDS[i]), Rect2(40 + i * 252, 232, 244, 90), 42, "secondary")
		Sfx.tag(b, "ui_tab")
		b.name = "Board_" + BOARDS[i]
		b.pressed.connect(func() -> void:
			board = BOARDS[i]
			reload())
	for i in SCOPES.size():
		var b := UiKit.button(self, I18n.t("ranking.scope_" + SCOPES[i]), Rect2(40 + i * 336, 330, 328, 82), 38, "secondary")
		Sfx.tag(b, "ui_tab")
		b.name = "Scope_" + SCOPES[i]
		b.pressed.connect(func() -> void:
			scope = SCOPES[i]
			reload())
	_message = UiKit.label(self, "", Rect2(40, 1626, 1000, 64), 38, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1700, 400, 130), 44, "secondary")
	Sfx.tag(close, "ui_close")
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
		InfoKit.offline(_body, Rect2(80, 560, 920, 520), reload)
		return
	if _data.is_empty():
		UiKit.label(_body, I18n.t("social.loading"), Rect2(80, 600, 920, 80), 44, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6))
		return
	var top: Array = _data.get("top", [])
	if top.is_empty():
		UiKit.icon(_body, "home_ranking", Rect2(400, 560, 280, 280)).modulate = Color(1, 1, 1, 0.6)
		InfoKit.big(_body, I18n.t("ranking.empty"), Rect2(80, 860, 920, 80), 48, UiKit.COLOR_TEXT_DIM)
	var y := 428.0
	for e in top:
		if y > 1380:
			break
		_row(e, y)
		y += 96.0
	var me = _data.get("me")
	var line := InfoKit.pill(_body, Rect2(40, 1486, 1000, 126), Color(0.2, 0.17, 0.06, 0.95), UiKit.COLOR_YELLOW, 24)
	if typeof(me) == TYPE_DICTIONARY:
		UiKit.label(line, I18n.t("ranking.my_rank", {"rank": int(me["rank"])}), Rect2(28, 8, 500, 66), 48, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
		UiKit.label(line, I18n.t("ranking.of_total", {"total": int(_data.get("total", 0))}), Rect2(28, 72, 500, 46), 34, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM)
		UiKit.label(line, _value_text(me), Rect2(540, 22, 430, 80), 46, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GOLD)
	else:
		UiKit.label(line, I18n.t("ranking.not_ranked_guild" if board == "guild" else "ranking.not_ranked"), Rect2(24, 14, 950, 98), 46, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)


func _value_text(e: Dictionary) -> String:
	if board == "guild":
		return I18n.t("ranking.guild_value", {"n": int(e["value"])})
	return I18n.t("stage.title", {"n": int(e["value"])})


func _row(e: Dictionary, y: float) -> void:
	var me := bool(e.get("me", false))
	var row := UiKit.panel(_body, Rect2(40, y, 1000, 90))
	if me:
		row.modulate = Color(1.2, 1.15, 0.8)
	var rank := int(e["rank"])
	if rank <= 3 and Art.texture("raid_medal_%d" % rank):
		UiKit.icon(row, "raid_medal_%d" % rank, Rect2(20, 5, 80, 80))
	else:
		UiKit.label(row, str(rank), Rect2(10, 5, 100, 80), 44, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8))
	var name := String(e.get("nickname", ""))
	UiKit.label(row, name if name != "" else I18n.t("common.default_nickname"), Rect2(124, 5, 480, 80), 38)
	UiKit.label(row, _value_text(e), Rect2(610, 5, 366, 80), 40, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_GOLD)
