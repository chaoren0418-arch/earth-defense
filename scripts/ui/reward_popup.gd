class_name RewardPopup
extends Control
## 獲得獎勵彈窗（0.12.6，第十二批 A～C 的圖）。
##
## 演出：畫面變暗 →（有開場就先播開場：寶箱晃三下打開、光柱往上衝／蛋晃一晃裂開、蛋殼往外飛／抽卡光門）
## → 上方緞帶「獲得獎勵」→ 物品一格一格彈出（閃光爆），背後的放射光慢慢轉、染成拿到的最高稀有度
## → 有金幣、寶石就往上噴 → 點一下關閉（演出還沒播完時點一下直接跳到最後）。
## 商店購買、開寶箱、孵蛋、領信件、領任務、領討伐獎勵都用這個。沒有圖的部分用程式畫的代替圖。
##
## 用法：RewardPopup.open(節點, 獎勵字典, 開場)；獎勵字典的格式和伺服器回的一樣：
## {gold, gems, tickets, energy, shards:{武器:數量}, items:{物品:數量}, gear:[{slot, rarity}], pet, pet_rarity, new_weapons:[...]}。
## 開場：""、"chest_common"、"chest_rare"、"chest_epic"、"chest_progress"、"egg_common"、"egg_rare"、"gacha"。

signal closed

const W := 1080.0
const H := 1920.0
const SLOT := 186.0
const SLOT_GAP := 204.0
const PER_ROW := 5
const PANEL_Y := 900.0
const POP_EVERY := 0.14
const RARITY_ORDER := ["green", "blue", "red", "purple", "gold"]

var entries: Array = []
var intro := ""
var note := ""
var _t := 0.0
var _intro_len := 0.0
var _best := "green"
var _labels: Array = []
var _hint: Label
var _title: Label
var _note_label: Label
var _done := false
## 第一排格子的中心高度：東西超過一排時整塊往上移，格子從緞帶下面開始排（以前第一排會疊在「獲得獎勵」上）。
var _py := PANEL_Y
var _shells: Array = []
var _played: Dictionary = {}
## 只有一樣東西（例如孵出的寵物）時格子放大。
var _k := 1.0


static func open(host: Node, reward: Dictionary, intro_kind := "", note_text := "") -> RewardPopup:
	var list := build_entries(reward)
	if list.is_empty() and intro_kind == "":
		return null
	var p := RewardPopup.new()
	p.entries = list
	p.intro = intro_kind
	p.note = note_text
	var layer := CanvasLayer.new()
	layer.layer = 60
	# 戰鬥結算時遊戲是暫停的，彈窗要照樣動
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var root := host.get_tree().current_scene if host.get_tree().current_scene else host
	root.add_child(layer)
	layer.add_child(p)
	p.closed.connect(layer.queue_free)
	return p


