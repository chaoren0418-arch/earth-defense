class_name InfoKit
extends RefCounted
## 0.13 介面「少字多圖」共用元件（REN 2026-12-23）。規則見 docs/UI_STYLE_GUIDE.md：
##   1. 能用圖片就用圖片：獎勵、價格、屬性、機制一律「圖示＋數字」。
##   2. 說明越短越好：8 個字以內；光看圖示會不懂的地方要留短字（第 N 關解鎖、剩餘 N 次）。
##   3. 一行只講一件事，用換行，不用逗號、「・」、括號串在一起。
##
## 用法：
##   InfoKit.chips(父節點, [["icon_gold", "2,116"], ["icon_gem", "×5"]], Rect2(...))      一排「圖示＋數字」
##   InfoKit.face(按鈕, [["", "升級"], ["icon_gold", "998"]], "升級 998 金幣")             按鈕上放文字＋圖示＋價格
##   InfoKit.slots(父節點, InfoKit.rewards(獎勵字典), Rect2(...))                         獎勵格（跟獲得彈窗同一種格子）
##   InfoKit.lock(父節點, InfoKit.unlock_text(112), Rect2(...))                           鎖頭＋「第 112 關解鎖」
##   InfoKit.uses_left(2)                                                                 「剩餘 2 次」
##   InfoKit.timer(父節點, 秒數, Rect2(...))                                              沙漏＋「2 天 5 時後換新」
##   InfoKit.mech_card(父節點, "regen", Rect2(...))                                       特殊機制：圖示＋名字＋一句短說明
##   InfoKit.counter(父節點, "wind", "earth", Rect2(...))                                 屬性相剋：風 → 地 +25%
##   InfoKit.info_button(父節點, Rect2(...), 標題, [一行, 一行])                           「i」按鈕，長說明收在裡面
##
## 圖的寫法（spec）："icon_gold" 這種美術編號；"w:cannon" 武器、"s:cannon" 武器碎片、
## "m:81:normal" 第 81 關的怪物、"p:mud_pig" 寵物、"cards" 三張卡、"to" 箭頭、"x:regen" 特殊機制（紅圈）。

## 字級（1080 寬的畫面）：標題、重點數字、一般數字、按鈕、短字、最小。
const TITLE := 68
const KEY := 48
const NUM := 40
const BUTTON := 44
const TEXT := 36
const MIN := 30

const GREEN := Color(0.45, 1.0, 0.5)
const RED := Color(1.0, 0.5, 0.45)
const CARD_BG := Color(0.13, 0.17, 0.36, 0.95)
const CARD_BORDER := Color(0.4, 0.5, 0.95)
const MECH_BG := Color(0.32, 0.09, 0.13, 0.95)
const MECH_BORDER := Color(1.0, 0.5, 0.45)
const MECH_TEXT := Color(1.0, 0.85, 0.8)

## Muse 第十四批（docs/ART_BATCH14.md）的新圖示：圖到了自動換上，沒到之前用現有的圖頂替。
const STAND_IN := {
	"mech_enrage": "status_burn", "mech_regen": "ui_plus", "mech_splitter": "icon_spread", "mech_surge": "icon_velocity", "mech_evolve": "skill_kind_effect",
	"dmg_physical": "skill_kind_weapon", "dmg_magic": "proj_magic", "dmg_explosive": "icon_burst",
	"eff_push": "icon_warp", "eff_pull": "icon_warp", "eff_homing": "icon_crit", "eff_bounce": "icon_lightning", "eff_ground": "icon_area", "eff_through": "icon_pierce", "eff_execute": "icon_critdmg",
	"ui_power": "tab_battle", "ui_hp": "status_bleed", "ui_time": "skill_kind_cooldown", "ui_refresh": "skill_auto", "ui_chest_monster": "enemy_chest", "ui_best": "home_ranking",
	"icon_counter": "icon_critdmg", "icon_collection": "hall_trophy",
}


# --- 短字 -------------------------------------------------------------------

static func t(key: String, params := {}) -> String:
	return UiKit.i18n().t(key, params)


## 「地屬性」這種寫法（屬性名＋屬性），屬性相剋的提示用（REN 12/24）
static func element_attr(e: String) -> String:
	return t("element.attr", {"name": t("element." + e)})


static func uses_left(n: int) -> String:
	return t("common.uses_left", {"n": maxi(0, n)})


static func unlock_text(stage: int) -> String:
	return t("common.unlock_stage", {"n": stage})


