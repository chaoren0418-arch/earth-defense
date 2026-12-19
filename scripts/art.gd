class_name Art
extends RefCounted
## 美術資源入口：引擎一律從 res://assets/art/ 依「素材 ID」讀圖（PNG 或 WebP）。
##
## 例如 Art.texture("enemy_cell") 會先找 res://assets/art/enemy_cell.png，沒有再找 enemy_cell.webp。
## 第三批正式美術是 WebP；骨架分件與動作表原檔保存在 art_source/（不打包進遊戲）。
## 檔案不存在時回傳 null，呼叫端就改畫幾何佔位圖形。
## 所以美術只要把同名 PNG 放進 assets/art/，打開 Godot 匯入後就會自動換上，
## 不需要改任何程式。完整素材清單見 docs/ART_HANDOFF.md。

const ART_DIR := "res://assets/art/"

static var _cache: Dictionary = {}

## 還沒有專屬圖時借用的圖（Muse 交了同名圖就自動改用新圖）。
## 武器專屬卡（icon_sig_<武器>）一律用那把武器的圖示。
## 第九階段：新卡的圖示在 Muse 交圖前先借用意思最近的圖。
const FALLBACK := {"icon_width": "icon_spread", "icon_range": "icon_velocity"}


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var tex: Texture2D = null
	for ext in [".png", ".webp"]:
		var path: String = ART_DIR + id + ext
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
			break
	if tex == null and id.begins_with("icon_sig_"):
		tex = texture("weapon_" + id.trim_prefix("icon_sig_"))
	elif tex == null and FALLBACK.has(id):
		tex = texture(String(FALLBACK[id]))
	if tex == null and OS.has_environment("ART_MISSING_LOG"):
		print("[art] missing ", id)
	_cache[id] = tex
	return tex


## 把貼圖置中畫在 size 大小的方框內；沒有貼圖時回傳 false。
static func draw_centered(canvas: CanvasItem, id: String, size: Vector2, modulate := Color.WHITE, center := Vector2.ZERO) -> bool:
	var tex := texture(id)
	if tex == null:
		return false
	canvas.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, modulate)
	return true


## 大數字縮寫，依目前語系：英文 12.3K、中文 12.3萬、韓文 12.3만（見 I18n.format_compact）。
static func format_number(value: int) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var i18n: Node = tree.root.get_node_or_null("I18n") if tree else null
	return i18n.format_compact(value) if i18n else str(value)
