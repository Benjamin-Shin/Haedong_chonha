extends SceneTree
## 나라의 목표: 자료의 틀, 고르기, 공사, 이룸과 놓침, 명소, 급한 일, 실록의 왕, 거들기, 저장, 시대 넘기기, 다른 나라의 뜻, 창.
## 실행: godot --headless --path . --script res://tests/goals_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/goals_test.gd -- shot [en]
var bad := 0
var G
var D
var O    # autoload를 쓰는 스크립트라 실행한 뒤에 부른다
var main

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _year(y: int) -> void:
	G.t = (y - G.start_year) * 4

func _snap(name: String) -> void:
	if not "shot" in OS.get_cmdline_user_args():
		return
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://goals_%s.png" % name)

## 땅 이름과 나라가 그 시대에 있고, 효과의 이름을 화면이 아는가
func _data() -> void:
	var ids := {}
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		var mine: Array = O.data()["goals"].filter(func(d): return d.get("era", "") == era)
		var f: String = {"four_kingdoms": "goguryeo", "north_south": "silla", "goryeo": "goryeo"}.get(era, "joseon")
		G.new_game(f, era)
		for d in mine:
			for x in d["f"] + d["need"].get("fs", []) + (d["aim"] if d.get("aim") is Array else []):
				_check(G.facs.has(x), "없는 나라: %s %s" % [d["id"], x])
			for c in d["need"].get("ids", []) + ([d["gain"]["at"]] if d.get("gain", {}).has("at") else []):
				_check(G.cities.has(c), "없는 성: %s %s" % [d["id"], c])
			_check(int(d["years"][0]) <= int(d.get("hist", d["years"][0])) and int(d.get("hist", d["years"][0])) <= int(d["years"][1]), "역사의 해: " + d["id"])
	for d in O.data()["goals"]:
		_check(not ids.has(d["id"]), "겹친 목표: " + d["id"])
		ids[d["id"]] = true
		for k in d.get("keep", {}):
			_check(k == "loy" or O.KEEP_TEXT.has(k), "모르는 효과: " + k)
		_check(O.reward(G, d) != "", "얻는 것: " + d["id"])
	for n in ["goguryeo", "baekje", "silla", "gaya"]:
		G.new_game(n, "four_kingdoms")
		for s in O.SPANS:
			var ds: Array = O.offers(G, s)
			_check(ds.size() >= 2, "고를 것이 둘은 된다: %s %s" % [n, s])
			for d in ds:
				_check(O.need_text(G, d) != "", "조건의 글: " + d["id"])

## 공사: 금을 쓰고, 다 지으면 명소가 서고 효과가 남는다
func _build() -> void:
	G.new_game("silla", "four_kingdoms")
	_check(O.site_year(G, "cheomseongdae") == 0 and O.site_year(G, "mireuksa") == -1, "우리 명소만 기다린다")
	_year(645)
	_check(not main.map_view.site_shown({"id": "cheomseongdae", "from": 640, "to": 9999}), "짓지 않은 첨성대는 서지 않는다")
	O.take(G, "sil_star")
	var cost: int = G.goals["now"]["mid"]["cost"]
	_check(cost > 0, "공사에는 금이 든다")
	G.facs["silla"]["gold"] = 1000000
	var market: float = load("res://scripts/core/tech.gd").k(G, "silla", "harvest")
	for i in 8:
		G.t += 1
		O._step(G, "mid")
	_check(absi(1000000 - G.facs["silla"]["gold"] - cost) <= 8, "쓴 금: %d / %d" % [1000000 - G.facs["silla"]["gold"], cost])
	_check(not G.goals["now"].has("mid") and O.site_year(G, "cheomseongdae") == G.year(), "여덟 계절에 첨성대가 선다")
	_check(main.map_view.site_shown({"id": "cheomseongdae", "from": 640, "to": 9999}), "지도에 보인다")
	_check(load("res://scripts/core/tech.gd").k(G, "silla", "harvest") > market, "추수의 힘이 남는다")
	_check(not O.offers(G, "mid").any(func(d): return d["id"] == "sil_star"), "이룬 목표는 다시 나오지 않는다")
	# 금이 없으면 멈춘다
	O.take(G, "any_law")
	G.facs["silla"]["gold"] = 0
	O._step(G, "mid")
	_check(G.goals["now"]["mid"]["part"] == 0.0, "금이 없으면 늦어진다")

