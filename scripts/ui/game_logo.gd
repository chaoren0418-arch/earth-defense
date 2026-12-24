class_name GameLogo
extends Control
## 遊戲 logo（登入畫面和啟動圖共用，0.13.4）。設計尺寸 960×540（Muse 第十六批 A 組的 logo 是 1600×900，同比例），放多大就等比縮放。
## 依序找：
##   1. `logo_<語言>`（例如 logo_zh_tw，第十六批 A 組的完整 logo，字和龍都在圖裡）
##   2. `logo_draft_<語言>`（第十六批規格附的文字草稿 docs/art_ref/logo_text_draft.png，新 logo 到之前先用）
##   3. 舊的標題牌 LogoEmblem，遊戲名稱由程式寫上去（其他語言還沒有 logo 圖時用）
## 啟動圖是一張固定的圖（Godot 開機和網頁版載入時都用它），由 tools/art/bake_boot_splash.sh 把這個元件拍下來疊上去，
## 所以新的 logo 到了：放進 assets/art，再跑一次那支工具。

const DESIGN := Vector2(960, 540)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build.call_deferred()


static func logo_texture() -> Texture2D:
	var code := String(I18n.current).to_lower().replace("-", "_")
	for id in ["logo_" + code, "logo_draft_" + code]:
		var tex := Art.texture(id)
		if tex:
			return tex
	return null


func _build() -> void:
	var k := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size = DESIGN
	box.scale = Vector2(k, k)
	box.position = (size - DESIGN * k) * 0.5
	add_child(box)
	var full := logo_texture()
	if full:
		var tr := TextureRect.new()
		tr.texture = full
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size = DESIGN
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr)
		return
	var emblem := LogoEmblem.new()
	emblem.position = Vector2(0, 60)
	emblem.size = Vector2(960, 420)
	box.add_child(emblem)
	UiKit.label(box, I18n.t("app.title"), Rect2(100, 190, 760, 150), 112, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.label(box, I18n.t("app.subtitle"), Rect2(140, 325, 680, 70), 46, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.95, 0.85))
