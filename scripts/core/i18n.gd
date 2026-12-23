extends Node
## 多語系（自動載入的單例，名稱 I18n）。
##
## - 文字：一律用 key 取字，I18n.t("lobby.start")、I18n.tn("lobby.stage_cells", n)。
##   翻譯來源是 i18n/strings.csv，由 tools/i18n/build_i18n.py 產生 i18n/po/*.po。
## - 數字與日期：依語系格式化（千分位、K／M／B 等縮寫）。
## - 字型：核心只帶拉丁字型（含越南文）與「語言名稱」小字型；
##   中日韓等字型放在獨立的語言包 .pck，切換語言時才下載或載入；
##   沒有語言包時退回系統字型，玩家輸入的名字也靠系統字型顯示。
## - 右到左語言（阿拉伯文、希伯來文）：UiKit 依 is_rtl() 左右鏡像版面。
## 語系設定在 i18n/locales.json。

signal locale_changed

const LOCALES_PATH := "res://i18n/locales.json"
const SETTINGS_PATH := "user://settings.json"
const PACK_DIR := "user://packs"
const CORE_FONT := "res://i18n/fonts/core_latin.woff2"
const FONT_DIR := "res://i18n/fonts"
const DEV_PACK_DIR := "res://dist/packs"

var data: Dictionary = {}
var current := "en"
## 測試用：強制右到左版面（環境變數 EARTH_DEFENSE_FORCE_RTL=1）。
var force_rtl := false
## 假語系（開發用）：字母換成帶重音的版本、加長約 40%、前後加括號，
## 用來檢查版面會不會被長字串撐破、以及有沒有字串漏掉沒走字串表。
var pseudo := false

var _loaded_packs: Dictionary = {}
var _font: FontFile
## 標題、按鈕用的粗圓體（0.11.2：M+ 圓體 Black 裁切版；缺字退回加粗的粉圓）
var _title_font: Font


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	data = (load(LOCALES_PATH) as JSON).data
	force_rtl = OS.get_environment("EARTH_DEFENSE_FORCE_RTL") == "1"
	pseudo = OS.get_environment("EARTH_DEFENSE_PSEUDO") == "1"
	var saved := String(_load_settings().get("locale", ""))
	var env := OS.get_environment("EARTH_DEFENSE_LOCALE")
	var code: String = saved if saved != "" else detect_os_locale()
	if not enabled_codes().has(code):
		code = default_code()  # 以前存的語言現在沒開放（例如英文）→ 回到預設的繁體中文
	if env != "":
		code = env  # 測試用：可以強制任何已建檔的語系
	_apply_locale(code)


# --- 文字 ---

func t(key: String, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate(key))
	text = text.format(_stringify(args)) if not args.is_empty() else text
	return _pseudo(text) if pseudo else text


## 複數：key 在表裡寫成 key[one]、key[other]…；{n} 會自動帶入格式化後的數字。
func tn(key: String, n: int, args: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate_plural(key, key + ".plural", n))
	var all := args.duplicate()
	all["n"] = format_int(n)
	text = text.format(_stringify(all))
	return _pseudo(text) if pseudo else text


const _PSEUDO_FROM := "aeiouyAEIOUYcnsCNS"
const _PSEUDO_TO := "áéíóúýÁÉÍÓÚÝçñšÇÑŠ"


## 在套完參數之後才轉換，所以 {gold} 這類參數名稱不會被弄壞。
func _pseudo(text: String) -> String:
	var out := ""
	var letters := 0
	for ch in text:
		var i := _PSEUDO_FROM.find(ch)
		out += _PSEUDO_TO[i] if i >= 0 else ch
		if ch != " " and ch != "\n":
			letters += 1
	var pad := "~".repeat(ceili(letters * 0.4 / 2.0))
	return "[" + pad + out + pad + "]"


func _stringify(args: Dictionary) -> Dictionary:
	var out := {}
	for k in args:
		var v = args[k]
		# 參數裡的整數：一萬以上自動縮寫成 K／M／B（金幣、傷害、戰力……都一樣）；要完整數字的地方先自己格式化成字串再傳進來
		out[k] = format_compact(v) if typeof(v) == TYPE_INT else str(v)
	return out


# --- 語系 ---

## 玩家看得到、可以切換的語系（i18n/locales.json 的 "enabled"）。
## 目前只開放繁體中文：其他語言還沒翻完（第四階段之後的新字只有中文），開放了會變成中英混雜。
## 翻譯完成後把語系加進 "enabled" 就會出現在語言選單。all=true 列出所有已建檔的語系（測試用）。
func shipped_locales(all := false) -> Array:
	var list := []
	for code in (data["shipped"] if all else enabled_codes()):
		list.append({"code": code, "native": String(data["locales"][code]["native"])})
	return list


func enabled_codes() -> Array:
	return data.get("enabled", data["shipped"])


func default_code() -> String:
	return String(data.get("default", data["fallback"]))


