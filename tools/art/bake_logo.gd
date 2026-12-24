extends SceneTree
## 把遊戲標題 GameLogo 拍成一張透明 PNG（960×540），給 bake_boot_splash.sh 疊到啟動圖上。
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 960x540 --script res://tools/art/bake_logo.gd -- out=/tmp/logo.png

var out := "/tmp/game_logo_layer.png"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	_go.call_deferred()


func _go() -> void:
	root.transparent_bg = true
	root.size = Vector2i(960, 540)
	# 腳本模式下要等自動載入（I18n、Art）好了才能編譯 GameLogo，所以用 load() 在執行時載入
	var logo: Control = load("res://scripts/ui/game_logo.gd").new()
	logo.size = Vector2(960, 540)
	root.add_child(logo)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
