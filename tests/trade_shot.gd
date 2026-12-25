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
	Game.facs["goryeo"]["gold"] = 5000
	Trade.open_far(Game, Trade.far_ports(Game, Trade.far_def("daesik"))[0]["id"], "daesik", "gold")
	main._refresh()
	main.map_view.queue_redraw()
	await _snap("map")
	var z: Vector2 = main.map_view.camera.zoom
	var at: Vector2 = main.map_view.camera.position
	main.map_view.camera.zoom = Vector2(1.1, 1.1)
	main.map_view.camera.position = Vector2(520, 560)
	main.map_view.queue_redraw()
	await _snap("wide")
	main.map_view.camera.zoom = z
	main.map_view.camera.position = at
	main._on_trade()
	var win = main.ui.find_children("*", "TradeWindow", true, false)[0] if not main.ui.find_children("*", "TradeWindow", true, false).is_empty() else null
	if win != null:
		win.pick["f"] = ""
		win.pick["far"] = "daesik"
		win.fill()
	await _snap("dialog")
	await _close(main)
	# 약속이 하나도 없을 때의 먼 나라
	var keep: Dictionary = Game.trade
	Game.trade = Trade.fresh()
	Game.dip["pacts"] = {} if Game.dip.get("pacts") is Dictionary else Game.dip.get("pacts")
	main._on_trade()
	await _snap("far")
	await _close(main)
	Game.trade = keep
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
