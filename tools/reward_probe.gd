extends SceneTree
## 獲得彈窗截圖：xvfb-run godot --path . --rendering-driver opengl3 --resolution 1080x1920 --script res://tools/reward_probe.gd -- out=/tmp/x
## 每種開場拍幾張（開場中、彈出中、播完）。

var out := "/tmp/reward_shots"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	_go.call_deferred()


func _go() -> void:
	root.size = Vector2i(1080, 1920)
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.3, 0.5)
	bg.size = Vector2(1080, 1920)
	root.add_child(bg)
	var jobs := [
		["chest_epic", {"gold": 12500, "shards": {"iaido": 6, "arc": 3}, "new_weapons": ["iaido"]}, [0.5, 1.0, 1.3, 3.5]],
		["egg_rare", {"pet": "flame_dog"}, [0.7, 1.15, 3.0]],
		["gacha", {"gold": 30000, "shards": {"orbital": 2, "arc": 5, "whip": 3}, "gear": [{"slot": "helmet", "rarity": "purple"}, {"slot": "boots", "rarity": "blue"}], "items": {"chest_rare": 2, "egg_common": 1}, "gems": 40}, [0.6, 3.5]],
		["", {"energy": 30, "items": {"egg_common": 1}}, [2.0]],
	]
	for j in jobs:
		var p := RewardPopup.open(bg, j[1], String(j[0]), "孵出新寵物：火焰犬！" if String(j[0]).begins_with("egg") else "")
		var t := 0.0
		for at in j[2]:
			while t < float(at):
				await process_frame
				t += 1.0 / 60.0
			root.get_texture().get_image().save_png("%s/%s_%.1f.png" % [out, String(j[0]) if j[0] != "" else "plain", float(at)])
		p.closed.emit()
		p.queue_free()
		for i in 3:
			await process_frame
	# 按鈕狀態：一般、按下（圖）、不能按、可領取（光框＋反光）、紅點、鎖
	var y := 300.0
	for style in ["confirm", "yellow", "primary"]:
		var b := UiKit.button(bg, "領取", Rect2(120, y, 300, 110), 36, style)
		var b2 := UiKit.button(bg, "按下", Rect2(460, y, 300, 110), 36, style)
		b2.add_theme_stylebox_override("normal", b2.get_theme_stylebox("pressed"))
		var b3 := UiKit.button(bg, "不能按", Rect2(800, y, 220, 110), 30, style)
		b3.disabled = true
		if style == "yellow":
			UiKit.set_claimable(b, true)
		var d := UiKit.badge(b, Rect2(260, -14, 50, 50))
		d.count = 3
		y += 200.0
	UiKit.lock_icon(bg, Rect2(480, 1000, 120, 120))
	for i in 100:
		await process_frame
	root.get_texture().get_image().save_png(out + "/buttons.png")
	quit()
