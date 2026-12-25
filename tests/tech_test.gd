extends SceneTree
## 기술 시험: 자료, 시작할 때 가진 것, 연구, 배워 오기, 퍼짐, 효과, 저장, 시대 넘기기, 건의와 돕기.
var Game
var T
var bad := 0

func _check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  실패 ", what)
	bad += 0 if ok else 1

func _seasons(n: int) -> void:
	for i in n:
		Game.t += 1
		T.season(Game)

func _initialize() -> void:
	await process_frame
	Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	T = load("res://scripts/core/tech.gd")
	var P = load("res://scripts/core/pacts.gd")
	var Trade = load("res://scripts/core/trade.gd")
	var Travel = load("res://scripts/core/travel.gd")
	var Woes = load("res://scripts/core/woes.gd")
	var Troops = load("res://scripts/core/troops.gd")
	seed(4)
	# 자료
	GameData.roster = 3
	for e in T.ERAS:
		GameData.load_era(e)
		var xs: Array = T.of_era(e)
		_check(xs.size() == 6, "%s: 여섯 가지" % e)
		var ids: Array = GameData.people.map(func(p): return p["id"])
		var facs: Array = GameData.factions.map(func(f): return f["id"])
		for x in xs:
			for w in x.get("who", []):
				_check(w in ids, "%s의 인물 %s이 이 시대에 있다" % [x["id"], w])
			_check(x.get("have", {}).keys().any(func(f): return f in facs) or x.get("have", {}).is_empty(), "%s: 가진 나라가 이 시대에 있다" % x["id"])
			_check(int(x["year"]) <= int(GameData.era["end_year"]), "%s: 이 시대가 끝나기 전에 나온다" % x["id"])
	for file in ["troops", "ships"]:
		var txt := FileAccess.get_file_as_string("res://data/%s.json" % file)
		var re := RegEx.create_from_string("\"tech\": ?\"(\\w+)\"")
		for m in re.search_all(txt):
			_check(T.data()["techs"].any(func(x): return x["id"] == m.get_string(1)), "%s의 기술 %s가 있다" % [file, m.get_string(1)])
	GameData.roster = 1
	# 시작
	Game.new_game("baekje", "four_kingdoms")
	print("  백제가 가진 것 ", Game.tech["own"], " ", Game.year())
	_check(Game.tech["f"] == "baekje" and not T.has(Game, "baekje", "cataphract"), "백제는 철갑 기병이 없다")
	_check(T.has(Game, "goguryeo", "cataphract") and T.has(Game, "liang", "siege"), "고구려와 중국은 있다")
	# 연구
	var F: Dictionary = Game.facs["baekje"]
	F["gold"] = 100
	_check(T.block(Game, "siege") != "", "금이 없으면 시작하지 못한다")
	F["gold"] = 2000
	var x: Dictionary = T.def("siege")
	var who: String = T.scholars(Game, x)[0]["id"]
	var alone: float = T.speed(Game, x, who)["v"]
	_check(T.early(Game, x) > 1.0, "역사보다 이르면 더 걸린다")
	P.sign_pact(Game, "baekje", "liang", "trade")
	_check(is_equal_approx(T.speed(Game, x, who)["v"], alone * 2), "교역하는 나라가 가졌으면 두 배로 빠르다")
	print("  공성 기계 ", T.left(Game, x, who), "계절 ", T.speed(Game, x, who))
	T.start(Game, "siege", who)
	_check(F["gold"] == 1700 and Game.tech["now"] == "siege", "금 300을 내고 시작한다")
	_seasons(3)
	var part: float = Game.tech["part"]["siege"]
	T.start(Game, "ox", who)
	_check(F["gold"] == 1400 and Game.tech["part"]["siege"] == part, "바꾸면 쌓은 것이 남는다")
	T.start(Game, "siege", who)
	_check(F["gold"] == 1400, "다시 시작할 때는 금을 내지 않는다")
	# 맡은 사람이 죽으면
	Game.people[who]["st"] = "dead"
	_seasons(1)
	_check(Game.tech["who"] != who and Game.tech["who"] != "", "맡은 사람이 죽으면 다른 사람이 잇는다")
	Game.stories.clear()
	Game.tech["part"]["siege"] = 999.0
	_seasons(1)
	_check(T.has(Game, "baekje", "siege") and Game.tech["now"] == "" and Game.stories.size() == 1, "다 쌓이면 익히고 장면이 뜬다")
	# 퍼짐과 효과
	var cap: String = Game.capital("baekje")
	var before: Dictionary = Game.city_income(Game.cities[cap])
	var other: Dictionary = Game.cities_of("baekje").filter(func(c): return c["id"] != cap)[0]
	var b2: Dictionary = Game.city_income(other)
	T.gain(Game, "ox", "study")
	_check(Game.city_income(Game.cities[cap])["harvest"] > before["harvest"] and Game.city_income(other)["harvest"] == b2["harvest"], "도읍부터 추수가 는다")
	for i in 80:
		T._spring(Game)
	_check(not Game.tech["at"].has("ox") and Game.city_income(other)["harvest"] > b2["harvest"], "해가 가면 온 나라에 퍼진다")
	Game.tech["own"]["rail"] = 0
	_check(Travel.step(Game, "baekje") == 3, "효과 없는 옛 기술은 셈하지 않는다")
	Game.tech["own"].erase("rail")
	# 저장
	Game.tech["part"]["pagoda"] = 3.5
	var saved: Dictionary = Game.tech.duplicate(true)
	Game.save_game()
	Game.load_game()
	_check(Game.tech["own"].has_all(saved["own"].keys()) and Game.tech["part"] == saved["part"], "저장하고 불러와도 그대로다")
	Game.tech = T.fresh()
	Game.save_game()
	Game.load_game()
	_check(Game.tech["f"] == "baekje", "옛 저장은 역사대로 채운다")
	# 늦게라도 들어온다
	Game.new_game("silla", "four_kingdoms")
	Game.t = (600 + T.LATE - Game.start_year) * 4
	T._come(Game)
	_check(T.has(Game, "silla", "ox") and not T.has(Game, "silla", "cataphract"), "보급된 기술만 25년 늦게 저절로 들어온다")
	# 시대를 넘긴다
	T.gain(Game, "calendar", "study")
	Game.tech["at"].clear()
	var own: Dictionary = Game.tech["own"].duplicate()
	var old: Dictionary = Game.tech.duplicate(true)
	GameData.load_era("north_south")
	Game.new_game("silla", "north_south")
	T.carry(Game, old)
	_check(own.keys().all(func(k): return int(Game.tech["own"][k]) == int(own[k])) and T.k(Game, "silla", "harvest") >= 0.1, "가진 기술은 효과까지 이어진다")
	# 재해
	Game.new_game("joseon", "joseon")
	Game.t = 400
	T.gain(Game, "seedling", "study")
	_check(is_equal_approx(T.mul(Game, "joseon", "drought", Game.capital("joseon")), 1.5), "모내기는 가뭄의 피해를 키운다")
	T.gain(Game, "rain", "study")
	_check(is_equal_approx(T.mul(Game, "joseon", "drought", Game.capital("joseon")), 1.2), "측우기가 그것을 덜어 준다")
	# 병종
	_check(not Troops.fits(Game, {"f": ["joseon"], "tech": "panok"}, "joseon"), "판옥선을 익히기 전에는 없다")
	T.gain(Game, "panok", "study")
	_check(Troops.fits(Game, {"f": ["joseon"], "tech": "panok"}, "joseon"), "익히면 생긴다")
	# 철도
	Game.new_game("joseon", "modern")
	var me: String = Game.player
	print("  근대 ", me, " ", Game.tech["own"])
	var src: Dictionary = Game.cities[Game.capital(me)]
	var n0: int = Travel.haul(Game, src).size()
	Game.tech["own"].erase("rail")
	T.gain(Game, "rail", "study")
	_check(Travel.step(Game, me) == 6 and Travel.haul(Game, src).size() > n0, "철도가 놓이면 멀리 간다 (%d → %d)" % [n0, Travel.haul(Game, src).size()])
	# 건의와 돕기
	Game.new_game("goryeo", "goryeo")
	Game.mode = "clan"
	var g: Dictionary = Game.pv(Game.gens_of("goryeo").filter(func(o): return o["id"] != Game.facs["goryeo"]["ruler"])[0])
	g["off"] = 2
	Game.hero = g["id"]
	Game.hero_ap = 3
	Game.facs["goryeo"]["gold"] = 5000
	_check(T.can_ask(Game) and T.ask_odds(Game, "celadon") > 0, "벼슬아치는 건의할 수 있다 (가망 %d%%)" % T.ask_odds(Game, "celadon"))
	for i in 60:
		g["tech_t"] = 0
		if Game.tech["now"] == "":
			T.ask(Game, "celadon")
	_check(Game.tech["now"] == "celadon" and Game.tech["who"] == g["id"], "받아들여지면 주인공이 맡는다")
	_check(T.ask(Game, "celadon") == "" or T.ask_wait(Game) > 0, "건의한 뒤에는 기다린다")
	var acts: Array = Game.hero_actions().map(func(a): return a[0])
	_check("research" in acts, "맡은 사람은 연구를 돌볼 수 있다")
	var p0: float = Game.tech["part"].get("celadon", 0.0)
	Game.hero_act("research")
	_check(Game.tech["part"]["celadon"] > p0, "돌보면 앞당겨진다")
	g["st"] = "civ"; g["cls"] = "artisan"
	Game.tech["who"] = ""
	_check("research" in Game.hero_actions().map(func(a): return a[0]), "기술자도 돕는다")
	for i in 4:
		Game.hero_ap = 1
		Game.hero_act("research")
	T.gain(Game, "celadon", "study")
	_check(g["st"] == "act" and g["off"] == 1, "네 번 도운 기술자는 벼슬을 얻는다")
	# 교역로 자리
	Game.new_game("silla", "north_south")
	var port: Dictionary = Game.cities_of("silla").filter(func(c): return Trade.seats(Game, c) > 0)[0]
	var s0: int = Trade.seats(Game, port)
	T.gain(Game, "ship", "study")
	_check(Trade.seats(Game, port) == s0 + 1, "먼바다 배로 자리가 는다")
	Woes._hurt(Game, {"k": "drought", "big": false}, port)
	print("실패 %d" % bad if bad else "TECH OK")
	quit(1 if bad else 0)
