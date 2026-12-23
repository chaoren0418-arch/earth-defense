extends SceneTree
## 讀取畫面截圖：xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/loading_probe.gd -- out=/tmp/x
## 拍三張：進戰鬥（第 61 關）、回大廳、回登入。

var out := "/tmp/loading_shots"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	_go.call_deferred()


func _go() -> void:
	root.size = Vector2i(1080, 1920)
	for job in [["battle", {"stage": 61, "difficulty": "normal"}, "loading_stage61"], ["lobby", {}, "loading_lobby"], ["login", {}, "loading_login"]]:
		var s = load("res://scripts/ui/loading_screen.gd").new()
		s.setup(String(job[0]), job[1])
		var layer := CanvasLayer.new()
		root.add_child(layer)
		layer.add_child(s)
		for i in 50:
			await process_frame
		root.get_texture().get_image().save_png(out + "/" + String(job[2]) + ".png")
		layer.queue_free()
		await process_frame
	quit()