func _ends() -> void:
	G.new_game("silla", "four_kingdoms")
	O.take(G, "sil_gaya")
	for c in G.cities_of("gaya"):
		c["f"] = "silla"
	G.facs["gaya"]["alive"] = false
	O._step(G, "short")
	_check(G.goals["done"].has("sil_gaya") and G.goals["news"].size() == 1, "가야 병합")
	O.take(G, "any_store")
	var who: Dictionary = G.gens_of("silla").filter(func(g): return g["id"] != G.facs["silla"]["ruler"])[0]
	var loy: int = who["loy"]
	G.facs["silla"]["food"] = 0
	G.t += 8
	O._step(G, "short")
	_check(who["loy"] == loy - 2 and not G.goals["now"].has("short"), "놓치면 신하들의 충성이 내린다")
	# 지키는 목표
	G.new_game("goguryeo", "four_kingdoms")
	O.take(G, "gog_han")
	G.cities["hanseong"]["f"] = "silla"
	O._step(G, "short")
	_check(not G.goals["now"].has("short") and not G.goals["done"].has("gog_han"), "지키던 성을 잃으면 끝난다")

func _crisis() -> void:
	for id in ["push", "halt", "drop"]:
		G.new_game("silla", "four_kingdoms")
		O.take(G, "any_law")
		G.goals["now"]["mid"]["part"] = 40.0
		var due: int = G.goals["now"]["mid"]["due"]
		G.phases.append({"id": "x", "name": "시험 원정", "attacker": "china", "target": "silla", "army": 30000})
		O._crisis(G)
		_check(G.goals["ask"].get("kind", "") == "war", "원정군이 오면 묻는다")
		var tr: int = G.total_troops("silla")
		O.answer(G, id)
		match id:
			"push": _check(G.total_troops("silla") < tr and G.goals["now"]["mid"]["part"] == 40.0, "밀고 나가면 군사가 준다")
			"halt": _check(G.goals["now"]["mid"]["part"] == 34.0 and G.goals["now"]["mid"]["due"] == due + 4, "멈추면 이룬 것을 잃고 기한이 밀린다")
			"drop": _check(not G.goals["now"].has("mid") and G.goals["now"]["short"]["id"] == "survive", "버리면 위기 넘기기가 단기 목표가 된다")
		O._crisis(G)
		_check(G.goals["ask"].is_empty(), "같은 원정은 한 번만 묻는다")
		G.phases.clear()

## 실록의 벼슬아치: 왕이 역사의 해에 시작해 역사의 해에 마친다
func _book() -> void:
	G.new_game("joseon", "joseon")
	var p: Dictionary = D.people.filter(func(x): return x["faction"] == "joseon" and x["clan"] != null and int(x["appear"]) <= 1392 and int(x["death"]) > 1404 and not x["ruler"] and not x["royal"])[0]
	G.start_clan(p["clan"], p["id"])
	_check(G.fixity == "silrok" and not G.commands_nation(), "실록의 벼슬아치")
	_year(1794)
	G.facs["joseon"]["gold"] = 0
	G.goals["king"] = G.facs["joseon"]["ruler"]
	O.season(G)
	_check(G.goals["now"].get("mid", {}).get("id", "") == "jos_hwaseong", "1794년에 화성을 쌓기 시작한다")
	while G.year() < 1796 or G.season() < 2:
		G.t += 1
		O.season(G)
	_check(O.site_year(G, "hwaseong") == 1796 and O.tells(G, {"id": "jos_hwaseong"}), "1796년 가을에 마친다: %s" % O.site_year(G, "hwaseong"))
	# 거들면 공사가 빨라지고 공을 나눈다
	G.goals["now"].clear()
	O.take(G, "any_law")
	_check(O.building(G), "공사 중")
	for i in 4:
		O.hand(G)
	_check(G.goals["now"]["mid"]["part"] == 4.0, "거든 만큼 앞당긴다")
	var g: Dictionary = G.pv(G.people[G.hero])
	var m: int = g["merit"]
	G.goals["now"]["mid"]["part"] = 100.0
	O._step(G, "mid")
	_check(g["merit"] == m + 10, "이루면 공적을 얻는다")

func _keep() -> void:
	G.new_game("silla", "four_kingdoms")
	O.take(G, "any_law")
	G.goals["done"]["sil_star"] = 640
	G.goals["sites"]["cheomseongdae"] = 640
	var st: Dictionary = O.load_state(JSON.parse_string(JSON.stringify(G.goals)))
	_check(st["now"]["mid"]["due"] is int and st["sites"]["cheomseongdae"] is int and str(st["done"]) == str(G.goals["done"]), "저장하고 읽는다")
	O.carry(G, G.goals.duplicate(true))
	_check(G.goals["now"].is_empty() and O.site_year(G, "cheomseongdae") == 640 and O.site_year(G, "hwangnyongsa") == 0, "시대를 넘긴다")
	G.player = "baekje"
	O.settle(G)
	_check(G.goals["done"].is_empty() and O.site_year(G, "hwangnyongsa") == -1 and O.site_year(G, "mireuksa") == 0, "나라를 옮기면 그 나라의 목표로")

