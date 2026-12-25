extends SceneTree
## 養成規則（Meta）比對：讀一串事件（JSON），用遊戲端規則依序套用到一份新存檔，
## 每一步輸出結果和存檔，給 server/tests/test_meta_parity.py 比對伺服器端。
## 用法：godot --headless --script res://tests/meta_dump.gd -- <事件檔> <輸出路徑>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var steps = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var p: Dictionary = Rules.default_profile()
	p["player_id"] = "parity"
	p["gold"] = 5000000
	p["gems"] = 20000
	var rng := DetRng.new(20261219)
	var out: Array = []
	for st in steps:
		var r = null
		var now := int(st.get("now", 0))
		var day := String(st.get("day", "20261219"))
		match String(st["op"]):
			"meta":
				r = Meta.dispatch(p, String(st["action"]), st.get("args", {}), now, day, rng)
			"battle":
				r = Rules.apply_battle(p, int(st["stage"]), String(st["difficulty"]), bool(st["cleared"]), String(st["weapon"]), int(st["kills"]), day, now)
			"progress":
				p["progress"]["normal"] = int(st["stage"])
			"items":
				Rules.add_items(p, st["items"])
			"tickets":
				p["tickets"] = int(st["n"])
			"spend":
				r = Meta.energy_spend(p, now, int(st["n"]))
			"energy":
				r = {"now": Meta.energy_now(p, now), "next": Meta.energy_next_seconds(p, now)}
			"dungeon":
				r = Meta.apply_dungeon(p, String(st["id"]), int(st["percent"]), day, rng)
			"hall":
				r = Meta.apply_hall(p, String(st["tier"]), int(st["percent"]), Meta.week_of(day))
			"revive_price":
				r = {"list": [1, 5, 6, 10, 37, 50, 51, 100, 101, 150, 151, 200].map(func(s): return ["normal", "hard", "hell"].map(func(d): return [0, 1, 2, 3].map(func(k): return Meta.revive_price(s, d, k))))}
			"revive_pay":
				r = Meta.revive_pay(p, String(st["battle"]), int(st["stage"]), String(st["difficulty"]), int(st["n"]))
			"revive_done":
				Meta.revive_done(p, String(st["battle"]), int(st["k"]))
			"revive_settle":
				r = Meta.revive_settle(p, String(st["battle"]), int(st["used"]))
			"revive_refund":
				r = Meta.revive_refund(p)
			"train":
				r = {"error": Rules.upgrade_turret(p, int(st["count"]))}
				p.erase("daily")
				p.erase("stats")
			"legacy":
				p["character"].erase("train_v")
				p["character"]["crit"] = int(st["crit"])
				p["character"]["haste"] = int(st["haste"])
				p["progress"]["normal"] = int(st.get("progress", p["progress"]["normal"]))
			"own":
				if not p["character"]["skins"].has(String(st["skin"])):
					p["character"]["skins"].append(String(st["skin"]))
			"wallet":
				p["gold"] = int(st["gold"])
				p["gems"] = int(st["gems"])
			"bonus":
				r = {"bonus": Meta.battle_bonus(p), "pets": Meta.battle_pets(p), "subs": Meta.battle_subs(p)}
			"offers":
				r = {"extra": Meta.extra_offers(p, day), "key": Meta.shop_key(p, day), "week": Meta.week_of(day),
					"preview": Meta.dungeon_reward_preview(p, "gold"), "chest": Meta.stage_chest_reward(int(st.get("stage", 10)), 100),
					"biome": Meta.biome(int(st.get("stage", 10))), "hall": Meta.hall_params(p, "t2", Meta.week_of(day))["hps"].slice(0, 5),
					"dparams": Meta.dungeon_params(p, "gear")["hps"].slice(0, 5),
					"dkinds": Meta.dungeon_params(p, "gear")["kinds"].slice(0, 30), "dshard": Meta.dungeon_params(p, "shard")["mechanics"],
					"dspeed": snappedf(float(Meta.dungeon_params(p, "gold")["speed"]), 0.001)}
		out.append({"result": r.duplicate(true) if typeof(r) == TYPE_DICTIONARY else r, "profile": p.duplicate(true)})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)
