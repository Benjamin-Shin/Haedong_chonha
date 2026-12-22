extends SceneTree
## 화면 확인용: 시작 화면과 게임 화면을 PNG로 저장한다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/screenshot.gd

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)

func _run() -> void:
	for i in 10:
		await process_frame
	await _snap("user://shot_title.png")
	var main = current_scene
	main._start("goguryeo")
	for i in 5:
		await process_frame
	# 시작 설정 창은 켜지 않은 채 그대로 시작한다
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.confirmed.emit()
			d.hide()
	for i in 10:
		await process_frame
	await _snap("user://shot_story.png")
	# 사건 설명 화면: 세 번째 장면(인물 대사)으로 넘겨서 찍는다
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.confirmed.emit()
			d.confirmed.emit()
	for i in 5:
		await process_frame
	await _snap("user://shot_story_speaker.png")
	for k in 3:
		for d in main.ui.get_children():
			if d is AcceptDialog and d.visible:
				d.hide()
		for i in 5:
			await process_frame
	main.selected = "pyeongyang"
	main._refresh()
	for i in 10:
		await process_frame
	await _snap("user://shot_game.png")
	quit()
