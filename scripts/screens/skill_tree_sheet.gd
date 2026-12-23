class_name SkillTreeSheet
extends ColorRect
## 0.13 指揮官技能樹（整頁）：中心是指揮官頭像，5 條屬性分支像星星往外放射
## （上＝火、右上＝水、右下＝風、左下＝雷、左上＝地），每條 6 格，內圈點了才能點外圈。
## 手指拖動、雙指（或滑鼠滾輪）縮放；點一格在下方看說明和「學習」。

signal closed

const BRANCH_DEG := {"fire": -90.0, "water": -18.0, "wind": 54.0, "thunder": 126.0, "earth": 198.0}
const NODE_R0 := 175.0
const NODE_STEP := 120.0
const NODE_SIZE := 150.0
## 樹畫在上方標題列和下方說明之間的裁切區（拖到外面的部分不會蓋住標題和按鈕）。
const CLIP := Rect2(0, 280, 1080, 1140)
const CENTER := Vector2(540, 580)

var lobby: Node
var sel_element := "fire"
var sel_node := 1

var _tree: Control
var _zoom := 0.68
var _pan := Vector2.ZERO
var _touches: Dictionary = {}
var _pinch_d := 0.0
var _drag_moved := 0.0
var _points_label: Label
var _detail: Control
var _message: Label


func _ready() -> void:
	color = Color(0.02, 0.03, 0.08, 1.0)
	size = GameConfig.SCREEN_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := Control.new()
	bg.size = GameConfig.SCREEN_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(func() -> void:
		var tex := Art.texture("skilltree_bg")
		if tex:
			bg.draw_texture_rect(tex, Rect2(Vector2.ZERO, GameConfig.SCREEN_SIZE), false))
	add_child(bg)
	var clip := Control.new()
	clip.position = CLIP.position
	clip.size = CLIP.size
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	_tree = Control.new()
	_tree.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree.draw.connect(_draw_links)
	clip.add_child(_tree)
	# 上方：標題、點數、重置
	var top := UiKit.panel(self, Rect2(20, 150, 1040, 120))
	UiKit.label(top, I18n.t("skilltree.title"), Rect2(24, 10, 420, 100), 52, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	UiKit.icon(top, "skill_point", Rect2(440, 20, 80, 80), Color(0.8, 0.7, 1.0))
	_points_label = UiKit.label(top, "", Rect2(524, 10, 260, 100), 36, HORIZONTAL_ALIGNMENT_LEFT)
	var respec := UiKit.button(top, I18n.t("skilltree.respec", {"n": int(Balance.config()["skills"]["respec_gems"])}), Rect2(790, 14, 236, 92), 26, "secondary")
	respec.name = "Respec"
	respec.pressed.connect(_on_respec)
	_detail = Control.new()
	_detail.position = Vector2(0, 1430)
	_detail.size = Vector2(1080, 290)
	add_child(_detail)
	_message = UiKit.label(self, "", Rect2(40, 1716, 1000, 50), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1770, 400, 120), 44, "secondary")
	close.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	PlayerData.changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Meta.ensure(PlayerData.profile)
	for c in _tree.get_children():
		c.queue_free()
	_points_label.text = I18n.t("skilltree.points", {"n": Meta.skill_points_free(PlayerData.profile), "total": Meta.skill_points_total(PlayerData.profile)})
	var nodes: Array = Balance.config()["skills"]["nodes"]
	# 中心：指揮官頭像
	var av := AvatarView.new()
	av.position = -Vector2(84, 84)
	av.size = Vector2(168, 168)
	_tree.add_child(av)
	var ring := UiKit.icon(_tree, "skill_node_center", Rect2(-120, -120, 240, 240), Color(1.0, 0.8, 0.3))
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for e in Balance.elements():
		for i in nodes.size():
			_make_node(e, i, nodes[i])
	_apply_transform()
	_draw_detail()


func node_pos(e: String, i: int) -> Vector2:
	var a := deg_to_rad(float(BRANCH_DEG[e]))
	return Vector2(cos(a), sin(a)) * (NODE_R0 + NODE_STEP * i)


