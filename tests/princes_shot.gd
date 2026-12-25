extends SceneTree
## 「왕위 다툼」 창을 PNG로 찍는다.
## xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/princes_shot.gd -- /tmp/shots [en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	for i in 10:
		await process_frame
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	var main = current_scene
	var G = root.get_node("Game")
	var P = load("res://scripts/core/princes.gd")
	G.met_path = ""
	root.get_node("GameData").roster = 3
	if args.size() > 1:
		load("res://scripts/core/i18n.gd").set_lang(args[1])
	seed(5)
	G.fixity = "yeonui"
	G.new_game("joseon", "joseon")
	G.fixity = "yeonui"
	var me: String = G.found_clan("진", "noble", G.capital("joseon"))
	G.start_clan(G.people[me]["clan"], me)
	G.people[me]["gold"] = 900
	var ls: Array = P.list(G)
	print("후보 ", ls.map(func(r): return G.people[r["id"]]["name"]))
	if ls.size() > 1:
		print(P.take_side(G, ls[1]["id"]))
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.selected = ""
	main._refresh()
	await _shot(dir + "/prince_side.png")
	load("res://scripts/ui/prince_window.gd").open(main)
	await _shot(dir + "/princes.png")
	quit()

func _shot(path: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png(path)
