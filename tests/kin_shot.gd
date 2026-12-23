extends SceneTree
## 인물 규모 고르기와 족보 화면 확인용 PNG.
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
	for c in n.get_children(true):
		var r = _find(c, cls)
		if r != null:
			return r
	return null

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	Game.met_path = ""
	Game.met.clear()
	main.sel_era = "joseon"
	main._show_title()
	await _snap("user://shot_roster.png")
	GameData.roster = 3
	Game.new_game("joseon", "joseon")
	Game.t = (1600 - Game.start_year) * 4
	main._ensure_map()
	main._enter_game()
	# 자손이 가장 많이 이어진 인물의 족보를 연다
	var best := ""
	var most := 0
	for p in GameData.people:
		var id: String = GameData.kin_id("joseon", p["id"])
		var lines: Array = []
		if id != "" and p["clan"] != "jeonju_lee" and p["faction"] == "joseon":
			main._enc_branch(id, 0, id, lines)
		if lines.size() > most:
			most = lines.size(); best = p["id"]
	Game.meet(best, "조선의 신하")
	for p in GameData.people:
		if p["faction"] == "joseon" and p.get("clan") == GameData.pack_def("joseon", "people", best).get("clan"):
			Game.meet(p["id"], "조선의 신하")
	main._on_encyclopedia()
	for i in 5:
		await process_frame
	var d: Node = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			d = c
	var list: ItemList = _find(d, "ItemList")
	for i in list.item_count:
		if list.get_item_text(i).contains(GameData.pack_def("joseon", "people", best)["name"]):
			list.select(i); list.item_selected.emit(i)
			break
	await _snap("user://shot_kin_1.png")
	var detail: RichTextLabel = _find(d, "RichTextLabel")
	detail.meta_clicked.emit("tree:" + GameData.kin_id("joseon", best))
	await _snap("user://shot_kin_2.png")
	quit()
