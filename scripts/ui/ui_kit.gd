class_name UiKit
extends RefCounted
## 共用介面元件：文字、按鈕、面板。所有畫面都透過這裡產生元件。
##
## 多語系相關（見 docs/PHASE_REVIEW_01.md 的多語系章節）：
## - 文字自動縮小以塞進框內（翻譯可能比中文長 40% 以上），字級最小縮到 55%。
## - 右到左語言（阿拉伯文、希伯來文）時，元件位置與對齊會左右鏡像。
## - 按鈕的文字是子節點 Label，同樣會自動縮小。
## 有美術圖（assets/art/ui_*.png）就用圖，沒有就用純色圓角框頂替。

const COLOR_PRIMARY := Color(0.1, 0.5, 0.82)
const COLOR_SELECTED := Color(0.12, 0.2, 0.36)
const COLOR_SECONDARY := Color(0.2, 0.24, 0.36)
const COLOR_DANGER := Color(0.85, 0.3, 0.3)
const COLOR_PANEL := Color(0.07, 0.09, 0.18, 0.92)
const COLOR_GOLD := Color(1.0, 0.85, 0.35)
const COLOR_GEM := Color(0.55, 0.9, 1.0)
const DIFFICULTY_COLORS := {
	"normal": Color(1, 1, 1),
	"hard": Color(1.0, 0.7, 0.3),
	"hell": Color(1.0, 0.35, 0.35),
}


static func difficulty_color(difficulty: String) -> Color:
	return DIFFICULTY_COLORS.get(difficulty, Color.WHITE)


## I18n 單例（測試腳本在單例註冊前就編譯，所以用節點路徑動態取得）。
static func i18n() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("I18n") if tree else null


static func is_rtl() -> bool:
	var n := i18n()
	return n != null and n.is_rtl()


## 右到左時把矩形在父節點內左右鏡像。
static func place(control: Control, parent: Node, rect: Rect2) -> void:
	var r := rect
	if is_rtl():
		var width := GameConfig.SCREEN_SIZE.x
		if parent is Control and (parent as Control).size.x > 0.0:
			width = (parent as Control).size.x
		r.position.x = width - rect.position.x - rect.size.x
	control.position = r.position
	control.size = r.size


static func _align(align: HorizontalAlignment) -> HorizontalAlignment:
	if not is_rtl():
		return align
	if align == HORIZONTAL_ALIGNMENT_LEFT:
		return HORIZONTAL_ALIGNMENT_RIGHT
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		return HORIZONTAL_ALIGNMENT_LEFT
	return align


static func label(parent: Node, text: String, rect: Rect2, font_size: int,
		align := HORIZONTAL_ALIGNMENT_LEFT, color := Color.WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = _align(align)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	# 文字太長就自動縮小字級，最小到 55%。
	l.resize_font_to_fit = true
	l.maximum_font_size = font_size
	l.minimum_font_size = maxi(12, int(font_size * 0.55))
	l.text = text
	parent.add_child(l)
	place(l, parent, rect)
	return l


## style：primary（主要動作）、secondary（次要）、danger（危險／放棄）。
static func button(parent: Node, text: String, rect: Rect2, font_size := 48, style := "primary") -> Button:
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	set_button_style(b, style)
	parent.add_child(b)
	place(b, parent, rect)
	var l := label(b, text, Rect2(16, 8, rect.size.x - 32, rect.size.y - 16), font_size, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	l.name = "Text"
	return b


## 設定按鈕或文字元件的文字（按鈕的文字在子節點 Text）。
static func set_text(node: Control, text: String) -> void:
	if node is Button:
		var l := node.get_node_or_null("Text") as Label
		if l:
			l.text = text
			return
		(node as Button).text = text
	elif node is Label:
		(node as Label).text = text


static func set_button_style(b: Button, style: String) -> void:
	var normal := _button_box(style, 1.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", _button_box(style, 0.8))
	b.add_theme_stylebox_override("disabled", _button_box("secondary", 0.6))


static func _button_box(style: String, brightness: float) -> StyleBox:
	var tex := Art.texture("ui_button_" + style)
	if tex:
		var t := StyleBoxTexture.new()
		t.texture = tex
		t.modulate_color = Color(brightness, brightness, brightness)
		t.set_texture_margin_all(24)
		return t
	var color := COLOR_PRIMARY
	match style:
		"secondary":
			color = COLOR_SECONDARY
		"danger":
			color = COLOR_DANGER
		"selected":
			color = COLOR_SELECTED
	var flat := StyleBoxFlat.new()
	flat.bg_color = color * Color(brightness, brightness, brightness, 1.0)
	flat.border_color = color.lightened(0.35)
	flat.set_border_width_all(3)
	if style == "selected":
		# 選中的卡片：底色維持深色讓小字好讀，用亮框標示
		flat.border_color = Color(0.4, 0.85, 1.0)
		flat.set_border_width_all(7)
	flat.set_corner_radius_all(22)
	return flat


static func panel(parent: Node, rect: Rect2, art_id := "ui_panel") -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := Art.texture(art_id)
	if tex:
		var t := StyleBoxTexture.new()
		t.texture = tex
		t.set_texture_margin_all(32)
		p.add_theme_stylebox_override("panel", t)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = COLOR_PANEL
		flat.border_color = Color(0.35, 0.5, 0.85, 0.6)
		flat.set_border_width_all(2)
		flat.set_corner_radius_all(26)
		p.add_theme_stylebox_override("panel", flat)
	parent.add_child(p)
	place(p, parent, rect)
	return p


static func full_rect_control(parent: Node) -> Control:
	var c := Control.new()
	c.position = Vector2.ZERO
	c.size = GameConfig.SCREEN_SIZE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c
