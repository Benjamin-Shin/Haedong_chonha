extends SceneTree
## 관등·관직 이름, 성주의 부름(공적·모함), 명예 관등, 외직, 저장, 여러 해 진행을 본다.
## 실행: godot --headless --path . --script res://tests/court_test.gd
var bad := 0
var G
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

## 거칠부를 사벌의 성주로 세운 새 판
func _setup(off: int = 2, who: String = "s02") -> Dictionary:
	G.new_game("silla")
	var g: Dictionary = G.people[who]
	G.start_clan(g["clan"] if g["clan"] else "silla_kim", g["id"])
	g["st"] = "act"; g["f"] = "silla"; g["c"] = "sabeol"; g["off"] = off; g["merit"] = 0; g["infl"] = 20; g["loy"] = 90; g["d"] = 700
	G.cities["sabeol"]["lord"] = g["id"]
	return g

func _run() -> void:
	G = root.get_node("Game")
	G.met_path = ""
	seed(7)
	# 재상인 성주: 다음 계절에 부름을 받는다
	var g := _setup(4)
	_check(G.role(g) == "성주", "재상인 성주의 신분이 성주가 아님: " + G.role(g))
	Court.season(G)
	_check(G.recall.get("kind", "") == "merit" and int(G.recall["post"]) == 4, "재상 성주에게 부름이 없음")
	print(Court.letter(G)[1])
	print(Court.answer(G, "stay"))
	_check(g["off"] == 2 and g["hon"] == 4 and Offices.grade(G, g) == "이찬" and Court.is_lord(G, g), "사양 뒤 명예 관등: " + Offices.label(G, g))
	_check(G.salary(g) == 60 + 40 + 80, "명예 관등 녹봉 %d" % G.salary(g))
	print(Offices.label(G, g))
	# 도읍으로 간다
	g = _setup(4)
	Court.season(G)
	print(Court.answer(G, "go"))
	var heir: String = G.governor("sabeol")
	_check(g["c"] == G.capital("silla") and g["off"] == 4 and heir != g["id"] and heir != "", "도읍으로 가지 않음")
	_check(Offices.grade(G, g) in ["이찬", "이벌찬"], "재상의 관등 " + Offices.grade(G, g))
	# 외직을 청해 다시 성주로
	for i in 40:
		if g["c"] != G.capital("silla"):
			break
		Court.ask_city(G, g)
	_check(Court.is_lord(G, g) and g["off"] == 2 and g["hon"] == 4, "외직을 청해도 성주가 되지 않음")
	# 공적이 찬 중급 성주
	g = _setup(2)
	g["merit"] = 60
	G._promotions()
	_check(g["off"] == 2, "주인공 성주가 묻지 않고 승진함")
	Court.season(G)
	Court.answer(G, "stay")
	_check(g["hon"] == 1 and g["merit"] == 5 and Offices.grade(G, g) == "대아찬", "명예 한 단계")
	# 모함: 모든 답을 여러 번
	for ans in ["go", "stay", "plead"]:
		var kept := 0
		for i in 60:
			g = _setup(2)
			Court.start(G, "scheme", 3)
			_check(G.recall["by"] != "" and G.recall["by"] != g["id"], "모함한 사람이 없음")
			G.recall["known"] = ans == "plead"
			if i == 0:
				print(Court.letter(G)[1])
			var msg := Court.answer(G, ans)
			if i == 0:
				print(msg)
			_check(G.recall.is_empty() and g["off"] >= 1, "모함 처리")
			if Court.is_lord(G, g):
				kept += 1
			else:
				_check(g["c"] == G.capital("silla") and G.governor("sabeol") != g["id"], "성을 잃었는데 도읍에 없음")
		print(ans, ": 성을 지킨 횟수 ", kept, "/60")
		_check((kept == 0) if ans == "go" else (kept > 5 and kept < 58), "%s의 결과가 한쪽으로 쏠림" % ans)
	# 골품: 6두품은 아찬에서 막히고, 큰 공을 세우면 특명으로 진골에 든다
	g = _setup(2)
	g["bone"] = "6두품"; g["merit"] = 80; g["fame"] = 70
	G._promotions()
	_check(g["off"] == 2 and Offices.grade(G, g) == "삼중아찬", "6두품의 관등 " + Offices.grade(G, g))
	Court.season(G)
	_check(G.recall.get("kind", "") != "merit", "6두품이 대신으로 불림")
	G.recall = {}
	g["merit"] = 120
	G._promotions()
	_check(g["bone"] == "진골" and Offices.grade(G, g) == "대아찬", "왕의 특명")
	# 이름: 문무와 해
	_check(Offices.court_post("silla", "civ", 4, 551) == "상대등" and Offices.court_post("silla", "mil", 4, 551) == "병부령", "재상 이름")
	_check(Offices.court_post("silla", "civ", 3, 551) == "대등" and Offices.court_post("silla", "civ", 3, 760) == "시중", "대신 이름")
	_check(Offices.governor_title("silla", "sabeol", "mil", 551) == "군주" and Offices.governor_title("silla", "sabeol", "mil", 800) == "도독", "성주 이름")
	_check(Offices.court_post("goguryeo", "mil", 4, 551) == "대장군" and Offices.governor_title("goguryeo", "pyeongyang", "civ", 551) == "성주", "공통 이름")
	_check(Offices.table_text("silla", "신라", 551).contains("이벌찬") and Offices.table_text("baekje", "백제", 551) != "", "관직표")
	# 여러 해: 부름이 얼마나 자주 오는가. 답은 아무렇게나
	var n := {"merit": 0, "scheme": 0}
	var seasons := 0
	for k in 6:
		g = _setup(2)
		for i in 80:
			if G.over or G.hero != g["id"]:
				break
			G.end_turn()
			G.pending_choices.clear()
			seasons += 1
			if not G.recall.is_empty():
				n[G.recall["kind"]] += 1
				Court.answer(G, ["go", "stay"].pick_random())
			while G.hero_ap > 0:
				var acts: Array = G.hero_actions().filter(func(a): return a[3] and a[0] in ["duty", "ask_city", "socialize", "train"])
				G.hero_act(acts.pick_random()[0])
	print("%d계절 동안 부름: 공적 %d, 모함 %d" % [seasons, n["merit"], n["scheme"]])
	_check(n["merit"] > 0 and n["scheme"] > 0, "부름이 오지 않음")
	# 저장
	g = _setup(4)
	Court.season(G)
	Court.answer(G, "stay")
	var data = JSON.parse_string(JSON.stringify(G.people))
	G.people = data
	G._fix_ints()
	_check(typeof(G.people["s02"]["hon"]) == TYPE_INT and Offices.grade(G, G.people["s02"]) == "이찬", "불러온 뒤 명예 관등")
	print("COURT_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
