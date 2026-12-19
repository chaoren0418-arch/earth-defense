extends Control
## 登入畫面：輸入指揮官名稱 → 開始遊戲。
## 有設定伺服器就用訪客帳號連線登入，連不上自動改用離線模式（進度存在本機）。
## 右上角可以切換語言。

const VERSION := GameConfig.VERSION

var _name_edit: LineEdit
var _start_button: Button
var _google_button: Button
var _status: Label


func _ready() -> void:
	Music.play("lobby")
	size = GameConfig.SCREEN_SIZE
	var bg := MenuBackground.new()
	bg.art_id = "login_bg"
	add_child(bg)

	var lang := UiKit.button(self, I18n.locale_info()["native"], Rect2(740, 40, 300, 90), 34, "secondary")
	lang.pressed.connect(func() -> void: add_child(LanguagePicker.new()))

	var logo := Art.texture("logo")
	if logo:
		var tr := TextureRect.new()
		tr.texture = logo
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(tr)
		UiKit.place(tr, self, Rect2(140, 260, 800, 400))
	else:
		UiKit.label(self, I18n.t("app.title"), Rect2(40, 330, 1000, 170), 120, HORIZONTAL_ALIGNMENT_CENTER, Color(0.6, 0.9, 1.0))
		UiKit.label(self, I18n.t("app.subtitle"), Rect2(40, 500, 1000, 80), 56, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8))

	UiKit.panel(self, Rect2(110, 820, 860, 700))
	UiKit.label(self, I18n.t("login.name_label"), Rect2(170, 860, 740, 60), 38, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.8))
	_name_edit = LineEdit.new()
	_name_edit.max_length = 12
	_name_edit.placeholder_text = I18n.t("login.name_placeholder")
	_name_edit.text = PlayerData.nickname() if PlayerData.has_profile() else ""
	_name_edit.add_theme_font_size_override("font_size", 46)
	# 玩家輸入的名字可能是任何語言的字，所以讓文字方向自動判斷（字型最後會退回系統字型）。
	_name_edit.text_direction = Control.TEXT_DIRECTION_AUTO
	add_child(_name_edit)
	UiKit.place(_name_edit, self, Rect2(170, 930, 740, 110))

	_start_button = UiKit.button(self, I18n.t("login.start"), Rect2(170, 1090, 740, 140), 56, "primary")
	_start_button.pressed.connect(_on_start)

	# Google 登入（換手機可以拿回進度、組隊找朋友）。這個平台還不能用時按鈕會說明原因。
	_google_button = UiKit.button(self, I18n.t("login.google"), Rect2(170, 1250, 740, 110), 40, "secondary")
	_google_button.pressed.connect(_on_google)

	_status = UiKit.label(self, _server_hint(), Rect2(170, 1380, 740, 120), 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)

	UiKit.label(self, I18n.t("app.version", {"version": VERSION}), Rect2(30, 1840, 1020, 50), 26, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.4))


func _server_hint() -> String:
	var url := String(AccountService.server_url())
	if url == "":
		return I18n.t("login.server_none")
	return I18n.t("login.server_url", {"url": url})


func _on_start() -> void:
	_start_button.disabled = true
	_status.text = I18n.t("login.signing_in")
	await AccountService.login(_name_edit.text)
	_status.text = AccountService.status_text()
	if not AccountService.logged_in:
		_start_button.disabled = false
		return
	GameFlow.goto_lobby()


func _on_google() -> void:
	if not GoogleSignIn.available():
		_status.text = I18n.t("error.google_unavailable")
		return
	_google_button.disabled = true
	_start_button.disabled = true
	_status.text = I18n.t("login.signing_in")
	var err: String = await AccountService.login_google(_name_edit.text)
	_google_button.disabled = false
	_start_button.disabled = false
	if err != "":
		_status.text = I18n.t("error." + err)
		return
	GameFlow.goto_lobby()


## Android 返回鍵：登入畫面直接離開遊戲（網頁版不做事，關分頁就是離開）。
func handle_back() -> void:
	if OS.has_feature("web"):
		return
	get_tree().quit()