## 把獎勵字典拆成一格一格：{art, text, name, rarity, kind（icon／pet）, pet}。
static func build_entries(r: Dictionary) -> Array:
	var out: Array = []
	if r.has("pet") and String(r["pet"]) != "":
		var pet := String(r["pet"])
		var rar := String(r.get("pet_rarity", Meta.pet_info(pet).get("rarity", "green")))
		out.append({"kind": "pet", "pet": pet, "text": "", "name": UiKit.i18n().t("pet.%s.name" % pet), "rarity": rar})
	var cur := [["gold", "icon_gold", "blue"], ["gems", "icon_gem", "purple"], ["tickets", "icon_ticket", "red"], ["energy", "icon_energy", "green"]]
	for c in cur:
		var n := int(r.get(c[0], 0))
		if n > 0:
			out.append({"kind": "icon", "art": c[1], "text": "×" + Art.format_number(n), "name": UiKit.i18n().t("reward.name_" + String(c[0])), "rarity": c[2]})
	var shards: Dictionary = r.get("shards", {})
	var news: Array = r.get("new_weapons", [])
	for w in shards:
		var n := int(shards[w])
		if n <= 0:
			continue
		var wid := String(w)
		out.append({"kind": "icon", "art": "weapon_" + wid, "fallback_art": "icon_shard", "text": "×" + str(n),
			"name": UiKit.i18n().t(WeaponDB.name_key(wid)), "rarity": WeaponDB.rarity(wid), "new": news.has(wid)})
	var items: Dictionary = r.get("items", {})
	for id in items:
		var n := int(items[id])
		if n <= 0:
			continue
		var info := Balance.item_info(String(id))
		out.append({"kind": "icon", "art": "item_" + String(id), "text": "×" + str(n), "name": UiKit.i18n().t("item.%s.name" % id), "rarity": String(info.get("rarity", "green"))})
	var gear = r.get("gear", [])
	if gear is Dictionary:
		gear = [gear] if (gear as Dictionary).has("slot") else []
	for g in gear:
		var slot := String(g.get("slot", "armor"))
		var rar := String(g.get("rarity", "green"))
		var art := "equip_%s_%s" % [slot, rar] if Art.texture("equip_%s_%s" % [slot, rar]) else "equip_" + slot
		out.append({"kind": "icon", "art": art, "text": "", "name": GearText.name_of(g), "rarity": rar, "elem": Meta.gear_element(g) if g.has("seed") else ""})
	return out


## 每日商店買到的（{gold}／{item}／{weapon, shards, new_weapons}）轉成獎勵字典。
static func from_buy(r: Dictionary) -> Dictionary:
	if r.has("item"):
		return {"items": {String(r["item"]): 1}}
	if r.has("weapon"):
		return {"shards": {String(r["weapon"]): int(r.get("shards", 0))}, "new_weapons": r.get("new_weapons", [])}
	return {"gold": int(r.get("gold", 0))}


## 抽卡的每一抽加起來。
static func from_gacha(results: Array) -> Dictionary:
	var out := {"gold": 0, "shards": {}, "gear": [], "new_weapons": []}
	for r in results:
		out["gold"] = int(out["gold"]) + int(r.get("gold", 0))
		for w in r.get("shards", {}):
			out["shards"][w] = int(out["shards"].get(w, 0)) + int(r["shards"][w])
		for w in r.get("new_weapons", []):
			if not (out["new_weapons"] as Array).has(w):
				out["new_weapons"].append(w)
		if typeof(r.get("gear")) == TYPE_DICTIONARY and not (r["gear"] as Dictionary).is_empty():
			out["gear"].append(r["gear"])
	return out


static func best_rarity(list: Array) -> String:
	var best := 0
	for e in list:
		best = maxi(best, RARITY_ORDER.find(String(e.get("rarity", "green"))))
	return String(RARITY_ORDER[best])


