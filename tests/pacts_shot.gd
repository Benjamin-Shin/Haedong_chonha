extends SceneTree
## 외교 화면 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/pacts_shot.gd [-- en]

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://pacts_%s.png" % name)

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
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		load("res://scripts/core/i18n.gd").set_lang(args[0])
	seed(5)
	Game.new_game("baekje", "four_kingdoms")
	Game.stories.clear()
	main.sel_era = "four_kingdoms"
	main._ensure_map()
	main._enter_game()
	Pacts.act(Game, "goguryeo", "gift")
	Pacts.sign_pact(Game, "baekje", "goguryeo", "trade")
	Pacts.sign_pact(Game, "baekje", "goguryeo", "marriage")
	main._on_diplomacy()
	await _snap("dialog")
	await _close(main)
	Game.dip["rumor"] = {"f": "goguryeo"}
	main._show_envoy()
	await _snap("rumor")
	await _close(main)
	Game.dip["rumor"] = {}
	Game.dip["ask"] = {"f": "gaya", "k": "truce", "who": ""}
	main._show_envoy()
	await _snap("envoy")
	quit()
