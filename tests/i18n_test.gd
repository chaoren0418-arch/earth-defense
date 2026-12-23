extends SceneTree
## 多語系的無畫面測試：每個上線語言的字串都翻得出來、數字格式、複數、語言包載入與下載。
##
## godot --headless --script res://tests/i18n_test.gd
## 加上 EARTH_DEFENSE_SERVER=http://127.0.0.1:8787 會再測從伺服器下載語言包。
## 通過時結束碼 0，失敗 1。

var _failures: Array[String] = []

# 每個語言包要能顯示的代表字（各取幾個常用字與遊戲裡會出現的字）
const SAMPLE_CHARS := {
	"hant": "地球防衛關卡砲台",
	"hans": "地球防卫关卡炮台",
	"ja": "地球防衛ステージ",
	"ko": "지구방위스테이지",
}


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[i18n] %s %s" % ["OK  " if cond else "FAIL", what])
	if not cond:
		_failures.append(what)


func _keys() -> Array[String]:
	var keys: Array[String] = []
	var f := FileAccess.open("res://i18n/strings.csv", FileAccess.READ)
	f.get_csv_line()
	while f.get_position() < f.get_length():
		var row := f.get_csv_line()
		if row.size() < 2 or row[0] == "":
			continue
		var key := row[0]
		if key.ends_with("[one]") or key.ends_with("[other]") or key.ends_with("[few]") or key.ends_with("[many]") or key.ends_with("[two]") or key.ends_with("[zero]"):
			key = key.substr(0, key.find("["))
			if keys.has(key):
				continue
			keys.append(key + "#plural")
			continue
		keys.append(key)
	return keys


func _run() -> void:
	var i18n = root.get_node("I18n")
	var keys := _keys()
	_check(keys.size() > 50, "字串表讀到 %d 個鍵" % keys.size())

	var codes: Array[String] = []
	for entry in i18n.shipped_locales(true):
		codes.append(String(entry["code"]))
	for code in codes:
		i18n.set_locale(code)
		var missing: Array[String] = []
		for key in keys:
			var text: String
			if key.ends_with("#plural"):
				var k := key.trim_suffix("#plural")
				text = i18n.tn(k, 3, {"n": "3", "count": "3"})
				if text == k or text == k + ".plural":
					missing.append(k)
			else:
				text = i18n.t(key)
				if text == key:
					missing.append(key)
		_check(missing.is_empty(), "%s：所有字串都有翻譯%s" % [code, "" if missing.is_empty() else "（缺 %s）" % ", ".join(missing.slice(0, 5))])

	# 數字格式
	i18n.set_locale("en")
	_check(i18n.format_int(1234567) == "1,234,567", "英文千分位（%s）" % i18n.format_int(1234567))
	_check(i18n.format_compact(2500000) == "2.5M", "英文縮寫（%s）" % i18n.format_compact(2500000))
	_check(i18n.format_compact(9500) == "9,500", "小於 1 萬時顯示完整數字（%s）" % i18n.format_compact(9500))
	i18n.set_locale("zh_TW")
	# REN 12/23：中文也用 K／M／B／T，最多三位有效數字、捨去不進位
	var cases := {9999: "9,999", 10000: "10K", 12345: "12.3K", 100000: "100K", 999950: "999K", 999999: "999K",
		1000000: "1M", 1050000: "1.05M", 1230000: "1.23M", 12340000: "12.3M", 129000000: "129M",
		2000000000: "2B", 1290000000000: "1.29T", 1234567890123456: "1,234T", -25000: "-25K", 0: "0"}
	for v in cases:
		_check(i18n.format_compact(v) == cases[v], "K／M／B 縮寫 %d → %s（得到 %s）" % [v, cases[v], i18n.format_compact(v)])
	_check(i18n.t("raid.damage_now", {"damage": 1230000}).contains("1.23M"), "t() 的整數參數自動縮寫（%s）" % i18n.t("raid.damage_now", {"damage": 1230000}))
	i18n.set_locale("vi")
	_check(i18n.format_int(1234567) == "1.234.567", "越南文千分位用句點（%s）" % i18n.format_int(1234567))

	# 複數：英文 1 和 2 用不同字，中文一樣
	i18n.set_locale("en")
	var one: String = i18n.tn("lobby.stage_cells", 1, {"n": "1"})
	var many: String = i18n.tn("lobby.stage_cells", 2, {"n": "2"})
	_check(one != many and one.contains("1") and many.contains("2"), "英文複數（%s / %s）" % [one, many])

	# 語言包：從開發用資料夾載入，代表字都有字形
	for pack in SAMPLE_CHARS:
		var ok: bool = i18n.load_pack(pack)
		_check(ok, "載入語言包 %s" % pack)
		if not ok:
			continue
		var font: FontFile = i18n._loaded_packs[pack]
		var missing_chars := ""
		for ch in String(SAMPLE_CHARS[pack]):
			if not font.has_char(ch.unicode_at(0)):
				missing_chars += ch
		_check(missing_chars == "", "語言包 %s 含有代表字%s" % [pack, "" if missing_chars == "" else "（缺 %s）" % missing_chars])

	# 語言選單上的語言名稱：沒下載任何包也要能顯示（核心內建的小字型）
	for code in codes:
		var info: Dictionary = i18n.locale_info(code)
		var native := String(info.get("native", ""))
		var pack := String(info.get("font_pack", ""))
		var fonts: Array[FontFile] = []
		var core := load("res://i18n/fonts/core_latin.woff2") as FontFile
		fonts.append(core)
		if pack != "":
			fonts.append(load("res://i18n/fonts/names_%s.woff2" % pack) as FontFile)
		var lacking := ""
		for ch in native:
			if ch == " ":
				continue
			var found := false
			for f in fonts:
				if f and f.has_char(ch.unicode_at(0)):
					found = true
			if not found:
				lacking += ch
		_check(lacking == "", "語言名稱「%s」不用下載就能顯示%s" % [native, "" if lacking == "" else "（缺 %s）" % lacking])

	# 從伺服器下載
	var server := OS.get_environment("EARTH_DEFENSE_SERVER")
	if server != "":
		var target := "user://packs/ko.pck"
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		i18n._loaded_packs.erase("ko")
		var ok: bool = await i18n.download_pack("ko", server)
		_check(ok and FileAccess.file_exists(target), "從伺服器下載韓文語言包並通過檢查碼")
		var bad: bool = await i18n.download_pack("no_such_pack", server)
		_check(not bad, "不存在的語言包回報失敗")
		DirAccess.remove_absolute(target)
	else:
		print("[i18n] SKIP 沒設 EARTH_DEFENSE_SERVER，略過下載測試")

	print("[i18n] RESULT %s（%d 項失敗）" % ["PASS" if _failures.is_empty() else "FAIL", _failures.size()])
	quit(0 if _failures.is_empty() else 1)