## 剩下的時間：一天以上寫「2 天 5 時」，不到一天寫「21:09」。
static func time_text(seconds: int) -> String:
	if seconds >= 86400:
		return t("common.time_dh", {"d": seconds / 86400, "h": (seconds / 3600) % 24})
	return "%d:%02d" % [seconds / 3600, (seconds / 60) % 60]


## 沙漏＋「…後換新」。
static func timer(parent: Node, seconds: int, rect: Rect2, fs := NUM, align := "center") -> Control:
	return chips(parent, [["ui_time", t("common.renews_in", {"time": time_text(seconds)}), UiKit.COLOR_YELLOW]], rect, fs, align)


# --- 圖 ---------------------------------------------------------------------

## 有新圖就用新圖，沒有就用頂替的圖。
static func art(id: String) -> String:
	if STAND_IN.has(id) and Art.texture(id) == null:
		return String(STAND_IN[id])
	return id


static func pic(parent: Node, spec: String, r: Rect2, dim := false) -> void:
	if spec == "":
		return
	var arg := spec.substr(2)
	if spec.begins_with("w:") or spec.begins_with("s:"):
		var wi := WeaponIcon.new()
		wi.weapon_id = arg
		wi.dim = dim
		parent.add_child(wi)
		UiKit.place(wi, parent, r)
		if spec.begins_with("s:"):
			var k := r.size.x * 0.44
			UiKit.icon(parent, "icon_shard", Rect2(r.position + Vector2(-k * 0.12, r.size.y - k * 0.95), Vector2(k, k)))
	elif spec.begins_with("p:"):
		var pv := PetView.new()
		pv.pet = arg
		pv.locked = dim
		parent.add_child(pv)
		UiKit.place(pv, parent, r)
	elif spec.begins_with("m:"):
		var mi := MonsterIcon.new()
		mi.kind = spec.get_slice(":", 2)
		mi.stage = int(spec.get_slice(":", 1))
		mi.size = r.size * 1.24
		parent.add_child(mi)
		UiKit.place(mi, parent, r.grow_individual(r.size.x * 0.12, r.size.y * 0.12, r.size.x * 0.12, r.size.y * 0.12))
	elif spec == "cards":
		var cw := r.size.y * 0.58
		var x0 := (r.size.x - cw * 2.44) * 0.5
		for i in 3:
			var rc := SkillDB.rarity_color(["green", "blue", "purple"][i])
			var c := pill(parent, Rect2(r.position.x + x0 + i * cw * 0.72, r.position.y, cw, r.size.y), rc.darkened(0.35), rc.lightened(0.35), 10)
			big(c, "?", Rect2(0, 0, cw, r.size.y), int(r.size.y * 0.6))
	elif spec.begins_with("x:"):
		mech_badge(parent, arg, r)
	elif spec == "to":
		arrow(parent, r.get_center(), r.size.x * 0.4, Color(1, 0.95, 0.8))
	else:
		UiKit.icon(parent, art(spec), r)


