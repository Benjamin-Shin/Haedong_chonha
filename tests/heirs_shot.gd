extends SceneTree
## 「후계」 창을 PNG로 찍는다.
## xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/heirs_shot.gd -- /tmp/shots [en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	for i in 10:
		await process_frame
	var dir: String = OS.get_cmdline_user_args()[0]
	var main = current_scene
	var G = root.get_node("Game")
	var H = load("res://scripts/core/heirs.gd")
	G.met_path = ""
	root.get_node("GameData").roster = 3
	if OS.get_cmdline_user_args().size() > 1:
		load("res://scripts/core/i18n.gd").set_lang(OS.get_cmdline_user_args()[1])
	seed(5)
	G.new_game("joseon", "joseon")
	var me: String = G.found_clan("진", "noble", G.capital("joseon"))
	G.start_clan(G.people[me]["clan"], me)
	var g: Dictionary = G.people[me]
	g["a"] = G.year() - 28
	g["gold"] = 900
	for n in [30, 26, 22, 9]:
		var k: Dictionary = G._make_child(g, G.year() + 20 - n)
		k["born"] = true
		if n >= 20:
			k["st"] = "act"
	H.yearly(G)
	var ls: Array = H.kids(G, me)
	ls[0]["temper"] = "ambit"
	H.name_heir(G, ls[1]["id"])
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.selected = ""
	main._refresh()
	await _shot(dir + "/heir_side.png")
	var W = load("res://scripts/ui/heir_window.gd")
	W.open(main)
	await _shot(dir + "/heirs.png")
	var list: ItemList = main.ui.find_children("*", "ItemList", true, false).back()
	list.select(1)
	list.item_selected.emit(1)
	await _shot(dir + "/heirs_two.png")
	list.select(3)
	list.item_selected.emit(3)
	await _shot(dir + "/heirs_kid.png")
	quit()

func _shot(path: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png(path)
