extends SceneTree
## 預先算好每種路線每條鏈的長度，寫到 data/layouts_baked.json（伺服器算最短過關時間用）。
## 用法：godot --headless --script res://tools/bake_layouts.gd
## 加 -- check 只檢查檔案是不是最新的（不一致時結束碼 1）。

const OUT := "res://data/layouts_baked.json"


func _initialize() -> void:
	var check := OS.get_cmdline_user_args().has("check")
	var layouts := Balance.layouts()
	var out := {}
	for name in layouts:
		if String(name).begins_with("_"):
			continue
		var lay: Dictionary = layouts[name]
		var uses_stage := false
		for t in lay["tracks"]:
			if typeof(t.get("rows", 0)) == TYPE_STRING:
				uses_stage = true
		var entry := {}
		for rows in ([5, 6] if uses_stage else [0]):
			var lens: Array = []
			for t in lay["tracks"]:
				var curve := ChainPath.build_track(t, rows)
				lens.append(snappedf(curve.get_baked_length(), 0.1))
			entry[str(rows) if uses_stage else "*"] = lens
		out[name] = entry
	var text := JSON.stringify(out, "  ", true) + "\n"
	if check:
		var current := FileAccess.get_file_as_string(OUT)
		if current != text:
			printerr("layouts_baked.json is out of date: run tools/bake_layouts.gd")
			quit(1)
			return
		print("layouts_baked.json OK")
		quit(0)
		return
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print(text)
	quit(0)
