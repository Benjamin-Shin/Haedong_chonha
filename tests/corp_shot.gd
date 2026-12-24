extends SceneTree
## 현대 기업 가문 화면 확인: 시작 화면, 창업 창, 본 화면과 창들을 PNG로 저장한다.
## 실행: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/corp_shot.gd -- /tmp/shots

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
	var data = root.get_node("GameData")
	main.sel_era = "contemporary"
	main._show_title()
	await _snap("1_title")
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_corp_test.save"
	var Screen = load("res://scripts/ui/corp_screen.gd")
	Screen.found(main, Corp.origins()[1])
	for i in 3:
		await process_frame
	# 둘째 값이 있으면 가상 역사를 켠다
	if OS.get_cmdline_user_args().size() > 1:
		_top().find_children("*", "CheckBox", true, false)[0].button_pressed = true
	await _snap("0_option")
	_top().confirmed.emit()
	_top().hide()
	for i in 5:
		await process_frame
	await _snap("2_found")
	_top().confirmed.emit()
	_top().hide()
	for i in 5:
		await process_frame
	await _snap("3_story")
	var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[0]
	await _shut()
	await _snap("4_game")
	# 길잡이의 걸음과 도움말
	s.guide.next_btn.pressed.emit()
	await _snap("4a_guide_business")
	s.guide.next_btn.pressed.emit()
	await _snap("4b_guide_city")
	s._on_help()
	await _snap("4c_help")
	await _shut()
	s.guide.open_help("industry")
	await _snap("4d_help_industry")
	await _shut()
	s._select("daegu")
	await _snap("5_city")
	s._on_build("daegu")
	await _snap("6_build")
	await _shut()
	# 자동 플레이로 1985년까지 보낸 뒤
	var bot = load("res://tests/corp_test.gd").new()
	var c = s.c
	while c.year() < 1985 and c.over == "":
		while not c.prompts.is_empty():
			c.resolve(0)
		bot._play_turn(c, true)
		while not c.prompts.is_empty():
			c.resolve(0)
		c.end_turn()
	c.stories.clear()
	c.prompts.clear()
	bot.free()
	print(c.over, " ", c.date_str())
	c.firm()["name"] = "해동천하무역상사그룹"   # 가장 긴 이름에서도 위쪽 단추가 밀리지 않는지
	s._select("")
	s.guide.restart()
	s.guide.next_btn.pressed.emit()
	s.guide.next_btn.pressed.emit()
	await _snap("7_1985")
	for w in [["8_rivals", s._on_rivals], ["9_market", s._on_market], ["10_money", s._on_money], ["11_family", s._on_family], ["12_gov", s._on_gov], ["13_biz", s._on_business.bind(c.businesses(c.firm())[0])]]:
		w[1].call()
		await _snap(w[0])
		await _shut()
	quit()
