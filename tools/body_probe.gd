extends SceneTree
## 頭＋身體對照圖（REN 12/23：身體節點要跟鏈頭的妖怪一致）：每隻妖怪一列，左邊是頭（一般怪的鏈頭、章節關主、
## 副本關主、討伐巨獸），後面接 3 隻身體節點；最後一張是特殊節點（鐵甲、護盾、分裂、迷你）疊在幾種身體上。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/body_probe.gd -- out=資料夾

const CELL := preload("res://scenes/chain_cell.tscn")
const ROW_H := 300.0
var _out := "/tmp/body_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("out="):
			_out = String(a).substr(4)
	_run.call_deferred()


func _entries() -> Array:
	var out: Array = []
	var biomes: Array = Balance.config()["biomes"]
	var normals: Dictionary = Balance.config()["bestiary"]["normal_by_biome"]
	for b in biomes:
		var id := String(normals[String(b["id"])]["id"])
		out.append({"label": "monster.%s.name" % id, "stage": int(b["from"]) + 2, "kind": "normal", "body": "chain_seg_" + id})
	var bosses: Array = Balance.config()["bestiary"]["bosses"]
	for i in bosses.size():
		var id := String(bosses[i]["id"])
		out.append({"label": "monster.%s.name" % id, "stage": i * 10 + 10, "kind": "boss", "body": "chain_seg_" + id})
	for d in ["gold", "shard", "egg", "gear"]:
		out.append({"label": "dungeon.%s.name" % d, "stage": 60, "kind": "boss", "boss_art": "dungeon_boss_" + d, "body": "chain_seg_dungeon_" + d})
	for r in Balance.raid_config()["bosses"]:
		var id := String(r["id"])
		out.append({"label": "raid.boss.%s.name" % id, "stage": 60, "kind": "boss", "boss_art": "raid_boss_" + id, "radius": float(Balance.raid_config()["boss_radius"]), "body": "chain_seg_raid_" + id})
	return out


func _cell(parent: Node, pos: Vector2, kind: String, stage: int, body: String) -> ChainCell:
	var c := CELL.instantiate() as ChainCell
	c.setup(12345, kind, 0.0, 0.5)
	c.apply_theme(stage)
	if body != "" and Art.texture(body):
		c.body_art = body
	c.seg_len = 104.0 * 1.5
	c.position = pos
	c.facing = PI
	parent.add_child(c)
	c.set_on_path(true)
	c.visible = true
	return c


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var i18n = root.get_node("I18n")
	var list := _entries()
	var per := 6
	var page := 0
	while page * per < list.size():
		var holder := Node2D.new()
		root.add_child(holder)
		var bg := ColorRect.new()
		bg.color = Color(0.16, 0.2, 0.15)
		bg.size = Vector2(1080, 1920)
		holder.add_child(bg)
		for k in range(page * per, mini(list.size(), page * per + per)):
			var e: Dictionary = list[k]
			var y := 190.0 + (k - page * per) * ROW_H
			var name_l := Label.new()
			name_l.text = i18n.t(String(e["label"]))
			name_l.position = Vector2(400, y - 140)
			name_l.add_theme_font_size_override("font_size", 30)
			name_l.add_theme_color_override("font_outline_color", Color.BLACK)
			name_l.add_theme_constant_override("outline_size", 8)
			holder.add_child(name_l)
			# 身體從後往前畫（後面的先畫，頭最後畫在最上面）
			for j in range(3, 0, -1):
				_cell(holder, Vector2(250 + j * 156, y), "normal", int(e["stage"]), String(e["body"]))
			var head := _cell(holder, Vector2(190, y), String(e["kind"]), int(e["stage"]), String(e["body"]))
			head.is_head = true
			if e.has("boss_art"):
				head.boss_art = String(e["boss_art"])
			if e.has("radius"):
				head.radius = float(e["radius"])
		for i in 20:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/body_%d.png" % [_out, page + 1])
		holder.queue_free()
		page += 1
	# 特殊節點：鐵甲、護盾、分裂、迷你疊在 4 種身體上
	var holder2 := Node2D.new()
	root.add_child(holder2)
	var bg2 := ColorRect.new()
	bg2.color = Color(0.16, 0.2, 0.15)
	bg2.size = Vector2(1080, 1920)
	holder2.add_child(bg2)
	var bodies := ["chain_seg_tanuki", "chain_seg_nian_lion", "chain_seg_dungeon_gold", "chain_seg_raid_cloud_whale", "chain_seg_kappa", "chain_seg_poltergeist"]
	var kinds := ["normal", "armored", "shielded", "splitter", "mini"]
	for bi in bodies.size():
		for ki in kinds.size():
			_cell(holder2, Vector2(130 + ki * 200, 200 + bi * 280), String(kinds[ki]), 30, String(bodies[bi]))
	for i in 20:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s/body_special.png" % _out)
	quit()
