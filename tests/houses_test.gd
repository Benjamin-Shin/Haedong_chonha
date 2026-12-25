extends SceneTree
## 가문 사이의 일 (scripts/core/houses.gd)을 확인한다. 화면을 찍으려면 xvfb로 열고 폴더를 준다.
## godot --headless --path . --script res://tests/houses_test.gd

var G
var Houses   # 자동으로 여는 GameData를 쓰는 스크립트라 첫 프레임 뒤에 연다
var Bonds
var Feats
var bad := 0

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "  FAIL  ") + what)
	if not ok:
		bad += 1

func _start(f: String, era: String, clan: String = "") -> void:
	G.new_game(f, era)
	var best := ""
	for g in G.people.values():
		if g["f"] == f and g["st"] == "act" and g["clan"] != null and (clan == "" or g["clan"] == clan) and Houses.of(G, g) != Houses.royal(G, f):
			if best == "" or G.pv(g)["off"] > G.people[best]["off"]:
				best = g["id"]
	if best == "":   # 왕실 말고는 가문이 밝혀지지 않은 나라
		best = G.found_clan("진", "noble", G.capital(f))
	G.start_clan(G.people[best]["clan"], best)
	G.people[best]["gold"] = 5000

func _init() -> void:
	await process_frame
	G = root.get_node("Game")
	Houses = load("res://scripts/core/houses.gd")
	Bonds = load("res://scripts/core/bonds.gd")
	Feats = load("res://scripts/core/feats.gd")
	seed(7)
	if "long" in OS.get_cmdline_user_args():
		await _long()
		return
	print("[순위]")
	for s in [["silla", "four_kingdoms"], ["baekje", "four_kingdoms"], ["silla", "north_south"], ["goryeo", "goryeo"], ["joseon", "joseon"], ["joseon", "modern"]]:
		_start(s[0], s[1])
		var ls: Array = Houses.list(G, G.player)
		var foes: Array = G.houses["foes"].map(func(h): return Houses.name_of(G, h))
		print("    %s %s: 집안 %d · %s" % [s[1], s[0], ls.size(), ", ".join(ls.slice(0, 5).map(func(r): return "%s %d" % [Houses.name_of(G, r["id"]), r["power"]]))])
		print("      맞수: ", foes)
		_check(ls.size() >= 2 and Houses.place(G, ls) > 0, "겨룰 집안이 있고 우리도 순위에 있다")
		_check(not Houses.royal(G, G.player) in ls.map(func(r): return r["id"]), "왕실은 순위에 없다")

	print("[은혜와 원한]")
	_start("joseon", "joseon")
	var foe: String = Houses.list(G, G.player).filter(func(r): return r["id"] != G.lead)[0]["id"]
	Houses.add(G, G.lead, foe, -30, "모함을 당함")
	Houses.yearly(G)
	_check(Houses.ours(G, foe) == -29, "해마다 1씩 옅어진다")
	Houses.add(G, G.lead, foe, -40, "왕에게 고발함")
	Houses.yearly(G)
	_check(Houses.ours(G, foe) == -69 and Houses.label(-69) == "원수", "깊은 원한은 옅어지지 않는다")
	_check(foe in G.houses["foes"], "원수는 맞수가 된다")
	var man: Dictionary = G.people.values().filter(func(g): return g["st"] == "act" and Houses.of(G, g) == foe)[0]
	_check(Houses.malice(G, man["id"]) > 1.5, "원수는 우리를 더 노린다")
	_check(Bonds.base(G, man["id"], G.hero) < Bonds.base(G, G.hero, man["id"]) + 40 and Houses.lean(G, man, G.people[G.hero]) == -20, "집안의 원한이 친밀도에 밴다")

	print("[화해와 혼담]")
	var tries := 0
	while Houses.ours(G, foe) == -69 and tries < 40:
		G.houses.erase("asked")
		Houses.peace(G, foe)
		tries += 1
	_check(Houses.ours(G, foe) == -44, "화해하면 25 풀린다")
	Houses.add(G, G.lead, foe, -20, "모함을 당함")
	G.people[G.hero].erase("spouse")
	G.people[G.hero]["gold"] = 90000
	tries = 0
	while not G.people[G.hero].has("spouse") and tries < 200:
		G.hero_ap = 2
		Houses.propose(G, G.hero, foe)
		tries += 1
	print("    ", G.people[G.hero]["name"], " + ", G.people[G.hero].get("spouse"), " · ", Houses.why(G, foe))
	_check(str(G.people[G.hero]["spouse"]).begins_with(Houses.surname(G, foe)), "배우자는 그 집안의 성씨를 쓴다")
	_check(Houses.kin(G, foe) and Houses.malice(G, man["id"]) == 0.0, "사돈은 우리를 노리지 않는다")
	Feats.check(G)
	_check(G.feats.has("foe_wed"), "업적 「원수를 사돈으로」")
	_check(Houses.propose(G, G.hero, foe) == "", "이미 혼인한 사람은 혼담을 넣을 수 없다")

	print("[가풍]")
	_check(not Houses.can_pick_way(G), "처음에는 고를 수 없다")
	for i in 15:
		Houses._mark(G, "t%d" % i, 1)
	Houses.pick_way(G, "learn")
	_check(Houses.way(G, "learn") == 2 and Houses.way(G, "arms") == 0, "학문 2단계")
	var s := [50, 50, 50, 50, 50]
	Houses.raise(G, G.lead, s)
	_check(s == [50, 50, 54, 54, 50], "아이의 지력과 정치가 오른다")
	Houses.pick_way(G, "arms")
	_check(G.houses["way"]["kind"] == "learn", "한 번 고르면 바꿀 수 없다")

	print("[저장]")
	var keep: Dictionary = G.houses.duplicate(true)
	G.save_game()
	G.load_game()
	_check(Houses.ours(G, foe) == int(keep["ties"][Houses._key(G.lead, foe)]["v"]) and Houses.way(G, "learn") == 2, "저장하고 불러와도 그대로다")
	G.houses = {}
	Houses.yearly(G)
	_check(Houses.way_pts(G) <= 1, "규칙이 없던 저장은 지난 일을 가풍으로 치지 않는다")

	print("[신분이 낮은 가문]")
	G.new_game("joseon", "joseon")
	var c: String = G.capital("joseon")
	var h: String = G.found_clan("마", "slave", c)
	G.start_clan(G.people[h]["clan"], h)
	var ps: Array = Houses.list(G, G.player).filter(func(r): return r["id"] != G.lead)
	_check(Houses.low(G) and G.houses["foes"].is_empty(), "노비 가문은 맞수가 없다")
	var other: String = Houses.patron_foe(G, ps[1]["id"])
	print("    ", Houses.take_patron(G, ps[1]["id"]))
	_check(Houses.ours(G, ps[1]["id"]) == 20 and Houses.ours(G, other) == -20, "후원 가문과 가까워지고 그 맞수와 멀어진다")
	var gold: int = G.people[h]["gold"]
	Houses.yearly(G)
	_check(G.people[h]["gold"] == gold + 40, "해마다 살림을 거든다")

	print("실패 %d" % bad)
	quit(1 if bad else 0)