static func rarity_color(rarity: String) -> Color:
	return SkillDB.rarity_color(rarity)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = Vector2(W, H)
	_best = best_rarity(entries)
	_py = PANEL_Y - clampf((_rows() - 1) * 110.0, 0.0, 360.0)
	_k = 1.5 if entries.size() == 1 else 1.0
	match intro:
		"chest_common", "chest_rare", "chest_epic", "chest_progress":
			_intro_len = 1.35
		"egg_common", "egg_rare":
			_intro_len = 1.6
		"gacha":
			_intro_len = 0.9
	_title = UiKit.label(self, UiKit.i18n().t("reward.title"), Rect2(240, _py - 300 - 2, 600, 96), 46, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	UiKit.style_title(_title, 46, "soft")
	for i in entries.size():
		var c := _slot_center(i)
		var e: Dictionary = entries[i]
		var sl := SLOT * _k
		var nl := UiKit.label(self, String(e["name"]), Rect2(c.x - SLOT_GAP * 0.5, c.y + sl * 0.5 + 2, SLOT_GAP, 48), 32 if _k == 1.0 else 44, HORIZONTAL_ALIGNMENT_CENTER, rarity_color(String(e["rarity"])).lightened(0.25), true)
		var cl := UiKit.label(self, String(e["text"]), Rect2(c.x - sl * 0.5, c.y + sl * 0.5 - 58, sl - 6, 56), 42 if _k == 1.0 else 56, HORIZONTAL_ALIGNMENT_RIGHT, Color.WHITE)
		cl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12))
		cl.add_theme_constant_override("outline_size", 12)
		var tag: Control = null
		if bool(e.get("new", false)):
			tag = InfoKit.tag(self, UiKit.i18n().t("reward.new"), Rect2(c.x - sl * 0.5 - 16, c.y - sl * 0.5 - 22, 104, 54), 36)
		_labels.append([nl, cl, tag])
	var bottom := _py + (_rows() - 1) * (SLOT_GAP + 40) + SLOT * _k * 0.5 + 60
	_note_label = UiKit.label(self, note, Rect2(80, bottom, 920, 66), 44, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)
	_hint = UiKit.label(self, UiKit.i18n().t("reward.tap_close"), Rect2(240, minf(bottom + 90, 1700), 600, 56), 36, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	_apply_visibility()
	if intro.begins_with("egg"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for k in 8:
			_shells.append({"k": k, "v": Vector2(rng.randf_range(-520, 520), rng.randf_range(-900, -420)), "spin": rng.randf_range(-8, 8)})


func _rows() -> int:
	return maxi(1, ceili(entries.size() / float(PER_ROW)))


func _slot_center(i: int) -> Vector2:
	var n := entries.size()
	var row := i / PER_ROW
	var in_row := mini(PER_ROW, n - row * PER_ROW)
	var col := i % PER_ROW
	var x := W * 0.5 + (col - (in_row - 1) * 0.5) * SLOT_GAP
	var y := _py + row * (SLOT_GAP + 40)
	return Vector2(x, y)


func _pop_time(i: int) -> float:
	return _intro_len + 0.35 + i * POP_EVERY


func _end_time() -> float:
	return _pop_time(maxi(0, entries.size() - 1)) + 0.5


func _process(delta: float) -> void:
	_t += delta
	_sounds()
	_apply_visibility()
	queue_redraw()


const RARE := ["purple", "gold"]


func _sounds() -> void:
	if intro.begins_with("chest"):
		for k in 3:
			_once("shake%d" % k, 0.1 + k * 0.28, "chest_shake", k)
		_once("open", 0.95, _chest_sound())
	elif intro.begins_with("egg"):
		_once("crack1", 0.6, "egg_crack", 0)
		_once("crack2", 0.85, "egg_crack", 1)
		_once("open", 1.1, "egg_hatch")
	elif intro == "gacha":
		_once("portal", 0.05, "gacha_portal")
	for i in entries.size():
		var rare := RARE.has(String(entries[i].get("rarity", "")))
		_once("pop%d" % i, _pop_time(i), "reward_rare" if rare else "reward_pop", i % 4)
	if _has_currency("icon_gold") or _has_currency("icon_gem"):
		_once("coins", _end_time() - 0.3, "coin")


## 寶箱愈好，打開的聲音愈盛大。
func _chest_sound() -> String:
	if intro.contains("epic"):
		return "chest_open_epic"
	return "chest_open_rare" if intro.contains("rare") or intro.contains("progress") else "chest_open"


## step：獎勵一格一格跳出時，第幾個音（連起來是一句往上的旋律）。
func _once(key: String, at: float, sfx: String, step := -1) -> void:
	if _t >= at and not _played.has(key):
		_played[key] = true
		var sfx_node := get_node_or_null("/root/Sfx")
		if sfx_node and at > _t - 0.25:
			sfx_node.play(sfx, 0.0, 0.0 if step >= 0 else 0.04, step)


func _has_currency(art: String) -> bool:
	for e in entries:
		if String(e.get("art", "")) == art:
			return true
	return false


func _apply_visibility() -> void:
	var panel_on := _t >= _intro_len + 0.15
	_title.visible = panel_on
	_title.modulate.a = clampf((_t - _intro_len - 0.15) / 0.25, 0.0, 1.0)
	for i in _labels.size():
		var on := _t >= _pop_time(i) + 0.08
		for l in _labels[i]:
			if l:
				(l as CanvasItem).visible = on
	_note_label.visible = _t >= _end_time() - 0.2 and note != ""
	_hint.visible = _t >= _end_time()
	_hint.modulate.a = 0.6 + 0.4 * sin(_t * 4.0)


func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	if not tap:
		return
	accept_event()
	if _t < _end_time():
		_t = _end_time()
		return
	if not _done:
		_done = true
		closed.emit()
		queue_free()


func _draw() -> void:
	var dim := clampf(_t / 0.2, 0.0, 1.0) * 0.78
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.03, 0.08, dim))
	_draw_intro()
	if _t < _intro_len + 0.15:
		return
	var a := clampf((_t - _intro_len - 0.15) / 0.3, 0.0, 1.0)
	var col := rarity_color(_best)
	# 放射光：慢慢轉、染成最高稀有度
	var rays := Art.texture("reward_rays")
	var rc := Vector2(W * 0.5, _py + (_rows() - 1) * (SLOT_GAP + 40) * 0.5)
	var rs := 980.0 if entries.size() > PER_ROW else 860.0
	draw_set_transform(rc, _t * 0.35, Vector2.ONE)
	if rays:
		draw_texture_rect(rays, Rect2(-rs * 0.5, -rs * 0.5, rs, rs), false, Color(col.r, col.g, col.b, 0.75 * a).lightened(0.35))
	else:
		for k in 12:
			var ang := k * TAU / 12.0
			var w := 0.12 if k % 2 == 0 else 0.07
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(ang - w) * rs * 0.5, Vector2.from_angle(ang + w) * rs * 0.5]), Color(col.r, col.g, col.b, 0.22 * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 緞帶
	var rib := Vector2(W * 0.5, _py - 255)
	if not Art.draw_centered(self, "reward_ribbon", Vector2(800, 180) * (0.92 + 0.08 * a), Color(1, 1, 1, a), rib):
		draw_rect(Rect2(rib - Vector2(330, 50), Vector2(660, 100)), Color(0.85, 0.15, 0.2, a))
	# 物品格
	for i in entries.size():
		_draw_slot(i)
	# 金幣、寶石噴發
	var burst_t := (_t - (_end_time() - 0.35)) / 0.8
	if burst_t >= 0.0 and burst_t <= 1.0:
		var f := Art.sheet_frame(4, burst_t)
		if _has_currency("icon_gold"):
			Art.draw_sheet(self, "fx_coin_burst", 4, f, Vector2(W * 0.5 - 150, _py - 120), 360)
		if _has_currency("icon_gem"):
			Art.draw_sheet(self, "fx_gem_burst", 4, f, Vector2(W * 0.5 + 150, _py - 120), 360)


func _draw_slot(i: int) -> void:
	var t := _t - _pop_time(i)
	if t < 0.0:
		return
	var e: Dictionary = entries[i]
	var c := _slot_center(i)
	# 彈出：0 → 1.15 → 1
	var k := clampf(t / 0.22, 0.0, 1.0)
	var sc := k * 1.15 if k < 1.0 else lerpf(1.15, 1.0, clampf((t - 0.22) / 0.12, 0.0, 1.0))
	var s := SLOT * _k * sc
	var rar := String(e["rarity"])
	var col := rarity_color(rar)
	if not Art.draw_centered(self, "reward_slot_" + rar, Vector2(s, s) * 1.08, Color.WHITE, c):
		draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), col.darkened(0.6))
		draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), col, false, 8.0)
	var inner := s * 0.66
	if String(e["kind"]) == "pet":
		CharacterArt.draw_pet(self, String(e["pet"]), c + Vector2(0, inner * 0.42), inner * 1.15)
	elif not Art.draw_centered(self, String(e["art"]), Vector2(inner, inner), Color.WHITE, c):
		if not Art.draw_centered(self, String(e.get("fallback_art", "")), Vector2(inner, inner), Color.WHITE, c):
			draw_circle(c, inner * 0.4, col)
	if String(e.get("elem", "")) != "":
		Art.draw_centered(self, "elem_" + String(e["elem"]), Vector2(s, s) * 0.3, Color.WHITE, c + Vector2(s, -s) * 0.34)
	if t < 0.4:
		Art.draw_sheet(self, "reward_sparkle", 4, Art.sheet_frame(4, t / 0.4), c, s * 1.6)


