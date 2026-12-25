extends SceneTree
## 성 맡기기 시험: 맡기기와 되찾기, 계절마다 하는 일과 방침, 창고 지키기, 훈련 횟수, 성주가 죽거나 떠나거나 성을 잃을 때, 저장, 시대 넘기기, 화면.
## 실행: godot --headless --path . --script res://tests/steward_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/steward_test.gd -- shot

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	if not "shot" in OS.get_cmdline_user_args():
		return
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://steward_%s.png" % name)

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var S = load("res://scripts/core/steward.gd")
	Game.met_path = ""
	Game.new_game("goguryeo")
	# 장수 셋이 있는 성을 하나 만든다 (고구려의 성은 거의 다 장수가 없다)
	var town: Dictionary = Game.cities_of("goguryeo").filter(func(c): return c["id"] != Game.capital("goguryeo") and Game.gens_in(c["id"]).is_empty())[0]
	for x in Game.people.values().filter(func(x): return x["st"] == "act" and x["f"] != "goguryeo" and not x["royal"] and Game.facs[x["f"]]["ruler"] != x["id"]).slice(0, 3):
		x["f"] = "goguryeo"; x["c"] = town["id"]
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	var F: Dictionary = Game.facs["goguryeo"]
	F["gold"] = 20000; F["food"] = 50000
	var mine: Array = Game.controlled_cities()
	var open: Array = mine.filter(func(c): return S.block(Game, c) == "")
	print("고구려 성 %d곳, 맡길 수 있는 성 %d곳" % [mine.size(), open.size()])

	# 맡기기와 되찾기
	var cap: Dictionary = Game.cities[Game.capital("goguryeo")]
	_check(not S.give(Game, cap) and not cap.has("steward"), "왕이 머무는 성은 맡길 수 없다")
	_check(open.size() == mine.size() - 1 and S.give_all(Game, "auto") == open.size(), "왕이 머무는 성 말고는 장수가 없어도 한 번에 모두 맡긴다")
	S.take_all(Game)
	_check(not mine.any(func(c): return S.on(Game, c)), "한 번에 모두 되찾는다")
	S.give_all(Game, "split")
	_check(open.all(func(c): return c["steward"]["plan"] == ("defence" if S.border(Game, c) else "growth")), "국경은 방어, 안쪽은 성장으로 맡긴다")

	# 자동 내정은 맡긴 성을 건드리지 않는다
	Game.auto_develop()
	_check(open.all(func(c): return c["used"] == 0) and cap["used"] > 0, "자동 내정은 맡긴 성을 빼고 한다")

	# 계절마다 하는 일: 명령 수와 훈련 횟수를 지키고, 플레이어가 쓴 명령은 빼고 쓴다
	var one: Dictionary = open.filter(func(c): return Game.max_act(c) >= 2 and S.lord(Game, c) != "")[0]
	Game.cmd_train(one)
	S.season(Game)
	_check(open.all(func(c): return c["used"] <= Game.max_act(c) and c["steward"]["did"].size() <= Game.max_act(c)), "성마다 정해진 명령 수를 넘지 않는다")
	_check(one["steward"]["did"].size() == Game.max_act(one) - 1 and not one["steward"]["did"].any(func(t): return t.begins_with("훈련")), "플레이어가 먼저 쓴 명령과 훈련은 다시 쓰지 않는다")
	_check("성주에게 맡긴 성" in Game.log_lines[-1]["t"], "한 일을 기록에 남긴다: " + Game.log_lines[-1]["t"])

	# 방침과 성주의 재주
	var count := {"growth": {}, "defence": {}}
	for plan in count:
		for i in 12:
			for c in open:
				c["agri"] = 300; c["comm"] = 300; c["def"] = 300; c["train"] = 50; c["tr"] = 2000; c["loy"] = 70; c["pop"] = 60000; c["used"] = 0; c["trained"] = false
				c["steward"]["plan"] = plan
			F["gold"] = 50000; F["food"] = 500000
			S.season(Game)
			for c in open:
				for d in c["steward"]["did"]:
					var k: String = d.split(" ")[0]
					count[plan][k] = count[plan].get(k, 0) + 1
	print("방침마다 한 일: ", count)
	_check(not count["growth"].has("징병") and count["growth"].get("농업", 0) + count["growth"].get("상업", 0) > count["growth"].get("성벽", 0) + count["growth"].get("훈련", 0), "성장 방침은 병사를 뽑지 않고 농업과 상업을 먼저 한다")
	_check(count["defence"].get("징병", 0) + count["defence"].get("성벽", 0) + count["defence"].get("훈련", 0) > count["defence"].get("농업", 0) + count["defence"].get("상업", 0), "방어 방침은 군사 일을 먼저 한다")
	var g: Dictionary = Game.people[one["steward"]["id"]]
	var was: Array = g["s"]
	one["steward"]["plan"] = "auto"
	one["used"] = 0; one["trained"] = false; one["train"] = 60; one["agri"] = 400; one["comm"] = 400
	g["s"] = [95, 90, 100, 30, 50]
	var war: Dictionary = S.wishes(Game, one)
	g["s"] = [30, 30, 100, 95, 50]
	var civ: Dictionary = S.wishes(Game, one)
	g["s"] = was
	_check(war["train"] > civ["train"] and civ["agri"] > war["agri"], "통솔이 높은 성주는 훈련을, 정치가 높은 성주는 농업을 더 한다")

	# 나라 창고 지키기
	for c in mine:
		c["used"] = 0
	Game.steward_keep = 1000
	F["gold"] = 1350; F["food"] = 500000
	S.season(Game)
	_check(F["gold"] >= 1000 and F["gold"] < 1350, "남길 금까지만 쓴다 (남은 금 %d)" % F["gold"])
	F["food"] = 100
	for c in open:
		c["used"] = 0; c["loy"] = 20
	S.season(Game)
	_check(F["food"] == 100, "군량이 모자라면 구휼하지 않는다")

	# 저장
	var data: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	var ok: bool = Game.save_game() and Game.load_game()
	if data != "":
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(data)
	else:
		DirAccess.remove_absolute(Game.SAVE_PATH)
	F = Game.facs["goguryeo"]
	open = open.map(func(c): return Game.cities[c["id"]])
	one = Game.cities[one["id"]]
	_check(ok and open.all(func(c): return S.on(Game, c)) and Game.steward_keep == 1000, "저장하고 불러와도 맡긴 것이 그대로다")

	# 성주가 죽으면 다른 장수가 잇고, 아무도 없으면 돌아온다
	var first: String = one["steward"]["id"]
	Game.kill_gen(first, "병으로 세상을 떠났다")
	S.sync(Game)
	_check(S.on(Game, one) and one["steward"]["id"] != first and Game.steward_news.is_empty(), "성주가 죽으면 다른 장수가 이어 맡는다: " + Game.log_lines[-1]["t"])
	for x in Game.gens_in(one["id"], "goguryeo"):
		x["c"] = Game.capital("goguryeo")
	S.sync(Game)
	_check(S.on(Game, one) and one["steward"]["id"] == "" and S.who(Game, one) == "고을 관리들", "장수가 모두 떠나면 고을 관리들이 이어 맡는다: " + Game.log_lines[-1]["t"])
	var came: Dictionary = Game.gens_of("goguryeo").filter(func(x): return x["id"] != F["ruler"])[0]
	came["c"] = one["id"]
	S.sync(Game)
	_check(one["steward"]["id"] == came["id"], "장수가 오면 그 사람이 이어 맡는다: " + Game.log_lines[-1]["t"])
	var king: Dictionary = Game.people[F["ruler"]]
	var home: String = king["c"]
	king["c"] = one["id"]
	S.sync(Game)
	_check(not one.has("steward") and Game.steward_news.size() == 1, "왕이 머물게 된 성은 돌아온다: " + str(Game.steward_news))
	king["c"] = home
	var lost: Dictionary = open.filter(func(c): return c.has("steward"))[0]
	lost["f"] = "silla"
	S.sync(Game)
	_check(not lost.has("steward") and Game.steward_news.size() == 1, "빼앗긴 성은 맡긴 것이 지워진다")
	lost["f"] = "goguryeo"

	# 벼슬이 더 높은 사람이 와도 맡긴 성주가 그대로다
	S.give_all(Game, "auto")
	var two: Dictionary = one
	var keep: String = two["steward"]["id"]
	var high: Dictionary = Game.gens_of("goguryeo").filter(func(x): return x["id"] != came["id"] and x["id"] != F["ruler"])[0]
	Game.pv(high)["off"] = 4
	high["c"] = two["id"]
	S.sync(Game)
	_check(two["steward"]["id"] == keep and Game.governor(two["id"]) == keep, "벼슬이 더 높은 사람이 와도 맡긴 성주가 그대로다")

	# 화면
	Game.steward_news.clear()
	S.give_all(Game, "split")
	Game.facs["goguryeo"]["gold"] = 6000; Game.facs["goguryeo"]["food"] = 60000
	for c in open:
		c["used"] = 0; c["trained"] = false; c["loy"] = 70
	S.season(Game)
	for c in mine:
		Game.cities[c["id"]]["used"] = 0
	main._refresh()
	await _snap("list")
	main.selected = two["id"]
	main._refresh()
	await _snap("city")
	var back: Array = main.side_box.find_children("*", "Button", true, false).filter(func(b): return b.text == "직접 다스리기" and not b.is_queued_for_deletion())
	_check(back.size() == 1, "맡긴 성 화면에 「직접 다스리기」가 있다")
	if not back.is_empty():
		back[0].pressed.emit()
	_check(not two.has("steward"), "누르면 되찾는다")
	main._on_stewards()
	await process_frame
	var d: AcceptDialog = main.ui.get_children().filter(func(x): return x is AcceptDialog and x.visible)[0]
	await _snap("window")
	var opts: Array = d.find_children("*", "OptionButton", true, false)
	var n: int = Game.controlled_cities().filter(func(c): return S.block(Game, c) == "").size()
	_check(opts.size() == n + 1, "창에 맡길 수 있는 성마다 방침 고르기가 있다")
	for b in d.find_children("*", "Button", true, false):
		if b.text == "모두 되찾기":
			b.pressed.emit()
	_check(not Game.controlled_cities().any(func(c): return c.has("steward")), "창에서 모두 되찾는다")
	d.hide()
	for i in 4:
		await process_frame

	# 턴을 이어 가도 멈추지 않고, 남길 금을 지킨다
	main.auto_battles = true   # 적이 쳐들어오면 묻는 창에서 멈추지 않게
	S.give_all(Game, "auto")
	main.auto_battles = true   # 쳐들어온 적과 직접 싸울지 묻는 창에서 멈추지 않게
	for i in 12:
		await Game.end_turn()
		Game.pending_choices.clear(); Game.stories.clear(); Game.steward_news.clear()
		S.give_all(Game, "auto")
	_check(not Game.over and Game.controlled_cities().any(func(c): return S.on(Game, c)), "12계절을 이어 가도 맡긴 성이 돌아간다")

	# 시대를 넘겨도 이어진다
	Game.steward_keep = 2000
	Game.era_end = "year"
	var before: Array = Game.controlled_cities().filter(func(c): return S.on(Game, c)).map(func(c): return c["id"])
	_check(Game.advance_era(), "다음 시대로 넘어간다")
	main._ensure_map()
	var after: int = Game.controlled_cities().filter(func(c): return S.on(Game, c)).size()
	print("맡긴 성: 시대를 넘기 전 %d곳, 넘은 뒤 %d곳" % [before.size(), after])
	_check(after > 0 and Game.steward_keep == 2000, "시대를 넘겨도 맡긴 것이 이어진다")

	print("STEWARD_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
