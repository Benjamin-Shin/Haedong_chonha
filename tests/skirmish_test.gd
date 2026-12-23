extends SceneTree
## 직접 지휘하는 싸움(Skirmish) 테스트: 컴퓨터가 양쪽을 두어 끝까지 가는지, 병력·장수가 어긋나지 않는지,
## 모든 길의 전장에서 본성까지 갈 수 있는지, 맡는 몫과 턴 멈춤이 맞는지 확인하고 병력 비율별 승률을 잰다.
## 실행: godot --headless --path . --script res://tests/skirmish_test.gd -- 120   (승률을 잴 판 수)

var failed = false
var Game
var GD
var asked: Array = []
var waiting := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true


func _initialize() -> void:
	var n = 120
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		n = int(args[0])
	Game = root.get_node("Game")
	GD = root.get_node("GameData")
	GD.load_era()

	# 1. 모든 길에서: 자리가 겹치지 않고, 공격군이 본성까지 갈 수 있다
	Game.new_game("goguryeo")
	var maps := 0
	for id in GD.adj:
		for to in GD.adj[id]:
			var c: Dictionary = Game.cities[id]
			var o: Dictionary = Game.cities[to]
			for tac in Battle.tactics_for(Game, Game.best_gen(id, c["f"]), GD.terrain(id, to)):
				var s = _make(c, o, 15000, tac, "d", "command")
				maps += 1
				var seen := {}
				for u in s.units:
					_check(s.inside(u["pos"]) and not seen.has(u["pos"]) and s.step_cost(u, u["pos"]) < 99, "%s→%s %s: %s의 자리가 잘못됨 %s" % [id, to, tac, u["name"], u["pos"]])
					seen[u["pos"]] = true
				var f: Dictionary = s._field_to(Skirmish.KEEP, "a")
				for u in s.alive("a"):
					_check(f.has(u["pos"]), "%s→%s %s: 본성으로 갈 길이 없다" % [id, to, tac])
	print("전장 %d개 확인" % maps)

	# 2. 컴퓨터끼리 끝까지: 병력 비율별 공격 승률
	var bucket := {}
	var cs: Array = Game.cities.values()
	while n > 0:
		var c: Dictionary = cs.pick_random()
		var o: Dictionary = Game.neighbors(c["id"]).pick_random()
		if c["f"] == o["f"]:
			continue
		n -= 1
		var k := float(randi_range(1, 4))
		var s = _make(c, o, int(o["tr"] * k), Battle.tactics_for(Game, Game.best_gen(c["id"], c["f"]), GD.terrain(c["id"], o["id"])).pick_random(), "d", "command")
		s.finish_auto()
		var r: Dictionary = s.result()
		_check(s.done and s.turn <= Skirmish.TURNS + 1, "싸움이 끝나지 않았다")
		_check(r["at"] <= s.A["tr"] + 1 and r["dt"] <= s.D["tr"] + 1 and r["def"] <= s.D["def"], "싸움에서 병력이나 성벽이 늘었다")
		_check(r["win"] or r["dt"] > 0.0, "수비군이 없는데 지켰다")
		var b: Array = bucket.get(k, [0, 0])
		bucket[k] = [b[0] + 1, b[1] + (1 if r["win"] else 0)]
	for k in [1.0, 2.0, 3.0, 4.0]:
		if bucket.has(k):
			print("  공격군이 %d배: 공격 승리 %d%% (%d판)" % [int(k), roundi(100.0 * bucket[k][1] / bucket[k][0]), bucket[k][0]])
	_check(bucket[1.0][1] * 2 < bucket[1.0][0] and bucket[4.0][1] * 2 > bucket[4.0][0], "병력 차이가 승패에 드러나지 않는다")

	# 3. 행동마다: 책략, 일기토, 성문, 구원군, 후퇴
	_actions()

	# 4. 맡는 몫
	_roles()

	# 5. 화면처럼 여러 프레임을 기다려도 턴이 이어진다. 자동 처리(null)는 턴 끝에 보고한다
	Game.battle_ui = _ui
	for f in ["gaya", "baekje", "silla", "gaya", "baekje", "silla", "gaya", "baekje"]:
		if asked.count("direct") >= 2 and "auto" in asked:
			break
		Game.new_game(f)
		for i in 60:
			if Game.over:
				break
			var t0: int = Game.t
			var auto0: int = asked.count("auto")
			Game.auto_develop()
			await Game.end_turn()
			_check(Game.over or Game.t == t0 + 1, "턴이 끝까지 가지 않았다")
			_check(waiting == 0, "싸움이 끝나기 전에 턴이 넘어갔다")
			_check(Game.reports.size() == asked.count("auto") - auto0, "보고 수가 자동 처리한 싸움 수와 다르다")
			Game.stories.clear()
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
	print("턴을 멈춘 싸움: 직접 %d번, 자동 %d번" % [asked.count("direct"), asked.count("auto")])
	_check("direct" in asked and "auto" in asked, "턴을 멈춘 싸움이 모자라다")
	Game.battle_ui = Callable()
	print("SKIRMISH_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)


func _make(c: Dictionary, o: Dictionary, n: int, tac: String, side: String, role: String):
	return Skirmish.new(Game, {"g": Game.best_gen(c["id"], c["f"]), "tr": n, "train": 60, "tactic": tac},
		{"g": Game.best_gen(o["id"], o["f"]), "tr": o["tr"], "train": 60, "def": o["def"], "terrain": GD.terrain(c["id"], o["id"])}, c, o, side, role)


func _actions() -> void:
	Game.new_game("goguryeo")
	var c: Dictionary = Game.cities["pyeongyang"]
	var near: Array = Game.neighbors("pyeongyang")
	for o in near:
		o["f"] = "goguryeo"
		o["tr"] = 9000
	near[0]["f"] = "baekje"
	var s = _make(near[0], c, 15000, "front", "d", "command")
	var a: Dictionary = s.leader("a")
	var d: Dictionary = s.leader("d")
	for u in [a, d]:
		u["s"] = [80, 90, 90, 50, 50]
		u["gid"] = Game.gens_of(u["f"])[0]["id"]
		u["mp"] = 99
	a["pos"] = Vector2i(10, 6)
	d["pos"] = Vector2i(11, 6)
	s.grid[6][11] = "ford"
	for art in ["water", "confuse"]:
		_check(d in s.art_targets(a, art, a["pos"]), "책략 %s를 쓸 수 없다" % art)
	_check(not d in s.art_targets(a, "fire", a["pos"]), "물 위의 적에게 화계를 썼다")
	s.grid[6][11] = "forest"
	_check(d in s.art_targets(a, "fire", a["pos"]), "숲의 적에게 화계를 쓸 수 없다")
	a["tr"] *= 0.5
	_check(a in s.art_targets(a, "rally", a["pos"]), "격려를 쓸 수 없다")
	for art in Skirmish.ARTS:
		_check(not s.cast(a, art, a if art == "rally" else d).is_empty(), "책략 %s에 아무 일도 없다" % art)
	_check(d in s.duel_targets(a, a["pos"]), "일기토를 할 수 없다")
	s.fight_duel(a, d)
	_check(s.duel != null and s.duel_targets(a, a["pos"]).is_empty(), "일기토가 두 번 된다")
	var x = _make(near[0], c, 15000, "front", "d", "command")
	var g := Vector2i(Skirmish.WALL_X, Skirmish.GATES[0])
	var u: Dictionary = x.leader("a")
	_check(x.step_cost(u, g) >= 99 and x.step_cost(x.leader("d"), g) < 99, "닫힌 성문을 적이 지나거나 우리가 못 지난다")
	while x.gate_closed(g):
		x.strike_gate(u, g)
	_check(x.step_cost(u, g) < 99, "부서진 성문을 지날 수 없다")
	# 구원군: 보낸 성에서 빠지고 세 차례 뒤 닿는다
	var y = _make(near[0], c, 15000, "front", "d", "command")
	var h: Dictionary = y.helper()
	y.call_relief()
	_check(h["tr"] == 6750 and y.helper().is_empty(), "구원군이 잘못 떠났다")
	for i in Skirmish.RELIEF_TURNS * 2 + 1:
		y.end_side()
	_check(y.relief_total == 2250 and y.alive("d").any(func(q): return q["name"].ends_with("구원군")), "구원군이 닿지 않았다")
	# 후퇴: 장수와 군사 85%가 빠져나간다
	var z = _make(near[0], c, 15000, "front", "d", "command")
	var to: Dictionary = z._friends()[0]
	var before: int = to["tr"]
	z.retreat()
	_check(z.done and z.win and to["tr"] == before + roundi(z.D["tr"] * Skirmish.RETREAT_SAVE), "후퇴한 병력이 맞지 않다")
	_check(Game.gens_in("pyeongyang", "goguryeo").is_empty(), "물러났는데 장수가 성에 남았다")

	# 원군: 물러나면 원군은 제 성으로 돌아가고, 우리 몫만 이웃 성으로 간다
	Game.cities["aid_probe"] = {"tr": 9000}
	for fled in [true, false]:
		Game.cities["aid_probe"]["tr"] = 9000
		var w = _make(near[0], c, 15000, "front", "d", "command")
		w.D["own"] = w.D["tr"] - 4000
		var t0: int = w._friends()[0]["tr"]
		if fled:
			w.retreat()
		else:
			w._end(false, "시험", [])
		var r: Dictionary = w.result()
		Game._settle_aid(r, w.D["own"], [{"c": "aid_probe", "f": "silla", "n": 4000}])
		_check(Game.cities["aid_probe"]["tr"] == (9000 - 600 if fled else 9000), "원군의 셈이 틀렸다 %d" % Game.cities["aid_probe"]["tr"])
		_check((w._friends()[0]["tr"] - t0 == roundi(w.D["own"] * 0.85)) if fled else absf(r["dt"] - w.D["own"]) < 1.0, "원군과 우리 군사가 섞였다")
	Game.cities.erase("aid_probe")


func _roles() -> void:
	Game.new_game("goguryeo")
	var c: Dictionary = Game.cities["gungnae"]
	var foe: Dictionary = Game.neighbors("gungnae")[0]
	foe["f"] = "baekje"
	for g in Game.gens_of("goguryeo").filter(func(x): return x["id"] != Game.facs["goguryeo"]["ruler"]).slice(0, 4):
		g["c"] = "gungnae"
	var A := {"g": Game.gens_of("baekje")[0]["id"], "tr": 9000, "train": 60, "tactic": "front"}
	_check(Game.battle_part(A, foe, c) == {"side": "d", "role": "command"}, "나라 모드에서 수비를 지휘하지 못한다")
	_check(Game.battle_part(A, c, foe) == {"side": "a", "role": "command"}, "나라 모드에서 공격을 지휘하지 못한다")
	Game.mode = "clan"
	var gov: String = Game.governor("gungnae")
	var lead: String = Game.best_gen("gungnae", "goguryeo")
	Game.hero = gov
	_check(Game.battle_part(A, foe, c).get("role") == "governor", "성주가 지휘하지 못한다")
	Game.hero = Game.gens_in("gungnae", "goguryeo").filter(func(g): return g["id"] != gov and g["id"] != lead)[0]["id"]
	_check(Game.battle_part(A, foe, c).get("role") == "officer", "성안의 장수가 제 부대를 맡지 못한다")
	var s = _make(foe, c, 12000, "front", "d", "officer")
	_check(s.units.filter(func(u): return s.mine(u)).size() == 1, "장수는 한 부대만 움직여야 한다")
	A["g"] = Game.hero
	_check(Game.battle_part(A, c, foe) == {"side": "a", "role": "governor"}, "공격을 이끄는 주인공이 지휘하지 못한다")
	Game.people[Game.hero]["c"] = "pyeongyang"
	A["g"] = lead
	_check(Game.battle_part(A, foe, c).is_empty() and Game.battle_part(A, c, foe).is_empty(), "끼지 않은 싸움을 맡았다")


## 화면 대신: 번갈아 자동 처리하거나, 한 수마다 한 프레임씩 쉬며 끝까지 둔다
func _ui(ctx: Dictionary):
	if asked.size() % 2 == 1:
		asked.append("auto")
		return null
	asked.append("direct")
	waiting += 1
	var s = Skirmish.new(Game, ctx["A"], ctx["D"], ctx["src"], ctx["tgt"], ctx["side"], ctx["role"])
	while not s.done:
		await process_frame
		var u = s.next_auto(true)
		if u == null:
			s.end_side()
		else:
			s.perform(s.plan(u))
	waiting -= 1
	return s