func locale_info(code := "") -> Dictionary:
	return data["locales"].get(code if code != "" else current, {})


func is_rtl() -> bool:
	return force_rtl or bool(locale_info().get("rtl", false))


func detect_os_locale() -> String:
	var os_locale := OS.get_locale()  # 例：zh_TW、zh_Hant_HK、ja_JP、en_US
	var lang := OS.get_locale_language()
	if lang == "zh":
		var traditional := os_locale.contains("Hant") or os_locale.contains("TW") \
				or os_locale.contains("HK") or os_locale.contains("MO")
		var zh := "zh_TW" if traditional else "zh_CN"
		return zh if enabled_codes().has(zh) else default_code()
	for code in enabled_codes():
		if String(code) == lang:
			return code
	return default_code()


func set_locale(code: String) -> void:
	_apply_locale(code)
	_save_settings({"locale": current})
	locale_changed.emit()


func _apply_locale(code: String) -> void:
	if not data["locales"].has(code) or not data["shipped"].has(code):
		code = String(data["fallback"])
	current = code
	TranslationServer.set_locale(code)
	_rebuild_font()


# --- 數字與日期 ---

func format_int(n: int) -> String:
	var info := locale_info()
	var sep := String(info.get("group", ","))
	var neg := n < 0
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = sep + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if neg else "") + digits + out


## 縮寫大數字：英文 12.3K / 4.5M，中文 12.3萬 / 4.5億，韓文 12.3만。
func format_compact(n: int) -> String:
	# REN 12/23：大數字一律用 K／M／B／T（不用萬、億）。規則：
	# - 小於最小單位的 10 倍（一萬）寫完整數字加千分位，例如 9,500。
	# - 之後最多三位有效數字，捨去不進位（血量 999,950 顯示 999K，不會寫成 1000K 或 1M 讓人以為快到了）。
	# - 超過最大單位（T）時整數部分加千分位，例如 1,234T。
	var info := locale_info()
	var units: Array = info.get("compact", [])
	var first_unit := int(units[units.size() - 1][0]) if units.size() > 0 else 1000
	var a := absi(n)
	var sign := "-" if n < 0 else ""
	if a < first_unit * 10:
		return format_int(n)
	var dec := String(info.get("decimal", "."))
	for u in units:
		var size := int(u[0])
		if a < size:
			continue
		var whole := a / size
		var text := ""
		if whole >= 1000:
			text = format_int(whole)
		elif whole >= 100:
			text = str(whole)
		elif whole >= 10:
			var t := a / (size / 10)
			text = _trim_frac(str(t / 10), str(t % 10), dec)
		else:
			var t := a / (size / 100)
			text = _trim_frac(str(t / 100), "%02d" % (t % 100), dec)
		return sign + text + String(u[1])
	return format_int(n)


func _trim_frac(whole: String, frac: String, dec: String) -> String:
	frac = frac.rstrip("0")
	return whole if frac == "" else whole + dec + frac


func format_decimal(x: float, digits := 2) -> String:
	var text := ("%." + str(digits) + "f") % x
	return text.replace(".", String(locale_info().get("decimal", ".")))


func format_date(unix_time: int) -> String:
	var d := Time.get_date_dict_from_unix_time(unix_time)
	var pattern := String(locale_info().get("date", "{y}-{m}-{d}"))
	return pattern.format({"y": d["year"], "m": "%02d" % d["month"], "d": "%02d" % d["day"]})


# --- 字型與語言包 ---

## 目前語系需要的語言包名稱（空字串 = 核心字型就夠）。
func required_pack(code := "") -> String:
	return String(locale_info(code).get("font_pack", ""))


func has_pack(pack: String) -> bool:
	return pack == "" or _loaded_packs.has(pack)


## 本機（已下載或開發用資料夾）有這個語言包的檔案。
func pack_file(pack: String) -> String:
	var downloaded := PACK_DIR.path_join(pack + ".pck")
	if FileAccess.file_exists(downloaded):
		return downloaded
	var dev := ProjectSettings.globalize_path(DEV_PACK_DIR).path_join(pack + ".pck")
	if OS.is_debug_build() and FileAccess.file_exists(dev):
		return dev
	return ""


## 載入語言包（已在本機的話）。回傳是否成功。
## 開放中的語系（目前是繁體中文）字型內建在遊戲裡（i18n/fonts/pack_<pack>.woff2），不用下載；
## 網頁版沒有系統字型可以退回，字型沒載到中文就會變成方塊。
func load_pack(pack: String) -> bool:
	if has_pack(pack):
		return true
	var bundled := FONT_DIR.path_join("pack_%s.woff2" % pack)
	if ResourceLoader.exists(bundled):
		var bf := load(bundled) as FontFile
		if bf:
			_loaded_packs[pack] = bf
			_rebuild_font()
			return true
	var path := pack_file(pack)
	if path == "" or not ProjectSettings.load_resource_pack(path, false):
		return false
	var font_path := "res://packs/%s/font.woff2" % pack
	if not FileAccess.file_exists(font_path):
		push_warning("Language pack %s has no font" % pack)
		return false
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes(font_path)
	_loaded_packs[pack] = f
	_rebuild_font()
	return true


