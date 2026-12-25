extends SceneTree
## 찾아오는 일: 자료의 칸, 오는 수, 답의 효과와 일손, 뒤끝, 저울, 승진 조건, 저장, 다른 시대는 그대로인지.
## 실행: godot --headless --path . --script res://tests/affairs_test.gd
var bad := 0
var G
var D
var A    # Affairs. autoload를 쓰는 스크립트라 실행한 뒤에 부른다
var Co   # Court
const FX := ["merit", "fame", "gold", "infl", "king", "who", "other", "patron", "pop", "store", "army", "scale", "off", "rung", "big", "house", "wed", "rise", "goal"]

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _setup(off := 1, era := "joseon", fac := "joseon") -> Dictionary:
	G.new_game(fac, era)
	var y := int(D.era["start_year"])
	var p: Dictionary = D.people.filter(func(x): return x["faction"] == fac and x["clan"] != null and int(x["appear"]) <= y and int(x["death"]) > y + 12 and not x["ruler"] and not x["royal"])[0]
	G.start_clan(p["clan"], p["id"])
	var g: Dictionary = G.people[G.hero]
	g["off"] = off
	g["d"] = 999
	g["gold"] = 5000
	g["c"] = G.capital(fac)
	G.affairs = A.fresh()
	A.sync(G)
	return g

func _card(id: String) -> Dictionary:
	var k := {"id": id, "who": "", "other": "", "city": G.people[G.hero]["c"]}
	for role in ["senior", "junior", "peer"]:
		var who: String = A._person(G, role)
		if who != "":
			k["who"] = who
			k["other"] = who
	var d: Dictionary = A.def(id)
	if d["from"] in A.HOUSES:
		k["house"] = Houses.of(G, G.people[k["who"]])
	if d.has("mate"):
		G.people[G.hero].erase("spouse")
		k["mate"] = G.hero
	G.affairs["cards"] = [k]
	return k

func _data() -> void:
	var ids := {}
	var after: Dictionary = A.pack()["after"]
	var used := {}
	for d in A.pack()["cards"].filter(func(x): return not x.has("peril")):   # 위기의 카드는 peril_test에서 본다
		_check(not ids.has(d["id"]), "같은 id: " + d["id"])
		ids[d["id"]] = true
		_check(d["from"] in ["king", "people", "patron", "rival", "senior", "junior", "peer"] + A.HOUSES and d["opts"].size() in [2, 3], "일의 틀: " + d["id"])
		_check(not d["title"].is_empty() and not "—" in str(d), "글: " + d["id"])
		if "{who}" in str(d):
			_check(d["from"] in ["patron", "rival", "senior", "junior", "peer"] + A.HOUSES, "{who}가 없는 일: " + d["id"])
		if "{mate}" in str(d) or "\"wed\"" in str(d["opts"]):
			_check(d.has("mate"), "{mate}가 없는 일: " + d["id"])
		if "{other}" in str(d):
			_check(d.has("other"), "{other}가 없는 일: " + d["id"])
		for o in d["opts"]:
			var fxs: Array = [o["fx"]]
			_check(o.has("r") != o.has("try"), "결과 글: %s %s" % [d["id"], o["t"]])
			if o.has("try"):
				fxs += [o["try"]["ok"]["fx"], o["try"]["no"]["fx"]]
				_check(A.STATS.has(o["try"]["s"]), "능력치: " + d["id"])
			for fx in fxs:
				for k in fx:
					_check(k in FX, "모르는 효과 %s: %s" % [k, d["id"]])
			# 잃는 것 없이 얻기만 하는 답은 없다 (갈림길은 해마다 잃는 것이 있다)
			var loss: bool = o.has("later") or fxs.any(func(fx): return fx.keys().any(func(k): return k != "scale" and fx[k] < 0))
			_check(loss or d.has("path") or o["fx"].size() <= 4 and d["opts"].size() == 3 and (o["fx"].get("merit", 0) + o["fx"].get("fame", 0)) <= 9, "값이 없는 답: %s %s" % [d["id"], o["t"]])
			if o.has("later"):
				_check(after.has(o["later"]["id"]) and o.has("hint"), "뒤끝: " + d["id"])
				used[o["later"]["id"]] = true
		_check(d.has("big") == d["opts"].any(func(o): return o["fx"].has("big") or o.has("try") and o["try"]["ok"]["fx"].has("big")), "큰일 표시: " + d["id"])
	_check(used.size() == after.size(), "쓰지 않는 뒤끝")
	_check(ids.size() >= 40, "일의 수")

