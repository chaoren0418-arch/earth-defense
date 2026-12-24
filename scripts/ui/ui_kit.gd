class_name UiKit
extends RefCounted
## 共用介面元件：文字、按鈕、面板。所有畫面都透過這裡產生元件。
##
## 多語系相關（見 docs/PHASE_REVIEW_01.md 的多語系章節）：
## - 文字自動縮小以塞進框內（翻譯可能比中文長 40% 以上），字級最小縮到 55%。
## - 右到左語言（阿拉伯文、希伯來文）時，元件位置與對齊會左右鏡像。
## - 按鈕的文字是子節點 Label，同樣會自動縮小。
## 有美術圖（assets/art/ui_*.png）就用圖，沒有就用純色圓角框頂替。

## 第七階段配色（REN 指定）：深色底為主，按鈕鮮明、對比強，玩家一眼看出哪裡能按。
const COLOR_BG := Color(0.078, 0.102, 0.2)
const COLOR_PRIMARY := Color(0.24, 0.55, 1.0)
const COLOR_CONFIRM := Color(0.2, 0.77, 0.42)
const COLOR_YELLOW := Color(1.0, 0.78, 0.24)
const COLOR_SELECTED := Color(0.14, 0.19, 0.36)
const COLOR_SECONDARY := Color(0.22, 0.28, 0.48)
const COLOR_DANGER := Color(1.0, 0.35, 0.35)
const COLOR_PANEL := Color(0.11, 0.14, 0.27, 0.95)
const COLOR_PANEL_BORDER := Color(0.3, 0.4, 0.75)
const COLOR_GOLD := Color(1.0, 0.85, 0.35)
const COLOR_GEM := Color(0.55, 0.9, 1.0)
const COLOR_ENERGY := Color(0.65, 1.0, 0.45)
const COLOR_TICKET := Color(1.0, 0.6, 0.8)
const COLOR_TEXT_DIM := Color(0.78, 0.82, 0.95)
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


## 0.11.2 標題字效（REN：照參考素材的字體）：粗圓體、深咖啡粗描邊、往下的立體陰影，gradient 是 "gold"（標題，白→金）、
## "soft"（大按鈕，白→奶油）或 ""（不加漸層）。漸層只染字本體（見 title_gradient.gdshader）。
const TITLE_GRADIENTS := {
	"gold": [Color(1.0, 0.99, 0.82), Color(1.0, 0.7, 0.16)],
	"soft": [Color(1.0, 1.0, 1.0), Color(1.0, 0.9, 0.66)],
}
static var _grad_shader: Shader


static func style_title(l: Label, font_size: int, gradient := "") -> void:
	var n := i18n()
	if n and n.has_method("title_font"):
		l.add_theme_font_override("font", n.title_font())
	# 參考素材的字效：很粗的深咖啡描邊＋往下的厚陰影（像字的側面）
	var outline := clampi(int(font_size * (0.26 if font_size >= 40 else 0.19)), 5, 20)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0.2, 0.08, 0.03, 1.0))
	l.add_theme_color_override("font_shadow_color", Color(0.08, 0.02, 0.0, 0.85))
	l.add_theme_constant_override("shadow_offset_y", clampi(int(font_size * 0.11), 2, 8))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_outline_size", outline)
	if gradient == "" or not TITLE_GRADIENTS.has(gradient):
		return
	if _grad_shader == null:
		_grad_shader = load("res://scripts/ui/title_gradient.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _grad_shader
	m.set_shader_parameter("top_color", TITLE_GRADIENTS[gradient][0])
	m.set_shader_parameter("bottom_color", TITLE_GRADIENTS[gradient][1])
	l.material = m
	_fit_gradient(l)
	var cb := _fit_gradient.bind(l)
	if not l.resized.is_connected(cb):
		l.resized.connect(cb)


static func _fit_gradient(l: Label) -> void:
	var m := l.material as ShaderMaterial
	if m:
		var h := maxf(1.0, l.size.y)
		var fs := float(l.get_theme_font_size("font_size"))
		m.set_shader_parameter("height", h)
		# 字只佔中間一條：漸層從字的上緣到下緣
		m.set_shader_parameter("top_pad", clampf((h - fs * 1.1) * 0.5 / h, 0.0, 0.45))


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
	l.add_theme_constant_override("outline_size", 8 if font_size < 40 else 12)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.1, 0.9))
	if font_size >= 40:
		# 標題：粗體字＋粗描邊＋往下的立體陰影＋上下漸層（白色字才會套漸層，有指定顏色的保留原色）
		style_title(l, font_size, "gold" if color == Color.WHITE else "")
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
	if not wrap and font_size >= 30:
		# 框比一行字還矮時，字會被自動縮小。上下各放寬一點（字的中心不動），畫出來才是指定的大小
		var need := l.get_theme_font("font").get_height(font_size) + 4.0
		if rect.size.y < need:
			rect = Rect2(rect.position.x, rect.position.y - (need - rect.size.y) * 0.5, rect.size.x, need)
	place(l, parent, rect)
	return l