func _draw_intro() -> void:
	if intro == "" or _t > _intro_len + 0.6:
		return
	var c := Vector2(W * 0.5, _py + 40)
	var fade := 1.0 - clampf((_t - _intro_len) / 0.5, 0.0, 1.0)
	var white := Color(1, 1, 1, fade)
	if intro.begins_with("chest"):
		var kind := intro.substr(6)
		# 晃三下（越晃越大）→ 打開 → 停在最後一格
		var frame := 0
		var rot := 0.0
		if _t < 0.85:
			var k := int(_t / 0.28)
			var amp := 0.06 + 0.05 * k
			rot = sin(_t * 26.0) * amp
			frame = 0 if k < 2 else 1
		elif _t < 1.0:
			frame = 2
		else:
			frame = 3
		if _t > 0.95:
			var pt := clampf((_t - 0.95) / 0.35, 0.0, 1.0)
			var pillar := "fx_chest_pillar_" + _best
			var ph := 900.0 * pt
			if Art.texture(pillar):
				var ptex := Art.texture(pillar)
				Art.draw_faded_bottom(self, ptex, Rect2(c.x - 170, c.y + 70 - ph, 340, ph), Rect2(Vector2.ZERO, ptex.get_size()), fade)
			else:
				var pc := rarity_color(_best)
				draw_rect(Rect2(c.x - 90, c.y + 120 - ph, 180, ph), Color(pc.r, pc.g, pc.b, 0.5 * fade))
		draw_set_transform(c + Vector2(0, 120), rot, Vector2.ONE)
		if not Art.draw_sheet(self, "chest_open_" + kind, 4, frame, Vector2(0, -230), 620, white):
			if not Art.draw_centered(self, "item_" + ("progress_chest" if kind == "progress" else "chest_" + kind), Vector2(300, 300), white, Vector2(0, -150)):
				draw_rect(Rect2(-130, -260, 260, 220), Color(0.6, 0.4, 0.2, fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif intro.begins_with("egg"):
		var frames := 6
		var frame := Art.sheet_frame(frames, _t / 1.3)
		var rot := 0.0
		if frame == 1:
			rot = -0.12
		elif frame == 2:
			rot = 0.12
		draw_set_transform(c + Vector2(0, 120), rot, Vector2.ONE)
		if not Art.draw_sheet(self, intro.replace("egg_", "egg_hatch_"), frames, frame, Vector2(0, -230), 620, white):
			Art.draw_centered(self, "item_" + intro, Vector2(260, 300), white, Vector2(0, -150))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 蛋殼碎片往外拋（第 5 格開始）
		var st := _t - 1.08
		var shell := Art.texture("fx_hatch_shell")
		if st > 0.0 and shell:
			for s in _shells:
				var idx := int(s["k"])
				var src := Rect2((idx % 4) * 128, (idx / 4) * 128, 128, 128)
				var v: Vector2 = s["v"]
				var p := c + Vector2(0, -110) + v * st + Vector2(0, 1400) * st * st
				draw_set_transform(p, float(s["spin"]) * st, Vector2.ONE)
				draw_texture_rect_region(shell, Rect2(-40, -40, 80, 80), src, Color(1, 1, 1, clampf(1.0 - st * 1.4, 0.0, 1.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif intro == "gacha":
		var grow := clampf(_t / 0.35, 0.0, 1.0)
		var f := Art.sheet_frame(4, _t / 0.5, true)
		if not Art.draw_sheet(self, "gacha_portal", 4, f, c, 640 * grow, white):
			draw_circle(c, 220 * grow, Color(0.5, 0.4, 1.0, 0.5 * fade))

