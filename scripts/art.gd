class_name Art
extends RefCounted
## 美術資源入口：引擎一律從 res://assets/art/ 依「素材 ID」讀 PNG。
##
## 例如 Art.texture("enemy_cell") 會讀 res://assets/art/enemy_cell.png。
## 檔案不存在時回傳 null，呼叫端就改畫幾何佔位圖形。
## 所以美術只要把同名 PNG 放進 assets/art/，打開 Godot 匯入後就會自動換上，
## 不需要改任何程式。完整素材清單見 docs/ART_HANDOFF.md。

const ART_DIR := "res://assets/art/"

static var _cache: Dictionary = {}


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var tex: Texture2D = null
	var path := ART_DIR + id + ".png"
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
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
