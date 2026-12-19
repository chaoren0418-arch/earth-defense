extends SceneTree
## 每日任務、成就、七日登入的規則比對：讀一串事件（JSON），用遊戲端規則依序套用到一份新存檔，
## 每一步把結果和存檔裡相關的欄位輸出成 JSON，給 server/tests/test_progression_parity.py 比對伺服器端。
## 用法：godot --headless --script res://tests/progression_dump.gd -- <事件檔> <輸出路徑>

const FIELDS := ["gold", "gems", "items", "stats", "daily", "achievements", "login", "progress", "turret_level"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var steps = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var p: Dictionary = Rules.default_profile()
	p["player_id"] = "parity"
	p["gold"] = 1000000
	var out: Array = []
	for st in steps:
		var r = null
		match String(st["op"]):
			"battle":
				r = Rules.apply_battle(p, int(st["stage"]), String(st["difficulty"]), bool(st["cleared"]), String(st["weapon"]), int(st["kills"]), String(st["day"]))
			"challenge":
				r = Rules.apply_challenge(p, String(st["day"]), bool(st["cleared"]), int(st["kills"]), String(st["now_day"]))
			"upgrade":
				r = Rules.upgrade_turret(p)
			"progress":
				p["progress"][String(st["difficulty"])] = int(st["stage"])
			"claim_daily":
				r = Progression.claim_daily(p, String(st["id"]), String(st["day"]), bool(st["online"]))
			"claim_bonus":
				r = Progression.claim_bonus(p, String(st["day"]), bool(st["online"]))
			"claim_achievement":
				r = Progression.claim_achievement(p, String(st["id"]), bool(st["online"]))
			"claim_login":
				r = Progression.claim_login(p, String(st["day"]))
			"view":
				r = Progression.view(p, String(st["day"]), bool(st["online"]))
		var snap := {}
		for k in FIELDS:
			var v = p.get(k)
			snap[k] = v.duplicate(true) if typeof(v) == TYPE_DICTIONARY else v
		out.append({"result": r.duplicate(true) if typeof(r) == TYPE_DICTIONARY else r, "profile": snap})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)
