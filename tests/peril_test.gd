extends SceneTree
## 벼슬길의 위기: 자료의 틀, 조짐과 추국, 판결, 귀양과 낙향, 역사의 사건, 처형과 먼 친족의 후계, 억울함 풀기, 저장, 다른 시대.
## 실행: godot --headless --path . --script res://tests/peril_test.gd
var bad := 0
var G
var D
var A    # autoload를 쓰는 스크립트라 실행한 뒤에 부른다
var P

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _setup(off := 3) -> Dictionary:
	G.new_game("joseon", "joseon")
	var p: Dictionary = D.people.filter(func(x): return x["faction"] == "joseon" and x["clan"] != null and int(x["appear"]) <= 1392 and int(x["death"]) > 1404 and not x["ruler"] and not x["royal"])[0]
	G.start_clan(p["clan"], p["id"])
	var g: Dictionary = G.pv(G.people[G.hero])
	g["off"] = off; g["merit"] = 40; g["d"] = 9999; g["c"] = G.capital("joseon"); g["gold"] = 1000
	G.affairs = A.fresh(); G.peril = P.fresh()
	A.sync(G); P.sync(G)
	G.affairs["cards"] = []
	return g

func _data() -> void:
	_setup()
	var pk: Dictionary = P.pack()
	var after_ok := ["heat", "term", "clean", "merit", "fame", "gold", "infl", "king", "who", "other", "pop", "scale"]
	for c in pk["causes"]:
		for step in ["omen", "trial"]:
			_check(pk["cards"].any(func(d): return d["peril"] == step and c in d["cause"]), "카드가 없는 까닭: %s %s" % [c, step])
	for d in pk["cards"]:
		_check(d["opts"].size() >= 3, "답의 수: " + d["id"])
		for o in d["opts"]:
			var all: Array = o["fx"].keys()
			if o.has("try"):
				all += o["try"]["ok"]["fx"].keys() + o["try"]["no"]["fx"].keys()
			_check(all.all(func(k): return k in after_ok), "모르는 값: " + d["id"])
			_check(not o.get("risk", false) or d["peril"] == "trial", "목숨을 건 답의 자리: " + d["id"])
	for e in pk["events"]:
		_check(D.people.any(func(x): return x["id"] == e["king"]), "모르는 왕: " + e["id"])

func _verdicts() -> void:
	for x in [[10, 3, "act"], [35, 3, "act"], [45, 2, "act"], [55, 2, "free"], [80, 2, "free"]]:
		var g := _setup()
		P.start(G, "frame")
		G.peril["heat"] = x[0]
		P.judge(G)
		_check(g["st"] == x[2] and int(g["off"]) <= 3 and G.peril["stage"] == "", "판결 %d: %s %d" % [x[0], g["st"], g["off"]])
		if x[0] == 80:
			_check(P.exiled(G, g) and G.role(g) == "귀양살이", "귀양")
	# 답을 잘 고른 사람과 가벼운 죄는 아무리 혐의가 커도 처형되지 않는다
	for i in 40:
		var g := _setup()
		P.start(G, "frame" if i % 2 == 0 else "impeach")
		G.peril["heat"] = 100
		G.peril["dodged"] = 0 if i % 2 == 0 else 2
		P.judge(G)
		_check(g["st"] != "dead", "까닭 없는 처형")

func _walk() -> void:
	var g := _setup()
	P.start(G, "frame")
	_check(G.peril["stage"] == "omen" and G.peril["at"] > G.t, "조짐")
	while G.peril["stage"] == "omen":
		var h: int = G.peril["heat"]
		G.t += 1
		A.season(G)
		_check(G.peril["heat"] >= h, "혐의가 저절로 줄었다")
	_check(G.peril["stage"] == "trial" and G.stories.any(func(s): return s["id"] == "peril"), "추국을 알림")
	var card: Dictionary = G.affairs["cards"].filter(func(c): return P.kind(c) == "trial")[0]
	_check(A.is_free(card), "추국은 일손이 들지 않는다")
	G.hero_ap = 0
	var res: String = A.answer(G, card, 1)   # 죄를 인정한다
	_check(res != "" and G.peril["stage"] == "" and g["st"] != "dead", "추국의 답")
	# 스스로 물러나기
	g = _setup()
	P.start(G, "impeach")
	P._put(G, "omen")
	card = G.affairs["cards"].filter(func(c): return P.kind(c) == "omen")[0]
	G.hero_ap = 2
	A.answer(G, card, 3)
	_check(g["st"] == "free" and G.peril["out"]["kind"] == "home" and G.hero_ap == 1, "물러나기")

