extends SceneTree
## 엔딩 테스트: 모든 결말의 그림과 글, 자취의 저장과 시대 넘기기, 옛 저장, 통일한 뒤 계속한 판의 마지막 해.
## 실행: godot --headless --path . --script res://tests/ending_test.gd
## 화면 저장: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/ending_test.gd -- /tmp/shots
var failed := false
var dir := ""
var Game
var GameData
var main
var E

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		dir = a[0]
		DirAccess.make_dir_recursive_absolute(dir)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _tops() -> Array:
	return main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

func _good(e: Dictionary, name: String) -> void:
	_check(not e["art"].is_empty() and e["art"].any(func(k): return Art.event(k) != null), "그림이 없다 " + name)
	for s in [e["title"], e["text"], e["real"]] + e["facts"].map(func(f): return f[1]):
		_check(not "(" in s or not ("(는)" in s or "(를)" in s or "(가)" in s), "조사가 남았다 %s: %s" % [name, s])
	_check(not e["chapters"].is_empty(), "돌아볼 일이 없다 " + name)
	for ch in e["chapters"]:
		_check(ch["best"].size() <= E.MANY and ch["best"][0] == ch["all"][0], "고른 줄이 이상하다 " + name)

## 창을 띄워 연표를 펼쳐 보고, 닫는다
func _window(e: Dictionary, name: String) -> void:
	_good(e, name)
	load("res://scripts/ui/ending_window.gd").show(main, e, "다음")
	await _wait(6)
	_check(_tops().size() == 1, "엔딩 창이 뜨지 않는다 " + name)
	if _tops().is_empty():
		return
	var d: AcceptDialog = _tops()[0]
	_check(d.size.y <= 880 and d.size.x <= 1000, "창이 화면보다 크다 %s %s" % [name, d.size])
	var scroll: ScrollContainer = d.find_children("*", "ScrollContainer", true, false)[0]
	if dir != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
		scroll.scroll_vertical = 330
		await _wait(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(name + "_2.png"))
	for b in d.find_children("*", "Button", true, false):
		if b.text == "연표 모두 보기":
			b.button_pressed = true
			await _wait(2)
	d.hide()
	await _wait(4)
	_check(_tops().is_empty(), "엔딩 창이 닫히지 않는다 " + name)

func _play(years: int) -> void:
	for i in years * 4:
		if Game.over:
			return
		await Game.end_turn()
		while not Game.pending_choices.is_empty():
			Game.resolve_fork(Game.pending_choices[0], 1)
		Game.stories.clear()
		Game.recall = {}
		Game.plot = {}

