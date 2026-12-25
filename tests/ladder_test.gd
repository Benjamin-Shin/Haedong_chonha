extends SceneTree
## 벼슬 사다리: 자료의 틀, 칸을 오르고 내리는 조건, 당상의 문턱, 갈림길, 칸이 주는 것, 알림, 저장, 다른 나라와 시대.
## 실행: godot --headless --path . --script res://tests/ladder_test.gd
var bad := 0
var G
var D
var A    # autoload를 쓰는 스크립트라 실행한 뒤에 부른다
var L
var O

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _setup(off := 1, trk := "civ") -> Dictionary:
	G.new_game("joseon", "joseon")
	var p: Dictionary = D.people.filter(func(x): return x["faction"] == "joseon" and x["clan"] != null and int(x["appear"]) <= 1392 and int(x["death"]) > 1404 and not x["ruler"] and not x["royal"])[0]
	G.start_clan(p["clan"], p["id"])
	var g: Dictionary = G.people[G.hero]
	g["off"] = off; g["trk"] = trk; g["merit"] = 0; g["d"] = 999; g["c"] = G.capital("joseon")
	G.affairs = A.fresh()
	A.sync(G)
	return g

func _data() -> void:
	_setup()
	var s: Dictionary = L.system("joseon")
	var last := 0
	for i in s["rungs"].size():
		var r: Dictionary = s["rungs"][i]
		_check(int(r["off"]) >= last and (r["gain"] != "" or i == 0), "칸의 차례와 얻는 것: " + r["name"])
		last = int(r["off"])
		for rows in [r["civ"], r["mil"]] + r.get("paths", {}).values():
			_check(int(rows[0][0]) == 0, "첫 해: " + r["name"])
			for k in range(1, rows.size()):
				_check(int(rows[k][0]) > int(rows[k - 1][0]), "해의 차례: %s %s" % [r["name"], rows[k][1]])
	_check(s["rungs"].size() == 11 and last == 4, "칸의 수")
	for d in A.pack()["cards"]:
		if d.has("on"):
			_check(s["paths"][d["on"]]["trk"] == d.get("trk", s["paths"][d["on"]]["trk"]), "길의 일: " + d["id"])
	for p in s["paths"]:
		_check(A.pack()["cards"].filter(func(d): return d.get("on", "") == p).size() == 3, "길마다 일 셋: " + p)

func _climb() -> void:
	var g := _setup()
	_check(L.at(G, g) == 0 and O.own_post(G, g) == "정9품 직관", "첫 자리: " + O.own_post(G, g))
	G.t += 40
	L.season(G)
	_check(L.at(G, g) == 0, "공적 없이 오름")
	g["merit"] = 30
	G.t = int(G.affairs["since"]) + 1
	L.season(G)
	_check(L.at(G, g) == 0, "햇수 없이 오름")
	Posting.seen(G)
	G.t = int(G.affairs["since"]) + 6
	L.season(G)
	_check(L.at(G, g) == 1 and g["merit"] == 30, "한 칸 오름")
	var scene: Dictionary = Posting.take(G)
	_check(not scene.is_empty() and "정8품" in str(scene) and "이제 사관" in str(scene), "오른 것을 알리지 않음: " + str(scene))
	_check(not A.may_rise(G, g), "끝 칸이 아닌데 큰 단계가 오름")
	G.t = int(G.affairs["since"]) + 16
	L.season(G)
	_check(L.at(G, g) == 2 and A.may_rise(G, g), "끝 칸에서 큰 단계로")
	load("res://scripts/core/court.gd").promote(G, g)
	A.sync(G)
	_check(g["off"] == 2 and L.at(G, g) == 3 and G.affairs["rung"] == 0 and A.goal_name(G) == "정5품", "정6품")
	# 내려가기: 한 칸씩, 큰 단계의 첫 칸에서는 아래 단계의 끝 칸으로
	_check(L.demote(G) and g["off"] == 1 and L.at(G, g) == 2, "아래 단계의 끝 칸")
	_check(L.demote(G) and L.at(G, g) == 1 and L.demote(G) and L.at(G, g) == 0 and not L.demote(G), "바닥까지")
	_check(int(G.affairs["since"]) <= G.t, "머문 햇수가 앞날로 감")