func _answers() -> void:
	# 모든 일의 모든 답: 일손 하나를 쓰고, 빈칸이 남지 않고, 값이 끝을 넘지 않는다
	for d in A.pack()["cards"].filter(func(x): return not x.has("peril")):   # 위기의 카드는 peril_test에서 본다
		for i in d["opts"].size():
			for off in [1, 3]:
				_setup(off)
				var c := _card(d["id"])
				var said: String = A.body(G, c) + A.from(G, c) + A.option_text(G, c, d["opts"][i])
				var res: String = A.answer(G, c, i)
				_check(res != "" and G.hero_ap == G.HERO_AP - (0 if d.has("path") else 1), "답할 수 없음: %s %d" % [d["id"], i])
				_check(not "{" in said + res and not "(이)" in said + res and not "이(가)" in said + res and not "(과)" in said + res and not "(와)" in said + res, "빈칸: %s" % said)
				var g: Dictionary = G.people[G.hero]
				_check(g["off"] >= 1 and g["merit"] >= 0 and g["gold"] >= 0 and g["infl"] in range(0, 101), "값: " + d["id"])
				_check(A.answer(G, c, i) == "", "두 번 답함")

func _rules() -> void:
	var g := _setup(2)
	g["merit"] = 500
	var need: int = A.YEARS[2] * 4
	G.affairs["rung"] = 3   # 이 단계의 끝 칸. 칸을 오르는 규칙은 ladder_test가 본다
	Bonds.add(G, G.facs["joseon"]["ruler"], G.hero, 200)
	_check(A.wait_left(G) == need and not A.may_rise(G, g), "머문 햇수가 없는데 오름")
	G.t += need
	_check(A.wait_left(G) == 0 and not A.may_rise(G, g), "큰일 없이 대신이 됨")
	Co.promote(G, g)
	_check(g["off"] == 2, "promote가 조건을 보지 않음")
	A.deed(G, G.hero)
	_check(A.may_rise(G, g), "조건이 찼는데 못 오름")
	Co.promote(G, g)
	A.sync(G)
	_check(g["off"] == 3 and A.wait_left(G) == A.YEARS[3] * 4 and A.big_left(G) == 2, "대신이 된 뒤의 조건")
	G.affairs["scale"] = -50
	_check(A.wait_left(G) == (A.YEARS[3] - 1) * 4, "왕의 뜻이 승진을 당기지 않음")
	var other: Dictionary = G.gens_of("joseon").filter(func(o): return o["id"] != G.hero)[0]
	_check(A.may_rise(G, other), "다른 사람의 승진을 막음")
	# 정무 보좌는 한 계절에 처음 한 번만 제대로
	g = _setup(1)
	var first: Array = A.duty(G)
	_check(first[0] >= A.DUTY[0] and first[1] == A.DUTY_LOY[0] and A.duty(G) == [A.DUTY_MORE, A.DUTY_LOY[1]], "정무 보좌의 공적과 민심")
	# 출전·순찰도 정무 보좌와 똑같이 머무는 성의 민심을 올린다
	for track in ["civ", "mil"]:
		g = _setup(1)
		g["trk"] = track
		_check(Offices.track(g) == track, "갈래를 바꾸지 못함: " + track)
		var c: Dictionary = G.cities[g["c"]]
		c["loy"] = 50
		var merit: int = g["merit"]
		G.hero_ap = 2
		var said: String = G.hero_act("duty")
		_check(c["loy"] == 53 and g["merit"] > merit and said.contains("민심 +3"), "%s: 첫 일의 민심과 공적" % track)
		G.hero_act("duty")
		_check(c["loy"] == 54, "%s: 같은 계절에 되풀이한 민심" % track)
		c["loy"] = 100
		G.hero_ap = 1
		_check(not G.hero_act("duty").contains("민심") and c["loy"] == 100, "%s: 민심이 100을 넘음" % track)
	# 공론으로 기울면 명성이 절반 더
	G.affairs["scale"] = 60
	_check(A.real(G, _card("water"), {"fame": 10})["fame"] == 15, "공론의 명성")

