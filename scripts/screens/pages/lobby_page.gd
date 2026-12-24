class_name LobbyPage
extends Control
## 大廳分頁的共同基底：lobby 是大廳本身（busy 旗標、act()、show_error()、make_sheet()）。
## 分頁的座標是相對於分頁區（大廳 y = 150 開始，高 1562）。

var lobby: Node


## 建立元件（只呼叫一次）。
func build() -> void:
	pass


## 存檔或狀態改變時重新整理顯示。
func refresh() -> void:
	pass


## 返回鍵：分頁自己處理了（例如關掉子視窗）回傳 true。
func handle_back() -> bool:
	return false


## 子分頁按鈕列（商店、活動、角色用）。回傳 {id: Button}。
func sub_tabs(ids: Array, y: float, on_pick: Callable, prefix: String) -> Dictionary:
	var out := {}
	var w := 1040.0 / ids.size()
	for i in ids.size():
		var id := String(ids[i])
		var b := UiKit.button(self, I18n.t(prefix + id), Rect2(20 + i * w + 4, y, w - 8, 90), 40, "secondary")
		Sfx.tag(b, "ui_tab")
		b.pressed.connect(on_pick.bind(id))
		out[id] = b
	return out


static func mark_tabs(tabs: Dictionary, current: String) -> void:
	for id in tabs:
		UiKit.set_button_style(tabs[id], "selected" if id == current else "secondary")


## 清掉某個容器裡的所有子元件（重畫子分頁內容用）。
static func clear(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func reward_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	if int(r.get("gold", 0)) > 0:
		parts.append(I18n.t("lobby.reward_gold", {"gold": Art.format_number(int(r["gold"]))}))
	if int(r.get("gems", 0)) > 0:
		parts.append(I18n.t("lobby.reward_gems", {"n": int(r["gems"])}))
	if int(r.get("tickets", 0)) > 0:
		parts.append(I18n.t("reward.tickets", {"n": int(r["tickets"])}))
	var shards: Dictionary = r.get("shards", {})
	for w in shards:
		parts.append(I18n.t("lobby.reward_shards", {"weapon": I18n.t(WeaponDB.name_key(String(w))), "n": int(shards[w])}))
	var items: Dictionary = r.get("items", {})
	for it in items:
		parts.append(I18n.t("mode.item_gained", {"item": I18n.t("item.%s.name" % String(it)), "n": int(items[it])}))
	for g in r.get("gear", []):
		if typeof(g) == TYPE_DICTIONARY and not g.is_empty():
			parts.append(I18n.t("mode.gear_gained", {"rarity": I18n.t("rarity." + String(g["rarity"])), "slot": I18n.t("equip." + String(g["slot"]))}))
	if int(r.get("energy", 0)) > 0:
		parts.append(I18n.t("reward.energy", {"n": int(r["energy"])}))
	return I18n.t("common.list_separator").join(parts)
