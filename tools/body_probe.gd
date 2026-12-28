extends SceneTree
## 頭＋身體對照圖（REN 12/23：身體節點要跟鏈頭的妖怪一致）：每隻妖怪一格，走兩個 90 度彎，前面是頭（一般怪的鏈頭、章節關主、
## 副本關主、討伐巨獸），後面接自己的圓形身體節點；最後一張是特殊節點（鐵甲、護盾、分裂、迷你）疊在幾種身體上。
##   xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/body_probe.gd -- out=資料夾

const CELL := preload("res://scenes/chain_cell.tscn")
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
		out.append({"label": "monster.%s.name" % id, "stage": int(b["from"]) + 2, "kind": "normal", "body": "chain_node_" + id})
	var bosses: Array = Balance.config()["bestiary"]["bosses"]
	for i in bosses.size():
		var id := String(bosses[i]["id"])
		out.append({"label": "monster.%s.name" % id, "stage": i * 10 + 10, "kind": "boss", "body": "chain_node_" + id})
	for d in ["gold", "shard", "egg", "gear"]:
		out.append({"label": "dungeon.%s.name" % d, "stage": 60, "kind": "boss", "boss_art": "dungeon_boss_" + d, "body": "chain_node_dungeon_" + d})
	for r in Balance.raid_config()["bosses"]:
		var id := String(r["id"])
		out.append({"label": "raid.boss.%s.name" % id, "stage": 60, "kind": "boss", "boss_art": "raid_boss_" + id, "radius": float(Balance.raid_config()["boss_radius"]), "body": "chain_node_raid_" + id})
	return out


## 一條小路線：左轉、往上、再往右（兩個 90 度彎），頭在最前面。座標是相對每一格的左上角。
const LANE := [[530, 452], [105, 452], [105, 190], [330, 190]]


func _dragon(parent: Node, at: Vector2, kinds: Array, stage: int, body: String, e := {}) -> void:
	var pts: Array = []
	for p in LANE:
		pts.append([float(p[0]) + at.x, float(p[1]) + at.y])
	var curve := ChainPath.build_track({"shape": "points", "points": pts, "radius": 70}, 5)
	var len_px := curve.get_baked_length()
	var cells: Array = []
	# 從尾巴往頭畫：靠鏈頭的在上面
	for j in range(kinds.size() - 1, -1, -1):
		var c := CELL.instantiate() as ChainCell
		c.setup(12345, String(kinds[j]), 0.0, 0.5)
		c.apply_theme(stage)
		if body != "" and Art.texture(body):
			c.body_art = body
		c.seg_len = 104.0 * 1.5
		c.path = curve
		c.vis_d = len_px - 156.0 * j
		if c.vis_d < 0.0:
			c.free()
			continue
		c.position = curve.sample_baked(c.vis_d)
		c.facing = (curve.sample_baked(c.vis_d) - curve.sample_baked(maxf(0.0, c.vis_d - 10.0))).angle()
		c.labels_by_chain = true
		c.is_head = j == 0
		if j == 0 and e.has("boss_art"):
			c.boss_art = String(e["boss_art"])
		if j == 0 and e.has("radius"):
			c.radius = float(e["radius"])
		parent.add_child(c)
		c.set_on_path(true)
		c.visible = true
		cells.append(c)
	var labels := Node2D.new()
	labels.z_index = 2
	labels.draw.connect(func() -> void:
		for c in cells:
			c.draw_label(labels, c.position))
	parent.add_child(labels)


func _page(bg_color: Color) -> Node2D:
	var holder := Node2D.new()
	root.add_child(holder)
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.size = Vector2(1080, 1920)
	holder.add_child(bg)
	return holder


func _shoot(holder: Node, file: String) -> void:
	for i in 6:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, file])
	holder.queue_free()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var i18n = root.get_node("I18n")
	var list := _entries()
	var per := 6
	var page := 0
	while page * per < list.size():
		var holder := _page(Color(0.27, 0.33, 0.24))
		for k in range(page * per, mini(list.size(), page * per + per)):
			var e: Dictionary = list[k]
			var i := k - page * per
			var at := Vector2(i % 2 * 540, i / 2 * 630 + 40)
			_dragon(holder, at, [e["kind"], "normal", "normal", "normal", "normal", "normal"], int(e["stage"]), String(e["body"]), e)
			var name_l := Label.new()
			name_l.text = i18n.t(String(e["label"]))
			name_l.position = at + Vector2(20, -30)
			name_l.z_index = 3
			name_l.add_theme_font_size_override("font_size", 30)
			name_l.add_theme_color_override("font_outline_color", Color.BLACK)
			name_l.add_theme_constant_override("outline_size", 8)
			holder.add_child(name_l)
		page += 1
		await _shoot(holder, "body_%d" % page)
	# 特殊節點：鐵甲、護盾、分裂、小怪、寶箱疊在 6 種身體上
	var holder2 := _page(Color(0.27, 0.33, 0.24))
	var bodies := ["tanuki", "nian_lion", "dungeon_gold", "raid_cloud_whale", "kappa", "poltergeist"]
	for bi in bodies.size():
		_dragon(holder2, Vector2(bi % 2 * 540, bi / 2 * 630 + 40), ["normal", "armored", "shielded", "splitter", "mini", "chest"] if bi % 2 == 0 else ["normal", "chest", "mini", "mini", "armored", "shielded"], 30, "chain_node_" + String(bodies[bi]))
	await _shoot(holder2, "body_special")
	quit()
