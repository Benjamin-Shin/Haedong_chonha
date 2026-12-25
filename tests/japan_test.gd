extends SceneTree
## 일본 열도: 성과 길, 옛 저장과 시대 넘기기의 성 주인, 에미시의 끝, 섬으로 건너가는 원정과 임진왜란의 균형.
## 실행: godot --headless --path . --script res://tests/japan_test.gd            (빠른 검사)
##       godot --headless --path . --script res://tests/japan_test.gd -- war joseon joseon 1450 30 4   (원정: 시대 나라 해 햇수 판 수)
##       godot --headless --path . --script res://tests/japan_test.gd -- imjin 8  (임진왜란 결과: 판 수)

var G
var D
var fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("실패 ", what)


func _initialize() -> void:
	G = root.get_node("Game")
	D = root.get_node("GameData")
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] == "war":
		await _war(a[1], a[2], int(a[3]), int(a[4]), int(a[5]))
	elif a.size() > 0 and a[0] == "imjin":
		await _imjin(int(a[1]))
	else:
		await _rules()
		print("통과" if fails == 0 else "실패 %d" % fails)
	quit(1 if fails > 0 else 0)


func _japan() -> Array:
	return D.map["cities"].filter(func(c): return c.get("region", "") == "japan").map(func(c): return c["id"])


## 저장한 뒤에 명단에 더해진 바깥 나라 사람은 하던 판에도 나온다. 우리 쪽 사람은 더하지 않고 군주도 바뀌지 않는다
func _new_people() -> void:
	G.new_game("goryeo", "goryeo")
	G.t = (1050 - G.start_year) * 4
	G.facs["jurchen"]["alive"] = false
	var gone := []
	for p in D.people:
		if not p["ruler"] and (p["faction"] in ["wa", "china", "khitan", "jurchen", "ming"] or p["faction"] == "goryeo" and p["appear"] > 1050 and p["appear"] < 1060):
			gone.append(p)
			G.people.erase(p["id"])
	var rulers := {}
	for f in G.facs:
		rulers[f] = G.facs[f]["ruler"]
	var n: int = G.people.size()
	G._add_new_people()
	_check(G.people.size() > n + 100, "옛 저장에 새 인물이 더해지지 않는다")
	for p in gone:
		var g: Dictionary = G.people.get(p["id"], {})
		if p["faction"] == "goryeo" or p["death"] <= 1050:
			_check(g.is_empty(), "옛 저장에 더해지면 안 될 사람: " + p["name"])
		elif p["appear"] > 1050:
			_check(g.get("st", "") == "wait", "아직 때가 아닌 사람: " + p["name"])
		elif G.facs[p["faction"]]["alive"]:
			_check(g.get("st", "") == "act" and G.cities[g["c"]]["f"] == p["faction"], "옛 저장의 새 인물이 제 나라 성에 없다: " + p["name"])
		else:
			_check(g.get("st", "") == "free", "망한 나라의 새 인물: " + p["name"])
	for f in rulers:
		_check(G.facs[f]["ruler"] == rulers[f], "새 인물이 군주를 바꾼다: " + f)


## 에도 막부의 쇼군이 역사의 차례대로 잇는다
func _shoguns() -> void:
	var line: Array = D.people.filter(func(p): return p["clan"] == "tokugawa" and p["royal"] and p["appear"] > 1600)
	line.sort_custom(func(a, b): return a["appear"] < b["appear"])
	_check(line.map(func(p): return p["name"].split(" ")[1]) == ["이에미쓰", "이에쓰나", "쓰나요시", "이에노부", "이에쓰구", "요시무네", "이에시게", "이에하루", "이에나리", "이에요시", "이에사다", "이에모치", "요시노부"], "쇼군의 차례가 다르다")


func _rules() -> void:
	for e in [["north_south", "silla", 20], ["goryeo", "goryeo", 22], ["joseon", "joseon", 24], ["modern", "joseon", 18]]:
		G.new_game(e[1], e[0])
		var jp := _japan()
		_check(jp.size() == e[2], "%s: 일본 성 %d곳" % [e[0], jp.size()])
		# 열도의 모든 성에 길이 닿는다
		var seen := {jp[0]: true}
		var q: Array = [jp[0]]
		while not q.is_empty():
			for n in D.adj[q.pop_front()]:
				if n in jp and not seen.has(n):
					seen[n] = true
					q.append(n)
		_check(seen.size() == jp.size(), "%s: 길이 끊긴 성이 있다" % e[0])
		var p: Dictionary = D.map["projection"]
		_check(jp.all(func(id): return Rect2(0, 0, p["width"], p["height"]).has_point(D.city_pos[id])), "%s: 지도 밖의 성" % e[0])
		_check(jp.any(func(id): return D.sea.has(id + "|geumgwan")), "%s: 부산에서 건너가는 길" % e[0])
		# 옛 저장: 새 성이 없던 판을 읽으면 가까운 옛 성의 주인을 따른다
		var old: Array = ["tsukushi", "izumo", "kibi", "yamato"]
		var me: String = e[1]
		for id in jp:
			if id in old:
				G.cities[id]["f"] = me
			else:
				G.cities.erase(id)
		G._add_new_cities()
		_check(jp.all(func(id): return G.cities[id]["f"] == me or id == "isawa"), "%s: 일본을 차지한 저장에서 일본이 되살아난다" % e[0])
		G.new_game(e[1], e[0])
		G.cities.erase("tsushima")
		G._add_new_cities()
		_check(G.cities["tsushima"]["f"] == "wa", "%s: 옛 저장의 대마도가 부산의 주인에게 간다" % e[0])
	_new_people()
	G.new_game("joseon", "joseon")
	_shoguns()
	# 시대 넘기기: 열도를 모두 차지했으면 새 성도 따라온다
	G.new_game("silla", "four_kingdoms")
	for c in G.cities.values():
		if D.is_village(c["id"]):
			c["f"] = "silla"
	G.facs["wa"]["alive"] = false
	G.t = (int(D.era["end_year"]) - G.start_year) * 4
	G.over = false
	G.era_end = "year"
	if G.advance_era():
		_check(_japan().all(func(id): return G.cities[id]["f"] == "silla"), "차지한 일본이 다음 시대에 되살아난다")
		_check(not G.facs["wa"]["alive"], "망한 왜가 되살아난다")
	else:
		_check(false, "시대를 넘기지 못했다")
	# 에미시: 이사와는 802년까지 야마토의 밖이다
	G.new_game("silla", "north_south")
	_check(G.cities["isawa"]["f"] == "emishi" and G.facs["emishi"]["ruler"] == "jl_ns20", "에미시의 이사와")
	G.fixity = "silrok"
	G.skip_to(801)
	_check(G.cities["isawa"]["f"] == "emishi", "801년의 이사와")
	G.skip_to(803)
	_check(G.cities["isawa"]["f"] == "wa" and not G.facs["emishi"]["alive"], "802년 이사와성")
	G.new_game("goryeo", "goryeo")
	G.fixity = "silrok"
	for y in [1100, 1200, 1280, 1350]:
		G.skip_to(y)
		var held: int = _japan().filter(func(id): return not G.gens_in(id, "wa").is_empty()).size()
		print("  %d년: 장수가 있는 일본 성 %d곳, 군사 %d" % [y, held, G.total_troops("wa")])


