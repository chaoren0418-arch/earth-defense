class_name GoogleSignIn
extends RefCounted
## 從 Google 拿 ID token（之後交給我們的伺服器驗證）。
##
## Android 上要靠 Android 外掛（Credential Manager 的「使用 Google 帳戶登入」），外掛名稱見 PLUGIN。
## 外掛需要 REN 的 Google Cloud 專案建立 OAuth 用戶端（Android 用和 Web 用各一），
## 還要用 Gradle 匯出；步驟見 docs/GOOGLE_SIGN_IN.md。沒有外掛的平台 available() 是 false，畫面會說明。
## 自動測試：設環境變數 EARTH_DEFENSE_GOOGLE_TEST_TOKEN 直接給一個 token。

const PLUGIN := "EarthDefenseGoogleSignIn"


static func available() -> bool:
	return OS.get_environment("EARTH_DEFENSE_GOOGLE_TEST_TOKEN") != "" or Engine.has_singleton(PLUGIN)


## 伺服器端驗證用的「Web 用戶端 ID」（token 的 aud 要是它）。專案設定 earth_defense/google_web_client_id。
static func web_client_id() -> String:
	return String(ProjectSettings.get_setting("earth_defense/google_web_client_id", ""))


## 回傳 {"ok": bool, "token": String, "error": 錯誤代碼}。
static func get_id_token() -> Dictionary:
	var test_token := OS.get_environment("EARTH_DEFENSE_GOOGLE_TEST_TOKEN")
	if test_token != "":
		return {"ok": true, "token": test_token}
	if not Engine.has_singleton(PLUGIN):
		return {"ok": false, "error": "google_unavailable"}
	if web_client_id() == "":
		return {"ok": false, "error": "google_not_configured"}
	var plugin := Engine.get_singleton(PLUGIN)
	# 外掛約定：signIn(web_client_id) 之後發出 sign_in_finished(ok: bool, token_or_error: String)
	plugin.call("signIn", web_client_id())
	var res: Array = await plugin.sign_in_finished
	if bool(res[0]):
		return {"ok": true, "token": String(res[1])}
	return {"ok": false, "error": "google_cancelled" if String(res[1]) == "cancelled" else "google_failed"}
