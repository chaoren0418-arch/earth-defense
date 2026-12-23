extends SceneTree
## 武器招式圖檢查（第十一批 wfx_*）：把 12 種招式特效排成 4×3 格，停在播放中途拍一張。
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1080x1920 --script res://tools/wfx_probe.gd -- out=/tmp/x

var out := "/tmp/wfx_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	_go.call_deferred()


func _cell(i: int) -> Vector2:
	return Vector2(150 + (i % 3) * 270, 260 + (i / 3) * 460)


func _label(text: String, at: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.position = at + Vector2(-160, 170)
	l.size = Vector2(320, 40)
	l.position.x += 0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	root.add_child(l)


func _go() -> void:
	root.size = Vector2i(1080, 1920)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.16, 0.12)
	bg.size = Vector2(1080, 1920)
	root.add_child(bg)
	var i := 0
	for job in [["wfx_quickdraw", "居合太刀", 0.32], ["wfx_sever", "斬鐵神刀", 0.4], ["wfx_lash", "九節龍鞭", 0.36]]:
		var s := SlashFx.new()
		s.sheet_id = job[0]
		s.sheet_duration = job[2]
		s.size = 110.0
		s.position = _cell(i)
		root.add_child(s)
		s._t = job[2] * 0.4
		s.set_process(false)
		_label(job[1], _cell(i))
		i += 1
	for job in [["wfx_shock", "奔雷劍", 170.0], ["wfx_corona", "金烏法杖", 300.0], ["wfx_shockwave", "鎮海神杵", 330.0], ["wfx_glacier", "永凍神槍", 330.0]]:
		var f := SheetFx.spawn(root, job[0], _cell(i), job[2], 0.5)
		f._t = 0.2
		f.set_process(false)
		f.queue_redraw()
		_label(job[1], _cell(i))
		i += 1
	var cloud = load("res://scripts/fx/thunder_cloud.gd").new()
	cloud.position = _cell(i)
	cloud._t = 0.5
	root.add_child(cloud)
	cloud.set_physics_process(false)
	_label("雷雲法杖", _cell(i))
	i += 1
	# 龍捲風要有鏈才會留著，這裡直接畫它用的圖
	var tor := SheetFx.spawn(root, "wfx_tornado", _cell(i) + Vector2(0, 20), 170.0, 0.4)
	tor._t = 0.1
	tor.set_process(false)
	_label("風神戟", _cell(i))
	i += 1
	var z = load("res://scripts/fx/zone.gd").new()
	z.style = "wall"
	z.radius = 150.0
	z.position = _cell(i)
	z._t = 0.6
	z.set_physics_process(false)
	root.add_child(z)
	_label("冰川長戟", _cell(i))
	i += 1
	var ob := OrbitalBeam.new()
	ob.position = Vector2(960, 1600)
	ob.width = 70.0
	ob._t = 0.5
	ob.set_physics_process(false)
	root.add_child(ob)
	_label("雷霆神錘", Vector2(900, 1450))
	for k in 6:
		await process_frame
	root.get_texture().get_image().save_png(out + "/wfx_grid.png")
	quit()
