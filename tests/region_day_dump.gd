extends SceneTree
## 印出遊戲端 Rules 在各種每日重置時間下的日期與倒數，給 server/tests/test_regions.py 和伺服器比對。

func _init() -> void:
	var out := []
	for off in [0.0, 8.0, -5.0, 1.0, 9.5]:
		Rules.day_offset_hours = off
		for t in [1797724800, 1797724800 - 8 * 3600 - 1, 1797724800 - 8 * 3600, 1797724800 + 4 * 3600, 1797724800 + 86399, 1798000000]:
			out.append({"off": off, "t": t, "day": Rules.day_at(t), "daily": Rules.seconds_to_daily_reset(t), "weekly": Rules.seconds_to_weekly_reset(t)})
	print("REGION_DAYS " + JSON.stringify(out))
	quit()
