extends SceneTree
## 미래 화면 확인: 시작 화면, 창업 창, 본 화면과 앞날 창의 여섯 쪽을 PNG로 저장한다.
## 실행: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/future_shot.gd -- /tmp/shots [goguryeo]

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
	print("saved ", n)

func _top() -> AcceptDialog:
	var ds = current_scene.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)
	return ds[-1] if not ds.is_empty() else null

func _shut() -> void:
	while _top() != null:
		_top().hide()
		for i in 3:
			await process_frame

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var args = OS.get_cmdline_user_args()
	main.sel_era = "future"
	main._show_title()
	await _snap("f1_title")
	var Corp = load("res://scripts/core/corp.gd")
	var F = load("res://scripts/core/future.gd")
	Corp.save_path = "user://save_future_test.save"
	var Screen = load("res://scripts/ui/corp_screen.gd")
	Screen.found(main, F.data()["origins"][3])
	for i in 3:
		await process_frame
	if args.size() > 1:
		_top().find_children("*", "CheckBox", true, false)[0].button_pressed = true
	_top().confirmed.emit()
	_top().hide()
	for i in 5:
		await process_frame
	await _snap("f2_found")
	_top().confirmed.emit()
	_top().hide()
	for i in 5:
		await process_frame
	await _snap("f3_story")
	var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[0]
	await _shut()
	await _snap("f4_game")
	# 자동 플레이로 2083년 여름(화성 문이 열리는 계절)까지
	var bot = load("res://tests/corp_test.gd").new()
	var plan = load("res://tests/future_test.gd").new()
	var c = s.c
	while c.over == "" and not (c.year() >= 2081 and F.window(c)):
		c.firm()["cash"] = maxf(c.firm()["cash"], c.scale() * 40)
		plan.plan(c, "mars")
		bot._play_turn(c, true)
		while not c.prompts.is_empty():
			c.resolve(0)
		c.end_turn()
	c.stories.clear()
	c.prompts.clear()
	c.births.clear()
	bot.free()
	plan.free()
	print(c.over, " ", c.date_str())
	c.fut["union"]["stage"] = 2
	c.fut["union"]["pt"] = 1
	F.reopen(c)
	c._market()
	s.refresh()
	await _snap("f5_later")
	for t in ["crisis", "tech", "moon", "mars", "union", "score"]:
		load("res://scripts/ui/future_window.gd").open(s, t)
		await _snap("f6_" + t)
		await _shut()
	s._on_family()
	await _snap("f7_family")
	await _shut()
	c.over = "mars"
	c.fut["won"].append("mars")
	s._finish()
	await _snap("f8_win")
	quit()
