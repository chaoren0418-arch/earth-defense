extends LobbyPage
## 商店分頁，五個子分頁：
## 特惠（每天換一組、可花寶石刷新、倒數到換日）、寶箱（抽獎、寶箱等級）、限時禮包（每週一次）、
## 兌換（挑戰券換蛋、寶箱、體力、限定造型）、儲值（之後才開放，先只有畫面）。

const SUBS := ["deals", "gacha", "limited", "exchange", "topup"]

var sub := "deals"
var _tabs: Dictionary = {}
var _box: Control
var _timer: Control


func build() -> void:
	_tabs = sub_tabs(SUBS, 10, _pick, "shop.tab_")
	_box = Control.new()
	_box.position = Vector2(0, 110)
	_box.size = Vector2(1080, 1450)
	add_child(_box)
	_tick()


func _pick(id: String) -> void:
	sub = id
	refresh()


func refresh() -> void:
	mark_tabs(_tabs, sub)
	clear(_box)
	_timer = null
	match sub:
		"deals":
			_draw_deals()
		"gacha":
			_draw_gacha()
		"limited":
			_draw_limited()
		"exchange":
			_draw_exchange()
		_:
			_draw_topup()


func _tick() -> void:
	while is_inside_tree():
		if _timer and is_instance_valid(_timer):
			_draw_timer()
		await get_tree().create_timer(1.0).timeout


## 沙漏＋「21:09:33 後換新」，每秒重畫。
func _draw_timer() -> void:
	clear(_timer)
	var left := Rules.seconds_to_daily_reset(AccountService.now_unix())
	InfoKit.chips(_timer, [["ui_time", I18n.t("common.renews_in", {"time": "%d:%02d:%02d" % [left / 3600, (left / 60) % 60, left % 60]}), UiKit.COLOR_YELLOW]], Rect2(0, 0, 600, 64), InfoKit.NUM)


func _can() -> bool:
	return not lobby.busy and AccountService.can_progress()


# --- 特惠 ---

func _draw_deals() -> void:
	var day := Rules.today()
	_timer = Control.new()
	_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.position = Vector2(40, 0)
	_box.add_child(_timer)
	_draw_timer()
	var cost := Meta.shop_refresh_cost(PlayerData.profile, day)
	var rb := UiKit.button(_box, I18n.t("shop.refresh", {"n": cost}) if cost >= 0 else I18n.t("shop.refresh_none"), Rect2(690, -8, 350, 82), 40, "yellow")
	if cost >= 0:
		InfoKit.face(rb, [["ui_refresh", I18n.t("shop.refresh_short")], ["icon_gem", str(cost)]], I18n.t("shop.refresh", {"n": cost}), 42, 52.0)
	rb.disabled = cost < 0 or PlayerData.gems() < cost or not _can()
	rb.pressed.connect(func() -> void: await lobby.act(func() -> String: return await AccountService.meta("shop_refresh"), "refresh"))
	var cards: Array = []
	for o in PlayerData.shop_today():
		cards.append({"kind": "offer", "o": o})
	var extra_bought: Dictionary = PlayerData.profile.get("shop2", {}).get("extra", {}) if String(PlayerData.profile.get("shop2", {}).get("day", "")) == day else {}
	for o in Meta.extra_offers(PlayerData.profile, day):
		o["bought"] = int(extra_bought.get(o["slot"], 0))
		cards.append({"kind": "extra", "o": o})
	for i in cards.size():
		var c: Dictionary = cards[i]
		var o: Dictionary = c["o"]
		var rect := Rect2(24 + (i % 4) * 260, 92 + (i / 4) * 448, 248, 436)
		_deal_card(rect, o, c["kind"] == "extra")