## 長條形的圖（橫幅）：照 rect 拉滿，不縮成方形。
static func wide(parent: Node, id: String, rect: Rect2) -> void:
	var tr := TextureRect.new()
	tr.texture = Art.texture(id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	UiKit.place(tr, parent, rect)


## 特殊機制的紅圈徽章（紅圈表示「小心」，不會看成按鈕）。
static func mech_badge(parent: Node, id: String, r: Rect2) -> void:
	pill(parent, r, Color(0.42, 0.06, 0.1, 0.95), MECH_BORDER, int(r.size.y * 0.5))
	UiKit.icon(parent, art("mech_" + id), r.grow(-r.size.x * 0.17))


static func _text_w(l: Label, fs: int, s: String) -> float:
	return l.get_theme_font("font").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## 一排「圖示＋短字」。list 每格 [圖, 字, 顏色（可省略）]；圖或字可以是 ""。
## align：left／center／right。放不下時整排等比例縮小。
static func chips(parent: Node, list: Array, rect: Rect2, fs := NUM, align := "left", gap := 34.0) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	box.size = rect.size
	var h := rect.size.y
	# 先量總寬（右到左語言時整排在框內鏡像，所以先放好寬度再排）
	var x := 0.0
	var made: Array = []
	for c in list:
		var spec := String(c[0])
		var ph := h
		if spec == "cards":
			ph = h * 1.42
		if spec != "":
			made.append(["pic", spec, x, ph])
			# 怪物圖會比格子大一圈（見 pic），旁邊的字要多讓一點
			x += ph + ((8.0 + (ph * 0.16 if spec.begins_with("m:") else 0.0)) if String(c[1]) != "" else 0.0)
		var s := String(c[1])
		if s != "":
			var l := UiKit.label(box, s, Rect2(0, 0, 10, h), fs, HORIZONTAL_ALIGNMENT_LEFT, c[2] if c.size() > 2 else Color.WHITE)
			l.add_theme_constant_override("outline_size", 10)
			var w := _text_w(l, fs, s) + 14.0
			made.append(["text", l, x, w])
			x += w
		x += gap
	x = maxf(1.0, x - gap)
	box.size.x = x
	for m in made:
		if m[0] == "pic":
			pic(box, m[1], Rect2(m[2], 0, m[3], h))
		else:
			# 字框可能比 h 高（UiKit.label 會放寬到放得下一行字），中心對齊就好
			var lh := maxf(h, (m[1] as Label).size.y)
			UiKit.place(m[1], box, Rect2(m[2], (h - lh) * 0.5, m[3], lh))
	var k := minf(1.0, rect.size.x / x)
	box.scale = Vector2(k, k)
	var free := rect.size.x - x * k
	var off := 0.0 if align == "left" else (free * 0.5 if align == "center" else free)
	if UiKit.is_rtl():
		var pw := (parent as Control).size.x if parent is Control and (parent as Control).size.x > 0.0 else GameConfig.SCREEN_SIZE.x
		box.position = Vector2(pw - rect.position.x - off - x * k, rect.position.y + h * (1.0 - k) * 0.5)
	else:
		box.position = Vector2(rect.position.x + off, rect.position.y + h * (1.0 - k) * 0.5)
	return box


## 按鈕上的內容換成「文字＋圖示＋數字」。say 是同樣意思的完整句子（給螢幕閱讀器和自動測試用，不會畫出來）。
## rows 給兩排時（[[...], [...]]）上下排：上面文字、下面價格。可以重複呼叫，舊的內容會清掉。
static func face(b: Button, list: Array, say := "", fs := BUTTON, h := 56.0) -> void:
	var old := b.get_node_or_null("Face")
	if old:
		old.name = "OldFace"
		(old as Control).visible = false
		old.queue_free()
	UiKit.set_text(b, "")
	b.accessibility_name = say
	var f := Control.new()
	f.name = "Face"
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.size = b.size
	b.add_child(f)
	var two: bool = not list.is_empty() and (list[0] as Array).size() > 0 and list[0][0] is Array
	var rows: Array = list if two else [list]
	# 只有字的那一排照字高排，圖示那一排才用 h；不然圖示會被擠到按鈕最上緣
	var hs: Array = []
	var total := (rows.size() - 1) * 6.0
	for r in rows:
		var has_pic := false
		for c in r:
			has_pic = has_pic or String(c[0]) != ""
		hs.append(h if has_pic or not two else minf(h, fs * 1.36))
		total += float(hs[-1])
	var y := (b.size.y - total) * 0.5 - 4.0
	for i in rows.size():
		chips(f, rows[i], Rect2(12, y, b.size.x - 24, float(hs[i])), fs, "center", 18.0)
		y += float(hs[i]) + 6.0


## 拿掉 face()，按鈕回到只有文字。
static func plain(b: Button, text: String) -> void:
	var old := b.get_node_or_null("Face")
	if old:
		old.name = "OldFace"
		(old as Control).visible = false
		old.queue_free()
	b.accessibility_name = ""
	UiKit.set_text(b, text)


# --- 獎勵 -------------------------------------------------------------------

## 獎勵字典（跟 RewardPopup 同一種格式）→ 獎勵格清單 [[圖, 字, 稀有度]…]。
static func rewards(r: Dictionary) -> Array:
	var out: Array = []
	if int(r.get("gold", 0)) > 0:
		out.append(["icon_gold", Art.format_number(int(r["gold"])), "blue"])
	if int(r.get("gems", 0)) > 0:
		out.append(["icon_gem", "×%d" % int(r["gems"]), "purple"])
	if int(r.get("tickets", 0)) > 0:
		out.append(["icon_ticket", "×%d" % int(r["tickets"]), "red"])
	if int(r.get("energy", 0)) > 0:
		out.append(["icon_energy", "×%d" % int(r["energy"]), "green"])
	for w in r.get("shards", {}):
		out.append(["s:" + String(w), "×%d" % int(r["shards"][w]), WeaponDB.rarity(String(w))])
	for it in r.get("items", {}):
		out.append(["item_" + String(it), "×%d" % int(r["items"][it]), String(Balance.item_info(String(it)).get("rarity", "green"))])
	var gear = r.get("gear", [])
	if gear is Dictionary:
		gear = [gear] if (gear as Dictionary).has("slot") else []
	for g in gear:
		var id := "equip_%s_%s" % [g["slot"], g["rarity"]]
		out.append([id if Art.texture(id) else "equip_" + String(g["slot"]), "", String(g["rarity"])])
	return out


## 獎勵清單 → 一排小圖示（不畫格子，用在列表的一行裡）。
static func reward_chips(r: Dictionary) -> Array:
	var out: Array = []
	for e in rewards(r):
		out.append([e[0], e[1]])
	return out


static func slot(parent: Node, spec: String, s: String, r: Rect2, rarity := "blue", fs := NUM) -> void:
	if Art.texture("reward_slot_" + rarity):
		UiKit.icon(parent, "reward_slot_" + rarity, r)
	else:
		UiKit.rarity_box(parent, r, rarity, false, false)
	pic(parent, spec, r.grow(-r.size.x * 0.17))
	if s != "":
		var l := UiKit.label(parent, s, Rect2(r.position.x - 10, r.end.y - fs * 1.15, r.size.x + 6, fs * 1.3), fs, HORIZONTAL_ALIGNMENT_RIGHT)
		l.add_theme_constant_override("outline_size", 12)


## 一排獎勵格。格子大小＝rect 的高；放不下就整排縮小。
static func slots(parent: Node, list: Array, rect: Rect2, gap := 22.0, align := "center", fs := NUM) -> void:
	if list.is_empty():
		return
	var s := rect.size.y
	var n := list.size()
	if n * s + (n - 1) * gap > rect.size.x:
		gap = minf(gap, 14.0)
		s = (rect.size.x - (n - 1) * gap) / n
	var x := rect.position.x + ((rect.size.x - n * s - (n - 1) * gap) * 0.5 if align == "center" else 0.0)
	var y := rect.position.y + (rect.size.y - s) * 0.5
	for c in list:
		slot(parent, String(c[0]), String(c[1]), Rect2(x, y, s, s), String(c[2]), fs)
		x += s + gap


# --- 成塊的說明 -------------------------------------------------------------

## 鎖頭＋短字（「第 112 關解鎖」）。鎖頭旁邊一定要有字。
static func lock(parent: Node, text: String, rect: Rect2, fs := TEXT, align := "center") -> Control:
	return chips(parent, [["ui_lock", text, Color(1.0, 0.86, 0.5)]], rect, fs, align, 10.0)


## 特殊機制卡：紅圈圖示、名字、一句短說明（最多 8 個字）。
static func mech_card(parent: Node, id: String, rect: Rect2) -> void:
	var c := pill(parent, rect, MECH_BG, MECH_BORDER, 24)
	var s := minf(rect.size.y - 44.0, 116.0)
	mech_badge(c, id, Rect2(22, (rect.size.y - s) * 0.5, s, s))
	var x := s + 44.0
	var w := rect.size.x - x - 10.0
	var mid := rect.size.y * 0.5
	big(c, t("mechanic.%s.name" % id), Rect2(x, mid - 62, w, 62), KEY, MECH_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	big(c, t("mechanic.%s.short" % id, mech_params(id)), Rect2(x, mid + 4, w, 54), TEXT, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)


## 機制短說明裡的數字，從 balance.json 帶入（0.13.4：例如「2 秒沒打中就回血」的 2 秒）
static func mech_params(id: String) -> Dictionary:
	var m: Dictionary = Balance.mechanic(id)
	match id:
		"regen":
			return {"n": _num(float(m.get("delay", 2.0)))}
		"splitter":
			return {"n": int(m.get("minis", 2))}
	return {}


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


## 幾個機制排成一排（1 或 2 個）。
static func mech_row(parent: Node, ids: Array, rect: Rect2) -> void:
	var n := ids.size()
	if n == 0:
		return
	var w := (rect.size.x - 16.0 * (n - 1)) / n
	for i in n:
		mech_card(parent, String(ids[i]), Rect2(rect.position.x + i * (w + 16.0), rect.position.y, w, rect.size.y))


## 屬性相剋：用 a 打 b 傷害增加。a 的圖 → b 的圖 +25%。
static func counter(parent: Node, a: String, b: String, rect: Rect2, fs := NUM) -> Control:
	var pct := roundi((float(Balance.config()["elements"]["counter_x"]) - 1.0) * 100.0)
	return chips(parent, [["elem_" + a, ""], ["to", ""], ["elem_" + b, "+%d%%" % pct, GREEN]], rect, fs, "center", 10.0)


# --- 小零件 -----------------------------------------------------------------

static func pill(parent: Node, r: Rect2, col := Color(0.04, 0.05, 0.13, 0.82), border := Color(1, 1, 1, 0.22), radius := 26) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = border
	s.set_border_width_all(3)
	s.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", s)
	parent.add_child(p)
	UiKit.place(p, parent, r)
	return p


## 進度條；text 有寫就疊在中間。
static func bar(parent: Node, r: Rect2, ratio: float, col: Color, text := "", fs := MIN) -> void:
	pill(parent, r, Color(0.02, 0.03, 0.08, 0.9), Color(1, 1, 1, 0.25), int(r.size.y * 0.5))
	if ratio > 0.0:
		pill(parent, Rect2(r.position + Vector2(3, 3), Vector2(maxf(r.size.y - 6, (r.size.x - 6) * clampf(ratio, 0.0, 1.0)), r.size.y - 6)), col, Color(0, 0, 0, 0), int(r.size.y * 0.5))
	if text != "":
		big(parent, text, Rect2(r.position.x, r.position.y + r.size.y * 0.5 - fs * 0.75, r.size.x, fs * 1.5), fs)


static func big(parent: Node, s: String, r: Rect2, fs: int, col := Color.WHITE, al := HORIZONTAL_ALIGNMENT_CENTER, wrap := false) -> Label:
	var l := UiKit.label(parent, s, r, fs, al, col, wrap)
	l.add_theme_constant_override("outline_size", maxi(10, int(fs * 0.24)))
	return l


## 紅色小標籤（打折、首通、還沒領）。
static func tag(parent: Node, s: String, r: Rect2, fs := NUM, col := Color(0.9, 0.16, 0.2)) -> Panel:
	var p := pill(parent, r, col, Color.WHITE, int(r.size.y * 0.5))
	big(p, s, Rect2(4, 0, r.size.x - 8, r.size.y), fs)
	return p


static func arrow(parent: Node, c: Vector2, s: float, col := Color(1, 0.85, 0.35), dir := "right") -> void:
	var n := Polygon2D.new()
	var k := -1.0 if dir == "left" else 1.0
	if UiKit.is_rtl():
		k = -k
		if parent is Control and (parent as Control).size.x > 0.0:
			c.x = (parent as Control).size.x - c.x
	n.polygon = PackedVector2Array([Vector2(k * s, 0), Vector2(0, -s * 0.8), Vector2(0, -s * 0.34), Vector2(-k * s, -s * 0.34), Vector2(-k * s, s * 0.34), Vector2(0, s * 0.34), Vector2(0, s * 0.8)])
	n.color = col
	n.position = c
	parent.add_child(n)


## 「i」按鈕：平常不顯示長說明，想看的人點開。lines 一行一件事。
static func info_button(parent: Node, rect: Rect2, title: String, lines: Array) -> Button:
	var b := Button.new()
	b.name = "Info"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.accessibility_name = title
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	parent.add_child(b)
	UiKit.place(b, parent, rect)
	UiKit.icon(b, "ui_info", Rect2(Vector2.ZERO, rect.size))
	b.pressed.connect(func() -> void: InfoPopup.open(b, title, lines))
	return b


## 沒連線時的共用畫面：斷線圖、一句短字、「重新連線」按鈕。
static func offline(parent: Node, rect: Rect2, on_back: Callable) -> void:
	var cx := rect.get_center().x
	var y := rect.position.y
	UiKit.icon(parent, "ui_offline", Rect2(cx - 130, y, 260, 260))
	big(parent, t("common.need_online"), Rect2(rect.position.x, y + 276, rect.size.x, 76), 52)
	var acc := UiKit.i18n().get_node("/root/AccountService")
	var b := UiKit.button(parent, t("common.reconnect"), Rect2(cx - 240, y + 380, 480, 130), 48, "confirm")
	b.name = "Reconnect"
	b.visible = acc.server_url() != ""
	b.pressed.connect(func() -> void:
		b.disabled = true
		await acc.reconnect()
		if is_instance_valid(b):
			b.disabled = false
			on_back.call())