## 일본과 맞닿은 우리 성으로 뒤쪽 성들의 남는 군사를 한 걸음씩 모으고, 승산이 6할을 넘으면 친다 (플레이어의 원정 흉내).
func _expedition(me: String) -> void:
	var gap := {}
	var q: Array = []
	for c in G.cities_of(me):
		if G.neighbors(c["id"]).any(func(o): return o["f"] == "wa"):
			gap[c["id"]] = ""
			q.append(c["id"])
	while not q.is_empty():
		var id: String = q.pop_front()
		for n in D.adj[id]:
			if not gap.has(n) and G.cities[n]["f"] == me:
				gap[n] = id
				q.append(n)
	for id in gap:
		var c: Dictionary = G.cities[id]
		if gap[id] != "" and c["tr"] > 6000:
			var n := int((c["tr"] - 5000) * 0.5)
			c["tr"] -= n
			G.cities[gap[id]]["tr"] += n
	var tries := 0
	for id in gap:
		var c: Dictionary = G.cities[id]
		if gap[id] != "" or tries >= 3 or c["f"] != me or c["used"] >= G.max_act(c):
			continue
		var best := {}
		for o in G.neighbors(id):
			if o["f"] != "wa":
				continue
			var n := int(c["tr"] * 0.8)
			var g: String = G.best_gen(id, me)
			var odds: float = Battle.odds(G, {"g": g, "f": me, "tr": n, "train": c["train"], "tactic": "front"},
				{"g": G.best_gen(o["id"], "wa"), "f": "wa", "tr": o["tr"], "train": o["train"], "def": o["def"], "terrain": G.battlefield(id, o["id"])}, 16)
			if n >= 3000 and odds > 0.6 and odds > best.get("p", 0.0):
				best = {"p": odds, "o": o, "g": g, "n": n}
		if not best.is_empty():
			tries += 1
			await G.attack(c, best["o"], best["g"], best["n"], "front")


## 컴퓨터에게 맡긴 우리 나라가 평화를 깨고 일본을 친다. 다섯 해마다 우리가 쥔 일본 성을 센다.
func _war(era: String, me: String, y: int, years: int, runs: int) -> void:
	var Ai = load("res://scripts/core/ai.gd")
	for r in runs:
		G.new_game(me, era)
		G.fixity = "silrok"
		G.skip_to(y)
		G.fired["peace_broken|" + G.key(me, "wa")] = true
		G.set_rel(me, "wa", -80)
		var home: int = G.cities_of(me).size()
		var line := "판 %d: 군사 %d 대 %d ·" % [r + 1, G.total_troops(me), G.total_troops("wa")]
		for i in years * 4:
			if not G.facs[me]["alive"]:
				break
			await _expedition(me)
			await Ai.run(G, me)
			await G.end_turn()
			G.over = false
			for fk in G.pending_choices.duplicate():
				G.resolve_fork(fk, 0)
			G.stories.clear()
			if i % 20 == 19:
				var held: int = _japan().filter(func(id): return G.cities[id]["f"] == me).size()
				line += " %d년 일본 %d/%d 본토 %d/%d" % [G.year(), held, _japan().size(), G.cities_of(me).size() - held, home]
		print(line)


func _imjin(runs: int) -> void:
	var tally := {}
	var lost := {}   # 원정이 빼앗은 성의 수
	for r in runs:
		G.new_game("joseon", "joseon")
		G.fixity = "silrok"
		G.skip_to(1600)
		for k in ["tsushima_1419", "imjin_1592", "jeongyu_1597"]:
			var n := "%s:%s" % [k, G.outcomes.get(k, "-")]
			tally[n] = tally.get(n, 0) + 1
		for c in G.chron:
			for k in ["임진왜란", "정유재란"]:
				if (k + "이 끝나다") in c["t"]:
					lost[k] = lost.get(k, []) + [c["t"].count(",") + 1]
		if r == 0:
			print("  1600년 군사: 조선 %d, 일본 %d" % [G.total_troops("joseon"), G.total_troops("wa")])
	print(tally, " 빼앗긴 성 ", lost)
