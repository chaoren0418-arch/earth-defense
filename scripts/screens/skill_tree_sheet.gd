class_name SkillTreeSheet
extends ColorRect
## 0.13 指揮官技能樹（整頁）：中心是指揮官頭像，5 條屬性分支像星星往外放射
## （上＝火、右上＝水、右下＝風、左下＝雷、左上＝地），每條 6 格，內圈點了才能點外圈。
## 手指拖動、雙指（或滑鼠滾輪）縮放；點一格在下方看說明和「學習」。

signal closed

const BRANCH_DEG := {"fire": -90.0, "water": -18.0, "wind": 54.0, "thunder": 126.0, "earth": 198.0}
## 每條分支的節點位置（沿分支方向 x、往右偏 y）：武器 → 主動技能（大）→ 左右分岔
## （左：寵物 → 冷卻；右：剋制）→ 最外圈進化（大）。
const LAYOUT := [Vector2(180, 0), Vector2(345, 0), Vector2(500, -115), Vector2(510, 120), Vector2(655, -150), Vector2(735, 40)]
const NODE_SIZE := 128.0
const BIG_SIZE := 176.0
## 樹畫在上方標題列和下方說明之間的裁切區（拖到外面的部分不會蓋住標題和按鈕）。
const CLIP := Rect2(0, 280, 1080, 1140)
const CENTER := Vector2(540, 560)

var lobby: Node
var sel_element := "fire"
var sel_node := 1

var _tree: Control
var _zoom := 0.62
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
			# 第 17 批的背景是一棵掛燈籠的大樹，細節多：壓暗一半，節點和連線才看得清楚
			bg.draw_texture_rect(tex, Rect2(Vector2.ZERO, GameConfig.SCREEN_SIZE), false, Color(0.5, 0.5, 0.58)))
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
	UiKit.label(top, I18n.t("skilltree.title"), Rect2(24, 10, 400, 100), 56, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	UiKit.icon(top, "skill_point", Rect2(440, 20, 80, 80), Color(0.8, 0.7, 1.0))
	_points_label = UiKit.label(top, "", Rect2(524, 10, 260, 100), 44, HORIZONTAL_ALIGNMENT_LEFT)
	var respec := UiKit.button(top, "", Rect2(790, 14, 236, 92), 30, "secondary")
	UiKit.label(respec, I18n.t("skilltree.respec"), Rect2(8, 0, 100, 92), 30, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.icon(respec, "icon_gem", Rect2(110, 26, 40, 40), UiKit.COLOR_GEM)
	UiKit.label(respec, "%d" % int(Balance.config()["skills"]["respec_gems"]), Rect2(152, 0, 80, 92), 30, HORIZONTAL_ALIGNMENT_LEFT)
	respec.name = "Respec"
	respec.pressed.connect(_on_respec)
	_detail = Control.new()
	_detail.position = Vector2(0, 1430)
	_detail.size = Vector2(1080, 290)
	add_child(_detail)
	_message = UiKit.label(self, "", Rect2(40, 1716, 1000, 50), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.7, 0.5), true)
	var close := UiKit.button(self, I18n.t("common.close"), Rect2(340, 1770, 400, 120), 44, "secondary")
	Sfx.tag(close, "ui_close")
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
	_points_label.text = "%d" % Meta.skill_points_free(PlayerData.profile)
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
	return (LAYOUT[i] as Vector2).rotated(deg_to_rad(float(BRANCH_DEG[e])))


func node_size(i: int) -> float:
	var kind := String(Balance.config()["skills"]["nodes"][i]["kind"])
	return BIG_SIZE if kind == "active" or kind == "evolve" else NODE_SIZE


func _state(e: String, i: int) -> String:
	if Meta.skill_level(PlayerData.profile, e, i) > 0:
		return "lit"
	for r in Meta.skill_requires(i):
		if Meta.skill_level(PlayerData.profile, e, int(r)) <= 0:
			return "locked"
	return "ready"


func _make_node(e: String, i: int, node: Dictionary) -> void:
	var st := _state(e, i)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Node_%s_%d" % [e, i]
	var ns := node_size(i)
	b.position = node_pos(e, i) - Vector2(ns, ns) * 0.5
	b.size = Vector2(ns, ns)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var kind := String(node["kind"])
	var lv := Meta.skill_level(PlayerData.profile, e, i)
	var is_sel := e == sel_element and i == sel_node
	b.draw.connect(func() -> void:
		var c := b.size * 0.5
		var dim := Color.WHITE if st != "locked" else Color(0.55, 0.55, 0.6)
		var k := ns / NODE_SIZE
		if is_sel:
			b.draw_circle(c, ns * 0.6, Color(1.0, 0.9, 0.4, 0.5))
		if kind == "active" or kind == "evolve":
			Art.draw_centered(b, "skill_" + e, Vector2(92, 92) * k, dim, c)
			if kind == "evolve":
				Art.draw_centered(b, "skill_kind_effect", Vector2(52, 52), dim, c + Vector2(44, 44))
		else:
			Art.draw_centered(b, "elem_" + e, Vector2(84, 84), dim, c)
			Art.draw_centered(b, "skill_kind_" + kind, Vector2(54, 54), dim, c + Vector2(30, 30))
		Art.draw_centered(b, "skill_node_" + st, b.size, Color.WHITE, c)
		# 等級：節點下緣中間的小膠囊（在節點自己的範圍內，不會被別的節點蓋到）
		var mx := int(node["max"])
		if mx > 1:
			var font := b.get_theme_default_font()
			var txt := "%d/%d" % [lv, mx]
			var fs := 34
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pill := Rect2(c.x - w * 0.5 - 12, ns - 40, w + 24, 40)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.05, 0.06, 0.14, 0.92)
			sb.border_color = Color(1.0, 0.82, 0.3) if lv >= mx else Color(1, 1, 1, 0.6)
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(20)
			b.draw_style_box(sb, pill)
			b.draw_string(font, Vector2(c.x - w * 0.5, ns - 9), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.85, 0.3) if lv >= mx else Color.WHITE))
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
		var col := CommanderSkill.color_of(e)
		for i in nodes.size():
			var p := node_pos(e, i)
			var on := Meta.skill_level(PlayerData.profile, e, i) > 0
			var c := col if on else Color(0.45, 0.48, 0.6, 0.6)
			var reqs := Meta.skill_requires(i)
			if reqs.is_empty():
				_link(Vector2.ZERO, 118.0, p, node_size(i) * 0.42, c)
			for r in reqs:
				_link(node_pos(e, int(r)), node_size(int(r)) * 0.42, p, node_size(i) * 0.42, c)


