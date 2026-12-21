extends SceneTree
## 字型效果比較圖（改字體時用）：xvfb-run godot --path . --script res://tools/font_probe.gd -- out=檔案.png

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "/tmp/font_probe.png"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("out="):
			out = String(a).substr(4)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.4, 0.3)
	bg.size = Vector2(1080, 1920)
	root.add_child(bg)
	var rounded := load("res://i18n/fonts/ui_rounded.woff2") as FontFile
	var title := load("res://i18n/fonts/ui_title.woff2") as FontFile
	var emb := FontVariation.new()
	emb.base_font = rounded
	emb.variation_embolden = 1.1
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/ui/title_gradient.gdshader")
	var texts := ["第 64 關．千觸海魔來襲", "開始戰鬥", "寶箱開啟！選一張卡", "疾風獵弓 Lv.5"]
	var variants := [["A 現在", rounded, false, 12], ["B 圓體加粗＋漸層", emb, true, 16], ["C 黑體 Black＋漸層", title, true, 16]]
	var y := 20.0
	for v in variants:
		var cap := Label.new()
		cap.text = String(v[0])
		cap.position = Vector2(20, y)
		cap.add_theme_font_override("font", rounded)
		cap.add_theme_font_size_override("font_size", 28)
		root.add_child(cap)
		y += 44
		for t in texts:
			var l := Label.new()
			l.text = t
			l.position = Vector2(40, y)
			l.size = Vector2(1000, 90)
			l.add_theme_font_override("font", v[1])
			l.add_theme_font_size_override("font_size", 64)
			l.add_theme_constant_override("outline_size", int(v[3]))
			l.add_theme_color_override("font_outline_color", Color(0.18, 0.08, 0.02))
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
			l.add_theme_constant_override("shadow_offset_y", 6)
			l.add_theme_constant_override("shadow_offset_x", 0)
			l.add_theme_constant_override("shadow_outline_size", int(v[3]))
			if v[2]:
				var m := mat.duplicate() as ShaderMaterial
				m.set_shader_parameter("height", 90.0)
				l.material = m
			root.add_child(l)
			y += 96
		y += 20
	for i in 10:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