func _deal_card(rect: Rect2, o: Dictionary, extra: bool) -> void:
	var card := UiKit.panel(_box, rect)
	var title := ""
	var qty := ""
	var color := Color.WHITE
	var spec := ""
	var item := String(o.get("item", ""))
	if item == "energy":
		title = I18n.t("reward.name_energy")
		qty = "×%d" % int(o["amount"])
		color = UiKit.COLOR_ENERGY
		spec = "icon_energy"
	elif item == "gear":
		title = I18n.t("shop.gear_pack")
		qty = "×1"
		color = SkillDB.rarity_color("blue")
		spec = "item_gear"
	elif item == "gold":
		title = I18n.t("reward.name_gold")
		qty = Art.format_number(int(o["gold"]))
		color = UiKit.COLOR_GOLD
		spec = "icon_gold"
	elif item != "":
		title = I18n.t("item.%s.name" % item)
		color = SkillDB.rarity_color(String(Balance.item_info(item).get("rarity", "green")))
		spec = "item_" + item
	else:
		var w := String(o["weapon"])
		title = I18n.t(WeaponDB.name_key(w))
		qty = "×%d" % int(o["shards"])
		color = WeaponDB.rarity_color(w)
		spec = "s:" + w
	InfoKit.pic(card, spec, Rect2(39, 36, 170, 170))
	if qty != "":
		InfoKit.big(card, qty, Rect2(40, 158, 200, 60), 46, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	var disc := float(o.get("discount", 1.0))
	if disc < 0.999:
		InfoKit.tag(card, I18n.t("shop.discount", {"n": roundi((1.0 - disc) * 100.0)}), Rect2(-6, -8, 132, 60), 38)
	InfoKit.big(card, title, Rect2(4, 222, 240, 56), 38, color)
	var left := int(o["limit"]) - int(o.get("bought", 0))
	UiKit.label(card, InfoKit.uses_left(left), Rect2(4, 278, 240, 46), 32, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	var gems := String(o["currency"]) == "gems"
	var price := Art.format_price(int(o["price"]))
	var b := UiKit.button(card, I18n.t("shop.sold_out"), Rect2(8, 330, 232, 98), 40, "yellow" if gems else "confirm")
	if left > 0:
		InfoKit.face(b, [["icon_gem" if gems else "icon_gold", price]], I18n.t("shop.price_gems" if gems else "shop.price_gold", {"price": price}), 42, 58.0)
	var wallet := PlayerData.gems() if gems else PlayerData.gold()
	b.disabled = left <= 0 or wallet < int(o["price"]) or not _can()
	if extra:
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("buy_extra", {"slot": String(o["slot"])}), "buy")
			if err == "":
				RewardPopup.open(self, AccountService.last_meta))
	else:
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.buy(String(o["slot"])), "buy")
			if err == "" and not AccountService.last_buy.is_empty():
				RewardPopup.open(self, RewardPopup.from_buy(AccountService.last_buy)))


# --- 寶箱抽獎 ---

func _draw_gacha() -> void:
	var g: Dictionary = Balance.config()["shop2"]["gacha"]
	var lv := Meta.gacha_level(PlayerData.profile)
	var levels := Meta.ints(g["levels"])
	var pulls := int(PlayerData.profile.get("shop2", {}).get("pulls", 0))
	var pct := roundi(float(g["gear_chance"]) * 100.0)
	var card := UiKit.panel(_box, Rect2(24, 0, 1032, 1190))
	InfoKit.info_button(card, Rect2(930, 24, 76, 76), I18n.t("shop.gacha_title"), [I18n.t("shop.gacha_info1"), I18n.t("shop.gacha_info2", {"pct": pct}), I18n.t("shop.gacha_info3")])
	UiKit.icon(card, "item_chest_rare", Rect2(316, 26, 400, 400), Color(0.6, 0.5, 1.0))
	# 寶箱等級：Lv 1 [進度條 3/10] Lv 2
	if lv < levels.size():
		InfoKit.big(card, "Lv %d" % lv, Rect2(40, 450, 180, 72), 54, UiKit.COLOR_GEM)
		InfoKit.bar(card, Rect2(226, 462, 580, 50), float(pulls) / maxf(1.0, levels[lv]), UiKit.COLOR_CONFIRM, "%d / %d" % [pulls, levels[lv]], 38)
		InfoKit.big(card, "Lv %d" % (lv + 1), Rect2(812, 450, 180, 72), 54, UiKit.COLOR_YELLOW)
	else:
		InfoKit.big(card, I18n.t("shop.gacha_max"), Rect2(40, 450, 952, 72), 54, UiKit.COLOR_YELLOW)
	InfoKit.big(card, I18n.t("shop.gacha_get"), Rect2(40, 548, 952, 60), 44, UiKit.COLOR_GOLD)
	InfoKit.slots(card, [["icon_shard", I18n.t("shop.gacha_shard"), "blue"], ["icon_gold", I18n.t("reward.name_gold"), "blue"], ["item_gear", "%d%%" % pct, "purple"]], Rect2(0, 618, 1032, 200), 44.0, "center", 42)
	var one := UiKit.button(card, "", Rect2(40, 900, 460, 210), 34, "yellow")
	InfoKit.face(one, [[["", I18n.t("shop.gacha_one_short")]], [["icon_gem", Art.format_price(int(g["single"]))]]], I18n.t("shop.gacha_one", {"n": int(g["single"])}), 56, 78.0)
	one.disabled = PlayerData.gems() < int(g["single"]) or not _can()
	one.pressed.connect(_pull.bind(1))
	var ten := UiKit.button(card, "", Rect2(532, 900, 460, 210), 34, "confirm")
	InfoKit.face(ten, [[["", I18n.t("shop.gacha_ten_short")]], [["icon_gem", Art.format_price(int(g["ten"]))]]], I18n.t("shop.gacha_ten", {"n": int(g["ten"])}), 56, 78.0)
	ten.disabled = PlayerData.gems() < int(g["ten"]) or not _can()
	ten.pressed.connect(_pull.bind(10))
	InfoKit.tag(card, I18n.t("shop.gacha_off"), Rect2(826, 862, 186, 72), 44)


