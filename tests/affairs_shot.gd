extends SceneTree
## 찾아오는 일의 화면 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy --script res://tests/affairs_shot.gd [-- en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://affairs_%s.png" % name)

func _close(main: Node) -> void:
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.hide()
	for i in 6:
		await process_frame

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var data = root.get_node("GameData")
	var affairs = load("res://scripts/core/affairs.gd")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		load("res://scripts/core/i18n.gd").set_lang(args[0])
	seed(8)
	Game.new_game("joseon", "joseon")
	var p: Dictionary = data.people.filter(func(x): return x["faction"] == "joseon" and x["clan"] != null and int(x["appear"]) <= 1392 and int(x["death"]) > 1404 and not x["ruler"] and not x["royal"])[0]
	Game.start_clan(p["clan"], p["id"])
	Game.stories.clear()
	var me: Dictionary = Game.people[Game.hero]
	Game.affairs["cards"] = [
		{"id": "palace", "who": "", "other": "", "city": me["c"]},
		{"id": "drink", "who": affairs._person(Game, "peer"), "other": "", "city": me["c"]}]
	main.sel_era = "joseon"
	main._ensure_map()
	main._enter_game()
	await _snap("side")
	await _close(main)
	main._on_affair(Game.affairs["cards"][0])
	await _snap("big")
	await _close(main)
	main._on_affair(Game.affairs["cards"][1])
	await _snap("ask")
	await _close(main)
	affairs.answer(Game, Game.affairs["cards"][1], 1)
	main._on_affair(Game.affairs["cards"][1])
	await _snap("result")
	await _close(main)
	# 맞수 가문이 가져온 일과 들어온 혼담
	me.erase("spouse")
	me["off"] = 2
	me["gold"] = 900
	Game.hero_ap = 2
	var H = load("res://scripts/core/houses.gd")
	var from: Dictionary = H.callers(Game)
	Game.affairs["cards"] = []
	for x in [["post_contest", "foe"], ["suitor", "suitor"]]:
		var who: String = from[x[1]]
		Game.affairs["cards"].append({"id": x[0], "who": who, "other": "", "city": me["c"], "house": H.of(Game, Game.people[who]), "mate": Game.hero})
	main._refresh()
	main._on_affair(Game.affairs["cards"][0])
	await _snap("rival")
	await _close(main)
	affairs.answer(Game, Game.affairs["cards"][1], 0)
	main._on_affair(Game.affairs["cards"][1])
	await _snap("wed")
	quit()
