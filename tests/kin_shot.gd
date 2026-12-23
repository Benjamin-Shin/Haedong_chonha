extends SceneTree
## 성씨별 족보와 백과 연결 화면 확인용 PNG.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/kin_shot.gd
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(path: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)

func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r = _find(c, cls)
		if r != null:
			return r
	return null

func _open(main: Node) -> Node:
	return main.ui.get_children().filter(func(c): return c is AcceptDialog and c.visible)[-1]

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	Game.met_path = ""
	Game.met.clear()
	GameData.roster = 2
	Game.new_game("joseon", "joseon")
	main._ensure_map()
	main._enter_game()
	Game.note_circle()
	main._on_family()
	await _snap("user://kin_ours.png")
	_open(main).hide()
	await process_frame
	await process_frame
	var ruler: String = GameData.genealogy().place("joseon", Game.facs["joseon"]["ruler"])
	main._on_family(ruler)
	await _snap("user://kin_tree.png")
	var view = _find(_open(main), "Tree").get_parent().get_parent()
	view._search.text = "이순신"
	view._find("이순신")
	await _snap("user://kin_find.png")
	view.opened.emit(ruler)
	await _snap("user://kin_enc.png")
	quit()