## style：primary（主要動作，亮藍）、confirm（開戰、領取、購買，亮綠）、yellow（強調，亮黃）、
## secondary（次要，灰藍）、selected（選中，深底亮框）、danger（危險／放棄，紅）。
static func button(parent: Node, text: String, rect: Rect2, font_size := 48, style := "primary") -> Button:
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	place(b, parent, rect)
	# 先放好位置再套底圖：圓角要照按鈕高度縮放
	set_button_style(b, style)
	var l := label(b, text, Rect2(16, 8, rect.size.x - 32, rect.size.y - 16), font_size, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	l.name = "Text"
	# 按鈕字：一律用粗體字＋描邊＋陰影，大按鈕帶淡淡的白到奶油色漸層
	style_title(l, font_size, "soft" if font_size >= 34 else "")
	_press_sink(b, l)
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
	var c := button_corner(b.size)
	var normal := _button_box(style, 1.0, c)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# 第十二批 D：按下去的圖（下緣厚邊變薄、按鈕面往下）和不能按的灰色圖；沒有圖就照舊把原圖調暗
	var pressed := _art_box("ui_button_%s_pressed" % style, c)
	b.add_theme_stylebox_override("pressed", pressed if pressed else _button_box(style, 0.8, c))
	var disabled := _art_box("ui_button_disabled", c)
	b.add_theme_stylebox_override("disabled", disabled if disabled else _button_box("secondary", 0.6, c))
	b.set_meta("press_art", pressed != null)


## 第十五批按鈕圖：原圖 512×256、四個角各 96px（圓角半徑 64）。
## 角要照按鈕高度一起縮小：顯示的角 = 高度 × 96/256，整張圖縮成剛好等高，上下不拉伸，左右只拉中段。
## 很窄的按鈕再壓小一點，左右兩個角不會疊在一起（兩端才不會變尖）。
const BUTTON_ART_CORNER := 96
const BUTTON_ART_HEIGHT := 256


static func button_corner(size: Vector2) -> int:
	var h := size.y if size.y > 0.0 else 96.0
	var c := h * float(BUTTON_ART_CORNER) / float(BUTTON_ART_HEIGHT)
	if size.x > 0.0:
		# 直的卡片（造型、技能）照高度算角會大到像一顆蛋，壓到卡片底下的價錢；直的改照寬度算
		c = minf(c, size.x * (0.45 if size.x >= size.y else 0.24))
	# 四捨五入到 2px，同樣大小的按鈕共用一張縮好的圖
	return clampi(int(round(c / 2.0)) * 2, 12, BUTTON_ART_CORNER)


static var _scaled_cache: Dictionary = {}


## 把圖縮成 scale 倍（九宮格的角在 Godot 是照原像素畫的，要縮角就得先縮圖）。
static func _scaled_texture(art_id: String, scale: float) -> Texture2D:
	var key := "%s@%.4f" % [art_id, scale]
	if _scaled_cache.has(key):
		return _scaled_cache[key]
	var tex := Art.texture(art_id)
	var out: Texture2D = tex
	if tex and absf(scale - 1.0) > 0.001:
		var img := tex.get_image()
		if img:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.resize(maxi(1, int(round(img.get_width() * scale))), maxi(1, int(round(img.get_height() * scale))), Image.INTERPOLATE_LANCZOS)
			out = ImageTexture.create_from_image(img)
	_scaled_cache[key] = out
	return out


## 圖的角是多少 px：第十五批的新圖（寬 512）是 96，舊圖（寬 256、角 24）照舊。
static func _button_tex(art_id: String, corner: int) -> Array:
	var tex := Art.texture(art_id)
	if tex == null:
		return []
	if tex.get_width() < 512:
		return [tex, 24]
	var s := float(corner) / float(BUTTON_ART_CORNER)
	return [_scaled_texture(art_id, s), corner]


static func _art_box(art_id: String, corner := 32) -> StyleBox:
	var pair := _button_tex(art_id, corner)
	if pair.is_empty():
		return null
	var t := StyleBoxTexture.new()
	t.texture = pair[0]
	t.set_texture_margin_all(pair[1])
	# 內容邊距跟舊版一樣，不讓大圓角把按鈕的最小尺寸撐大
	t.set_content_margin_all(16)
	return t


## 紅點：在 parent 的 rect 放一個 BadgeDot，之後設 .count。
static func badge(parent: Node, rect: Rect2) -> BadgeDot:
	var b := BadgeDot.new()
	parent.add_child(b)
	place(b, parent, rect)
	b.z_index = 2
	return b


## 可以領的按鈕：外圈呼吸的金光＋掃過的反光（on=false 拿掉）。
static func set_claimable(b: Control, on: bool) -> void:
	var g := b.get_node_or_null("ClaimGlow")
	if on and g == null:
		var cg := ClaimGlow.new()
		cg.name = "ClaimGlow"
		b.add_child(cg)
	elif not on and g:
		g.queue_free()


## 鎖（第十二批 D `ui_lock`）：沒解鎖的東西蓋一個鎖。
static func lock_icon(parent: Node, rect: Rect2) -> Control:
	var ic := icon(parent, "ui_lock", rect, Color(1.0, 0.8, 0.3))
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## 按下時按鈕面往下沉（按下的圖下緣厚邊比較薄），字跟著往下移一點。
const PRESS_SINK := 5.0


static func _press_sink(b: Button, l: Label) -> void:
	# 按下的當下才記位置：底部分頁這類按鈕，字是建好之後才移到圖示下面的（以前按過一次字就跑回上面，被圖示蓋住）
	b.button_down.connect(func():
		if bool(b.get_meta("press_art", false)) and not l.has_meta("sunk"):
			l.set_meta("sunk", true)
			l.position.y += PRESS_SINK)
	b.button_up.connect(func():
		if l.has_meta("sunk"):
			l.remove_meta("sunk")
			l.position.y -= PRESS_SINK)


static func _button_box(style: String, brightness: float, corner := 32) -> StyleBox:
	var art := _art_box("ui_button_" + style, corner)
	if art:
		(art as StyleBoxTexture).modulate_color = Color(brightness, brightness, brightness)
		return art
	var color := COLOR_PRIMARY
	match style:
		"secondary":
			color = COLOR_SECONDARY
		"danger":
			color = COLOR_DANGER
		"selected":
			color = COLOR_SELECTED
		"confirm":
			color = COLOR_CONFIRM
		"yellow":
			color = COLOR_YELLOW
	var flat := StyleBoxFlat.new()
	flat.bg_color = color * Color(brightness, brightness, brightness, 1.0)
	# 下緣深一點的厚邊，做出 Q 版按鈕的立體感
	flat.border_color = color.darkened(0.35)
	flat.set_border_width_all(3)
	flat.border_width_bottom = 9
	flat.shadow_color = Color(0, 0, 0, 0.35)
	flat.shadow_size = 4
	flat.shadow_offset = Vector2(0, 4)
	if style == "selected":
		# 選中的卡片：底色維持深色讓小字好讀，用亮黃框標示
		flat.border_color = COLOR_YELLOW
		flat.set_border_width_all(7)
	flat.set_corner_radius_all(26)
	return flat


## 面板圖（第十五批）原檔 512×512、四個角各 96px：原尺寸畫出來外框太粗，會壓到面板左上角的標題字。
## 縮成 1/4 再用（角 24px、外框約 10px），和原本的面板一樣細，版面不用重排。
## 舊圖（256×256、角 32px）縮一半、角 16px，跟以前一樣。
const PANEL_SCALE_NEW := 0.25
const PANEL_CORNER_NEW := 96


static func _panel_texture(art_id: String) -> Array:
	var tex := Art.texture(art_id)
	if tex == null:
		return []
	if tex.get_width() >= 512:
		return [_scaled_texture(art_id, PANEL_SCALE_NEW), int(PANEL_CORNER_NEW * PANEL_SCALE_NEW)]
	return [_scaled_texture(art_id, 0.5), 16]


static func panel(parent: Node, rect: Rect2, art_id := "ui_panel") -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pair := _panel_texture(art_id)
	if not pair.is_empty():
		var t := StyleBoxTexture.new()
		t.texture = pair[0]
		t.set_texture_margin_all(pair[1])
		p.add_theme_stylebox_override("panel", t)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = COLOR_PANEL
		flat.border_color = COLOR_PANEL_BORDER
		flat.set_border_width_all(3)
		flat.set_corner_radius_all(28)
		flat.shadow_color = Color(0, 0, 0, 0.3)
		flat.shadow_size = 6
		p.add_theme_stylebox_override("panel", flat)
	parent.add_child(p)
	place(p, parent, rect)
	return p


## 輸入框：圓角深色底、淡藍邊，左右留空（預設樣式的字會貼在框的最左邊）。
static func style_edit(e: LineEdit) -> void:
	for st in ["normal", "focus", "read_only"]:
		var b := StyleBoxFlat.new()
		b.bg_color = Color(0.03, 0.04, 0.1, 0.9)
		b.border_color = COLOR_YELLOW if st == "focus" else COLOR_PANEL_BORDER
		b.set_border_width_all(3)
		b.set_corner_radius_all(22)
		b.content_margin_left = 28
		b.content_margin_right = 28
		e.add_theme_stylebox_override(st, b)


static func full_rect_control(parent: Node) -> Control:
	var c := Control.new()
	c.position = Vector2.ZERO
	c.size = GameConfig.SCREEN_SIZE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## 一個有顏色外框的格子（武器、寵物、裝備、道具卡片用）。有 Muse 的 frame_<稀有度>.png 就用圖框（直式圖框；橫式卡片傳 use_art = false 只畫色框）。
static func rarity_box(parent: Node, rect: Rect2, rarity: String, selected := false, use_art := true) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.09, 0.11, 0.22)
	flat.border_color = COLOR_YELLOW if selected else SkillDB.rarity_color(rarity)
	flat.set_border_width_all(7 if selected else 5)
	flat.set_corner_radius_all(20)
	p.add_theme_stylebox_override("panel", flat)
	parent.add_child(p)
	place(p, parent, rect)
	var frame: Texture2D = Art.texture("frame_" + rarity) if use_art else null
	if frame:
		if frame.get_width() >= 512:
			# 第十五批武器框：原檔 512×640、外框 30px、四個角 112px。改九宮格：
			# 整張縮到跟格子同寬，角跟著縮，只拉長上下中段，橫式或方形格子的角才不會被壓扁。
			var s := clampf(minf(rect.size.x, rect.size.y * 0.8) / 512.0, 0.08, 1.0)
			s = round(s * 64.0) / 64.0
			var m := int(round(112.0 * s))
			var np := NinePatchRect.new()
			np.texture = _scaled_texture("frame_" + rarity, s)
			np.patch_margin_left = m
			np.patch_margin_right = m
			np.patch_margin_top = m
			np.patch_margin_bottom = m
			np.mouse_filter = Control.MOUSE_FILTER_IGNORE
			np.size = rect.size
			p.add_child(np)
		else:
			var tr := TextureRect.new()
			tr.texture = frame
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.size = rect.size
			p.add_child(tr)
	return p


## 一個小圖示（貨幣、道具）：有 assets/art/<id>.png 就畫圖，沒有就畫一個帶顏色的圓。
static func icon(parent: Node, art_id: String, rect: Rect2, fallback := Color.WHITE) -> Control:
	var c := IconView.new()
	c.art_id = art_id
	c.fallback = fallback
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	place(c, parent, rect)
	return c
