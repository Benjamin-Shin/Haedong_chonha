extends SceneTree
## 기술 화면 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/tech_shot.gd [-- en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://tech_%s.png" % name)

func _close(main: Node) -> void:
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.hide()
	for i in 4:
		await process_frame

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var Pacts = load("res://scripts/core/pacts.gd")
	var Tech = load("res://scripts/core/tech.gd")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		load("res://scripts/core/i18n.gd").set_lang(args[0])
	seed(5)
	Game.new_game("goryeo", "goryeo")
	Game.t = 900
	Game.stories.clear()
	main.sel_era = "goryeo"
	main._ensure_map()
	main._enter_game()
	Tech.settle(Game)
	Pacts.sign_pact(Game, "goryeo", "wa", "trade")
	Tech.gain(Game, "byeolmuban", "study")
	Game.stories.clear()
	Tech.start(Game, "type", Tech.scholars(Game, Tech.def("type"))[0]["id"])
	Tech.season(Game)
	main._refresh()
	await _snap("map")
	main._on_tech()
	await _snap("now")
	await _close(main)
	main._refresh()
	var w = load("res://scripts/ui/tech_window.gd").new(main)
	w.pick = "polder"
	w.fill()
	main._dialog("기술", w, "닫기")
	await _snap("pick")
	await _close(main)
	Tech.gain(Game, "celadon", "study")
	main._show_stories()
	await _snap("story")
	await _close(main)
	Game.mode = "clan"
	var g: Dictionary = Game.pv(Game.gens_of("goryeo").filter(func(o): return o["id"] != Game.facs["goryeo"]["ruler"])[0])
	g["off"] = 2
	Game.hero = g["id"]
	Game.hero_ap = 2
	main._refresh()
	await _snap("hero")
	main._on_tech()
	await _snap("ask")
	quit()
