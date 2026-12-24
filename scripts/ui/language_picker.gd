class_name LanguagePicker
extends Control
## 語言選單（登入畫面與大廳共用）。列出上架語系，名稱用各語言自己的寫法。
## 選了需要字型包的語言時：本機有就載入，沒有就向伺服器下載；
## 下載不到時照樣切換，先用系統字型顯示。切換後重新載入目前畫面。

var _status: Label
var _busy := false


func _ready() -> void:
	position = Vector2.ZERO
	size = GameConfig.SCREEN_SIZE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.size = size
	add_child(dim)
	var locales: Array = I18n.shipped_locales()
	var h := 200 + locales.size() * 130 + 200
	var top := (GameConfig.SCREEN_SIZE.y - h) * 0.5
	var panel := UiKit.panel(self, Rect2(140, top, 800, h))
	UiKit.label(panel, I18n.t("language.title"), Rect2(40, 40, 720, 90), 52, HORIZONTAL_ALIGNMENT_CENTER)
	var y := 150.0
	for loc in locales:
		var code := String(loc["code"])
		var b := UiKit.button(panel, String(loc["native"]), Rect2(80, y, 640, 110), 44,
				"primary" if code == I18n.current else "secondary")
		b.pressed.connect(_choose.bind(code))
		y += 130.0
	_status = UiKit.label(panel, "", Rect2(40, y, 720, 70), 36, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)
	var close := UiKit.button(panel, I18n.t("common.close"), Rect2(230, y + 80, 340, 90), 36, "secondary")
	Sfx.tag(close, "ui_close")
	close.pressed.connect(queue_free)


func _choose(code: String) -> void:
	if _busy:
		return
	_busy = true
	var pack := I18n.required_pack(code)
	if pack != "" and not I18n.load_pack(pack):
		_status.text = I18n.t("language.downloading")
		var ok: bool = await I18n.download_pack(pack, AccountService.server_url())
		if not ok:
			_status.text = I18n.t("language.download_failed")
			await get_tree().create_timer(1.5).timeout
	I18n.set_locale(code)
	get_tree().reload_current_scene()
