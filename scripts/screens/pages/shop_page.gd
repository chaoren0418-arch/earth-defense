extends LobbyPage
## 商店分頁，五個子分頁：
## 特惠（每天換一組、可花寶石刷新、倒數到換日）、寶箱（抽獎、寶箱等級）、限時禮包（每週一次）、
## 兌換（挑戰券換蛋、寶箱、體力、限定皮膚）、儲值（之後才開放，先只有畫面）。

const SUBS := ["deals", "gacha", "limited", "exchange", "topup"]

var sub := "deals"
var _tabs: Dictionary = {}
var _box: Control
var _timer: Label
var _result := ""


func build() -> void:
	_tabs = sub_tabs(SUBS, 10, _pick, "shop.tab_")
	_box = Control.new()
	_box.position = Vector2(0, 110)
	_box.size = Vector2(1080, 1450)
	add_child(_box)
	_tick()


func _pick(id: String) -> void:
	sub = id
	_result = ""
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
			_timer.text = _timer_text()
		await get_tree().create_timer(1.0).timeout


func _timer_text() -> String:
	var left := Rules.seconds_to_daily_reset(AccountService.now_unix())
	return I18n.t("shop.resets_in", {"time": "%d:%02d:%02d" % [left / 3600, (left / 60) % 60, left % 60]})


func _can() -> bool:
	return not lobby.busy and AccountService.can_progress()


# --- 特惠 ---

func _draw_deals() -> void:
	var day := Rules.today()
	_timer = UiKit.label(_box, _timer_text(), Rect2(40, 0, 600, 50), 28, HORIZONTAL_ALIGNMENT_LEFT, UiKit.COLOR_YELLOW)
	var cost := Meta.shop_refresh_cost(PlayerData.profile, day)
	var rb := UiKit.button(_box, I18n.t("shop.refresh", {"n": cost}) if cost >= 0 else I18n.t("shop.refresh_none"), Rect2(660, -6, 380, 66), 26, "yellow")
	rb.disabled = cost < 0 or PlayerData.gems() < cost or not _can()
	rb.pressed.connect(func() -> void: await lobby.act(func() -> String: return await AccountService.meta("shop_refresh")))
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
		var rect := Rect2(24 + (i % 4) * 260, 70 + (i / 4) * 420, 248, 408)
		_deal_card(rect, o, c["kind"] == "extra")
	UiKit.label(_box, I18n.t("shop.refresh_note"), Rect2(40, 70 + ceili(cards.size() / 4.0) * 420, 1000, 60), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)


func _deal_card(rect: Rect2, o: Dictionary, extra: bool) -> void:
	var card := UiKit.panel(_box, rect)
	var title := ""
	var color := Color.WHITE
	var art := ""
	var item := String(o.get("item", ""))
	if extra:
		match item:
			"energy":
				title = I18n.t("shop.energy_pack", {"n": int(o["amount"])})
				color = UiKit.COLOR_ENERGY
				art = "icon_energy"
			"gear":
				title = I18n.t("shop.gear_pack")
				color = SkillDB.rarity_color("blue")
				art = "item_gear"
			_:
				title = I18n.t("item.%s.name" % item)
				color = SkillDB.rarity_color(String(Balance.item_info(item).get("rarity", "green")))
				art = "item_" + item
	elif item == "gold":
		title = I18n.t("shop.gold_pack", {"gold": Art.format_number(int(o["gold"]))})
		color = UiKit.COLOR_GOLD
		art = "icon_gold"
	elif item != "":
		title = I18n.t("item.%s.name" % item)
		color = SkillDB.rarity_color(String(Balance.item_info(item).get("rarity", "green")))
		art = "item_" + item
	else:
		var w := String(o["weapon"])
		title = I18n.t(WeaponDB.name_key(w)) + " ×" + str(int(o["shards"]))
		color = WeaponDB.rarity_color(w)
		var wi := WeaponIcon.new()
		wi.weapon_id = w
		wi.position = Vector2(54, 50)
		wi.size = Vector2(140, 140)
		card.add_child(wi)
	if art != "":
		UiKit.icon(card, art, Rect2(54, 50, 140, 140), color)
	var disc := float(o.get("discount", 1.0))
	if disc < 0.999:
		var tag := UiKit.label(card, I18n.t("shop.discount", {"n": roundi((1.0 - disc) * 100.0)}), Rect2(0, 4, 130, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER)
		tag.add_theme_constant_override("outline_size", 8)
	UiKit.label(card, title, Rect2(6, 200, 236, 84), 24, HORIZONTAL_ALIGNMENT_CENTER, color, true)
	var left := int(o["limit"]) - int(o.get("bought", 0))
	UiKit.label(card, I18n.t("shop.limit", {"left": left, "limit": int(o["limit"])}), Rect2(6, 286, 236, 34), 19, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	var gems := String(o["currency"]) == "gems"
	var price_key := "shop.price_gems" if gems else "shop.price_gold"
	var b := UiKit.button(card, I18n.t(price_key, {"price": Art.format_number(int(o["price"]))}), Rect2(14, 322, 220, 74), 24, "yellow" if gems else "confirm")
	var wallet := PlayerData.gems() if gems else PlayerData.gold()
	b.disabled = left <= 0 or wallet < int(o["price"]) or not _can()
	if left <= 0:
		UiKit.set_text(b, I18n.t("shop.sold_out"))
	if extra:
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("buy_extra", {"slot": String(o["slot"])}))
			if err == "":
				RewardPopup.open(self, AccountService.last_meta))
	else:
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.buy(String(o["slot"])))
			if err == "" and not AccountService.last_buy.is_empty():
				RewardPopup.open(self, RewardPopup.from_buy(AccountService.last_buy)))