func _pull(count: int) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("gacha", {"count": count}), "buy")
	if err != "":
		return
	var got := RewardPopup.from_gacha(AccountService.last_meta.get("results", []))
	refresh()
	RewardPopup.open(self, got, "gacha")


# --- 限時禮包（每週每種一次） ---

func _draw_limited() -> void:
	var day := Rules.today()
	var s: Dictionary = PlayerData.profile.get("shop2", {})
	var bought: Array = s.get("limited", []) if String(s.get("week", "")) == Meta.week_of(day) else []
	InfoKit.timer(_box, Rules.seconds_to_weekly_reset(AccountService.now_unix()), Rect2(40, 0, 620, 68), 42, "left")
	UiKit.label(_box, I18n.t("shop.limited_once"), Rect2(680, 0, 360, 68), 40, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.COLOR_TEXT_DIM)
	var packs := Meta.limited_offers()
	var colors := [SkillDB.rarity_color("blue"), SkillDB.rarity_color("purple"), SkillDB.rarity_color("gold")]
	for i in packs.size():
		var p: Dictionary = packs[i]
		var id := String(p["id"])
		var color: Color = colors[mini(i, 2)]
		var card := UiKit.panel(_box, Rect2(24, 82 + i * 440, 1032, 424))
		UiKit.icon(card, "item_pack_" + id, Rect2(16, 70, 310, 310), color)
		InfoKit.big(card, I18n.t("shop.pack_%s" % id), Rect2(340, 16, 660, 68), 50, color, HORIZONTAL_ALIGNMENT_LEFT)
		var c: Dictionary = p["contents"]
		var inside := {"energy": int(c.get("energy", 0)), "items": c.get("items", {})}
		if c.has("gold_x"):
			inside["gold"] = Meta.rnd(Balance.first_clear_gold(maxi(1, PlayerData.highest("normal"))) * float(c["gold_x"]))
		InfoKit.slots(card, InfoKit.rewards(inside), Rect2(340, 96, 660, 184), 30.0, "left", 42)
		var done := bought.has(id)
		var b := UiKit.button(card, I18n.t("shop.sold_out"), Rect2(560, 298, 440, 112), 46, "yellow")
		if not done:
			InfoKit.face(b, [["icon_gem", Art.format_price(int(p["gems"]))]], I18n.t("shop.price_gems", {"price": int(p["gems"])}), 54, 74.0)
		b.disabled = done or PlayerData.gems() < int(p["gems"]) or not _can()
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("buy_limited", {"pack": id}), "buy")
			if err == "":
				var got: Dictionary = (AccountService.last_meta.get("reward", {}) as Dictionary).duplicate()
				got["energy"] = int(AccountService.last_meta.get("energy", 0))
				RewardPopup.open(self, got, "", I18n.t("shop.pack_%s" % id)))


# --- 兌換（挑戰券） ---

