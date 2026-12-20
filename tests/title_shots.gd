extends SceneTree
## 시작 화면 배경마다 한 장씩 찍는다: user://title_<이름>.png
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	for i in 5:
		await process_frame
	var main = current_scene
	for bg in Art.pool("ui", "title_bg"):
		main._show_title(bg)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var path = "user://title_%s" % bg.get_file()
		root.get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
	quit()
