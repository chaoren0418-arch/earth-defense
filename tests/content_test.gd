extends SceneTree
## 0.13.10：REN 2027-01-01 試玩回饋的兩件事，以後改資料時不能跑掉。
##   1. 每一關的妖怪：200 關都有名單、名字、圖；相鄰的關一定不同，同一隻至少隔 20 關。
##   2. 三選一卡片：每把武器 × 每張可能出現的卡 × 每一級，標題、說明、數字都要有，而且選了之後數字一定變大。
##   godot --headless --script res://tests/content_test.gd

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _run() -> void:
	var i18n = root.get_node("I18n")
	i18n.set_locale("zh_TW")
	_monsters(i18n)
	_cards(i18n)
	print("內容測試：", "通過" if fails == 0 else "失敗 %d 項" % fails)
	quit(0 if fails == 0 else 1)


func _monsters(i18n) -> void:
	var d := Balance.stage_monsters()
	check((d["stages"] as Array).size() == 200 and (d["stand_in"] as Array).size() == 200, "名單要有 200 關")
	var seen := {}
	var last := {}
	for s in range(1, 201):
		var boss := Balance.has_boss(s)
		var own := String(d["stages"][s - 1])
		check((own == "") == boss, "第 %d 關：關主關不填，其他都要填" % s)
		if own != "":
			check(not seen.has(own), "第 %d 關的妖怪 %s 重複" % [s, own])
			seen[own] = true
			var key := "monster.%s.name" % own
			check(i18n.t(key) != key, "缺名字 " + key)
			check((d["tint"] as Dictionary).has(own), "缺代表色 " + own)
		for kind in ["normal", "boss"]:
			var id := String(Balance.monster_theme(s, kind)["id"])
			check(Art.texture("monster_" + id) != null and Art.texture("chain_node_" + id) != null, "第 %d 關 %s 缺圖" % [s, id])
		var lead := String(Balance.monster_theme(s, "boss" if boss else "normal")["id"])
		check(s - int(last.get(lead, -99)) >= 20, "第 %d 關 %s 和上次只隔 %d 關" % [s, lead, s - int(last.get(lead, -99))])
		last[lead] = s


func _cards(i18n) -> void:
	var n := 0
	# 自動載入的 I18n 要等開始跑才有，所以這裡才讀腳本
	var picker: GDScript = load("res://scripts/ui/card_picker.gd")
	for w in WeaponDB.ORDER:
		# REN：「有的顯示星號…看不懂」。暈眩圖是三顆星星，放在卡上會被當成等級
		check(WeaponPoints.card_icon(w) != "status_stun", "%s 的卡片圖示是星星" % w)
		for id in SkillDB.SKILLS.keys() + [SkillDB.signature_for(w)]:
			if not SkillDB.applies(String(id), w):
				continue
			var total := 0.0
			for lv in SkillDB.max_level(String(id)):
				var f: Dictionary = picker.face_info(String(id), "green", w, lv, total)
				total += SkillDB.value_of(String(id), "green")
				n += 1
				for k in ["title", "say", "from", "to"]:
					var t := String(f[k])
					check(t != "" and not t.contains("card.") and not t.contains("{"), "%s %s 第 %d 級：%s＝%s" % [w, id, lv + 1, k, t])
				check(_num(String(f["to"])) > _num(String(f["from"])), "%s %s 第 %d 級：選了數字沒變大 %s → %s" % [w, id, lv + 1, f["from"], f["to"]])
				for line in String(f["say"]).split("\n"):
					check(line.length() <= 9, "%s %s 說明太長：%s" % [w, id, line])
				check(String(f["title"]).length() <= 7, "%s %s 標題太長：%s" % [w, id, f["title"]])
	print("檢查了 %d 張卡面" % n)


func _num(t: String) -> float:
	return t.replace("%", "").strip_edges().split(" ")[0].to_float()
