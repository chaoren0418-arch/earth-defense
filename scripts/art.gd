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


## 大數字縮寫：一萬以上 12.3K、1.23M、4.5B（REN 12/23：不用萬、億；見 I18n.format_compact）。
static func format_number(value: int) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var i18n: Node = tree.root.get_node_or_null("I18n") if tree else null
	return i18n.format_compact(value) if i18n else str(value)


## 要花的價格（升級、商城）：一百萬以下寫完整數字加千分位，玩家才比得出差多少；更大的才縮寫。
static func format_price(value: int) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var i18n: Node = tree.root.get_node_or_null("I18n") if tree else null
	if i18n == null:
		return str(value)
	return i18n.format_int(value) if absi(value) < 1000000 else i18n.format_compact(value)


## 0.12.4：自轉的 Q 版地球（tools/art/make_globe.py 產生的 ui_globe_spin，12 格橫排、每格 256）。
## c 是球心，body_d 是地球本體的直徑（不含描邊和外圈光），turns 是轉了幾圈（每圈 12 格）。
## 沒有圖時回傳 false，由呼叫端自己畫代替圖。
static func draw_globe(ci: CanvasItem, c: Vector2, body_d: float, turns: float) -> bool:
	var tex := texture("ui_globe_spin")
	if tex == null:
		return false
	var frames := 12
	var cell := float(tex.get_height())
	var i := int(floor(fposmod(turns, 1.0) * frames)) % frames
	var d := body_d * cell / 208.0
	ci.draw_texture_rect_region(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), Rect2(i * cell, 0, cell, cell))
	return true



## 橫排分格動畫（第十一、十二批的特效都是一列 N 格、每格一樣大）。
## 畫第 frame 格，中心在 c、寬 w（高度照格子比例）。沒有圖回傳 false，呼叫的人自己畫代替圖。
static func draw_sheet(ci: CanvasItem, id: String, frames: int, frame: int, c: Vector2, w: float, modulate := Color.WHITE) -> bool:
	var tex := texture(id)
	if tex == null:
		return false
	var fw := float(tex.get_width()) / frames
	var fh := float(tex.get_height())
	var h := w * fh / fw
	var f := clampi(frame, 0, frames - 1)
	ci.draw_texture_rect_region(tex, Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h)), Rect2(f * fw, 0, fw, fh), modulate)
	return true


## 畫一塊圖，下緣從 from（0～1）開始漸漸變透明。浪、光柱這種圖的底是直直切斷的，直接貼會看到一條硬邊。
static func draw_faded_bottom(ci: CanvasItem, tex: Texture2D, r: Rect2, src: Rect2, alpha: float, from := 0.62) -> void:
	var ts := tex.get_size()
	var cuts := [0.0, from, from + (1.0 - from) * 0.55, 1.0]
	var fades := [1.0, 1.0, 0.45, 0.0]
	for i in cuts.size() - 1:
		var y0 := r.position.y + r.size.y * float(cuts[i])
		var y1 := r.position.y + r.size.y * float(cuts[i + 1])
		var v0 := (src.position.y + src.size.y * float(cuts[i])) / ts.y
		var v1 := (src.position.y + src.size.y * float(cuts[i + 1])) / ts.y
		var u0 := src.position.x / ts.x
		var u1 := src.end.x / ts.x
		var a0 := Color(1, 1, 1, alpha * float(fades[i]))
		var a1 := Color(1, 1, 1, alpha * float(fades[i + 1]))
		ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1), Vector2(r.position.x, y1)]),
			PackedColorArray([a0, a0, a1, a1]), PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]), tex)


## 播放進度 t（0～1）對應到第幾格；loop 時 t 可以超過 1。
static func sheet_frame(frames: int, t: float, loop := false) -> int:
	if loop:
		return int(floor(fposmod(t, 1.0) * frames)) % frames
	return clampi(int(t * frames), 0, frames - 1)


## REN 12/23：血量和傷害數字用標題那套粗圓遊戲字（外加粗黑框）。字型由 I18n 載入，沒有時用預設字。
static var _num_font: Font


static func number_font() -> Font:
	if _num_font == null:
		var tree := Engine.get_main_loop() as SceneTree
		var n: Node = tree.root.get_node_or_null("I18n") if tree else null
		if n and n.has_method("title_font"):
			var tf: Font = n.title_font()
			# 數字每幀畫上百次、還要粗黑框：改用 MSDF（同一張字形貼圖適用所有字級和外框粗細，
			# 不必每種字級＋框各點陣化一次），也關掉次像素定位（每個小數位移各存一份字形）。
			if tf is FontFile:
				var f := (tf as FontFile).duplicate() as FontFile
				f.multichannel_signed_distance_field = true
				f.msdf_pixel_range = 36  # 外框最粗約 字級 × 0.4：range ≥ 2 × 框 × msdf_size ÷ 字級 才不會被切掉。36／44 實測打完幾關字形還在一張貼圖裡（48／48、40／48 會多一張，繪圖呼叫多 50%）
				f.msdf_size = 44
				f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
				f.fallbacks = tf.fallbacks
				_num_font = f
			else:
				_num_font = tf
	return _num_font if _num_font else ThemeDB.fallback_font


## 頭像、關主圖上血量數字的位置（圖中心為 0、寬高為 1），沒有記錄時回傳 null。
static var _spots: Dictionary = {}


static func label_spot(art_id: String) -> Variant:
	if _spots.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/label_spots.json"))
		_spots = d if typeof(d) == TYPE_DICTIONARY else {"_": 0}
	var v = _spots.get(art_id)
	if typeof(v) == TYPE_ARRAY and v.size() == 2:
		return Vector2(float(v[0]), float(v[1]))
	# 新妖怪還沒量過位置時，先用規格裡留給數字的地方（身體中間偏下，docs/ART_STAGE_MONSTERS.md）
	if art_id.begins_with("monster_"):
		return Vector2(0.0, 0.18)
	return null
