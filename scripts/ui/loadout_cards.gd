class_name LoadoutCards
extends Control
## 0.12：這場每把武器拿到了哪些卡。一把武器一組：左邊武器徽章（右下角 Lv＝專屬卡等級，到頂寫「滿級」），
## 右邊最多 6 個小卡圖示（兩排三個，右下角是等級）。戰鬥畫面下方和選卡畫面上方共用。

var badge_size := 100.0
var icon_size := 54.0
var _groups: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## weapons：這場的武器（第一把是主武器）；levels：{武器: {卡: 等級}}
func show_cards(weapons: Array, levels: Dictionary) -> void:
	for g in _groups:
		(g as Node).queue_free()
	_groups.clear()
	var gap := 44.0
	var group_w := badge_size + 10.0 + icon_size * 3 + 8.0
	var n := weapons.size()
	var total := n * group_w + maxf(0, n - 1) * gap
	var x := (size.x - total) * 0.5
	for i in n:
		var wid := String(weapons[i])
		var lv: Dictionary = levels.get(wid, {})
		var g := Control.new()
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.position = Vector2(x + i * (group_w + gap), (size.y - badge_size) * 0.5)
		g.size = Vector2(group_w, badge_size)
		add_child(g)
		_groups.append(g)
		var b := WeaponBadge.new()
		b.size = Vector2(badge_size, badge_size)
		g.add_child(b)
		b.set_weapon(wid)
		var sig := int(lv.get(SkillDB.signature_for(wid), 0))
		if sig > 0:
			var star := UiKit.label(g, I18n.t("loadout.max") if sig >= SkillDB.SIGNATURE_MAX else I18n.t("loadout.lv", {"n": sig}), Rect2(badge_size * 0.3, badge_size * 0.62, badge_size * 0.78, badge_size * 0.4), int(badge_size * 0.32), HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.85, 0.3))
			star.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.0))
			star.add_theme_constant_override("outline_size", 8)
		if i == 0 and n > 1:
			var tag := UiKit.label(g, I18n.t("weapons.slot_main_short"), Rect2(-badge_size * 0.12, -badge_size * 0.1, badge_size * 0.44, badge_size * 0.4), int(badge_size * 0.34), HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.85, 0.3))
			tag.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.0))
			tag.add_theme_constant_override("outline_size", 9)
		var k := 0
		for id in lv:
			if SkillDB.is_signature(String(id)) or int(lv[id]) <= 0:
				continue
			if k >= 6:
				break
			var ic := SkillIcon.new()
			ic.size = Vector2(icon_size, icon_size)
			ic.position = Vector2(badge_size + 10.0 + (k % 3) * (icon_size + 4.0), badge_size * 0.5 - icon_size - 2.0 + (k / 3) * (icon_size + 4.0))
			g.add_child(ic)
			ic.set_skill(String(id), int(lv[id]))
			k += 1
		for e in range(k, 6):
			var empty := SkillIcon.new()
			empty.size = Vector2(icon_size, icon_size)
			empty.position = Vector2(badge_size + 10.0 + (e % 3) * (icon_size + 4.0), badge_size * 0.5 - icon_size - 2.0 + (e / 3) * (icon_size + 4.0))
			empty.modulate.a = 0.6
			g.add_child(empty)
