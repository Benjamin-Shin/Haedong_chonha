extends SceneTree
## 왕에게 올리는 출전 건의: 고를 수 있는 길, 가망, 거절과 승낙, 싸움의 결과와 책임, 성을 맡기, 시대마다 되는지.
## 실행: godot --headless --path . --script res://tests/campaign_test.gd
var bad := 0
var G
var GD
var C
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

## 군주가 아닌 벼슬아치를 주인공으로 앉힌다
func _setup(f: String, era: String = "", off: int = 3) -> Dictionary:
	G.new_game(f, era)
	var ruler: String = G.facs[f]["ruler"]
	var gs: Array = G.gens_of(f).filter(func(g): return g["id"] != ruler and g["clan"] != null and str(g["clan"]) != "")
	if gs.is_empty():
		return {}
	var g: Dictionary = gs[0]
	G.start_clan(str(g["clan"]), g["id"])
	G.pv(g)
	g["off"] = off; g["merit"] = 10; g["infl"] = 20; g["d"] = 3000; g["c"] = G.capital(f)
	for c in G.cities_of(f):
		if c.get("lord", "") == g["id"]:
			c.erase("lord")
	G.sync_fief()
	return g

func _run() -> void:
	G = root.get_node("Game")
	GD = root.get_node("GameData")
	G.met_path = ""
	C = load("res://scripts/core/campaign.gd")
	seed(5)
	# 1. 시대마다: 왕이 있는 나라라면 청할 수 있고, 가망이 있는 길이 나온다
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		GD.load_era(era)
		for fd in GD.factions.duplicate():
			if not fd.get("playable", false):
				continue
			var h := _setup(fd["id"], era)
			if h.is_empty() or not C.eligible(G):
				print("%s %s: 청할 수 없음" % [era, fd["id"]])
				continue
			var t0 := Time.get_ticks_msec()
			var rs: Array = C.routes(G)
			var ms := Time.get_ticks_msec() - t0
			print("%s %s: 길 %d · %dms · %s" % [era, fd["id"], rs.size(), ms, ", ".join(rs.slice(0, 5).map(func(r): return "%s>%s 승산%d 가망%d(%s)" % [G.cities[r["src"]]["name"], G.cities[r["tgt"]]["name"], r["odds"] * 100, r["sum"], r["why"]]))])
			for r in rs:
				_check(G.cities[r["tgt"]]["f"] != fd["id"] and G.cities[r["src"]]["f"] == fd["id"] and r["tgt"] in GD.adj[r["src"]], "맞닿지 않은 길")
			_check(not rs.is_empty() and rs.any(func(r): return r["sum"] > 0), "들어줄 만한 길이 없음: " + era + " " + fd["id"])
	# 2. 거절: 군사도 성도 그대로, 두 계절 기다린다. 승산이 없는 싸움은 왕이 듣지 않는다
	var g := _setup("silla")
	_check(C.can_lead(G) and C.wait(G) == 0, "대신이 군사를 이끌지 못함")
	var r: Dictionary = C.routes(G)[0]
	_check(r["n"] > 0 and r["gen"] != g["id"], "맡길 장수가 주인공임")
	var no: Dictionary = r.duplicate(true)
	no["sum"] = 0
	var tr0: int = G.total_troops("silla")
	var ans: Dictionary = C.submit(G, no)
	print(ans["text"])
	_check(not ans["yes"] and C.wait(G) == C.WAIT_NO and G.total_troops("silla") == tr0, "거절의 뒤처리")
	_check(C.submit(G, r) == {}, "기다리지 않고 다시 건의함")
	G.people = JSON.parse_string(JSON.stringify(G.people))
	G._fix_ints()
	_check(C.wait(G) == C.WAIT_NO and G.people[G.hero]["war_t"] is int, "불러온 뒤 기다림이 사라짐")
	var src: Dictionary = G.cities[r["src"]]
	var tgt: Dictionary = G.cities[r["tgt"]]
	_check(C.weigh(G, src, tgt, r["n"], 0.1)["sum"] == 0, "승산 없는 싸움을 받아들임")
	# 가망: 친하면 오르고, 동맹이면 내린다
	var p0: int = C.weigh(G, src, tgt, r["n"], 0.7)["sum"]
	G.ally[G.key("silla", tgt["f"])] = true
	_check(C.weigh(G, src, tgt, r["n"], 0.7)["sum"] < p0, "동맹국도 거리낌 없이 침")
	G.ally.erase(G.key("silla", tgt["f"]))
	var low: int = C.weigh(G, src, tgt, r["n"], 0.5)["sum"]
	Bonds.add(G, G.facs["silla"]["ruler"], G.hero, 60)
	_check(C.weigh(G, src, tgt, r["n"], 0.5)["sum"] > low, "친밀도가 가망을 올리지 않음")
	# 3. 승낙하고 남에게 맡겨 이김: 성이 넘어오고, 보탠 군사가 빠지고, 공을 얻고, 자리는 그대로
	for win in [true, false]:
		g = _setup("silla")
		var ps: Array = C.routes(G).filter(func(x): return not x["levy"].is_empty() and not G.cities[x["src"]].has("store"))
		_check(not ps.is_empty(), "군사를 보태는 길이 없음")
		var p: Dictionary = ps[0]
		p["sum"] = 100
		var lid: String = p["levy"].keys()[0]
		var before: int = G.cities[lid]["tr"]
		_check(p["n"] <= G.cities[p["src"]]["tr"] + p["levy"].values().reduce(func(a, b): return a + b, 0), "있는 군사보다 많이 나섬")
		ans = C.submit(G, p)
		_check(ans["yes"] and C.wait(G) == C.WAIT_YES, "가망 100인데 거절됨")
		G.cities[p["tgt"]]["tr"] = 100 if win else 200000
		var home: String = g["c"]
		var m0: int = g["merit"]
		var i0: int = g["infl"]
		var res: Dictionary = await C.march(G, p, false)
		print(ans["text"], "\n", res["note"])
		_check(res["win"] == win and (G.cities[p["tgt"]]["f"] == "silla") == win, "싸움의 결과")
		_check(G.cities[lid]["tr"] == before - p["levy"][lid], "보탠 군사가 빠지지 않음")
		_check(G.cities[p["src"]]["tr"] >= 0, "군사가 0보다 적음")
		_check((g["merit"] > m0 and g["infl"] > i0) if win else (g["merit"] == m0 and g["infl"] < i0), "건의한 공과 책임")
		_check(g["c"] == home and not C.can_settle(G, res), "맡겼는데 자리가 바뀜")
	# 4. 직접 이끌어 이김: 성주가 되거나 돌아간다
	for stay in [true, false]:
		g = _setup("silla")
		var p: Dictionary = C.routes(G)[0]
		p["sum"] = 100
		C.submit(G, p)
		G.cities[p["tgt"]]["tr"] = 100
		var home: String = g["c"]
		Posting.seen(G)
		var res: Dictionary = await C.march(G, p, true)
		_check(res["A"]["g"] == G.hero and res["win"], "주인공이 이끌지 않음")
		if not C.can_settle(G, res):
			print("  (주인공이 일기토에서 죽음)")
			continue
		C.settle(G, res, stay)
		_check(g["c"] == (p["tgt"] if stay else home), "맡기나 돌아가기")
		_check(Court.is_lord(G, g) == stay and G.cities[p["tgt"]].has("store") == stay, "성주 자리")
		_check((Posting.take(G) != {}) == stay, "자리 알림")
		if stay:
			# 5. 성주는 맡은 성의 군사를 빼고 청하고, 직접 이끌지 못한다
			_check(C.eligible(G) and not C.can_lead(G), "성주의 처지")
			_check(C.routes(G).all(func(x): return x["src"] != p["tgt"] and not x["levy"].has(p["tgt"])), "성주의 성에서 군사를 빼감")
	# 6. 청할 수 없는 처지
	g = _setup("silla")
	g["off"] = 0
	_check(not C.eligible(G) and C.routes(G) == [], "벼슬 없는 이가 건의함")
	g["off"] = 3
	G.facs["silla"]["ruler"] = g["id"]
	_check(not C.eligible(G), "왕이 건의함")
	print("CAMPAIGN_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
