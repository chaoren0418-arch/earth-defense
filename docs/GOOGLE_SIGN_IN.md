# Google 登入：做好了什麼、還缺什麼

REN 2026-12-19 決定：帳號綁定先用 Google 登入（Android 首發）。

## 流程

```
手機（Android 外掛）──「使用 Google 帳戶登入」──> Google
        │  拿到 ID token（Google 簽章的 JWT）
        ▼
遊戲 AccountService.login_google() ── POST /api/v1/auth/google {id_token} ──> 我們的伺服器
                                                                            │ 用 Google 公開金鑰驗簽章、
                                                                            │ 檢查發行者、用戶端 ID、期限
                                                                            ▼
                                       已綁定 → 登入那個帳號；有訪客登入 → 綁到目前帳號；都沒有 → 建新帳號
```

- 伺服器只存 Google 帳號 ID 的雜湊（SHA-256），**不存 email、名字、頭像**。
- 訪客帳號隨時可以在「設定 → 帳號 → 綁定 Google 帳號」綁定；綁定後換手機用 Google 登入就拿回原本的進度。
- 一個遊戲帳號只能綁一個 Google 帳號；同一個 Google 帳號也只對應一個遊戲帳號。

## 已經做好、測過的

| 部分 | 檔案 | 測試 |
|---|---|---|
| 伺服器驗證 Google ID token（RS256 簽章、發行者、用戶端 ID、期限） | `server/google_auth.py` | `server/tests/test_social.py`：正確 token、錯的用戶端 ID、過期、不明金鑰、竄改簽章、格式錯誤、沒設定時拒絕 |
| 登入／綁定／建新帳號 | `server/app.py` 的 `r_google` | 同上：新帳號、再次登入同一帳號、訪客綁定後用 Google 拿回進度、重複綁定被拒 |
| 遊戲端登入與綁定 | `scripts/core/account_service.gd` 的 `login_google`、`scripts/core/google_sign_in.gd` | `tests/flow_test.gd`（連線模式）：訪客綁定 Google、進度不變 |
| 畫面 | 登入畫面「使用 Google 登入」、設定頁「帳號」 | 截圖檢查 |

自動測試用的是測試專用金鑰簽的假 token（`tools/testing/google_test_token.py`），不會連到 Google。

## 還缺什麼（需要 REN 的 Google 帳號）

1. **Google Cloud 專案**：建立專案、設定 OAuth 同意畫面（App 名稱、隱私權政策網址）。
2. **兩個 OAuth 用戶端 ID**：
   - 「Web 應用程式」類型：伺服器用它驗 token（填進伺服器環境變數 `EARTH_DEFENSE_GOOGLE_CLIENT_IDS`，也填進專案設定 `earth_defense/google_web_client_id`）。
   - 「Android」類型：要填套件名稱和簽章金鑰的 SHA-1。套件名稱和上架金鑰 REN 說之後再定，所以這一步要等那時候。
3. **Android 外掛**：用 Android 的 Credential Manager 做「使用 Google 帳戶登入」，包成 Godot Android 外掛（名稱 `EarthDefenseGoogleSignIn`）。
   約定的介面：`signIn(web_client_id)`，完成後發出 `sign_in_finished(ok: bool, token_or_error: String)`（取消時 `token_or_error` 是 `cancelled`）。
   外掛要用 Gradle 編譯、匯出也要改用 Gradle 建置。這個雲端環境下載不到 Google 的 Android 工具，所以外掛**還沒寫、也沒辦法在這裡編譯**；有能編譯的環境（或 REN 的電腦）時再做。
4. **伺服器上線**：Google 公開金鑰從 `https://www.googleapis.com/oauth2/v3/certs` 下載，正式伺服器要能連外網。

在這之前，登入畫面的「使用 Google 登入」按了會說明「這個版本還不能用 Google 登入」，訪客登入照常可以玩。