func _seasons() -> void:
	# 오는 수, 다시 오는 사이
	seed(5)
	var g := _setup(2)
	var n := [0, 0, 0]
	var last := {}
	for i in 400:
		G.t = i % 300
		if i == 300:
			last.clear()
			G.affairs = A.fresh()
			A.sync(G)
		G.affairs["cards"] = []
		A.draw(G)
		n[G.affairs["cards"].size()] += 1
		for c in G.affairs["cards"]:
			_check(G.t - last.get(c["id"], -99) >= A.COOLDOWN, "너무 빨리 다시 옴: " + c["id"])
			last[c["id"]] = G.t
	print("오는 수 0·1·2: ", n)
	_check(n[0] < 180 and n[2] > 60, "오는 수의 몫")
	# 그냥 두면 조금 잃고 지나간다
	g = _setup(2)
	_card("bridge")
	var loy: int = G.cities[g["c"]]["loy"]
	A.season(G)
	_check(G.cities[g["c"]]["loy"] == maxi(0, loy - 2), "지나간 일의 값")
	# 뒤끝
	g = _setup(3)
	G.affairs["later"] = [{"t": G.t, "id": "ledger_out", "who": "", "other": "", "city": g["c"]}]
	A.season(G)
	_check(g["off"] == 2 and G.affairs["later"].is_empty() and G.affairs["cards"].any(func(c): return c.get("after", false)), "뒤끝이 오지 않음")
	_check(G.affairs["off"] == 2 and G.affairs["since"] == G.t, "강등 뒤에 햇수를 다시 세지 않음")
	# 재야에게는 오지 않는다
	g["st"] = "free"
	_check(not A.eligible(G), "재야에게 일이 옴")
	A.season(G)
	_check(G.affairs["cards"].is_empty(), "재야에게 카드가 남음")

## 맞수 가문이 가져오는 일: 자리마다 맞는 집안이 오고, 집안 사이와 혼인이 실제로 바뀐다
func _rivals() -> void:
	var g := _setup(2)
	g.erase("spouse")
	Houses.setup(G)
	var foes: Array = G.houses["foes"]
	_check(not foes.is_empty(), "맞수가 없음")
	var who: String = Houses.callers(G)["foe"]
	_check(Houses.of(G, G.people[who]) in foes, "맞수가 아닌 집안이 옴")
	var ids := func() -> Array: return A._ready(G).map(func(x): return x[0]["id"])
	_check("foe_feast" in ids.call() and "suitor" in ids.call(), "맞수나 혼담이 오지 않음")
	_check(not "grudge_letter" in ids.call() and not "kin_loan" in ids.call(), "원한도 은혜도 없는데 옴")
	_check(not "post_contest" in ids.call(), "승진이 먼데 자리를 다툼")
	G.t += A.YEARS[2] * 4 - A.NEAR
	_check("post_contest" in ids.call(), "승진이 가까운데 다투지 않음")
	var h: String = foes[0]
	Houses.add(G, G.lead, h, -60, "시험")
	_check("grudge_letter" in ids.call() and "grudge_match" in ids.call(), "원한 있는 집안이 오지 않음")
	# 원수와 혼인하면 사돈이 되고 업적의 조건이 찬다
	var man: Dictionary = G.gens_of("joseon").filter(func(o): return Houses.of(G, o) == h)[0]
	var k := {"id": "grudge_match", "who": man["id"], "other": "", "city": g["c"], "house": h, "mate": G.hero}
	G.affairs["cards"] = [k]
	var gold: int = g["gold"]
	var res: String = A.answer(G, k, 0)
	_check(g.has("spouse") and Houses.kin(G, h) and Houses.ours(G, h) == 0 and G.houses.has("foe_wed") and g["gold"] == gold - 120, "혼담이 이루어지지 않음: " + res)
	_check("suitor" not in ids.call() or Houses.mate(G) != G.hero, "혼인한 사람에게 혼담이 옴")
	# 짝이 이미 생겼으면 받아들일 수 없다
	k = {"id": "suitor", "who": man["id"], "other": "", "city": g["c"], "house": h, "mate": G.hero}
	_check(not A.can(G, A.def("suitor")["opts"][0], k) and A.can(G, A.def("suitor")["opts"][1], k), "짝이 있는데 혼담을 받음")
	# 양보하면 가까워지고 상대의 공적이 오른다. 그냥 두면 조금 멀어진다
	h = foes[1]
	man = G.gens_of("joseon").filter(func(o): return Houses.of(G, o) == h)[0]
	k = {"id": "post_contest", "who": man["id"], "other": "", "city": g["c"], "house": h}
	G.affairs["cards"] = [k]
	var v: int = Houses.ours(G, h)
	var merit: int = man["merit"]
	A.answer(G, k, 2)
	_check(Houses.ours(G, h) == v + 25 and man["merit"] == merit + 15, "양보의 값")
	k = {"id": "foe_feast", "who": man["id"], "other": "", "city": g["c"], "house": h}
	G.affairs["cards"] = [k]
	A.season(G)
	_check(Houses.ours(G, h) == v + 22, "그냥 둔 일의 집안 사이")
	# 25년 동안 가문의 일이 얼마나 오는가
	var n := 0
	var all := 0
	_setup(2)
	for i in 100:
		G.t += 1
		G.affairs["cards"] = []
		A.draw(G)
		for c in G.affairs["cards"]:
			all += 1
			n += 1 if c.get("house", "") != "" else 0
	print("25년에 온 일 %d, 그 가운데 가문의 일 %d" % [all, n])
	_check(n >= 6 and n <= all / 2, "가문의 일의 몫")