## 從伺服器下載語言包（伺服器 /packs/manifest.json 列出檔名、大小與 SHA-256）。
## 回傳是否下載並載入成功；失敗時遊戲仍可用系統字型顯示。
func download_pack(pack: String, base_url: String) -> bool:
	if base_url == "":
		return false
	var api := ApiClient.new()
	add_child(api)
	api.base_url = base_url
	api.timeout_sec = 60.0
	var manifest := await api.get_json("/packs/manifest.json")
	var entry: Dictionary = manifest["data"].get("packs", {}).get(pack, {}) if manifest["ok"] else {}
	if entry.is_empty():
		api.queue_free()
		return false
	var res := await api.get_bytes("/packs/" + String(entry["file"]))
	api.queue_free()
	if not res["ok"]:
		return false
	var bytes: PackedByteArray = res["bytes"]
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	if ctx.finish().hex_encode() != String(entry["sha256"]):
		push_warning("Language pack %s failed checksum; discarded" % pack)
		return false
	DirAccess.make_dir_recursive_absolute(PACK_DIR)
	var f := FileAccess.open(PACK_DIR.path_join(pack + ".pck"), FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return load_pack(pack)


func _rebuild_font() -> void:
	var pack := required_pack()
	# 繁體中文用可愛的圓體（jf open 粉圓裁切版，OFL 授權，見 docs/FONTS.md）當主字型，
	# 圓體沒有的字再退回黑體語言包、拉丁核心字型、系統字型。
	var rounded := load(UI_FONT) as FontFile if pack == "hant" and ResourceLoader.exists(UI_FONT) else null
	if rounded:
		_font = rounded.duplicate()
	else:
		_font = FontFile.new()
		var core := load(CORE_FONT) as FontFile
		if core:
			_font = core.duplicate()
	var fallbacks: Array[Font] = []
	if rounded:
		var core2 := load(CORE_FONT) as FontFile
		if core2:
			fallbacks.append(core2)
	if pack != "" and not _loaded_packs.has(pack):
		load_pack(pack)
	# 目前語系的字型包排第一（同一個漢字在中日韓字形不同，要先用對的那套）
	if _loaded_packs.has(pack):
		fallbacks.append(_loaded_packs[pack])
	for other in _loaded_packs:
		if other != pack:
			fallbacks.append(_loaded_packs[other])
	# 語言選單上各語言自己的名稱（例如「日本語」），核心內建的小字型
	for pack_name in data["font_packs"]:
		var names := load(FONT_DIR.path_join("names_%s.woff2" % pack_name)) as FontFile
		if names:
			fallbacks.append(names)
	# 最後退回系統字型：沒下載語言包時、以及玩家輸入的名字含有罕見字時。
	fallbacks.append(SystemFont.new())
	_font.fallbacks = fallbacks
	ThemeDB.fallback_font = _font
	# 介面元件用的是預設主題的字型（引擎內建的拉丁字型），不會看 fallback_font：
	# 一定要把預設主題的字型也換成這套，否則沒有系統字型的平台（網頁版）中文會變成方塊。
	var theme := ThemeDB.get_default_theme()
	if theme:
		theme.default_font = _font
	var project_theme := ThemeDB.get_project_theme()
	if project_theme:
		project_theme.default_font = _font
	# 標題、按鈕字（0.11.2，照 REN 的參考素材）：繁中用 M+ 圓體 Black；它是日文字型，少數繁體字沒有，
	# 缺的字退回「加粗的粉圓」（同樣是圓體，粗細接近），再退回一般字型。其他語系先用同一套圓體加粗。
	var bold_rounded := FontVariation.new()
	bold_rounded.base_font = _font
	bold_rounded.variation_embolden = TITLE_EMBOLDEN
	var title := load(TITLE_FONT) as FontFile if pack == "hant" and ResourceLoader.exists(TITLE_FONT) else null
	if title:
		var tf := title.duplicate() as FontFile
		tf.fallbacks = [bold_rounded, _font] as Array[Font]
		_title_font = tf
	else:
		_title_font = bold_rounded


const UI_FONT := "res://i18n/fonts/ui_rounded.woff2"
const TITLE_FONT := "res://i18n/fonts/ui_title.woff2"
## 標題缺字時，粉圓加粗的程度（和 M+ 圓體 Black 的粗細對齊）
const TITLE_EMBOLDEN := 0.75


func font() -> Font:
	return _font


func title_font() -> Font:
	return _title_font if _title_font else _font


# --- 設定存檔 ---

func _load_settings() -> Dictionary:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _save_settings(values: Dictionary) -> void:
	var d := _load_settings()
	for k in values:
		d[k] = values[k]
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