func _gate() -> void:
	var g := _setup(2)
	g["merit"] = 99
	G.affairs["rung"] = 3
	G.affairs["big"] = 1
	G.t += 40
	var king: String = G.facs["joseon"]["ruler"]
	Bonds.add(G, king, G.hero, -300)
	_check(not A.may_rise(G, g) and "왕과 친밀도 -100/10" in A.goal(G), "왕이 꺼리는데 당상에 오름: " + A.goal(G))
	G.affairs["scale"] = A.LEAN
	_check(A.may_rise(G, g), "공론이 받쳐 주는데 막힘")
	G.affairs["scale"] = 0
	Bonds.add(G, king, G.hero, 110)
	_check(A.may_rise(G, g), "왕의 마음을 얻었는데 막힘")

func _paths() -> void:
	for trk in ["civ", "mil"]:
		for i in 2:
			var g := _setup(2, trk)
			A.season(G)
			_check(not G.affairs["cards"].any(func(c): return A.is_free(c)), "정6품에 갈림길이 옴")
			G.affairs["rung"] = 1
			A.season(G)
			A.season(G)
			var fork: Array = G.affairs["cards"].filter(func(c): return A.is_free(c))
			_check(fork.size() == 1, "갈림길이 하나 남아 있어야 함: %d" % fork.size())
			G.hero_ap = 0
			_check(A.answer(G, fork[0], i) != "" and G.hero_ap == 0 and G.affairs["path"] != "", "일손 없이 고르지 못함")
			var path: String = G.affairs["path"]
			_check(L.system("joseon")["paths"][path]["trk"] == trk, "갈래에 맞는 길")
			A.season(G)
			_check(not G.affairs["cards"].any(func(c): return A.is_free(c)), "고른 뒤에 다시 물음")
			var got: Array = A._ready(G).map(func(x): return x[0]).filter(func(d): return d.has("on"))
			_check(not got.is_empty() and got.all(func(d): return d["on"] == path), "길의 일: " + path)
			while G.season() != 0:
				G.t += 1
			var fame: int = g["fame"]
			L.season(G)
			if path == "censor":
				_check(g["fame"] > fame and O.own_post(G, g) == "정5품 잡단", "간관의 한 해와 이름: " + O.own_post(G, g))

func _powers() -> void:
	var g := _setup(1)
	_check(Petition.targets(G, "agri").size() <= 1 and Petition.limit(G, g) == 1 and L.hands(G) == 0, "정9품의 건의")
	G.affairs["rung"] = 2
	_check(Petition.targets(G, "agri").size() > 1, "정7품의 건의는 모든 성에")
	g = _setup(2)
	var pay: int = G.salary(g)
	G.affairs["rung"] = 2
	_check(Petition.limit(G, g) == 2 and G.salary(g) == pay + 30, "정4품의 건의와 녹봉")
	g = _setup(3)
	_check(L.hands(G) == 0, "당상의 할 일")
	G.affairs["rung"] = 2
	_check(L.hands(G) == 1, "정2품 위의 할 일")
	for i in 40:
		G.hero_ap = 1
		G.hero_act("remonstrate")
	_check(g["off"] == 3 and int(G.affairs["rung"]) == 2, "종1품의 간언이 노여움을 삼")
	_check("정1품" in L.table_text(G, "joseon") and "찬성사" in L.table_text(G, "joseon"), "관직표")

func _keep() -> void:
	var g := _setup(2)
	G.affairs["rung"] = 2
	G.affairs["path"] = "near"
	var name: String = O.label(G, g)
	G.save_game()
	_setup()
	G.load_game()
	_check(typeof(G.affairs["rung"]) == TYPE_INT and O.label(G, G.people[G.hero]) == name, "저장: %s / %s" % [name, O.label(G, G.people[G.hero])])
	# 다른 사람은 이름만, 다른 시대와 나라는 예전 그대로
	var other: Dictionary = G.gens_of("joseon").filter(func(o): return o["id"] != G.hero and G.facs["joseon"]["ruler"] != o["id"])[0]
	G.pv(other)
	_check("품" in O.label(G, other), "다른 사람의 품계: " + O.label(G, other))
	for era in [["silla", "four_kingdoms"], ["joseon", "modern"]]:
		G.new_game(era[0], era[1])
		_check(L.system(era[0]).is_empty() and O.court_post(era[0], "civ", 4, 600) != "", "사다리가 없는 시대: " + era[1])

func _run() -> void:
	G = root.get_node("Game")
	D = root.get_node("GameData")
	A = load("res://scripts/core/affairs.gd")
	L = load("res://scripts/core/ladder.gd")
	O = load("res://scripts/core/offices.gd")
	G.met_path = ""
	seed(3)
	_data()
	_climb()
	_gate()
	_paths()
	_powers()
	_keep()
	print("벼슬 사다리: ", "통과" if bad == 0 else "실패 %d" % bad)
	quit(1 if bad else 0)
