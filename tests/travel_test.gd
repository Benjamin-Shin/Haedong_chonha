extends SceneTree
## 관리 이동 시험: 길 찾기, 한 계절 3칸, 가는 동안 일하지 못함, 멈추기, 행선지를 잃거나 길이 끊길 때, 함락, 맡긴 성, 주인공, 저장, 시대 넘기기, 화면.
## 실행: godot --headless --path . --script res://tests/travel_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/travel_test.gd -- shot

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 6:
		await process_frame
	if "shot" in OS.get_cmdline_user_args():
		await create_timer(0.4).timeout
		root.get_texture().get_image().save_png("user://travel_%s.png" % name)

func _run() -> void:
	seed(5)
	await process_frame
	await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var Data = root.get_node("GameData")
	var T = load("res://scripts/core/travel.gd")
	var S = load("res://scripts/core/steward.gd")
	Game.new_game("goguryeo", "four_kingdoms")
	main._ensure_map()
	main._enter_game()
	Game.stories.clear()
	var f := "goguryeo"
	var cap: String = Game.capital(f)
	var src: Dictionary = Game.cities[cap]
	# 봄의 죽음 같은 다른 일이 끼지 않게, 오래 살 사람을 도읍에 모은다
	var king: String = Game.facs[f]["ruler"]
	var men: Array = Game.gens_of(f).filter(func(g): return g["id"] != king).slice(0, 4)
	for g in men:
		g["c"] = cap; g["d"] = 9999; g["royal"] = true

	# 길 찾기
	var dist: Dictionary = T.reach(Game, f, cap)
	var far := ""
	for id in T.targets(Game, src):
		if far == "" or dist[id] > dist[far]:
			far = id
	var path: Array = T.route(Game, f, cap, far)
	print("가장 먼 성: %s, %d칸, %s" % [Game.cities[far]["name"], path.size(), path])
	_check(path.size() == dist[far] and path.size() > 3 and path[-1] == far, "여러 칸 떨어진 성까지 길을 찾는다")
	var steps: Array = [cap] + path
	_check(range(path.size()).all(func(i): return steps[i + 1] in Data.adj[steps[i]]), "길은 맞닿은 성으로만 이어진다")
	_check(steps.all(func(id): return T.open(Game, f, id)), "우리 성과 동맹의 성만 지난다")
	_check([1, 3, 4, 7].map(func(n): return T.seasons(n)) == [1, 1, 2, 3], "한 계절에 3칸: 1칸과 3칸은 1계절, 4칸은 2계절, 7칸은 3계절")

	# 떠나기
	var used: int = src["used"]
	var acts: int = Game.gens_in(cap, f).size()
	var a: Dictionary = men[0]
	var msg: String = T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	print(msg)
	_check(T.on(a) and src["used"] == used and Game.gens_in(cap, f).size() == acts - 1, "떠나면 그 성에서 일하지 않고, 명령 횟수는 쓰지 않는다")
	_check(not a["id"] in T.travellers(Game, "silla").map(func(g): return g["id"]) and T.travellers(Game, f).size() == 1, "길을 가는 사람을 셀 수 있다")
	_check(T.cmd_go(Game, src, Game.cities[far], [a["id"]]) == "", "이미 떠난 사람은 다시 보낼 수 없다")
	T.stop(Game, a)
	_check(not a.has("trip") and Game.gens_in(cap, f).size() == acts, "떠난 계절에 멈추면 그대로 남는다")

	# 계절마다 3칸
	T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	var n := 0
	var at: Array = []
	while T.on(a) and n < 20:
		T.season(Game)
		n += 1
		at.append(a["c"])
	_check(n == T.seasons(path.size()) and a["c"] == far and at[0] == path[2], "계절마다 3칸씩 가서 %d계절 만에 도착한다" % n)
	_check(a in Game.gens_in(far, f), "도착하면 그 성에서 일한다")

	# 저장
	T.cmd_go(Game, Game.cities[far], src, [a["id"]])
	T.season(Game)
	var keep: Dictionary = a["trip"].duplicate()
	var data: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	var ok: bool = Game.save_game() and Game.load_game()
	if data != "":
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(data)
	else:
		DirAccess.remove_absolute(Game.SAVE_PATH)
	a = Game.people[a["id"]]
	src = Game.cities[cap]
	_check(ok and T.on(a) and a["trip"] == keep, "저장하고 불러와도 가던 길을 간다")
	while T.on(a):
		T.season(Game)
	_check(a["c"] == cap, "불러온 뒤에도 도착한다")

	# 행선지를 잃음
	T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	T.season(Game)
	Game.cities[far]["f"] = "silla"
	T.season(Game)
	_check(not a.has("trip") and a["c"] == path[2] and Game.travel_news.size() == 1, "행선지를 잃으면 머물던 성에 멈춘다: " + str(Game.travel_news))
	Game.cities[far]["f"] = f
	Game.travel_news.clear()

	# 묵던 성까지 잃음: 가까운 우리 성으로
	a["c"] = cap
	T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	T.season(Game)
	Game.cities[far]["f"] = "silla"; Game.cities[a["c"]]["f"] = "silla"
	var was: String = a["c"]
	T.season(Game)
	_check(a["c"] != was and Game.cities[a["c"]]["f"] == f, "묵던 성도 잃으면 가까운 우리 성으로 물러난다")
	Game.cities[far]["f"] = f; Game.cities[was]["f"] = f
	Game.travel_news.clear()

	# 길이 사방으로 막힘
	a["c"] = cap
	T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	var shut: Array = Data.adj[cap].filter(func(id): return Game.cities[id]["f"] == f)
	for id in shut:
		Game.cities[id]["f"] = "silla"
	T.season(Game)
	_check(not a.has("trip") and a["c"] == cap, "길이 끊기면 멈춘다: " + str(Game.travel_news))
	for id in shut:
		Game.cities[id]["f"] = f
	Game.travel_news.clear()

	# 동맹의 성은 지나고, 남의 성은 지나지 못한다
	var other: String = Data.adj[cap].filter(func(id): return Game.cities[id]["f"] == f)[0]
	Game.cities[other]["f"] = "baekje"
	Game.ally.erase(Game.key(f, "baekje"))
	var before: bool = T.reach(Game, f, cap).has(other)
	Game.ally[Game.key(f, "baekje")] = true
	_check(not before and T.reach(Game, f, cap).has(other) and not other in T.targets(Game, src), "동맹을 맺으면 그 나라 성을 지나지만, 행선지로는 고르지 못한다")
	Game.ally.erase(Game.key(f, "baekje"))
	Game.cities[other]["f"] = f

	# 묵던 성이 함락되면 함께 잡히거나 달아난다
	T.cmd_go(Game, src, Game.cities[far], [a["id"]])
	T.season(Game)
	was = a["c"]
	Game.cities[was]["f"] = "silla"
	Game._take_captives(Game.cities[was], "silla", f)
	_check(not a.has("trip") and (a["c"] != was or a["f"] == "silla" or a["st"] != "act"), "묵던 성이 함락되면 이동도 끝난다")
	Game.cities[was]["f"] = f
	a["st"] = "act"; a["f"] = f; a["c"] = cap

	# 맡긴 성의 성주가 떠남
	var town: Dictionary = Game.cities[path[0]]
	for g in Game.gens_in(town["id"], f):
		g["c"] = cap
	a["c"] = town["id"]
	S.give(Game, town)
	T.cmd_go(Game, town, Game.cities[far], [a["id"]])
	S.sync(Game)
	_check(S.on(Game, town) and town["steward"]["id"] == "" and Game.governor(town["id"]) == "", "맡은 성주가 떠나면 고을 관리들이 이어 맡는다: " + Game.log_lines[-1]["t"])
	a["c"] = cap
	T.season(Game)
	_check(not a.has("trip") and a["c"] == cap, "길에서 다른 명으로 자리가 바뀌면 이동은 없던 일이 된다")

	# 화면
	for g in men:
		var m: Dictionary = Game.people[g["id"]]
		m["c"] = cap; m["st"] = "act"; m["f"] = f; m.erase("trip")
	src["used"] = 9   # 명령을 다 써도 관리는 보낼 수 있다
	main.selected = cap
	main._refresh()
	var b: Button = main.spots["cmd:people"]
	_check(not b.disabled and main.spots["cmd:move"].disabled, "명령을 다 써도 「관리 이동」은 누를 수 있다")
	b.pressed.emit()
	_check(far in main._targets() and main._targets().size() > Data.adj[cap].size(), "먼 성도 지도에서 고를 수 있다")
	await _snap("targets")
	main._on_city(far)
	await process_frame
	var d: AcceptDialog = main.ui.get_children().filter(func(x): return x is AcceptDialog and x.visible)[0]
	var boxes: Array = d.find_children("*", "CheckBox", true, false)
	_check(d.get_ok_button().disabled and boxes.size() == Game.gens_in(cap, f).size(), "떠날 사람을 고르기 전에는 보낼 수 없다")
	for x in boxes:
		if x.get_meta("gid") in [men[0]["id"], men[1]["id"]]:
			x.button_pressed = true
	await _snap("dialog")
	d.get_ok_button().pressed.emit()
	for i in 6:
		await process_frame
	_check(T.travellers(Game, f).size() == 2, "창에서 고른 두 사람이 떠난다")
	main.side_scroll.scroll_vertical = 9999
	await _snap("city")
	main.selected = ""
	main._refresh()
	var stops := func() -> Array: return main.side_box.find_children("*", "Button", true, false).filter(func(x): return x.text == "멈추기" and not x.is_queued_for_deletion())
	_check(stops.call().size() == 2, "나라 화면에 길을 가는 사람이 보인다")
	await _snap("nation")
	stops.call()[0].pressed.emit()
	_check(T.travellers(Game, f).size() == 1, "「멈추기」를 누르면 멈춘다")

	# 턴을 실제로 넘긴다
	await Game.end_turn()
	Game.pending_choices.clear(); Game.stories.clear(); Game.steward_news.clear()
	var went: Array = T.travellers(Game, f)
	_check(went.size() == 1 and went[0]["c"] != cap, "턴을 넘기면 길을 간다")

	# 시대를 넘기면 닿은 것으로 친다
	Game.era_end = "year"
	var ids: Array = went.map(func(g): return g["id"])
	_check(Game.advance_era(), "다음 시대로 넘어간다")
	_check(not Game.people.values().any(func(g): return g.has("trip")), "새 시대에는 길 위에 남은 사람이 없다")
	for id in ids:
		if Game.people.has(id) and Game.people[id]["st"] == "act":
			_check(Game.cities[Game.people[id]["c"]]["f"] == Game.people[id]["f"], "새 시대에 자기 나라 성에 있다")

	await _hero(Game, T, main)
	print("TRAVEL_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)


## 주인공 성주가 스스로 길을 떠난다
func _hero(Game, T, main) -> void:
	var P = load("res://scripts/core/posting.gd")
	Game.new_game("silla", "four_kingdoms")
	var clan := ""
	var who := ""
	for g in Game.gens_of("silla"):
		if g["clan"] != null and g["id"] != Game.facs["silla"]["ruler"]:
			clan = g["clan"]; who = g["id"]
			break
	Game.start_clan(clan, who)
	main._ensure_map()
	main._enter_game()
	Game.stories.clear()
	var h: Dictionary = Game.pv(Game.people[Game.hero])
	h["d"] = 9999; h["off"] = 2
	var cap: String = Game.capital("silla")
	var home: Dictionary = {}
	for c in Game.cities_of("silla"):
		if c["id"] != cap and T.targets(Game, c).any(func(id): return T.route(Game, "silla", c["id"], id).size() > 3):
			home = c
			break
	h["c"] = home["id"]
	home["lord"] = Game.hero
	Game.sync_fief()
	P.seen(Game)
	_check(Game.controlled_cities() == [home] and home.has("store"), "주인공이 %s의 성주다" % home["name"])
	var to: String = T.targets(Game, home).filter(func(id): return T.route(Game, "silla", home["id"], id).size() > 3)[0]
	T.cmd_go(Game, home, Game.cities[to], [Game.hero])
	_check(Game.controlled_cities().is_empty() and not home.has("store") and P.take(Game).is_empty(), "떠나면 성주 자리와 성 창고를 내놓고, 스스로 고른 일이라 다시 알리지 않는다")
	var acts := {}
	for x in Game.hero_actions():
		acts[x[0]] = x[3]
	_check(not acts["duty"] and not acts["remonstrate"] and acts["train"], "길에서는 정무를 보지 못하고 수련은 한다")
	_check(not load("res://scripts/core/petition.gd").eligible(Game) and not load("res://scripts/core/campaign.gd").eligible(Game), "길에서는 왕에게 건의하지 못한다")
	main.selected = ""
	main._refresh()
	await _snap("hero")
	T.season(Game)
	_check(T.on(h) and P.take(Game).is_empty(), "지나는 성마다 알리지 않는다")
	while T.on(h):
		T.season(Game)
	var st: Dictionary = P.take(Game)
	_check(h["c"] == to and not st.is_empty(), "도착하면 사건 화면으로 알린다: %s / %s" % [st.get("title", ""), st["lines"][0]["text"].replace("\n", " ") if not st.is_empty() else ""])
