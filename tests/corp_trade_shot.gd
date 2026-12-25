extends SceneTree
## 현대의 난이도, 수출, 태풍 화면을 PNG로 저장한다.
## 실행: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/corp_trade_shot.gd -- /tmp/shots [언어]

var dir := "/tmp/shots"

func _initialize() -> void:
	var a = OS.get_cmdline_user_args()
	if a.size() > 0:
		dir = a[0]
	DirAccess.make_dir_recursive_absolute(dir)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(n: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(n + ".png"))

func _tops() -> Array:
	return current_scene.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

func _shut() -> void:
	while not _tops().is_empty():
		_tops()[-1].hide()
		for i in 3:
			await process_frame

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var args = OS.get_cmdline_user_args()
	if args.size() > 1:
		load("res://scripts/core/i18n.gd").set_lang(args[1])
	main.sel_era = "contemporary"
	main._show_title()
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_corp_trade_shot.save"
	load("res://scripts/ui/corp_screen.gd").found(main, Corp.origins()[1])
	for i in 3:
		await process_frame
	_tops()[-1].confirmed.emit()
	_tops()[-1].hide()
	await _snap("c1_found")
	_tops()[-1].confirmed.emit()
	_tops()[-1].hide()
	for i in 5:
		await process_frame
	await _shut()
	var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[0]
	var c = s.c
	var bot = load("res://tests/corp_test.gd").new()
	while c.year() < 2002 or c.season() != 1:
		c.firm()["cash"] = maxf(c.firm()["cash"], c.scale() * 20)
		bot._play_turn(c, true)
		while not c.prompts.is_empty():
			c.resolve(0)
		c.end_turn()
	bot.free()
	c.stories.clear()
	c.prompts.clear()
	c.births.clear()
	c.firm()["plants"].append({"city": "gangneung", "ind": "elec", "cap": c.unit("elec"), "at": 0})
	c.act_office("cn")
	s.refresh()
	await _snap("c2_side")
	s._on_export()
	await _snap("c3_export")
	await _shut()
	s._on_market()
	await _snap("c4_market")
	await _shut()
	s._select("gangneung")
	await _snap("c5_city")
	main._wait(main._dialog("옵션", s._option_rows()[2], "닫기"))
	await _snap("c6_menu")
	await _shut()
	c.end_turn()
	s._after()
	await _snap("c7_story")
	_tops()[-1].hide()
	await _snap("c8_ask")
	quit()