func _aims() -> void:
	G.new_game("silla", "four_kingdoms")
	_year(570)
	O._aims(G)
	_check(G.goals["aims"].is_empty(), "실록에서는 노리지 않는다")
	G.new_game("joseon", "joseon")
	G.fixity = "cheonha"
	_check(G.at_peace("ming", "joseon"), "오랜 평화")
	G.goals["aims"]["ming"] = {"to": "joseon", "stop": 99, "until": 199, "had": G.cities_of("ming").size()}
	_check(not G.at_peace("ming", "joseon") and O.bold(G, "ming") > 0, "노리는 나라에는 평화가 막지 못한다")
	G.goals["aims"]["ming"]["had"] -= 5
	_check(G.at_peace("ming", "joseon"), "얻을 만큼 얻으면 그만둔다")
	G.goals["aims"].clear()
	# 되받아치는 쪽에도 한도가 있다
	G.goals["aims"]["ming"] = {"to": "joseon", "stop": 99, "until": 199, "had": G.cities_of("ming").size()}
	_check(not G.at_peace("joseon", "ming"), "노리는 나라에는 되받아친다")
	G.goals["aims"]["ming"]["had"] += 5
	_check(G.at_peace("joseon", "ming") and not G.at_peace("ming", "joseon"), "되받아 얻을 만큼 얻으면 멈춘다")
	G.fixity = "yeonui"
	G.goals["aims"]["ming"]["had"] -= 5
	_check(not G.at_peace("ming", "joseon"), "연의에서도 플레이어의 나라를 노린다")
	G.goals["size"] = ceili(G.cities_of("joseon").size() / 0.8) + 1
	_check(G.at_peace("ming", "joseon"), "연의에서는 이미 많이 줄어든 나라를 더 노리지 않는다")
	G.fixity = "cheonha"
	G.goals["aims"].clear()
	_year(1420)
	for i in 40:
		O._aims(G)
	_check(not G.goals["aims"].is_empty() and not G.goals["aims"].has("joseon"), "천하에서는 다른 나라가 노린다")

func _window() -> void:
	var a: Array = OS.get_cmdline_user_args()
	if a.size() > 1:
		load("res://scripts/core/i18n.gd").set_lang(a[1])
	G.new_game("silla", "four_kingdoms")
	main._ensure_map()
	main._enter_game()
	main.busy = false
	for i in 4:
		await process_frame
	for x in main.ui.get_children():
		if x is AcceptDialog:
			x.hide()
	G.t = 2
	main._show_goals()
	for i in 4:
		await process_frame
	var ds: Array = main.ui.get_children().filter(func(x): return x is AcceptDialog and x.visible)
	_check(ds.size() == 1, "목표를 고르는 창")
	await _snap("pick")
	for x in ds:
		x.hide()
	for i in 4:
		await process_frame
	for id in ["sil_han", "any_law", "sil_three"]:
		O.take(G, id)
	main._refresh()
	_check(main.spots.has("goal:mid"), "오른쪽 칸의 목표")
	await _snap("panel")
	G.goals["ask"] = {"kind": "war", "why": "수의 원정! 수의 원정군 30000명이 쳐들어왔다."}
	main._show_goals()
	await _snap("crisis")
	for x in main.ui.get_children():
		if x is AcceptDialog:
			x.hide()
	for i in 4:
		await process_frame
	# 벼슬아치의 오른쪽 칸
	G.new_game("joseon", "joseon")
	var p: Dictionary = D.people.filter(func(x): return x["faction"] == "joseon" and x["clan"] != null and int(x["appear"]) <= 1392 and int(x["death"]) > 1404 and not x["ruler"] and not x["royal"])[0]
	G.start_clan(p["clan"], p["id"])
	O.take(G, "any_law")
	main._ensure_map()
	main._enter_game()
	main._refresh()
	_check(main.spots.has("goal:mid"), "벼슬아치도 나라의 목표를 본다")
	await _snap("officer")

func _run() -> void:
	for i in 10:
		await process_frame
	main = current_scene
	G = root.get_node("Game")
	D = root.get_node("GameData")
	O = load("res://scripts/core/goals.gd")
	_data()
	_build()
	_ends()
	_crisis()
	_book()
	_keep()
	_aims()
	await _window()
	print("통과" if bad == 0 else "실패 %d" % bad)
	quit(1 if bad else 0)
