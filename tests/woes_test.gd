extends SceneTree
## 난이도와 자연재해: godot --headless --path . --script res://tests/woes_test.gd

var fails := 0
var Game
var Woes            # class_name을 쓰면 자동 불러오기(GameData)보다 먼저 풀려 멈춘다
var Difficulty
var Steward


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	await process_frame
	Game = root.get_node("Game")
	Woes = load("res://scripts/core/woes.gd")
	Difficulty = load("res://scripts/core/difficulty.gd")
	Steward = load("res://scripts/core/steward.gd")
	seed(7)
	_difficulty()
	_strike()
	_answers()
	_plague()
	_works()
	_lord()
	_history()
	_save()
	await _long()
	print("실패 %d" % fails)
	quit(1 if fails else 0)


func _new(f := "goryeo", era := "goryeo") -> void:
	Game.new_game(f, era)
	Game.stories.clear()


## 닥친 큰 재해 하나
func _hit(k: String, big := true) -> Dictionary:
	Game.woes.clear()
	var w: Dictionary = Woes.begin(Game, Game.player, k, big, Game.capital(Game.player), 1)
	Game.t = w["at"]
	Woes._strike(Game, w)
	return w


func _difficulty() -> void:
	print("난이도")
	_new()
	var c: Dictionary = Game.cities[Game.capital(Game.player)]
	var other: Dictionary = Game.cities.values().filter(func(x): return x["f"] != Game.player)[0]
	var a: Dictionary = Game.city_income(c)
	var o: Dictionary = Game.city_income(other)
	_check(Difficulty.text(Game) == "보통", "처음은 보통")
	Difficulty.begin(Game, {"fight": "hard", "purse": "story", "woe": "hard", "dip": "hard"})
	_check(Game.city_income(c)["harvest"] > a["harvest"] and Game.city_income(other) == o, "살림은 우리 성의 수입만 바꾼다")
	_check(Difficulty.v(Game, "fight", "grace") == 4.0 and Difficulty.v(Game, "dip", "chance") == -10.0, "칸마다 값이 다르다")
	_check("싸움 어려움" in Difficulty.text(Game), "섞인 난이도의 이름")
	Difficulty.put(Game, "fight", "story")
	Difficulty.put(Game, "fight", "hard")
	_check("싸움 이야기" in Difficulty.lowest(Game) and "싸움 어려움" in Difficulty.text(Game), "가장 낮았던 난이도를 기억한다")
	var ev := {"id": "x", "name": "시험 원정", "attacker": "jurchen", "target": "goryeo", "script": "x", "generals": [], "army": 50000, "waves": 1, "attrition": 0.9, "train": 80}
	Game.start_invasion(ev)
	_check(not Game.phases.is_empty() and Game.phases[-1]["army"] == 60000, "어려움에서는 침략군이 크다")


func _strike() -> void:
	print("닥침")
	_new()
	var c: Dictionary = Game.cities[Game.capital("goryeo")]
	var before: int = Game.city_income(c)["harvest"]
	var w := _hit("drought")
	_check(w["st"] == "on" and w["cities"].size() > 3 and w["cities"].all(func(id): return Game.cities[id]["f"] == "goryeo"), "큰 가뭄은 우리 성 여러 곳에 든다")
	_check(Game.city_income(c)["harvest"] < before * 0.6, "추수가 절반쯤 준다")
	_check(w.get("ask", false) and Game.stories.size() == 1 and Game.stories[0]["fiction"], "사건 창이 뜨고 답을 기다린다")
	while Game.season() != 2:
		Game.t += 1
	Game._economy()
	_check(not c.has("blight"), "추수가 끝나면 흉작이 가신다")
	_check(Woes.coastal("tamna") and Woes.coastal("geumgwan") and not Woes.coastal("gugwon") and not Woes.coastal("sabeol"), "바닷가 성을 가린다")
	w = _hit("typhoon", false)
	_check(w["cities"].size() <= 3, "작은 재해는 세 곳까지")


func _answers() -> void:
	print("대응")
	for id in ["open", "half", "tax", "leave"]:
		_new("goryeo", "goryeo")
		Game.facs["goryeo"]["food"] = 999999
		var w := _hit("drought")
		var c: Dictionary = Game.cities[w["cities"][0]]
		var food: int = Game.facs["goryeo"]["food"]
		var need: int = Woes.food_need(Game, w)
		var loy: int = c["loy"]
		Woes.answer(Game, w, id)
		match id:
			"open": _check(Game.facs["goryeo"]["food"] == food - need and c["loy"] == loy + 10 and not w in Game.woes, "창고를 열면 군량이 나가고 끝난다")
			"half": _check(Game.facs["goryeo"]["food"] == food - need / 2 and w["st"] == "after" and w["soft"] == 1, "절반만 열면 뒤끝이 남는다")
			"tax": _check(Game.city_income(c)["tax"] == 0, "다음 봄 세금을 걷지 않는다")
			"leave":
				loy = c["loy"]
				Woes._step(Game, w)
				_check(c["loy"] < loy and w["left"] == 4, "내버려 두면 민심이 내린다")
				c["used"] = 0
				Game.cmd_relief(c)
				_check(not c["id"] in w["cities"], "구휼하면 그 성의 뒤끝이 가신다")
		_check(Game.woes.any(func(x): return x.get("again", false)), "고려의 큰 가뭄은 이듬해에 다시 온다")
	var w2 := _hit("quake")
	Game.facs["goryeo"]["food"] = 0
	_check(Woes.options(Game, w2).filter(func(o): return o["id"] == "open")[0]["ok"] == false, "군량이 없으면 창고를 열 수 없다")
	Woes._step(Game, w2)
	_check(not w2.get("ask", false), "답하지 않고 넘겨도 멈추지 않는다")


