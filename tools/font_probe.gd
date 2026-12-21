extends SceneTree
## 字型效果比較圖（改字體時用）：xvfb-run godot --path . --script res://tools/font_probe.gd -- out=檔案.png

func _initialize() -> void:
	_run.call_deferred()

func _style(l: Label, font: Font, fs: int, grad: bool, outline: int) -> void:
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0.22, 0.08, 0.03))
	l.add_theme_color_override("font_shadow_color", Color(0.1, 0.03, 0.0, 0.9))
	l.add_theme_constant_override("shadow_offset_y", 7)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_outline_size", outline)
	if grad:
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/ui/title_gradient.gdshader")
		m.set_shader_parameter("height", 190.0)
		m.set_shader_parameter("top_pad", 0.12)
		l.material = m

func _run() -> void:
	var out := "/tmp/font_probe.png"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("out="):
			out = String(a).substr(4)
	var bg := ColorRect.new()
	bg.color = Color(0.55, 0.45, 0.7)
	bg.size = Vector2(1080, 1920)
	root.add_child(bg)
	var rounded := load("res://i18n/fonts/ui_rounded.woff2") as FontFile
	var title := load("res://i18n/fonts/ui_title.woff2") as FontFile
	var mplus := (load("res://i18n/fonts/_probe_mplus.woff2") as FontFile).duplicate() as FontFile
	var emb := FontVariation.new()
	emb.base_font = rounded
	emb.variation_embolden = 0.75
	mplus.fallbacks = [emb] as Array[Font]
	var texts := ["開始戰鬥", "寶匣妖 獎勵"]
	var variants := [["1 粉圓加粗", emb], ["2 M+圓體Black（缺字用粉圓加粗）", mplus], ["3 昭源黑體Black", title]]
	var y := 10.0
	for v in variants:
		var cap := Label.new()
		cap.text = String(v[0])
		cap.position = Vector2(20, y)
		cap.add_theme_font_override("font", rounded)
		cap.add_theme_font_size_override("font_size", 30)
		root.add_child(cap)
		y += 46
		for t in texts:
			var l := Label.new()
			l.text = t
			l.position = Vector2(30, y)
			l.size = Vector2(1040, 190)
			_style(l, v[1], 150, true, 34)
			root.add_child(l)
			y += 200
		y += 12
	for i in 10:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
