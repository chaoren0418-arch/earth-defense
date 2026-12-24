# 介面規則：少字多圖

REN 2026-12-23 定的三個原則，全遊戲都照這份做：

1. 能用圖片就用圖片。
2. 能少寫字就少寫字。
3. 不寫連在一起的長說明，用換行，不用逗號。

補充（同一天 REN 看過對照圖後說的）：未解鎖和次數**要有短字**。只有鎖頭加數字、只有綠點，玩家看不懂。

## 每種資訊的寫法

| 資訊 | 寫法 | 不要這樣寫 |
|---|---|---|
| 獎勵 | 金幣圖 `2,116`、寶石圖 `×5` | 首通獎勵：2,116 金幣・寶石 ×5 |
| 價格 | `抽 1 次` 寶石圖 `60` | 抽 1 次　60 寶石 |
| 武器碎片 | 武器圖（左下角小碎片）`×4` | 聖光法杖碎片 ×4 |
| 屬性相剋 | 風圖 → 地圖 `+25%` | 用風屬性武器打傷害較高 |
| 能力 | 圖＋短名字＋數字：`攻擊力 +32%` | 攻擊力 +32%（累積 +47%） |
| 特殊機制 | 紅圈圖＋名字＋一句：`再生` `2 秒沒打中就回血` | 特殊機制：再生 |
| 抗性 | 圖＋`物理 -50%` | 物理傷害減半 |
| 時間 | 沙漏＋`2 天 5 時後換新` | 每週一台灣時間早上 8 點換新 |
| 次數 | `剩餘 2 次` | 綠點、2/2 |
| 未解鎖 | 鎖頭＋`第 112 關解鎖` | 鎖頭＋112 |
| 進度 | 進度條，中間寫 `0/3` | 0/3　998 金幣 |

第一次玩的人單看圖不懂的地方，旁邊補 2 到 6 個字。

## 字級（畫面寬 1080）

| 用途 | 大小 | 常數 |
|---|---|---|
| 標題 | 68 | `InfoKit.TITLE` |
| 重點數字、名字 | 48 | `InfoKit.KEY` |
| 按鈕 | 44 | `InfoKit.BUTTON` |
| 一般數字 | 40 | `InfoKit.NUM` |
| 短字 | 36 | `InfoKit.TEXT` |
| 最小 | 30 | `InfoKit.MIN` |

- 說明一句 8 個字以內，最多兩行。讀取提示 12 個字以內。
- 一行只講一件事。不用 `，` `・` `（）` 串句子。
- 刪除帳號、付費這類提醒保留完整內容，但一行寫一件事。
- 長說明收進「i」按鈕（`InfoKit.info_button`），想看的人才點開。

## 共用元件（`scripts/ui/info_kit.gd`）

```gdscript
# 一排「圖＋短字」。放不下會整排等比例縮小
InfoKit.chips(parent, [["icon_gold", "2,116"], ["icon_gem", "×5"]], Rect2(0, 0, 600, 60), InfoKit.NUM, "center")

# 按鈕：文字＋圖＋價格。第三個參數是完整句子，給螢幕閱讀器和自動測試用，不會畫出來
InfoKit.face(button, [["", "升級"], ["icon_gold", "998"]], "升級 998 金幣")
InfoKit.face(button, [[["", "升級"]], [["icon_gold", "998"]]], "升級 998 金幣")   # 上下兩排

# 獎勵格（跟獲得彈窗同一種格子）；reward_chips 是同樣內容的一排小圖
InfoKit.slots(parent, InfoKit.rewards(reward_dict), Rect2(40, 1310, 1000, 210))
InfoKit.chips(parent, InfoKit.reward_chips(reward_dict), rect)

InfoKit.lock(parent, InfoKit.unlock_text(112), rect)     # 鎖頭＋第 112 關解鎖
InfoKit.uses_left(2)                                     # 剩餘 2 次
InfoKit.timer(parent, seconds, rect)                     # 沙漏＋2 天 5 時後換新
InfoKit.mech_row(parent, ["regen", "enrage"], rect)      # 特殊機制卡，1 或 2 張
InfoKit.counter(parent, "wind", "earth", rect)           # 風 → 地 +25%
InfoKit.bar(parent, rect, 0.6, UiKit.COLOR_CONFIRM, "60%")
InfoKit.info_button(parent, rect, "標題", ["一行一件事", "第二行"])
InfoKit.offline(parent, rect, reload)                    # 沒連線：斷線圖＋重新連線
```

圖的寫法：美術編號（`icon_gold`）、`w:cannon` 武器、`s:cannon` 武器碎片、`m:81:normal` 第 81 關的怪物、`p:mud_pig` 寵物、`cards` 三張卡、`to` 箭頭、`x:regen` 特殊機制。

## 還沒有圖的

`InfoKit.STAND_IN` 列出 Muse 第十四批（`docs/ART_BATCH14.md`）的新圖和現在頂替的圖。新圖放進 `assets/art/` 就會自動換上，不用改程式。

## 加字的步驟

1. 字寫在 `tools/i18n/phase14/*.txt`，跑 `python3 tools/i18n/add_strings.py 檔案` 和 `python3 tools/i18n/build_i18n.py`。
2. 跑 `python3 tools/fonts/build_title_font.py`、`python3 tools/fonts/build_ui_font.py`，新的字才不會變成方塊。