func _exile() -> void:
	var g := _setup()
	P._send(G, g, "exile", 8, 2)
	_check(g["c"] != G.capital("joseon"), "귀양지")
	var acts: Array = G.hero_actions()
	_check(not acts.filter(func(a): return a[0] == "serve")[0][3] and not acts.filter(func(a): return a[0] == "wander")[0][3], "귀양지에서 떠날 수 있다")
	A.season(G)
	_check(G.affairs["cards"].size() == 1 and P.kind(G.affairs["cards"][0]) == "exile", "귀양살이의 일")
	G.hero_ap = 2
	_check(A.answer(G, G.affairs["cards"][0], 0) != "", "귀양지에서 답하기")
	G.peril["out"]["until"] = G.t + 8
	P.shorten(G, 2)
	G.t += 6
	A.season(G)
	_check(g["st"] == "act" and int(g["off"]) == 2 and g["c"] == G.capital("joseon"), "풀려나기")

func _event() -> void:
	var n := 0
	for i in 30:
		var g := _setup()
		G.start_year = 1498; G.t = 2
		_check(G.year() == 1498, "해")
		G.facs["joseon"]["ruler"] = "js10"
		G.people["js10"]["st"] = "act"; G.people["js10"]["f"] = "joseon"
		G.affairs["scale"] = 50 if i < 20 else -50
		var e: String = P._event(G, g)
		if e == "muo":
			n += 1
			_check(i < 20, "왕의 편이 무오사화에 휘말림")
	_check(n >= 8, "무오사화: %d" % n)
	var g2 := _setup()
	G.start_year = 1498; G.t = 2; G.affairs["scale"] = 50
	_check(P._event(G, g2) == "", "왕이 다른데 일어난 사화")

func _fall() -> void:
	var g := _setup()
	var kid: Dictionary = g.duplicate(true)
	kid["id"] = "kid1"; kid["father"] = g["id"]; kid["st"] = "act"; kid["name"] = "맏이"
	G.people["kid1"] = kid
	P.condemn(G, g["id"])
	G.kill_gen(g["id"], "처형되었다")
	G.follow_line()
	var h: Dictionary = G.people[G.hero]
	_check(not G.over and G.hero != "kid1" and G.hero != g["id"] and h["clan"] == G.lead, "먼 친족의 후계")
	_check(kid["barred"] and kid["st"] == "free" and int(h["gold"]) <= 60 and int(h["off"]) <= 1, "연좌")
	P.sync(G)
	_check(not G.peril["stain"].is_empty() and "억울함" in P.status(G), "남은 억울함")
	var d: Dictionary = JSON.parse_string(JSON.stringify(G.peril))
	_check(P.load_state(d) == G.peril, "저장")
	P._clean(G, 100)
	_check(G.peril["stain"].is_empty() and not kid.has("barred"), "억울함이 풀림")
	# 아무도 남지 않았으면 가상의 먼 친족이 나타난다
	g = _setup()
	for o in G.people.values():
		if o["clan"] == G.lead and o["id"] != g["id"]:
			o["st"] = "dead"
	P.condemn(G, g["id"])
	G.kill_gen(g["id"], "처형되었다")
	G.follow_line()
	_check(not G.over and G.people[G.hero].get("fic", false), "가상의 먼 친족")

func _run() -> void:
	G = root.get_node("Game"); D = root.get_node("GameData")
	A = load("res://scripts/core/affairs.gd"); P = load("res://scripts/core/peril.gd")
	seed(7)
	_data(); _verdicts(); _walk(); _exile(); _event(); _fall()
	G.new_game("goguryeo", "four_kingdoms")
	_check(not P.on(G), "다른 시대에서는 돌지 않는다")
	print("벼슬길의 위기: ", "통과" if bad == 0 else "실패 %d" % bad)
	quit(1 if bad > 0 else 0)
