class_name GearText
## 0.13 裝備的顯示文字：名字（屬性字首＋稀有度材質的部位名，例如「雷鳴鐵盔」）、隨機增益。


static func name_of(it: Dictionary) -> String:
	var i18n := UiKit.i18n()
	if not it.has("seed"):
		return i18n.t("equip." + String(it.get("slot", "armor")))
	return i18n.t("gear.name", {"prefix": i18n.t("gear.prefix." + Meta.gear_element(it)),
		"noun": i18n.t("gear.noun.%s.%s" % [String(it["slot"]), String(it["rarity"])])})


static func bonus_text(it: Dictionary, stat: String, value: float) -> String:
	var i18n := UiKit.i18n()
	return i18n.t("gearbonus." + stat, {"v": "%.1f" % (value * 100.0), "elem": i18n.t("element." + Meta.gear_element(it))})


static func bonus_lines(it: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not it.has("seed"):
		return out
	for b in Meta.gear_bonuses(it):
		out.append(bonus_text(it, String(b["stat"]), float(b["value"])))
	return out


static func icon_id(slot: String, rarity: String) -> String:
	if rarity != "" and Art.texture("equip_%s_%s" % [slot, rarity]):
		return "equip_%s_%s" % [slot, rarity]
	return "equip_" + slot


## 0.13：增益的圖示（REN：能用圖就用圖）。屬性武器增傷用裝備自己的屬性徽章。
static func stat_icon(stat: String, it: Dictionary) -> String:
	match stat:
		"attack_x":
			return "icon_power"
		"crit":
			return "icon_crit"
		"rate_x":
			return "icon_rapid"
		"elite_x":
			return "icon_elite"
		"chest_x":
			return "item_chest_common"
		"elem_x":
			return "elem_" + Meta.gear_element(it)
		"pet_x":
			return "skill_kind_pet"
		"skill_x":
			return "skill_kind_effect"
		"cd_x":
			return "skill_kind_cooldown"
	return "icon_power"


static func value_text(stat: String, value: float) -> String:
	return ("-" if stat == "cd_x" else "+") + ("%.1f%%" % (value * 100.0))


## 標籤文字：兩到四個字＋數字（例如「暴擊 +6.7%」「冷卻 -7.8%」「雷武器 +12%」）。
static func chip_text(stat: String, value: float, it: Dictionary) -> String:
	var i18n := UiKit.i18n()
	return i18n.t("gear.chip", {"word": i18n.t("gearshort." + stat, {"elem": i18n.t("element." + Meta.gear_element(it))}), "v": value_text(stat, value)})
