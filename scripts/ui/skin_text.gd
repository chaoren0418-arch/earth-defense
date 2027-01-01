class_name SkinText
## 0.13.8 造型加成的顯示：一種能力一個「圖＋短字＋數字」。數值在 data/balance.json 的 skins（wear 穿戴、own 收藏）。

## 收藏加成會用到的能力，照這個順序排在「收藏加成」頁。
const COLLECT := ["attack_x", "rate_x", "crit", "elite_x", "pet_x", "skill_x", "cd_x",
	"elem_fire", "elem_water", "elem_wind", "elem_earth", "elem_thunder"]


static func icon(stat: String) -> String:
	if stat.begins_with("elem_"):
		return stat
	if stat == "counter_x":
		return "icon_counter"
	if stat == "chest_x":
		return "ui_chest_monster"
	return GearText.stat_icon(stat, {})


static func word(stat: String) -> String:
	var i18n := UiKit.i18n()
	if stat.begins_with("elem_"):
		return i18n.t("gearshort.elem_x", {"elem": i18n.t("element." + stat.substr(5))})
	return i18n.t("gearshort." + stat)


static func value(stat: String, v: float) -> String:
	if is_zero_approx(v):
		return "0%"
	return ("-" if stat == "cd_x" and v > 0.0 else "+") + "%d%%" % roundi(v * 100.0)


## 一組加成 → InfoKit.chips 的清單。words = false 時只有圖和數字（商店卡片這種窄的地方）。
static func chips(stats: Dictionary, col := InfoKit.GREEN, words := true) -> Array:
	var out: Array = []
	for k in stats:
		var v := value(String(k), float(stats[k]))
		out.append([icon(String(k)), UiKit.i18n().t("gear.chip", {"word": word(String(k)), "v": v}) if words else v, col])
	return out


## 一句話（彈出的字、螢幕閱讀器用）：「雷武器 +4%」，兩種就用空格隔開。
static func line(stats: Dictionary) -> String:
	var parts: Array[String] = []
	for k in stats:
		parts.append(word(String(k)) + " " + value(String(k), float(stats[k])))
	return "　".join(parts)