# --- 寶箱抽獎 ---

func _draw_gacha() -> void:
	var g: Dictionary = Balance.config()["shop2"]["gacha"]
	var lv := Meta.gacha_level(PlayerData.profile)
	var levels := Meta.ints(g["levels"])
	var pulls := int(PlayerData.profile.get("shop2", {}).get("pulls", 0))
	var card := UiKit.panel(_box, Rect2(24, 0, 1032, 980))
	UiKit.label(card, I18n.t("shop.gacha_title"), Rect2(20, 14, 992, 70), 48, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	UiKit.icon(card, "item_chest_rare", Rect2(366, 100, 300, 300), Color(0.6, 0.5, 1.0))
	UiKit.label(card, I18n.t("shop.gacha_level", {"n": lv}), Rect2(20, 410, 992, 56), 36, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
	var next_text := I18n.t("shop.gacha_max")
	if lv < levels.size():
		next_text = I18n.t("shop.gacha_next", {"n": levels[lv] - pulls})
	UiKit.label(card, next_text, Rect2(20, 466, 992, 44), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM)
	UiKit.label(card, I18n.t("shop.gacha_desc", {"pct": roundi(float(g["gear_chance"]) * 100.0)}), Rect2(60, 516, 912, 120), 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85), true)
	var one := UiKit.button(card, I18n.t("shop.gacha_one", {"n": int(g["single"])}), Rect2(60, 650, 430, 130), 34, "yellow")
	one.disabled = PlayerData.gems() < int(g["single"]) or not _can()
	one.pressed.connect(_pull.bind(1))
	var ten := UiKit.button(card, I18n.t("shop.gacha_ten", {"n": int(g["ten"])}), Rect2(542, 650, 430, 130), 34, "confirm")
	ten.disabled = PlayerData.gems() < int(g["ten"]) or not _can()
	ten.pressed.connect(_pull.bind(10))
	UiKit.label(card, I18n.t("shop.gacha_ten_note"), Rect2(542, 786, 430, 40), 22, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_DANGER)
	if _result != "":
		UiKit.label(card, _result, Rect2(40, 836, 952, 140), 24, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GOLD, true)


func _pull(count: int) -> void:
	var err: String = await lobby.act(func() -> String: return await AccountService.meta("gacha", {"count": count}), "kill_chest")
	if err != "":
		return
	var got := RewardPopup.from_gacha(AccountService.last_meta.get("results", []))
	_result = reward_text(got)
	refresh()
	RewardPopup.open(self, got, "gacha")


# --- 限時禮包（每週每種一次） ---

func _draw_limited() -> void:
	var day := Rules.today()
	var s: Dictionary = PlayerData.profile.get("shop2", {})
	var bought: Array = s.get("limited", []) if String(s.get("week", "")) == Meta.week_of(day) else []
	UiKit.label(_box, I18n.t("shop.limited_note"), Rect2(40, 0, 1000, 50), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_YELLOW)
	var packs := Meta.limited_offers()
	var colors := [SkillDB.rarity_color("blue"), SkillDB.rarity_color("purple"), SkillDB.rarity_color("gold")]
	for i in packs.size():
		var p: Dictionary = packs[i]
		var id := String(p["id"])
		var card := UiKit.panel(_box, Rect2(24, 60 + i * 300, 1032, 284))
		UiKit.icon(card, "item_pack_" + id, Rect2(20, 30, 220, 220), colors[mini(i, 2)])
		UiKit.label(card, I18n.t("shop.pack_%s" % id), Rect2(260, 14, 740, 60), 38, HORIZONTAL_ALIGNMENT_LEFT, colors[mini(i, 2)])
		var c: Dictionary = p["contents"]
		var parts: Array[String] = []
		if c.has("energy"):
			parts.append(I18n.t("reward.energy", {"n": int(c["energy"])}))
		if c.has("gold_x"):
			var gold := Meta.rnd(Balance.first_clear_gold(maxi(1, PlayerData.highest("normal"))) * float(c["gold_x"]))
			parts.append(I18n.t("lobby.reward_gold", {"gold": Art.format_number(gold)}))
		for it in c.get("items", {}):
			parts.append(I18n.t("mode.item_gained", {"item": I18n.t("item.%s.name" % String(it)), "n": int(c["items"][it])}))
		UiKit.label(card, I18n.t("common.list_separator").join(parts), Rect2(260, 80, 740, 100), 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.9), true)
		var done := bought.has(id)
		var b := UiKit.button(card, I18n.t("shop.sold_out") if done else I18n.t("shop.price_gems", {"price": int(p["gems"])}), Rect2(640, 186, 370, 84), 30, "yellow")
		b.disabled = done or PlayerData.gems() < int(p["gems"]) or not _can()
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("buy_limited", {"pack": id}), "kill_chest")
			if err == "":
				var got: Dictionary = (AccountService.last_meta.get("reward", {}) as Dictionary).duplicate()
				got["energy"] = int(AccountService.last_meta.get("energy", 0))
				RewardPopup.open(self, got, "", I18n.t("shop.bought", {"name": I18n.t("shop.pack_%s" % id)})))