func _draw_exchange() -> void:
	InfoKit.chips(_box, [["icon_ticket", I18n.t("shop.tickets_have", {"n": PlayerData.tickets()}), UiKit.COLOR_TICKET]], Rect2(40, 0, 480, 76), 46)
	var hall := UiKit.button(_box, "", Rect2(560, -6, 480, 86), 40, "secondary")
	InfoKit.face(hall, [["home_hall", I18n.t("shop.tickets_from")]], I18n.t("shop.tickets_from"), 38, 58.0)
	hall.pressed.connect(func() -> void:
		lobby.show_tab("events")
		lobby._page.sub = "hall"
		lobby._page.refresh())
	var offers: Array = Balance.config()["shop2"]["exchange"]
	for i in offers.size():
		var o: Dictionary = offers[i]
		var rect := Rect2(24 + (i % 3) * 348, 90 + (i / 3) * 450, 336, 440)
		var card := UiKit.panel(_box, rect)
		var title := ""
		var qty := ""
		var owned := false
		if o.has("skin"):
			var sk := String(o["skin"])
			title = I18n.t("skin.%s.name" % sk)
			owned = (PlayerData.character()["skins"] as Array).has(sk)
			var cv := CommanderView.new()
			cv.skin = sk
			cv.position = Vector2(-14, 62)
			cv.size = Vector2(200, 262)
			card.add_child(cv)
			# 右邊一欄：穿戴、收藏加成，一種一行，只放圖和數字
			var info: Dictionary = Balance.config()["skins"][sk]
			var ry := 72.0
			for row in [["character.wear_bonus", "wear"], ["character.own_bonus", "own"]]:
				UiKit.label(card, I18n.t(String(row[0])), Rect2(170, ry, 150, 48), 38, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
				ry += 50.0
				for chip in SkinText.chips(info[String(row[1])], InfoKit.GREEN, false):
					InfoKit.chips(card, [chip], Rect2(168, ry, 164, 44), 40)
					ry += 50.0
		elif o.has("energy"):
			title = I18n.t("reward.name_energy")
			qty = "×%d" % int(o["energy"])
			UiKit.icon(card, "icon_energy", Rect2(78, 40, 180, 180), UiKit.COLOR_ENERGY)
		else:
			var it := String((o["items"] as Dictionary).keys()[0])
			title = I18n.t("item.%s.name" % it)
			UiKit.icon(card, "item_" + it, Rect2(78, 40, 180, 180), SkillDB.rarity_color(String(Balance.item_info(it).get("rarity", "green"))))
		UiKit.label(card, title, Rect2(8, 12, 320, 58) if o.has("skin") else Rect2(8, 256, 320, 70), 42, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		if qty != "":
			InfoKit.big(card, qty, Rect2(120, 186, 180, 64), 50, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		var b := UiKit.button(card, I18n.t("character.owned"), Rect2(20, 334, 296, 98), 42, "primary")
		if not owned:
			InfoKit.face(b, [["icon_ticket", Art.format_price(int(o["tickets"]))]], I18n.t("shop.price_tickets", {"price": int(o["tickets"])}), 50, 66.0)
		b.disabled = owned or PlayerData.tickets() < int(o["tickets"]) or not _can()
		var oid := String(o["id"])
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("exchange", {"offer": oid}), "buy")
			if err == "":
				if o.has("skin"):
					lobby.show_note(I18n.t("shop.bought", {"name": title}), UiKit.COLOR_GOLD)
				else:
					RewardPopup.open(self, {"items": o.get("items", {}), "energy": int(o.get("energy", 0))}))


# --- 儲值（還沒開放） ---

func _draw_topup() -> void:
	var card := UiKit.panel(_box, Rect2(24, 0, 1032, 900))
	InfoKit.big(card, I18n.t("shop.soon"), Rect2(20, 24, 992, 90), 64, UiKit.COLOR_YELLOW)
	var packs := [60, 330, 680, 1280, 3280, 6480]
	for i in packs.size():
		var b := UiKit.button(card, Art.format_number(packs[i]), Rect2(40 + (i % 3) * 324, 140 + (i / 3) * 280, 304, 256), 52, "secondary")
		b.disabled = true
		UiKit.icon(b, "icon_gem", Rect2(82, 24, 140, 140), UiKit.COLOR_GEM)
		UiKit.place(b.get_node("Text"), b, Rect2(0, 166, 304, 76))
	InfoKit.chips(card, [["icon_elite", I18n.t("shop.gems_from"), UiKit.COLOR_GEM]], Rect2(20, 736, 992, 90), 50, "center")
