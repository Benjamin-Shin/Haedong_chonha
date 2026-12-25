extends SceneTree
## 교역 화면 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/trade_shot.gd [-- en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://trade_%s.png" % name)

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
	var Trade = load("res://scripts/core/trade.gd")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		load("res://scripts/core/i18n.gd").set_lang(args[0])
	seed(5)
	Game.new_game("goryeo", "goryeo")
	Game.stories.clear()
	main.sel_era = "goryeo"
	main._ensure_map()
	main._enter_game()
	for f in ["wa", "khitan"]:
		Pacts.sign_pact(Game, "goryeo", f, "trade")
	Trade._auto(Game)
	Game.trade["routes"][0]["cut"] = Game.t + 2
	Game.trade["routes"][0]["why"] = "풍랑"
	Game.trade["routes"][1]["want"] = "arms"
	main._refresh()
	main.map_view.queue_redraw()
	await _snap("map")
	main._on_trade()
	await _snap("dialog")
	await _close(main)
	Game.mode = "clan"
	var g: Dictionary = Game.pv(Game.gens_of("goryeo")[3])
	g["cls"] = "merchant"
	g["st"] = "civ"
	g["gold"] = 900
	Game.hero = g["id"]
	Game.hero_ap = 1
	main._refresh()
	main._on_caravan()
	await _snap("caravan")
	quit()
