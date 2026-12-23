extends SceneTree
## 왕에게 올리는 건의와 재상의 정책: 갈래, 횟수, 성의 범위, 창고, 받아들일 가망, 공적의 크기.
## 실행: godot --headless --path . --script res://tests/petition_test.gd
var bad := 0
var G
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _setup(off: int, trk: String, where: String = "") -> Dictionary:
	G.new_game("silla")
	G.start_clan("silla_kim", "s02")
	var g: Dictionary = G.people["s02"]
	g["st"] = "act"; g["f"] = "silla"; g["off"] = off; g["trk"] = trk; g["merit"] = 10; g["infl"] = 20; g["d"] = 700
	g["c"] = where if where != "" else G.capital("silla")
	G.facs["silla"]["gold"] = 5000
	return g

func _run() -> void:
	G = root.get_node("Game")
	G.met_path = ""
	seed(11)
	var g := _setup(3, "civ")
	_check(Petition.kinds(g) == ["agri", "comm"] and Petition.left(G) == 2, "문관 대신의 갈래와 횟수")
	_check(Petition.targets(G, "agri").size() == G.cities_of("silla").size(), "대신은 모든 성에 건의한다")
	var vil: Dictionary = G.cities["tsukushi"]
	vil["agri"] = G.VILLAGE_MAX["agri"] - 1
	Petition._raise(G, vil, "agri", 50)
	_check(vil["agri"] == G.VILLAGE_MAX["agri"], "군락이 끝을 넘어 자람")
	_check(Petition.submit(G, "def", "sabeol") == "", "문관이 성벽을 건의함")
	print(Petition.submit(G, "agri", "sabeol"))
	print(Petition.submit(G, "comm", "sabeol"))
	_check(Petition.left(G) == 0 and Petition.submit(G, "agri", "sabeol") == "", "횟수를 넘겨 건의함")
	G.t += 1
	_check(Petition.left(G) == 2, "계절이 바뀌어도 횟수가 돌아오지 않음")
	_check(not Petition.is_chief(G) and Petition.policy(G, "agri") == "", "대신이 정책을 폄")
	g = _setup(1, "mil")
	_check(Petition.targets(G, "def").size() == 1 and Petition.kinds(g).has("patrol"), "하급 무관의 범위")
	g = _setup(2, "civ", "sabeol")
	G.cities["sabeol"]["lord"] = "s02"
	_check(Court.is_lord(G, g) and not Petition.eligible(G), "성주가 건의함")
	# 가망: 친밀도가 높으면 오르고, 창고가 비면 0
	g = _setup(3, "civ")
	var king: String = G.facs["silla"]["ruler"]
	var p0: int = Petition.weigh(G, "agri", "sabeol")["sum"]
	Bonds.add(G, king, "s02", 60)
	_check(Petition.weigh(G, "agri", "sabeol")["sum"] > p0, "친밀도가 가망을 올리지 않음")
	G.facs["silla"]["gold"] = 50
	_check(Petition.weigh(G, "agri", "sabeol")["sum"] == 0, "빈 창고에서도 받아들임")
	var before: Dictionary = G.cities["sabeol"].duplicate()
	Petition.submit(G, "agri", "sabeol")
	_check(G.cities["sabeol"]["agri"] == before["agri"] and G.facs["silla"]["gold"] == 50, "거절했는데 돈이나 값이 바뀜")
	# 정책: 해마다 한 번, 모든 성
	for trk in ["civ", "mil"]:
		for kind in Petition.BY_TRACK[trk]:
			g = _setup(4, trk)
			var key: String = Petition.KINDS[kind][2]
			var old := {}
			for c in G.cities_of("silla"):
				c[key] = mini(c[key], 60)
				old[c["id"]] = c[key]
			var gold: int = G.facs["silla"]["gold"]
			print(Petition.policy(G, kind))
			_check(G.cities_of("silla").all(func(c): return c[key] > old[c["id"]]), "정책이 닿지 않은 성: " + kind)
			_check(G.facs["silla"]["gold"] == gold - Petition.policy_cost(G) and not Petition.can_policy(G), "정책의 값과 횟수")
			G.t += 4
			_check(Petition.can_policy(G), "다음 해에 정책을 펴지 못함")
	# 크기: 갈래마다 400번. 받아들인 비율, 평균 효과와 공적을 성주의 명령 하나와 견준다
	for trk in ["civ", "mil"]:
		for kind in Petition.BY_TRACK[trk]:
			g = _setup(3, trk)
			var key: String = Petition.KINDS[kind][2]
			var c: Dictionary = G.cities["sabeol"]
			var v0: int = mini(c[key], 60)
			var yes := 0
			var inc := 0
			var merit := 0
			for i in 400:
				G.t += 1
				c[key] = v0; g["merit"] = 10; G.facs["silla"]["gold"] = 5000
				g.erase("bond"); G.people[king].erase("bond")
				Petition.submit(G, kind, "sabeol")
				if G.facs["silla"]["gold"] < 5000:
					yes += 1
					inc += c[key] - v0
					merit += g["merit"] - 10
			print("%s: 받아들임 %d%% · 평균 효과 +%.1f · 평균 공적 %.1f" % [kind, yes / 4, float(inc) / maxi(1, yes), float(merit) / maxi(1, yes)])
			_check(yes > 80 and yes < 380, "가망이 한쪽으로 쏠림: " + kind)
			_check(float(merit) / maxi(1, yes) < 4.0, "공적이 정무 보좌보다 많음")
	# 저장
	g = _setup(4, "civ")
	Petition.policy(G, "agri")
	Petition.submit(G, "agri", "sabeol")
	G.people = JSON.parse_string(JSON.stringify(G.people))
	G._fix_ints()
	_check(Petition.left(G) == 1 and not Petition.can_policy(G), "불러온 뒤 횟수가 되돌아감")
	print("PETITION_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