## 왕의 성격을 따르는 일: 맞는 왕 밑에서만 오고, 기록이 궁궐뿐인 왕에게는 잔치의 일이 오지 않는다
func _moods() -> void:
	var g := _setup(2)
	var F: Dictionary = G.facs["joseon"]
	var king: Dictionary = G.people[F["ruler"]]
	var came := func() -> Array: return A._ready(G).map(func(x): return x[0]).filter(func(d): return d.has("mood")).map(func(d): return d["id"])
	for d in A.pack()["cards"].filter(func(x): return x.has("mood")):
		_check(d["mood"].all(func(m): return m in Royal.data()["kinds"]) and d.get("topic", "palace") in Royal.data()["whims"].map(func(w): return w["id"]), "성격과 씀씀이: " + d["id"])
	var recs: Array = Royal.data()["kings"]
	var fake := {"id": king["id"], "name": king["name"], "kind": "normal"}
	recs.append(fake)
	_check(came.call().is_empty(), "보통 왕에게서 옴")
	fake["kind"] = "tyrant"
	_check("last_word" in came.call() and "jailed_voice" in came.call() and not "king_granary" in came.call(), "포악한 왕의 일")
	fake["kind"] = "kind"
	_check(came.call() == ["king_granary"], "어진 왕의 일")
	fake["kind"] = "lavish"
	_check("feast_grain" in came.call() and not "last_word" in came.call(), "사치스러운 왕의 일")
	fake["only"] = ["palace"]
	_check("palace_men" in came.call() and not "feast_grain" in came.call() and not "king_purse" in came.call(), "기록에 없는 씀씀이가 옴")
	recs.erase(fake)
	# 군량이 드는 답: 나라의 군량에서 나가고, 모자라면 고를 수 없다
	F["food"] = 5000
	var k := _card("feast_grain")
	A.answer(G, k, 0)
	_check(F["food"] == 1000 and "나라 군량 -4000" in k["result"], "군량이 나가지 않음: " + k["result"])
	k = _card("feast_grain")
	_check(not A.can(G, A.def("feast_grain")["opts"][0], k) and A.can(G, A.def("feast_grain")["opts"][2], k), "없는 군량을 냄")

func _keep() -> void:
	_setup(2)
	A.draw(G, 1)
	G.affairs["later"] = [{"t": 9, "id": "gift_out", "who": "", "other": "", "city": G.capital("joseon")}]
	var d: Dictionary = JSON.parse_string(JSON.stringify(G.affairs))
	var back: Dictionary = A.load_state(d)
	_check(JSON.stringify(back) == JSON.stringify(G.affairs) and back["since"] is int, "저장하고 불러온 값이 다름")
	_check(A.load_state({})["cards"] == [], "옛 저장 파일")

func _others() -> void:
	_setup(1, "goryeo", "goryeo")
	_check(not A.on(G) and A.may_rise(G, G.people[G.hero]), "고려에서 돌고 있음")
	A.season(G)
	_check(G.affairs["cards"].is_empty(), "고려에 일이 옴")
	G.new_game("joseon", "joseon")
	_check(not A.on(G), "나라로 시작했는데 돌고 있음")

func _run() -> void:
	G = root.get_node("Game")
	D = root.get_node("GameData")
	A = load("res://scripts/core/affairs.gd")
	Co = load("res://scripts/core/court.gd")
	G.met_path = ""
	seed(3)
	_setup()
	_data()
	_answers()
	_rules()
	_seasons()
	_rivals()
	_moods()
	_keep()
	_others()
	print("찾아오는 일: ", "통과" if bad == 0 else "실패 %d" % bad)
	quit(1 if bad else 0)
