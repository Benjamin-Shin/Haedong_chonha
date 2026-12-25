extends SceneTree
## 해전(Naval) 시험: 시대마다 모든 바닷길의 바다와 함대, 끝까지 가는지, 물살·유인·태풍·묶인 배, 상륙으로 이어지는 셈, 역사 속 해전의 승률과 결과.
## 실행: godot --headless --path . --script res://tests/naval_test.gd -- 30   (승률을 잴 판 수)

var failed = false
var Game
var GD
var asked: Array = []
var answer = "fight"      # fight | auto | stay


func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true


func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 30
	Game = root.get_node("Game")
	GD = root.get_node("GameData")
	GD.load_era()
	_data()
	_seas()
	_rules()
	_odds(n)
	_pieces(n)
	await _landing()
	await _history()
	print("NAVAL_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)


func _data() -> void:
	for id in GD.ships["units"]:
		var u: Dictionary = GD.ships["units"][id]
		_check(FileAccess.file_exists("res://assets/art/troops/%s.webp" % u["art"]), "%s 그림이 없다" % u["art"])
		_check(Naval.SHIPS.has(u["role"]), "%s의 역할이 없다" % id)
	for r in GD.ships["roster"]:
		_check(GD.ships["units"].has(r["unit"]), "없는 배 %s" % r["unit"])
	for x in [["joseon", "joseon", 1500, "joseon", "big", "maeng"], ["joseon", "joseon", 1592, "joseon", "big", "panok"], ["joseon", "joseon", 1592, "joseon", "ram", "turtle"],
			["joseon", "joseon", 1592, "wa", "big", "atake"], ["joseon", "joseon", 1500, "wa", "big", "wa_old"], ["goryeo", "goryeo", 1380, "goryeo", "big", "goryeo_gun"], ["goryeo", "goryeo", 1100, "goryeo", "ram", "spear"],
			["silla", "four_kingdoms", 551, "china", "big", "tower"], ["joseon", "modern", 1904, "russia", "big", "battleship"]]:
		Game.new_game(x[0], x[1])
		Game.start_year = x[2]
		load("res://scripts/core/tech.gd").settle(Game)   # 그해까지 역사대로 얻은 기술
		_check(Naval.fleet(Game, x[3])[x[4]][0] == x[5], "%d년 %s의 배 %s" % [x[2], x[3], Naval.fleet(Game, x[3])])


func _duel(af: String, df: String, a: int, d: int, ter: Dictionary, side := "d") -> Naval:
	ter["naval"] = true
	return Naval.new(Game, {"g": "", "gens": [], "f": af, "tr": a, "train": 70, "tactic": "front"}, {"g": "", "gens": [], "f": df, "tr": d, "train": 70, "def": 0, "terrain": ter},
		{"id": "a", "name": "가", "f": af}, {"id": "d", "name": "나", "f": df}, side, "command")


func _seas() -> void:
	var seen := {}
	for era in [["silla", "four_kingdoms"], ["silla", "north_south"], ["goryeo", "goryeo"], ["joseon", "joseon"], ["joseon", "modern"]]:
		Game.new_game(era[0], era[1])
		for k in GD.sea:
			var p: PackedStringArray = k.split("|")
			var kind := Naval.water_of(Game, p[0], p[1])
			seen[kind] = true
			_sea_ok(_duel(Game.cities[p[0]]["f"], Game.cities[p[1]]["f"], 14000, 14000, {"water": kind, "name": k}), k)
	_check(seen.size() == 4, "나오지 않는 바다가 있다 %s" % [seen.keys()])


func _sea_ok(s: Naval, at: String) -> void:
	var spots := {}
	for u in s.units:
		_check(s.inside(u["pos"]) and not spots.has(u["pos"]) and s.step_cost(u, u["pos"]) < 99, "%s: 배의 자리가 잘못됨" % at)
		spots[u["pos"]] = true
	var way := s._way(s.leader("a")["pos"])
	for u in s.units:
		_check(way.has(u["pos"]), "%s: 배끼리 만날 물길이 없다" % at)


func _rules() -> void:
	Game.new_game("joseon", "joseon")
	Game.start_year = 1592
	var s := _duel("wa", "joseon", 12000, 12000, {"water": "strait", "flow": 1, "name": "물살"})
	var u: Dictionary = s.leader("a")
	var v: Dictionary = s.leader("d")
	for o in s.units:
		if o != u and o != v:
			o["tr"] = 0.0
	u["pos"] = Vector2i(7, 6)
	v["pos"] = Vector2i(9, 6)
	var down := s.damage(u, v, u["pos"], v["pos"])
	s.flow = -1
	_check(s.damage(u, v, u["pos"], v["pos"]) < down, "물살을 타도 더 세지 않다")
	s.flow = 1
	s.end_side()
	s.end_side()
	_check(u["pos"] == Vector2i(8, 6) and v["pos"] == Vector2i(10, 6), "물살이 배를 밀지 않는다 %s %s" % [u["pos"], v["pos"]])
	for i in 6:
		s.end_side()
	_check(s.flow == -1 and s.turn == 5, "물살이 다섯째 차례에 바뀌지 않는다")
	# 유인: 두 칸 끌려 나오고 더 다친다
	s = _duel("wa", "joseon", 12000, 12000, {"water": "open", "name": "유인"})
	for y in 12:
		s.grid[y].fill("water")
	u = s.leader("d")
	v = s.leader("a")
	u["gid"] = "js65"; u["s"] = [98, 90, 100, 80, 96]; u["mp"] = 99
	u["pos"] = Vector2i(10, 6)
	v["pos"] = Vector2i(5, 6)
	v["s"] = [50, 50, 1, 50, 50]
	_check(v in s.art_targets(u, "lure", u["pos"]) and not "water" in s.arts_of(u), "유인을 쓸 수 없거나 수계를 쓴다")
	var calm := s.damage(u, v, u["pos"], v["pos"])
	while v["pos"] == Vector2i(5, 6):
		s.cast(u, "lure", v)
	_check(v["pos"] == Vector2i(7, 6) and s.damage(u, v, u["pos"], v["pos"]) > calm, "꾀어낸 배가 끌려오지 않는다")
	# 에워싸기
	var w: Dictionary = s.units.filter(func(o): return o["side"] == "d" and o != u)[0]
	w["pos"] = Vector2i(17, 0)
	var alone := s.ring(u, v)
	w["pos"] = Vector2i(7, 7)
	_check(s.ring(u, v) == alone + 1, "에워싸기가 세어지지 않는다")
	# 거북선에는 올라타지 못하고 하나뿐이다
	s.set_kind(v, "seki")
	s.set_kind(u, "sword"); u["spec"] = u["spec"].duplicate(); u["spec"]["noboard"] = false
	var board := s.damage(v, u, Vector2i(9, 6), u["pos"])
	u["spec"]["noboard"] = true
	_check(s.damage(v, u, Vector2i(9, 6), u["pos"]) < board, "창칼 꽂은 배에 올라탄다")
	for o in s.units:
		if o["spec"]["id"] == "turtle":
			s.set_kind(o, "hyeop")
	s.set_kind(u, "turtle")
	_check(not "turtle" in s.kinds_for(w) and "turtle" in s.kinds_for(u), "거북선이 여럿이다")
	# 태풍과 묶인 배
	s = _duel("goryeo", "wa", 12000, 12000, {"water": "bay", "storm": 3, "moored": true, "name": "태풍"})
	_check(s.reach(s.leader("d")).size() == 1 and s.reach(s.leader("a")).size() > 1, "묶인 배가 움직인다")
	var n := s.troops("a")
	for i in 4:
		s.end_side()
	_check(s.troops("a") < n * 0.95 and s.turn == 3, "태풍이 오지 않는다")
	s.end_side(); s.end_side()
	_check(s.reach(s.leader("d")).size() > 1, "묶인 배가 풀리지 않는다")


func _odds(n: int) -> void:
	for x in [["silla", "four_kingdoms", 551, "wa", "silla"], ["goryeo", "goryeo", 1100, "wa", "goryeo"], ["joseon", "joseon", 1592, "wa", "joseon"], ["joseon", "joseon", 1592, "joseon", "wa"], ["joseon", "modern", 1904, "russia", "wa"]]:
		Game.new_game(x[0], x[1])
		Game.start_year = x[2]
		var line := ""
		for k in [0.67, 1.0, 1.5, 2.0]:
			var w := 0
			var turns := 0
			var hits := 0
			for i in n:
				var s := _duel(x[3], x[4], int(12000 * k), 12000, {"water": ["open", "isles", "strait", "bay"][i % 4], "name": "바다%d" % i})
				s.finish_auto()
				turns += s.turn
				w += 1 if s.win else 0
				var r := s.result()
				_check(r["at"] <= s.A["tr"] + 1 and r["dt"] <= s.D["tr"] + 1, "해전에서 군사가 늘었다")
				hits += 1 if Naval.auto(Game, s.A, s.D)["win"] else 0
			line += "  ×%.2f %d%% (자동 %d%%, %d차례)" % [k, 100 * w / n, 100 * hits / n, turns / n]
		print("%d년 %s→%s%s" % [x[2], x[3], x[4], line])


func _pieces(n: int) -> void:
	for id in GD.ships["battles"]:
		var b: Dictionary = GD.ships["battles"][id]
		var player: String = b["a"]["f"] if b["for"] == "a" else b["d"]["f"]
		Game.new_game({"taebong": "silla", "wa": "goryeo"}.get(player, player) if b["era"] != "joseon" else "joseon", b["era"])
		Game.start_year = int(id.get_slice("_", 1))
		var w := 0
		var kept := 0
		for i in n:
			var side := func(x: Dictionary) -> Dictionary:
				var g: Array = x["gens"].filter(func(p): return Game.people.has(p))
				return {"g": g[0] if not g.is_empty() else "", "gens": g, "f": x["f"], "tr": int(x["tr"]), "train": int(x["train"]), "tactic": "front"}
			var A: Dictionary = side.call(b["a"])
			var D: Dictionary = side.call(b["d"])
			if b["d"].has("fleet"): D["fleet"] = b["d"]["fleet"]
			D["def"] = 0
			D["weather"] = b.get("weather", "clear")
			D["terrain"] = {"naval": true, "water": b["water"], "name": b["name"]}
			for k in ["flow", "storm", "moored"]:
				if b.has(k): D["terrain"][k] = b[k]
			var s := Naval.new(Game, A, D, {"id": "a", "name": b["name"], "f": A["f"]}, {"id": "d", "name": b["name"], "f": D["f"]}, "d", "command")
			if i == 0: _sea_ok(s, id)
			s.finish_auto()
			w += 1 if s.win == (b["for"] == "a") else 0
			if b.has("spared") and s.units.any(func(u): return u["gid"] == b["spared"]["person"] and u["tr"] >= u["max"] * b["spared"]["keep"]): kept += 1
		print("%s: 역사대로 끝난 판 %d%%%s" % [b["title"], 100 * w / n, "" if not b.has("spared") else " · 이순신이 산 판 %d%%" % (100 * kept / n)])


## 화면 대신
func _ui(ctx: Dictionary):
	asked.append(ctx)
	if not ctx.has("sea"):
		return null
	if answer == "stay" and ctx["sea"].get("stay", false):
		return "stay"
	if answer == "auto":
		return null
	var s := Naval.new(Game, ctx["A"], ctx["D"], ctx["src"], ctx["tgt"], ctx["side"], ctx["role"])
	await process_frame
	if answer == "fight":
		s.finish_auto()
	else:
		s._end(answer == "a", "시험", [])
	return s


## 상륙으로 이어지는 셈
func _landing() -> void:
	Game.battle_ui = _ui
	for want in ["a", "d", "stay", "auto"]:
		Game.new_game("joseon", "joseon")
		answer = want
		asked.clear()
		var src: Dictionary = Game.cities["tsushima"]
		var tgt: Dictionary = Game.cities["geumgwan"]
		src["tr"] = 30000
		tgt["tr"] = 9000
		var near: int = Game.cities["tongyeong"]["tr"]
		var res: Dictionary = await Game.attack(src, tgt, Game.best_gen("tsushima", "wa"), 20000)
		_check(asked[0].has("sea") and asked[0]["side"] == "d", "해전을 묻지 않았다")
		match want:
			"a":
				_check(asked.size() == 2 and asked[1]["D"]["terrain"].get("sea_won", false), "뚫은 뒤 상륙전이 이어지지 않는다")
				_check(asked[1]["D"]["tr"] < 9000 and Game.cities["tongyeong"]["tr"] <= near, "진 수군의 손실이 빠지지 않았다")
				_check(Battle.terrain_mult(asked[1]["D"]["terrain"]) < Battle.terrain_mult(Game.battlefield("tsushima", "geumgwan")), "바다에서 이겨도 상륙이 쉬워지지 않는다")
			"d":
				_check(asked.size() == 1 and not res["win"] and res.get("lost", false) and tgt["f"] == "joseon", "막았는데 상륙했다")
				_check(tgt["tr"] == 9000 and src["tr"] == 10000 + 17000, "막은 뒤의 군사가 다르다 %d %d" % [tgt["tr"], src["tr"]])
			"stay":
				_check(asked.size() == 2 and asked[1]["D"]["tr"] == 9000 and not asked[1]["D"]["terrain"].has("sea_won"), "기다렸는데 배가 나갔다")
	Game.battle_ui = Callable()


## 임진왜란: 나라를 맡은 플레이어가 역사 속 해전을 치르고, 결과가 연표와 원정군에 남는다
func _history() -> void:
	Game.battle_ui = _ui
	for want in ["a", "d", "auto"]:
		Game.new_game("joseon", "joseon")
		Game.fixity = "silrok"
		Game.start_year = 1592
		Game.t = 2
		for id in ["js65", "js76", "jw07", "jw05"]:
			Game.people[id]["st"] = "act"
		Game.phases = [{"id": "imjin_1592", "name": "임진왜란", "attacker": "wa", "target": "joseon", "army": 100000, "max": 100000, "gen": "", "waves": 5, "attr": 1.0, "train": 80, "took": [], "took_ids": [], "withdraw": true, "script": "imjin_1592"}]
		answer = want
		asked.clear()
		Game._run_life_events()
		_check(Game.sea_queue.size() == 1 and not Game.facts.has("lss_hansan"), "한산도 해전이 줄에 서지 않았다")
		await Game.run_sea()
		_check(asked.size() == 1 and asked[0]["side"] == "d", "한산도 해전을 묻지 않았다")
		_check(Game.phases[0]["army"] == (110000 if want == "a" else 75000), "해전의 결과가 원정군에 남지 않았다 %d" % Game.phases[0]["army"])
		_check(Game.facts.has("lss_hansan_lost" if want == "a" else "lss_hansan"), "해전의 결과가 사실로 남지 않았다")
		# 칠천량을 막아 내면 명량은 없다
		Game.phases[0]["id"] = "jeongyu_1597"
		Game.start_year = 1597
		Game._run_forced_events()
		await Game.run_sea()
		_check((Game.people["js76"]["st"] == "dead") == (want != "d"), "칠천량의 결과가 다르다")
		Game.t = 3
		Game._run_life_events()
		_check((not Game.sea_queue.is_empty()) == (want != "d"), "명량이 잘못 이어졌다")
		await Game.run_sea()
		Game.start_year = 1598
		Game._run_life_events()
		await Game.run_sea()
		_check(Game.facts.has("lss_noryang") or Game.facts.has("lss_noryang_lost"), "노량이 없었다")
	# 끼지 않은 나라에서는 전처럼 지나간다
	Game.new_game("ming" if GD.faction_ids().has("ming") else "wa", "joseon")
	Game.fixity = "silrok"
	Game.start_year = 1592
	Game.t = 2
	Game.people["js65"]["st"] = "act"
	Game._run_life_events()
	_check(Game.sea_queue.is_empty() and Game.facts.has("lss_hansan"), "남의 해전이 줄에 섰다")
	Game.battle_ui = Callable()