# --- 兌換（挑戰券） ---

func _draw_exchange() -> void:
	UiKit.label(_box, I18n.t("shop.exchange_note", {"n": PlayerData.tickets()}), Rect2(40, 0, 1000, 80), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TICKET, true)
	var offers: Array = Balance.config()["shop2"]["exchange"]
	for i in offers.size():
		var o: Dictionary = offers[i]
		var rect := Rect2(24 + (i % 3) * 348, 90 + (i / 3) * 450, 336, 440)
		var card := UiKit.panel(_box, rect)
		var title := ""
		var owned := false
		if o.has("skin"):
			var sk := String(o["skin"])
			title = I18n.t("skin.%s.name" % sk)
			owned = (PlayerData.character()["skins"] as Array).has(sk)
			var cv := CommanderView.new()
			cv.skin = sk
			cv.position = Vector2(48, 20)
			cv.size = Vector2(240, 230)
			card.add_child(cv)
		elif o.has("energy"):
			title = I18n.t("reward.energy", {"n": int(o["energy"])})
			UiKit.icon(card, "icon_energy", Rect2(78, 40, 180, 180), UiKit.COLOR_ENERGY)
		else:
			var it := String((o["items"] as Dictionary).keys()[0])
			title = I18n.t("item.%s.name" % it)
			UiKit.icon(card, "item_" + it, Rect2(78, 40, 180, 180), SkillDB.rarity_color(String(Balance.item_info(it).get("rarity", "green"))))
		UiKit.label(card, title, Rect2(8, 256, 320, 90), 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
		var b := UiKit.button(card, I18n.t("character.owned") if owned else I18n.t("shop.price_tickets", {"price": int(o["tickets"])}), Rect2(20, 360, 296, 80), 28, "primary")
		b.disabled = owned or PlayerData.tickets() < int(o["tickets"]) or not _can()
		var oid := String(o["id"])
		b.pressed.connect(func() -> void:
			var err: String = await lobby.act(func() -> String: return await AccountService.meta("exchange", {"offer": oid}), "weapon_get")
			if err == "":
				if o.has("skin"):
					lobby.show_note(I18n.t("shop.bought", {"name": title}), UiKit.COLOR_GOLD)
				else:
					RewardPopup.open(self, {"items": o.get("items", {}), "energy": int(o.get("energy", 0))}))


# --- 儲值（還沒開放） ---

func _draw_topup() -> void:
	var card := UiKit.panel(_box, Rect2(24, 0, 1032, 760))
	UiKit.label(card, I18n.t("shop.topup"), Rect2(20, 20, 992, 70), 44, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_GEM)
	var packs := [60, 330, 680, 1280, 3280, 6480]
	for i in packs.size():
		var b := UiKit.button(card, I18n.t("lobby.gems", {"gems": Art.format_number(packs[i])}), Rect2(40 + (i % 3) * 324, 110 + (i / 3) * 230, 304, 210), 30, "secondary")
		b.disabled = true
		UiKit.icon(b, "icon_gem", Rect2(102, 20, 100, 100), UiKit.COLOR_GEM)
		var t := b.get_node("Text") as Label
		UiKit.place(t, b, Rect2(0, 130, 304, 60))
	UiKit.label(card, I18n.t("shop.gems_note"), Rect2(40, 590, 952, 150), 26, HORIZONTAL_ALIGNMENT_CENTER, UiKit.COLOR_TEXT_DIM, true)
