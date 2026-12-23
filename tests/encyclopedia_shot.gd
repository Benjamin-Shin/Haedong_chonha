extends SceneTree
## 인물 백과 화면 확인: 아무도 만나지 않았을 때, 신라로 시작한 뒤, 고려까지 만난 뒤를 PNG로 저장한다.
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
func _open(main) -> Node:
	main._on_encyclopedia()
	for i in 5:
		await process_frame
	var d = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			d = c
	return d
func _pick(d: Node, item: String) -> void:
	var list: ItemList = _find(d, "ItemList")
	print("items: ", list.item_count)
	for i in list.item_count:
		if list.get_item_text(i).contains(item):
			list.select(i); list.item_selected.emit(i)
			list.ensure_current_is_visible()
			break
	for i in 5:
		await process_frame
func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	Game.met_path = ""   # 실제 기록은 건드리지 않는다
	Game.met.clear()
	var d = await _open(main)
	await _snap("user://shot_encyclopedia_1.png")
	d.hide(); d.confirmed.emit()
	Game.new_game("silla", "four_kingdoms")
	main._ensure_map()
	main._enter_game()
	d = await _open(main)
	await _pick(d, Game.people[Game.facs["silla"]["ruler"]]["name"])
	await _snap("user://shot_encyclopedia_2.png")
	d.hide(); d.confirmed.emit()
	Game.new_game("goryeo", "goryeo")
	main._ensure_map()
	main._enter_game()
	d = await _open(main)
	await _pick(d, "왕건")
	await _snap("user://shot_encyclopedia_3.png")
	quit()
