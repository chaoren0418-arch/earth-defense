extends RefCounted
## 列出畫面上看得到的文字（實際字級含縮放）和圖示，給 ui_tour.gd 用。
static func dump(root: Node, path: String) -> void:
	var out: Array = []
	var icons: Array = []
	_walk(root, out, icons, 0.0)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"labels": out, "icons": icons}))
	f.close()

static func _walk(n: Node, out: Array, icons: Array, _z: float) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	if n is Control:
		var c := n as Control
		var r := c.get_global_rect()
		if c.mouse_filter == Control.MOUSE_FILTER_STOP and r.size.x >= 1000 and r.size.y >= 1700:
			for o in out: o["covered"] = true
			for o in icons: o["covered"] = true
		if n is Label and (n as Label).text.strip_edges() != "" and c.modulate.a > 0.05:
			var l := n as Label
			out.append({"t": l.text, "base": l.get_theme_font_size("font_size"), "fs": l.get_rendered_font_size() * l.get_global_transform().get_scale().x,
				"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "lines": l.get_line_count(), "vis": l.get_visible_line_count(),
				"btn": l.get_parent() is Button, "covered": false})
		elif n is Button and (n as Button).text != "":
			out.append({"t": (n as Button).text, "base": c.get_theme_font_size("font_size"), "fs": c.get_theme_font_size("font_size"),
				"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "lines": 1, "vis": 1, "btn": true, "covered": false})
		elif n is IconView:
			icons.append({"id": (n as IconView).art_id, "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "covered": false})
	for ch in n.get_children():
		_walk(ch, out, icons, _z)