func _link(a: Vector2, ra: float, b: Vector2, rb: float, c: Color) -> void:
	var prev := a
	var p := b
	if true:
		if true:
			var from := prev + (p - prev).normalized() * ra
			var to := p - (p - prev).normalized() * rb
			var tex := Art.texture("skill_link")
			if tex:
				var len := from.distance_to(to)
				_tree.draw_set_transform(from, (to - from).angle(), Vector2.ONE)
				_tree.draw_texture_rect(tex, Rect2(0, -16, len, 32), true, c)
				_tree.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				_tree.draw_line(from, to, c, 8.0)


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


# --- 下方說明（REN：能用圖就用圖、短字、一行一件事）---------------------------

func node_name(e: String, i: int) -> String:
	var kind := String(Balance.config()["skills"]["nodes"][i]["kind"])
	return I18n.t("skilltree.node.%s" % kind, {"elem": I18n.t("element." + e), "skill": I18n.t("cskill.%s.name" % e)})


## 說明的內容：[[圖示, 文字], ...]，一行一件事。
func node_lines(e: String, i: int) -> Array:
	var node: Dictionary = Balance.config()["skills"]["nodes"][i]
	var kind := String(node["kind"])
	var per := I18n.t("skilltree.per_level", {"v": "%d" % roundi(float(node.get("value", 0.0)) * 100.0)})
	match kind:
		"active":
			var cd := "%d" % roundi(float(Balance.config()["skills"]["active"][e]["cooldown"]))
			return [["skill_" + e, I18n.t("cskill.%s.desc" % e)], ["skill_kind_cooldown", I18n.t("skilltree.cooldown", {"n": cd})]]
		"evolve":
			return [["skill_kind_effect", I18n.t("skilltree.evolve_dmg")], ["skill_" + e, I18n.t("cskill.%s.evolve" % e)]]
		"weapon":
			return [["skill_kind_weapon", per]]
		"pet":
			return [["skill_kind_pet", per]]
		"effect":
			return [["elem_" + e, I18n.t("skilltree.counter_line", {"v": per, "target": I18n.t("element." + String(Balance.config()["elements"]["beats"][e]))})]]
		"cooldown":
			return [["skill_kind_cooldown", I18n.t("skilltree.cd_line", {"v": per})]]
	return []


