extends SceneTree
## 난이도와 재해 화면 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/woes_shot.gd [-- en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://woes_%s.png" % name)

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
	var Woes = load("res://scripts/core/woes.gd")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		load("res://scripts/core/i18n.gd").set_lang(args[0])
	main._pick_difficulty()
	await _snap("pick")
	await _close(main)
	Game.new_game("goryeo", "goryeo")
	Game.stories.clear()
	main.sel_era = "goryeo"
	main._ensure_map()
	main._enter_game()
	main._show_options(main._option_rows())
	await _snap("options")
	await _close(main)
	Game.cities["seowon"]["works"] = {"dike": 1, "granary": 2}
	Woes.begin(Game, "goryeo", "typhoon", false, "geumgwan", 1)
	var p: Dictionary = Woes.begin(Game, "goryeo", "plague", false, "pyeongyang", 1)
	Woes._strike(Game, p)
	var w: Dictionary = Woes.begin(Game, "goryeo", "drought", true, "seowon", 1)
	w["cities"] = w["cities"].slice(0, 5)
	Woes._strike(Game, w)
	main._story_dialog(Game.stories.pop_front())
	await _snap("story")
	await _close(main)
	main._show_woes()
	await _snap("answer")
	w.erase("ask")
	Woes.answer(Game, w, "leave")
	main._refresh()
	await _snap("nation")
	main.selected = "seowon"
	main.map_view.focus("seowon")
	main._refresh()
	for d in main.ui.get_children():
		if d is AcceptDialog:
			d.queue_free()
	await _snap("city")
	main._on_works(Game.cities["seowon"])
	await _snap("works")
	quit()