## 자동으로 60년씩 돌린다: -- long 시대 나라
func _long() -> void:
	print("[오래 돌리기]")
	for s2 in [Array(OS.get_cmdline_user_args()).slice(1, 3)]:
		_start(s2[1], s2[0])
		G.fixity = "yeonui"
		var t0 := Time.get_ticks_msec()
		for i in 240:
			for x in Houses.singles(G).slice(0, 1):
				if i % 12 == 0:
					G.people[G.hero]["gold"] += 200
					var ms: Array = Houses.matches(G, x["id"])
					Houses.propose(G, x["id"], ms.pick_random()["id"] if not ms.is_empty() else "")
			await G.end_turn()
			G.pending_choices.clear(); G.stories.clear(); G.reports.clear()
			if Houses.can_pick_way(G):
				Houses.pick_way(G, "match")
			if G.over:
				break
		var ls2: Array = Houses.list(G, G.player)
		print("    %s %s · 세도 %d위/%d · 가풍 %d단계 (%d) · 맞수 %s · 사이 %s · %dms/계절" % [G.date_str(), G.mode_label(), Houses.place(G, ls2), ls2.size(), Houses.way_level(G), Houses.way_pts(G),
			G.houses["foes"].map(func(x): return Houses.name_of(G, x)), G.houses["ties"].keys().map(func(k): return "%s %d" % [k, G.houses["ties"][k]["v"]]).slice(0, 8), (Time.get_ticks_msec() - t0) / 240])
		var tops: Array = G.chron.filter(func(x): return "세도가 가장" in x["t"])
		print("    1위가 바뀐 횟수 %d: %s" % [tops.size(), tops.slice(0, 4).map(func(x): return x["t"])])
		_check(tops.size() <= 24, "연표가 순위로 넘치지 않는다")
	print("실패 %d" % bad)
	quit(1 if bad else 0)
