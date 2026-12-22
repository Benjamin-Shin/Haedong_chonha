extends SceneTree
## 인물 백과 화면 확인: 게임 인물·신라 검색·조선 목록을 PNG로 저장한다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/encyclopedia_shot.gd
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()
func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children(true):
		var r = _find(c, cls)
		if r != null:
			return r
	return null
func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	main._on_encyclopedia()
	for i in 5:
		await process_frame
	var d = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			d = c
	var list: ItemList = _find(d, "ItemList")
	var opt: OptionButton = _find(d, "OptionButton")
	print("era people items: ", list.item_count)
	list.select(5); list.item_selected.emit(5)
	for i in 5:
		await process_frame
	await _snap("user://shot_encyclopedia_1.png")
	opt.select(3); opt.item_selected.emit(3)
	var le: LineEdit = _find(d, "LineEdit")
	le.text = "김유신"; le.text_changed.emit("김유신")
	print("silla search items: ", list.item_count)
	list.select(0); list.item_selected.emit(0)
	for i in 5:
		await process_frame
	await _snap("user://shot_encyclopedia_2.png")
	opt.select(9); opt.item_selected.emit(9)
	le.text = ""; le.text_changed.emit("")
	print("joseon items: ", list.item_count)
	list.select(80); list.item_selected.emit(80)
	for i in 5:
		await process_frame
	await _snap("user://shot_encyclopedia_3.png")
	quit()