func _draw_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	var panel := UiKit.panel(_detail, Rect2(20, 0, 1040, 280))
	var node: Dictionary = Balance.config()["skills"]["nodes"][sel_node]
	var lv := Meta.skill_level(PlayerData.profile, sel_element, sel_node)
	var mx := int(node["max"])
	var col := CommanderSkill.color_of(sel_element)
	var kind := String(node["kind"])
	UiKit.icon(panel, ("skill_" if kind == "active" or kind == "evolve" else "elem_") + sel_element, Rect2(18, 18, 110, 110), col)
	UiKit.label(panel, node_name(sel_element, sel_node), Rect2(144, 10, 620, 60), 40, HORIZONTAL_ALIGNMENT_LEFT, col)
	UiKit.label(panel, "%d/%d" % [lv, mx], Rect2(860, 10, 160, 60), 40, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_YELLOW if lv >= mx else Color.WHITE)
	var y := 78.0
	for line in node_lines(sel_element, sel_node):
		var txt := String(line[1])
		var n := txt.count("\n") + 1
		UiKit.icon(panel, String(line[0]), Rect2(146, y + 2, 54, 54), col)
		UiKit.label(panel, txt, Rect2(210, y, 500, 50 * n + 8), 36 if n == 1 else 32, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE, true)
		y += 50.0 * n + 10.0
	var err := Meta.skill_learn_check(PlayerData.profile, sel_element, sel_node)
	var learn := UiKit.button(panel, I18n.t("skilltree.learn") if err != "max_level" else I18n.t("lobby.upgrade_max"), Rect2(720, 80, 300, 90), 40, "confirm")
	learn.name = "Learn"
	learn.disabled = err != "" or not AccountService.can_progress()
	learn.pressed.connect(_on_learn)
	if kind == "active" and lv > 0:
		var worn := String(PlayerData.profile["skills"].get("active", "")) == sel_element
		var eq := UiKit.button(panel, I18n.t("skilltree.equipped") if worn else I18n.t("skilltree.equip"), Rect2(720, 180, 300, 84), 34, "selected" if worn else "primary")
		eq.disabled = worn or not AccountService.can_progress()
		eq.pressed.connect(func() -> void:
			var el := sel_element
			await _act(func() -> String: return await AccountService.meta("active_skill", {"element": el}), "ui_equip"))
	elif err == "locked":
		UiKit.lock_icon(panel, Rect2(720, 192, 56, 56))
		UiKit.label(panel, I18n.t("skilltree.need_inner"), Rect2(784, 180, 240, 84), 30, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)
	elif err == "no_points":
		UiKit.icon(panel, "skill_point", Rect2(720, 192, 56, 56), Color(0.8, 0.7, 1.0))
		UiKit.label(panel, I18n.t("skilltree.need_points", {"n": int(Balance.config()["skills"]["points_normal"])}), Rect2(784, 180, 240, 84), 30, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_TEXT_DIM, true)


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
	if await _act(func() -> String: return await AccountService.meta("learn_skill", {"element": e, "node": i}), "star_up") == "" and is_inside_tree():
		# 點亮的那一格放光
		var ns := node_size(i) * _tree.scale.x
		var at := _tree.global_position + node_pos(e, i) * _tree.scale.x
		UpgradeFx.burst(self, Rect2(at - Vector2(ns, ns), Vector2(ns, ns) * 2.0), "Lv +1", CommanderSkill.color_of(e))


func _on_respec() -> void:
	await _act(func() -> String: return await AccountService.meta("respec_skills", {}), "refresh")
