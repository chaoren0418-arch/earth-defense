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
