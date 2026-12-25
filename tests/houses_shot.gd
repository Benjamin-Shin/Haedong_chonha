extends SceneTree
## 「가문」 창과 혼담 창을 PNG로 찍는다.
## xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/houses_shot.gd -- /tmp/shots [en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	for i in 10:
		await process_frame
	var dir: String = OS.get_cmdline_user_args()[0]
	var main = current_scene
	var G = root.get_node("Game")
	var H = load("res://scripts/core/houses.gd")
	G.met_path = ""
	root.get_node("GameData").roster = 3
	var I18n = load("res://scripts/core/i18n.gd")
	if OS.get_cmdline_user_args().size() > 1:
		I18n.set_lang(OS.get_cmdline_user_args()[1])
	G.new_game("joseon", "joseon")
	G.start_clan("bonghwa_jeong", G.people.values().filter(func(g): return g["clan"] == "bonghwa_jeong" and g["st"] == "act")[0]["id"])
	var ls: Array = H.list(G, "joseon").filter(func(r): return r["id"] != G.lead)
	H.add(G, G.lead, ls[0]["id"], -30, "모함을 당함")
	H.add(G, G.lead, ls[0]["id"], -40, "왕에게 고발함")
	H.add(G, G.lead, ls[2]["id"], 35, "혼인")
	H.yearly(G)
	for i in 6:
		H._mark(G, "t%d" % i, 1)
	G.people[G.hero]["gold"] = 900
	G.people[G.hero].erase("spouse")
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.selected = ""
	main._refresh()
	var W = load("res://scripts/ui/house_window.gd")
	W.open(main)
	await _shot(dir + "/houses.png")
	_close(main)
	W.wed(main, G.hero)
	await _shot(dir + "/wed.png")
	quit()

func _close(main) -> void:
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.hide()

func _shot(path: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png(path)