func _state(e: String, i: int) -> String:
	if Meta.skill_level(PlayerData.profile, e, i) > 0:
		return "lit"
	if i == 0 or Meta.skill_level(PlayerData.profile, e, i - 1) > 0:
		return "ready"
	return "locked"


func _make_node(e: String, i: int, node: Dictionary) -> void:
	var st := _state(e, i)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Node_%s_%d" % [e, i]
	b.position = node_pos(e, i) - Vector2(NODE_SIZE, NODE_SIZE) * 0.5
	b.size = Vector2(NODE_SIZE, NODE_SIZE)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var kind := String(node["kind"])
	var lv := Meta.skill_level(PlayerData.profile, e, i)
	var is_sel := e == sel_element and i == sel_node
	b.draw.connect(func() -> void:
		var c := b.size * 0.5
		var dim := Color.WHITE if st != "locked" else Color(0.55, 0.55, 0.6)
		if is_sel:
			b.draw_circle(c, NODE_SIZE * 0.56, Color(1.0, 0.9, 0.4, 0.45))
		if kind == "active" or kind == "evolve":
			Art.draw_centered(b, "skill_" + e, Vector2(104, 104), dim, c)
		else:
			Art.draw_centered(b, "elem_" + e, Vector2(96, 96), dim, c)
			Art.draw_centered(b, "skill_kind_" + ("cooldown" if kind == "cooldown" else kind), Vector2(56, 56), dim, c + Vector2(34, 34))
		Art.draw_centered(b, "skill_node_" + st, b.size, Color.WHITE, c)
		var mx := int(node["max"])
		if mx > 1 or kind == "evolve":
			var font := b.get_theme_default_font()
			var txt := "%d/%d" % [lv, mx]
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
			b.draw_string_outline(font, Vector2(c.x - w * 0.5, b.size.y + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(0, 0, 0, 0.9))
			b.draw_string(font, Vector2(c.x - w * 0.5, b.size.y + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE))
	b.pressed.connect(func() -> void:
		if _drag_moved > 24.0:
			return
		sel_element = e
		sel_node = i
		_rebuild())
	_tree.add_child(b)


func _draw_links() -> void:
	var nodes: Array = Balance.config()["skills"]["nodes"]
	for e in Balance.elements():
		var prev := Vector2.ZERO
		var col := CommanderSkill.color_of(e)
		for i in nodes.size():
			var p := node_pos(e, i)
			var on := Meta.skill_level(PlayerData.profile, e, i) > 0
			var c := col if on else Color(0.45, 0.48, 0.6, 0.6)
			var from := prev + (p - prev).normalized() * (120.0 if i == 0 else NODE_SIZE * 0.42)
			var to := p - (p - prev).normalized() * NODE_SIZE * 0.42
			var tex := Art.texture("skill_link")
			if tex:
				var len := from.distance_to(to)
				_tree.draw_set_transform(from, (to - from).angle(), Vector2.ONE)
				_tree.draw_texture_rect(tex, Rect2(0, -16, len, 32), true, c)
				_tree.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				_tree.draw_line(from, to, c, 8.0)
			prev = p


func _apply_transform() -> void:
	_zoom = clampf(_zoom, 0.45, 1.4)
	_pan = _pan.clamp(Vector2(-700, -700) * _zoom, Vector2(700, 700) * _zoom)
	_tree.position = CENTER + _pan
	_tree.scale = Vector2(_zoom, _zoom)
	_tree.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_drag_moved = 0.0
			if _touches.size() == 2:
				var ps: Array = _touches.values()
				_pinch_d = (ps[0] as Vector2).distance_to(ps[1])
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var ps: Array = _touches.values()
			var d := (ps[0] as Vector2).distance_to(ps[1])
			if _pinch_d > 1.0:
				_zoom *= d / _pinch_d
			_pinch_d = d
			_drag_moved = 99.0
		else:
			_pan += event.relative
			_drag_moved += event.relative.length()
		_apply_transform()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom *= 1.1
			_apply_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom /= 1.1
			_apply_transform()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_drag_moved = 0.0
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and not DisplayServer.is_touchscreen_available():
		_pan += event.relative
		_drag_moved += event.relative.length()
		_apply_transform()


# --- 下方說明 ---------------------------------------------------------------

func node_name(e: String, i: int) -> String:
	var kind := String(Balance.config()["skills"]["nodes"][i]["kind"])
	return I18n.t("skilltree.node.%s" % kind, {"elem": I18n.t("element." + e), "skill": I18n.t("cskill.%s.name" % e)})


func node_desc(e: String, i: int) -> String:
	var node: Dictionary = Balance.config()["skills"]["nodes"][i]
	var kind := String(node["kind"])
	var v := "%d" % roundi(float(node.get("value", 0.0)) * 100.0)
	if kind == "active":
		return I18n.t("cskill.%s.desc" % e, {"cd": "%d" % roundi(float(Balance.config()["skills"]["active"][e]["cooldown"]))})
	if kind == "evolve":
		return I18n.t("cskill.%s.evolve" % e)
	return I18n.t("skilltree.desc.%s" % kind, {"elem": I18n.t("element." + e), "v": v, "skill": I18n.t("cskill.%s.name" % e)})


func _draw_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	var panel := UiKit.panel(_detail, Rect2(20, 0, 1040, 280))
	var node: Dictionary = Balance.config()["skills"]["nodes"][sel_node]
	var lv := Meta.skill_level(PlayerData.profile, sel_element, sel_node)
	var col := CommanderSkill.color_of(sel_element)
	UiKit.icon(panel, "elem_" + sel_element, Rect2(20, 20, 72, 72), col)
	UiKit.label(panel, node_name(sel_element, sel_node), Rect2(104, 14, 560, 64), 38, HORIZONTAL_ALIGNMENT_LEFT, col)
	UiKit.label(panel, I18n.t("skilltree.level", {"n": lv, "max": int(node["max"])}), Rect2(664, 20, 340, 56), 28, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_TEXT_DIM)
	UiKit.label(panel, node_desc(sel_element, sel_node), Rect2(28, 96, 640, 170), 26, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
	var err := Meta.skill_learn_check(PlayerData.profile, sel_element, sel_node)
	var learn := UiKit.button(panel, I18n.t("skilltree.learn") if err != "max_level" else I18n.t("lobby.upgrade_max"), Rect2(690, 96, 330, 80), 32, "confirm")
	learn.name = "Learn"
	learn.disabled = err != "" or not AccountService.can_progress()
	learn.pressed.connect(_on_learn)
	var kind := String(node["kind"])
	if kind == "active" and lv > 0:
		var worn := String(PlayerData.profile["skills"].get("active", "")) == sel_element
		var eq := UiKit.button(panel, I18n.t("skilltree.equipped") if worn else I18n.t("skilltree.equip"), Rect2(690, 184, 330, 80), 28, "selected" if worn else "primary")
		eq.disabled = worn or not AccountService.can_progress()
		eq.pressed.connect(func() -> void:
			var el := sel_element
			await _act(func() -> String: return await AccountService.meta("active_skill", {"element": el}), "ui_click"))
	elif err == "locked":
		UiKit.label(panel, I18n.t("skilltree.need_inner"), Rect2(690, 184, 330, 80), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
	elif err == "no_points":
		UiKit.label(panel, I18n.t("skilltree.need_points", {"n": int(Balance.config()["skills"]["points_normal"])}), Rect2(690, 184, 330, 80), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)


func _act(action: Callable, sound := "coin") -> String:
	var err := ""
	if lobby:
		err = await lobby.act(action, sound)
	else:
		err = await action.call()
	_message.text = "" if err == "" else I18n.t("error." + err)
	_rebuild()
	return err


func _on_learn() -> void:
	var e := sel_element
	var i := sel_node
	await _act(func() -> String: return await AccountService.meta("learn_skill", {"element": e, "node": i}), "kill_chest")


func _on_respec() -> void:
	await _act(func() -> String: return await AccountService.meta("respec_skills", {}), "ui_click")