func _run() -> void:
	await _wait(5)
	main = current_scene
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	E = load("res://scripts/core/epilogue.gd")
	Game.met_path = ""
	seed(7)

	# 나라로 20년: 자취와 고른 갈림길이 남는다
	Game.new_game("goguryeo", "four_kingdoms")
	main._ensure_map()
	main._enter_game()
	Game.battle_ui = Callable()   # 싸움을 묻는 창을 기다리지 않는다
	await _play(20)
	_check(int(Game.trail[0]["y"]) == 551 and Game.trail.size() > 3, "자취가 남지 않는다")
	_check(Game.trail.size() < 170, "바뀌지 않은 계절도 적는다 %d" % Game.trail.size())
	_check(Game.chron.any(func(c): return c.get("me", false)), "우리 일이라는 표시가 없다")
	for c in Game.cities.values():
		if c["f"] in ["silla", "baekje", "gaya"] or c["id"] in GameData.map["peninsula"]:
			c["f"] = "goguryeo"
	Game.check_unify()
	var e: Dictionary = E.build(Game, "unified")
	_check(e["win"] and not e["chart"].is_empty(), "통일이 승리가 아니다")
	await _window(e, "1_unified")
	Game.unified = "china"
	_check(not E.build(Game, "unified")["win"], "남의 통일이 승리로 나온다")
	await _window(E.build(Game, "unified"), "2_unified_other")
	Game.unified = "goguryeo"

	# 저장하고 불러와도 자취가 같고, 자취가 없는 옛 저장도 끝맺는다
	var n: int = Game.trail.size()
	var had: bool = FileAccess.file_exists(Game.SAVE_PATH)
	var old := FileAccess.get_file_as_string(Game.SAVE_PATH) if had else ""
	Game.save_game()
	_check(Game.load_game() and Game.trail.size() == n, "자취가 저장되지 않는다")
	E.mark(Game)
	_check(Game.trail.size() == n, "불러온 뒤 같은 모습을 또 적는다")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE_PATH))
	data.erase("trail")
	data.erase("trail_who")
	for c in data["chron"]:
		c.erase("me")
		c.erase("pick")
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	_check(Game.load_game(), "옛 저장을 읽지 못한다")
	await _window(E.build(Game, "unified"), "3_old_save")
	_check(E.build(Game, "unified")["chart"].is_empty(), "옛 저장에 없는 판도를 그린다")

	# 통일한 뒤 계속해도 마지막 해에 다음 시대로 넘어갈 수 있다
	Game.era_end = "unified"
	Game.fired["_era_prompt_unified"] = true
	Game.t = (int(GameData.era["end_year"]) - Game.start_year) * 4 - 1
	await Game.end_turn()
	_check(Game.era_end == "year", "통일한 뒤에는 시대가 저물지 않는다")

	# 시대마다: 결산과 멸망, 그리고 다음 시대로 이어지는 자취
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		_check(Game.era_id == era, "시대가 이어지지 않는다 " + era)
		_check(Art.event("end_unify_" + era) != null, "통일 그림이 없다 " + era)
		await _window(E.build(Game, "year"), "4_year_" + era)
		_good(E.build(Game, "fall"), "fall " + era)
		if era != "modern":
			Game.era_end = "year"
			Game.fired["_era_prompt_year"] = true
			var k: int = Game.trail.size()
			_check(Game.advance_era(), "다음 시대로 가지 못한다 " + era)
			_check(Game.trail.size() >= k, "앞 시대의 자취가 사라졌다")
			main._ensure_map()
			Game.stories.clear()
			await _play(4)
	await _window(E.build(Game, "fall"), "5_fall_modern")

	# 끝난 판을 불러오면 엔딩이 다시 나오고 시작 화면으로 간다
	Game.new_game("gaya", "four_kingdoms")
	main._ensure_map()
	Game.stories.clear()
	await _play(2)
	for c in Game.cities_of("gaya"):
		c["f"] = "silla"
	Game.check_dead("gaya", "silla")
	_check(Game.over and Game.over_reason == "fall", "멸망하지 않았다")
	Game.save_game()
	Game.load_game()
	main._enter_game()
	main._after_events()
	await _wait(6)
	_check(_tops().size() == 1 and _tops()[0].ok_button_text == "시작 화면으로", "끝난 판에 엔딩이 없다")
	if dir != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("6_fall_loaded.png"))
	for d in _tops():
		d.hide()
	await _wait(5)
	_check(main.title_screen.visible, "엔딩 뒤에 시작 화면이 나오지 않는다")
	if had:
		f = FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
		f.store_string(old)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))

	# 가문의 대가 끊김
	Game.new_game("silla", "four_kingdoms")
	var hero: Dictionary = Game.gens_of("silla").filter(func(g): return g["clan"] != null)[0]
	Game.start_clan(hero["clan"], hero["id"])
	await _play(10)
	Game.over = true
	Game.over_reason = "line"
	await _window(E.build(Game, "line"), "7_line")

	# 기업 가문: 모든 결말
	var CorpC = load("res://scripts/core/corp.gd")
	CorpC.use_world("", "contemporary")
	var c = CorpC.new()
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": CorpC.origins()[0]["id"], "city": CorpC.origins()[0]["city"]}, 3)
	_check(c.trail.size() == 1, "창업한 해의 자취가 없다")
	while c.over == "" :
		c.firm()["cash"] = maxf(c.firm()["cash"], c.scale() * 5)
		c.firm()["distress"] = 0
		c.stories.clear()
		while not c.prompts.is_empty():
			c.resolve(0)
		c.end_turn()
	_check(c.over == "end", "2029년까지 가지 못했다 " + c.over)
	c.over = "end"
	for l in ["bankrupt", "line", "end"]:
		c.over = l
		await _window(E.build_corp(c), "8_corp_" + l)
	c.enter_future()
	for i in 12:
		c.stories.clear()
		while not c.prompts.is_empty():
			c.resolve(0)
		c.end_turn()
	for l in ["end", "union", "mars"]:
		c.over = l
		if l != "end":
			c.fut["won"].append(l)
		await _window(E.build_corp(c), "9_future_" + l)
	c.variant = "goguryeo"
	c.over = "union"
	_good(E.build_corp(c), "연합")
	c.variant = ""
	c.trail = []
	for x in c.chron:
		x.erase("me")
	_good(E.build_corp(c), "자취 없는 기업")
	print("엔딩 테스트 ", "실패" if failed else "통과")
	quit(1 if failed else 0)
