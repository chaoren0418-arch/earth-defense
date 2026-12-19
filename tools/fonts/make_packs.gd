extends SceneTree
## 把 <來源資料夾>/<語言包>/ 底下的檔案包成 <輸出資料夾>/<語言包>.pck。
## 包內路徑是 res://packs/<語言包>/<檔名>，遊戲用 ProjectSettings.load_resource_pack() 載入。
## 由 tools/fonts/build_fonts.py 呼叫。


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var src_root: String = args[0]
	var out_root: String = args[1]
	for pack in DirAccess.get_directories_at(src_root):
		var packer := PCKPacker.new()
		var out_path := out_root.path_join(pack + ".pck")
		packer.pck_start(out_path)
		for file in DirAccess.get_files_at(src_root.path_join(pack)):
			packer.add_file("res://packs/%s/%s" % [pack, file], src_root.path_join(pack).path_join(file))
		packer.flush()
		print("packed ", out_path)
	quit(0)
