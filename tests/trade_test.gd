extends SceneTree
## 교역 시험: 길 열기, 벌이의 상한, 받아 올 것, 끊김, 재해와 전쟁, 상단, 저장, 시대 넘기기.
var Game
var P
var T
var bad := 0

func _check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  실패 ", what)
	bad += 0 if ok else 1

func _initialize() -> void:
	await process_frame
	Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	P = load("res://scripts/core/pacts.gd")
	T = load("res://scripts/core/trade.gd")
	seed(11)
	for e in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		GameData.load_era(e)
		var none := []
		for c in GameData.map["cities"]:
			var lon: float = c["lon"]
			var lat: float = c["lat"]
			if not T.data()["lands"].any(func(l): return lon >= l["box"][0] and lon <= l["box"][2] and lat >= l["box"][1] and lat <= l["box"][3]):
				none.append(c["id"])
		_check(none.is_empty(), "%s: 모든 성에 나는 물건이 있다 %s" % [e, none])
	Game.new_game("baekje", "four_kingdoms")
	var me := "baekje"
	var F: Dictionary = Game.facs[me]
	F["gold"] = 3000
	_check(T.block(Game, "liang") != "", "약속이 없으면 못 연다")
	P.sign_pact(Game, me, "liang", "trade")
	_check(T.block(Game, "liang") == "", "약속을 맺으면 연다")
	T._auto(Game)
	_check(Game.trade["routes"].size() == 1 and F["gold"] == 3000, "길 하나는 저절로, 공짜로 열린다")
	var r: Dictionary = Game.trade["routes"][0]
	print("  ", r, T.cargo(Game, r["from"], r["to"]), T.worths(Game), " 한 해 ", T.yearly(Game, me))
	_check(not T.cargo(Game, r["from"], r["to"]).is_empty(), "보내는 물건이 있다")
	P.sign_pact(Game, me, "wa", "trade")
	P.sign_pact(Game, me, "silla", "trade")
	for f in ["wa", "silla", "liang"]:
		for i in 3:
			if T.block(Game, f) == "":
				T.open(Game, T.ports(Game, f)[0]["id"], f)
	var sum: float = T.worths(Game).reduce(func(s, v): return s + v, 0.0)
	print("  길 %d, 합 %d" % [Game.trade["routes"].size(), sum])
	_check(sum <= T.yearly(Game, me) * T.CAP + 1, "수입의 4분의 1을 넘지 않는다")
	_check(Game.trade["routes"].all(func(x): return T.with(Game, x["f"]).size() <= T.PER_LAND), "한 나라에 둘까지")
	# 받아 올 것
	for x in Game.trade["routes"]:
		x["since"] = Game.t - 4
	var g0: int = F["gold"]
	T._spring(Game)
	_check(F["gold"] > g0, "봄에 금이 는다 +%d" % (F["gold"] - g0))
	for x in Game.trade["routes"]: x["want"] = "food"
	var f0: int = F["food"]
	T._spring(Game)
	_check(F["food"] > f0 + 100, "군량으로 받는다 +%d" % (F["food"] - f0))
	Game.trade["routes"][0]["want"] = "arms"
	T._spring(Game)
	var c: Dictionary = Game.cities[Game.capital(me)]
	_check(Game.recruit_price(c) == 85, "징병 값이 준다 %d" % Game.recruit_price(c))
	for w in ["books", "silk"]:
		Game.trade["routes"][0]["want"] = w
		T._spring(Game)
		_check(Game.trade["last"]["dev" if w == "books" else "loy"] > 0, "%s %s" % [w, Game.trade["last"]])
	_check(Game.recruit_price(c) == 100, "길이 바뀌면 징병 값도 돌아온다")
	# 군량 팔기: 병사가 먹을 몫은 남긴다
	for x in Game.trade["routes"]:
		x["want"] = "gold"
		x["grain"] = true
	F["food"] = T.spare(Game) + 500
	T._spring(Game)
	_check(F["food"] == T.spare(Game) and Game.trade["last"]["sold"] == 500, "남는 군량만 판다")
	F["food"] = 90000
	T._spring(Game)
	_check(Game.trade["last"]["sold"] == T.GRAIN * Game.trade["routes"].size(), "한 길에 %d까지 판다" % T.GRAIN)
	# 끊김
	r = Game.trade["routes"][0]
	var full: float = T.yield_of(r, 400, 1.0)["gold"]
	_check(T.yield_of(r, 400, 0.5)["gold"] == roundi(full / 2), "절반 끊기면 절반만 번다")
	Game.cities[r["from"]]["shut"] = 4
	T._trouble(Game)
	_check(int(r["cut"]) > Game.t and r["lost"] == 1 and r["why"] == "재해", "장터가 닫히면 막힌다")
	_check(T.joined(Game, r["from"]).all(func(o): return o["id"] != r["to"]), "막힌 길로는 역병이 번지지 않는다")
	r["cut"] = 0
	_check(T.joined(Game, r["from"]).any(func(o): return o["id"] == r["to"]), "이어진 길로는 번진다")
	Game.cities[r["from"]].erase("shut")
	var was: int = Game.trade["routes"].size()
	P.struck(Game, me, r["f"])
	T._check(Game)
	_check(Game.trade["routes"].size() < was and T.with(Game, r["f"]).is_empty(), "치면 길이 끊긴다")
	# 닫은 나라는 저절로 다시 열지 않는다
	for f in T.partners(Game):
		for x in T.with(Game, f).duplicate():
			T.close(Game, x)
		Game.trade["off"][f] = true
	T._auto(Game)
	_check(Game.trade["routes"].is_empty(), "닫은 길은 닫힌 채다")
	T.open(Game, T.ports(Game, T.partners(Game)[0])[0]["id"], T.partners(Game)[0])
	_check(Game.trade["routes"].size() == 1, "다시 열 수 있다")
	# 저장
	Game.save_game()
	var keep: String = str(Game.trade["routes"][0]["to"])
	Game.trade = T.fresh()
	Game.load_game()
	_check(Game.trade["routes"].size() == 1 and Game.trade["routes"][0]["to"] == keep, "저장하고 읽는다")
	# 시대 넘기기
	var old: Dictionary = Game.trade.duplicate(true)
	Game.trade = T.fresh()
	T.carry(Game, old, func(f): return f)
	_check(Game.trade["routes"].size() == 1, "다음 시대로 이어진다")
	# 긴 판: 탈이 없고 계절마다 돈다
	Game.skipping = false
	Game.new_game("goryeo", "goryeo")
	for f in ["khitan", "wa", "song"]:
		if Game.facs.has(f) and Game.facs[f]["alive"]:
			P.sign_pact(Game, "goryeo", f, "trade")
	var got := 0
	var cuts := 0
	for i in 60:
		await Game.end_turn()
		Game.pending_choices.clear(); Game.stories.clear()
		Game.dip["ask"] = {}
		if Game.over: break
		cuts += Game.trade["routes"].filter(func(x): return int(x["cut"]) > Game.t).size()
		if Game.season() == 0: got += int(Game.trade["last"].get("gold", 0))
	print("  고려 15년: 교역 금 %d, 막힌 계절 %d, 길 %d, 한 해 수입 %d" % [got, cuts, Game.trade["routes"].size(), T.yearly(Game, "goryeo")])
	_check(got > 1000, "해마다 벌어 온다")
	# 상단: 기댓값은 남지만 잃기도 한다
	Game.new_game("goryeo", "goryeo")
	Game.mode = "clan"
	var g: Dictionary = Game.gens_of("goryeo")[0]
	Game.hero = g["id"]
	Game.pv(g)["cls"] = "merchant"
	g["c"] = "songak"
	var to: Array = T.trips(Game)
	_check(not to.is_empty(), "갈 곳 %s" % [to])
	for k in T.CARGO:
		var net := 0
		var lose := 0
		for i in 400:
			g["gold"] = 1000
			Game.hero_ap = 1
			T.go(Game, to[i % to.size()], k, 400)
			net += g["gold"] - 1000
			lose += 1 if g["gold"] < 1000 else 0
		print("  %s: 밑천 400에 평균 %+d, 잃은 판 %d%%" % [k["name"], net / 400, lose / 4])
		_check(net > 0 and lose > 0, "%s: 남지만 잃기도 한다" % k["name"])
	Game.hero_ap = 0
	_check("없다" in T.go(Game, to[0], T.CARGO[0], 100), "할 일을 다 쓰면 못 떠난다")
	_far(GameData)
	print("TRADE_TEST ", "OK" if bad == 0 else "실패 %d" % bad)
	quit(1 if bad else 0)