func _plague() -> void:
	print("역병")
	_new()
	var w := _hit("plague", true)
	var n: int = w["cities"].size()
	w["cities"] = [w["cities"][0]]
	for c in Game.cities.values():
		c.erase("sick_t")
	for i in 40:
		w["spread"] = 2
		Woes._spread(Game, w)
	_check(n >= 1 and w["cities"].size() > 1, "역병은 번진다")
	Woes.answer(Game, w, "shut")
	var c: Dictionary = Game.cities[w["cities"][0]]
	_check(w["spread"] == 0 and Game.city_income(c)["market"] == 0, "길을 막으면 번지지 않고 장터가 닫힌다")
	for i in 4:
		Woes.season(Game)
	_check(not c.has("shut"), "네 계절 뒤에 장터가 열린다")


func _works() -> void:
	print("대비 시설")
	_new()
	var c: Dictionary = Game.cities[Game.capital("goryeo")]
	Game.facs["goryeo"]["gold"] = 5000
	c["used"] = 0
	for i in 4:
		Game.cmd_works(c, "dike")
	_check(Woes.level(c, "dike") == 3 and Game.facs["goryeo"]["gold"] == 5000 - 800, "세 단계까지 짓는다")
	_hit("drought")
	_check(absf(c["blight"] - 0.5 * 0.4) < 0.01, "저수지가 가뭄을 줄인다")
	for x in Game.cities_of("goryeo"):
		x["used"] = 0
		x["loy"] = 80; x["train"] = 100; x["agri"] = 999; x["comm"] = 999; x["def"] = 999
	Game.facs["goryeo"]["gold"] = 50000
	Steward.give_all(Game, "growth")
	Game.woes.clear()
	Steward.season(Game)
	_check(Game.cities_of("goryeo").any(func(x): return x["id"] != c["id"] and x.has("works")), "맡은 성주도 시설을 짓는다")


## 성주: 자기 성만 스스로 답하고 나머지는 왕이 정한다
func _lord() -> void:
	print("성주")
	_new()
	var cid: String = Game.cities_of("goryeo").filter(func(c): return c["id"] != Game.capital("goryeo") and Game.gens_in(c["id"], "goryeo").size() > 0)[0]["id"]
	Game.mode = "clan"
	Game.hero = Game.governor(cid)
	Game.sync_fief()
	Game.woes.clear()
	var w: Dictionary = Woes.begin(Game, "goryeo", "drought", true, cid, 1)
	Woes._strike(Game, w)
	var asks: Array = Game.woes.filter(func(x): return x.get("ask", false))
	_check(asks.size() == 1 and asks[0]["cities"] == [cid], "성주는 맡은 성의 일만 답한다")
	Game.cities[cid]["store"]["food"] = 9999
	Woes.answer(Game, asks[0], "open")
	_check(Game.cities[cid]["store"]["food"] < 9999, "성 창고에서 나간다")


func _history() -> void:
	print("역사 속 재해")
	for x in [["silla", "north_south", 779, "quake_779"], ["goryeo", "goryeo", 946, "baekdu_946"], ["joseon", "joseon", 1821, "cholera_1821"], ["joseon", "joseon", 1671, "gyeongsin_1671"]]:
		_new(x[0], x[1])
		var ev: Dictionary = GameData_events(x[3])
		Game.t = (x[2] - Game.start_year) * 4 + int(ev["season"])
		Game._run_forced_events()
		_check(Game.stories.any(func(s): return s["id"] == x[3] and s["bg"] != "" and not s["fiction"]), "%s: 사건 창과 역사 배경" % x[3])
		_check(Game.woes.any(func(w): return w.get("hist", false)) or x[0] == "goryeo", "%s: 대응으로 이어진다" % x[3])
		if x[0] != "goryeo":
			_check(Game.woes.any(func(w): return w.get("ask", false)), "%s: 플레이어에게 묻는다" % x[3])


func GameData_events(id: String) -> Dictionary:
	for e in root.get_node("GameData").forced_events:
		if e["id"] == id:
			return e
	return {}


func _save() -> void:
	print("저장")
	_new()
	Difficulty.begin(Game, {"woe": "hard"})
	var c: Dictionary = Game.cities[Game.capital("goryeo")]
	Game.cmd_works(c, "clinic")
	var w := _hit("drought")
	Woes.answer(Game, w, "leave")
	var data = JSON.parse_string(JSON.stringify({"woes": Game.woes, "diff_low": Game.diff_low, "cities": Game.cities}))
	Game.woes = data["woes"]; Game.diff_low = data["diff_low"]; Game.cities = data["cities"]
	Game._fix_ints()
	_check(Game.woes[0]["left"] is int and Game.cities[c["id"]]["works"]["clinic"] is int and Game.diff_low["woe"] is int, "읽은 뒤 정수로 되돌린다")
	Woes.season(Game)
	_check(true, "읽은 판이 이어진다")


## 오래 돌려도 멈추지 않고 재해가 알맞게 든다
func _long() -> void:
	print("긴 판")
	_new()
	var small := 0
	var big := 0
	var seen := {}
	for i in 200:
		await Game.end_turn()
		Game.pending_choices.clear()
		Game.stories.clear()
		if Game.over:
			break
		for w in Woes.of(Game, Game.player):
			if w["st"] != "omen" and not seen.has(w["id"]):
				seen[w["id"]] = true
				if w["big"]: big += 1
				else: small += 1
	print("  50년: 작은 재해 %d, 큰 재해 %d" % [small, big])
	_check(small >= 3 and small <= 25 and big <= 8, "횟수가 알맞다")