## 먼 나라: 시대마다 오갈 곳이 있고, 약속 없이 길을 열고, 벌고, 끊기고, 이어진다
func _far(GameData) -> void:
	for e in [["goguryeo", "four_kingdoms"], ["baekje", "four_kingdoms"], ["silla", "four_kingdoms"], ["balhae", "north_south"], ["silla", "north_south"], ["goryeo", "goryeo"], ["joseon", "joseon"], ["joseon", "modern"]]:
		Game.new_game(e[0], e[1])
		var can: Array = T.fars(Game).filter(func(x): return T.far_block(Game, x) == "")
		print("  %s: %s / 열 수 있는 곳 %s" % [e[1], T.fars(Game).map(func(x): return x["name"]), can.map(func(x): return x["name"] + ":" + T.far_ports(Game, x)[0]["name"])])
		_check(not T.fars(Game).is_empty() or e[1] == "north_south", "%s: 오갈 먼 나라가 있다" % e[1])
	for x in T.data()["fars"]:
		_check(T.data()["wants"].any(func(w): return w["id"] == x["best"]) and x["best"] != "food" and x["from"] < x["to"], "%s의 자료" % x["name"])
	Game.new_game("goryeo", "goryeo")
	var F: Dictionary = Game.facs["goryeo"]
	F["gold"] = 3000
	T._meet(Game)
	_check(Game.trade["met"].has("daesik"), "먼 나라의 상인이 왔다고 알린다")
	var far: Dictionary = T.far_def("daesik")
	_check(T.far_block(Game, far) == "", "약속이 없어도 열 수 있다")
	var base: float = T.cap(Game)
	var r: Dictionary = T.open_far(Game, T.far_ports(Game, far)[0]["id"], "daesik", "gold")
	_check(not r.is_empty() and F["gold"] == 3000 - T.FAR_COST, "길을 연다")
	_check(T.cap(Game) > base, "상한이 오른다")
	_check(T.far_block(Game, far) != "" and T.open_far(Game, r["from"], "daesik", "gold").is_empty(), "한 나라에 하나만")
	_check(not T.sends(Game, r).is_empty(), "보내는 물건 %s" % [T.sends(Game, r)])
	r["since"] = Game.t - 4
	var g0: int = F["gold"]
	T._spring(Game)
	_check(F["gold"] > g0 + 100, "봄에 번다 +%d" % (F["gold"] - g0))
	r["cut"] = 0
	_check(T.joined(Game, r["from"]).is_empty(), "먼 길로는 역병이 번지지 않는다")
	T._check(Game)
	_check(r in Game.trade["routes"], "약속이 없어도 끊기지 않는다")
	var cut := 0
	for i in 400:
		Game.t = i * 4 + 2
		r["cut"] = 0
		T._trouble(Game)
		cut += 1 if r["why"] == "풍랑" else 0
	_check(cut > 30 and cut < 90, "가을 풍랑 %d/400" % cut)
	Game.new_game("goryeo", "goryeo")
	Game.facs["goryeo"]["gold"] = 3000
	r = T.open_far(Game, T.far_ports(Game, far)[0]["id"], "daesik", "gold")
	Game.save_game()
	Game.trade = T.fresh()
	Game.load_game()
	_check(Game.trade["routes"].size() == 1 and Game.trade["routes"][0]["far"] == "daesik", "저장하고 읽는다")
	var old: Dictionary = Game.trade.duplicate(true)
	Game.trade = T.fresh()
	T.carry(Game, old, func(f): return f)
	_check(Game.trade["routes"].size() == 1, "다음 시대로 이어진다")
	old["routes"][0]["far"] = "funan"
	Game.trade = T.fresh()
	T.carry(Game, old, func(f): return f)
	_check(Game.trade["routes"].is_empty(), "사라진 나라와의 길은 잇지 않는다")
	Game.trade["routes"].append(old["routes"][0])
	T._check(Game)
	_check(Game.trade["routes"].is_empty(), "때가 지나면 끊긴다")
	# 왕이 다스리는 나라는 스스로 연다
	Game.mode = "clan"
	var g: Dictionary = Game.gens_of("goryeo").filter(func(x): return x["id"] != Game.facs["goryeo"]["ruler"])[0]
	Game.hero = g["id"]
	Game.facs["goryeo"]["gold"] = 5000
	while Game.season() != 0: Game.t += 1
	T._meet(Game)
	_check(T.far_routes(Game).size() == 1, "왕이 먼 길을 연다")
	# 상단
	Game.pv(g)["cls"] = "merchant"
	g["c"] = "songak"
	_check("far:daesik" in T.trips(Game), "송악의 상인은 대식국 상인과 장사한다")
	for k in T.CARGO:
		var net := 0
		var lose := 0
		for i in 600:
			g["gold"] = 1000
			Game.hero_ap = 1
			T.go(Game, "far:daesik", k, 400)
			net += g["gold"] - 1000
			lose += 1 if g["gold"] < 1000 else 0
		print("  대식국 %s: 밑천 400에 평균 %+d, 잃은 판 %d%%" % [k["name"], net / 600, lose / 6])
		_check(net > 0 and lose > 0, "%s: 남지만 잃기도 한다" % k["name"])
