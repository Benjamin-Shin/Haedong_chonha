extends SceneTree
## 방어전 테스트: 컴퓨터 나라들이 실제로 걸어온 공격에서 명령 방식에 따라 성을 얼마나 지키는지 재고,
## 병력·장수가 어긋나지 않는지, 가문 모드에서 맡는 몫이 맞는지 확인한다.
## 실행: godot --headless --path . --script res://tests/defence_test.gd -- 3   (세력마다 돌릴 판 수)

var failed = false
const POLICIES := ["fight", "auto", "hold", "random", "smart"]   # fight = 예전 방식(Battle.fight)
const REPEAT := 12
var fights := 0
var waiting := 0
var tally := {}
var policy := ""
var Game


func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true


func _initialize() -> void:
	var runs = 3
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era()

	# 1. 명령 방식별 방어 성공률: 나라 모드로 40년씩 두면서, 걸려 온 싸움마다 같은 상황을 방식별로 되풀이해 본다
	for p in POLICIES:
		tally[p] = {"n": 0, "kept": 0, "retreat": 0}
	Game.defence_ui = _measure
	for f in GameData.factions:
		if not f["playable"]:
			continue
		for r in runs:
			Game.new_game(f["id"])
			for i in 160:
				if Game.over:
					break
				Game.auto_develop()
				Game.end_turn()
				Game.stories.clear()
				for fk in Game.pending_choices.duplicate():
					Game.resolve_fork(fk, 0)
				_check(Game.reports.is_empty(), "직접 지휘한 싸움이 보고로 또 나왔다")
	print("걸려 온 싸움 %d번, 방식마다 %d번씩 되풀이" % [fights, REPEAT])
	for p in POLICIES:
		var t: Dictionary = tally[p]
		print("  %-7s 지킴 %d%% · 물러남 %d%%" % [p, roundi(100.0 * t["kept"] / maxi(1, t["n"])), roundi(100.0 * t["retreat"] / maxi(1, t["n"]))])
	# 2. 강과 고개가 모두 있는 성에서 대비와 명령을 빠짐없이 한 번씩 써 본다
	Game.new_game("goguryeo")
	_every_choice()

	# 3. 가문 모드: 맡는 몫과 고를 수 있는 명령
	Game.new_game("goguryeo")
	var c: Dictionary = Game.cities["gungnae"]
	var foe: Dictionary = Game.neighbors("gungnae")[0]
	var gs: Array = Game.gens_in("gungnae", "goguryeo")
	if gs.size() < 3:
		for g in Game.gens_of("goguryeo").filter(func(x): return x["id"] != Game.facs["goguryeo"]["ruler"]).slice(0, 3):
			g["c"] = "gungnae"
		gs = Game.gens_in("gungnae", "goguryeo")
	_check(Game.defence_role(c) == "command", "나라 모드에서 지휘를 맡지 못했다")
	Game.mode = "clan"
	var gov: String = Game.governor("gungnae")
	var other: String = gs.filter(func(g): return g["id"] != gov and g["id"] != Game.best_gen("gungnae", "goguryeo"))[0]["id"]
	policy = "random"
	tally.clear()
	for x in [[gov, "governor"], [other, "officer"]]:
		Game.hero = x[0]
		Game.lead = str(Game.people[x[0]]["clan"])
		_check(Game.defence_role(c) == x[1], "%s의 몫이 %s가 아니라 %s" % [Game.people[x[0]]["name"], x[1], Game.defence_role(c)])
		for i in 200:
			var d = Defence.new(Game, {"g": "", "tr": 12000, "train": 60, "tactic": "front"},
				{"g": Game.best_gen("gungnae", "goguryeo"), "tr": 6000, "train": 60, "def": 400}, foe, c, x[1])
			var snap := _snap(d)
			_play(d)
			_check(d.done, "싸움이 끝나지 않았다")
			_restore(d, snap)
	Game.hero = other
	Game.people[other]["c"] = "pyeongyang"
	_check(Game.defence_role(c) == "", "성에 없는 주인공이 싸움을 맡았다")
	Game.skipping = true
	_check(Game.defence_role(Game.cities["pyeongyang"]) == "", "역사를 흘려보내는 중에 싸움이 멈췄다")
	Game.skipping = false

	# 4. 화면처럼 여러 프레임을 기다리는 싸움: 턴이 멈췄다가 이어져야 한다
	fights = 0
	Game.defence_ui = _slow
	for f in ["gaya", "baekje", "silla"]:
		Game.new_game(f)
		for i in 60:
			if Game.over:
				break
			var t0: int = Game.t
			Game.auto_develop()
			await Game.end_turn()
			Game.stories.clear()
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
			_check(Game.over or Game.t == t0 + 1, "턴이 끝까지 가지 않았다")
			_check(waiting == 0, "싸움이 끝나기 전에 턴이 넘어갔다")
	print("턴을 멈춘 싸움 %d번" % fights)
	_check(fights > 0, "턴을 멈춘 싸움이 없었다")
	Game.defence_ui = Callable()
	print("DEFENCE_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)


func _every_choice() -> void:
	var c: Dictionary = Game.cities["pyeongyang"]
	var near: Array = Game.neighbors("pyeongyang")
	for o in near:
		o["f"] = "goguryeo"; o["tr"] = 9000
	var foe: Dictionary = near[0]
	foe["f"] = "baekje"
	var ours: Dictionary = Game.gens_of("goguryeo")[0]
	var theirs: Dictionary = Game.gens_of("baekje")[0]
	ours["s"] = [85, 85, 85, 60, 60]
	theirs["s"] = [80, 80, 80, 60, 60]
	ours["c"] = "pyeongyang"
	for sid in Defence.STANCES:
		for oid in ["hold", "sortie", "ruse", "duel", "relief", "retreat"]:
			for tac in Battle.TACTICS:
				var d = Defence.new(Game, {"g": theirs["id"], "tr": 15000, "train": 60, "tactic": tac},
					{"g": ours["id"], "tr": 9000, "train": 60, "def": 500, "terrain": {"river": "대동강", "pass": "자비령"}}, foe, c, "command")
				var snap := _snap(d)
				var n0 := _mass(d)
				_check(d.scout()["text"] != "", "척후 보고가 비었다")
				_check(d.stances(ours["id"]).any(func(x): return x["id"] == sid), "대비 %s를 고를 수 없다" % sid)
				d.begin(ours["id"], sid)
				_check(d.orders().any(func(x): return x["id"] == oid), "명령 %s를 내릴 수 없다" % oid)
				var lines: Array = d.act(oid)
				_check(not lines.is_empty(), "명령 %s에 아무 일도 없다" % oid)
				d.delegate()
				var res: Dictionary = d.result()
				_check(_mass(d) <= n0 + 1, "%s·%s: 병력이 늘었다 %d → %d" % [sid, oid, n0, _mass(d)])
				if oid == "relief":
					_check(res["relief"] == 2250, "구원군이 닿지 않았다")
				if oid == "retreat":
					_check(res["win"] and ours["c"] != "pyeongyang", "물러났는데 장수가 성에 남았다")
				_restore(d, snap)


## 같은 싸움을 방식마다 여러 번 해 보고, 마지막에는 명령 없이 끝내 게임을 이어 간다
func _measure(d) -> void:
	fights += 1
	for p in POLICIES:
		policy = p
		for i in REPEAT:
			if p == "fight":
				tally[p]["n"] += 1
				tally[p]["kept"] += 0 if Battle.fight(Game, d.A.duplicate(), d.D.duplicate())["win"] else 1
				continue
			var x = Defence.new(Game, d.A.duplicate(), d.D.duplicate(), d.src, d.tgt, d.role)
			var snap := _snap(x)
			_play(x)
			_restore(x, snap)
	policy = "auto"
	d.begin(d.D["g"], "hold")
	d.delegate()


func _slow(d) -> void:
	fights += 1
	waiting += 1
	d.begin(d.D["g"], "hold")
	while not d.done:
		await process_frame
		d.act("hold")
	waiting -= 1


func _snap(d) -> Dictionary:
	var out := {"tr": {}, "c": {}, "agri": d.tgt["agri"], "loy": d.tgt["loy"]}
	for c in Game.neighbors(d.tgt["id"]):
		out["tr"][c["id"]] = c["tr"]
	for g in Game.gens_in(d.tgt["id"], d.tgt["f"]):
		out["c"][g["id"]] = g["c"]
	return out


func _restore(d, snap: Dictionary) -> void:
	d.tgt["agri"] = snap["agri"]
	d.tgt["loy"] = snap["loy"]
	for id in snap["tr"]:
		Game.cities[id]["tr"] = snap["tr"][id]
	for id in snap["c"]:
		Game.people[id]["c"] = snap["c"][id]


## 화면 대신 싸움을 진행한다
func _play(d) -> void:
	var n0 := _mass(d)
	var agg: Dictionary = tally.get(policy, {})
	var gid: String = d.D["g"]
	var ss: Array = d.stances(gid)
	var pick := "hold"
	if policy == "random":
		pick = ss.pick_random()["id"]
	elif policy == "smart":
		pick = "scorch"
		var best := 0.55
		for s in ss:
			if s["chance"] > best:
				best = s["chance"]; pick = s["id"]
		if d.scout()["known"]:
			for s in ss:
				if d.A.get("tactic", "front") in Defence.STANCES[s["id"]]["counter"]:
					pick = s["id"]
	d.begin(gid, pick)
	while not d.done:
		if policy == "auto":
			d.delegate()
			break
		var ids: Array = d.orders().map(func(o): return o["id"])
		var o := "hold" if "hold" in ids else "post"
		if policy == "random":
			o = ids.pick_random()
		elif policy == "smart":
			if "relief" in ids:
				o = "relief"
			elif "ruse" in ids and d.ruse_chance() > 0.4:
				o = "ruse"
			elif "duel" in ids and d.st["sd"][1] > d.st["sa"][1] + 3:
				o = "duel"
		var lines: Array = d.act(o)
		_check(not lines.is_empty(), "명령 %s에 아무 일도 일어나지 않았다" % o)
	var res: Dictionary = d.result()
	_check(res["at"] >= 0 and res["dt"] >= 0 and _mass(d) <= n0 + 1, "싸움에서 병력이 늘었다: %d → %d" % [n0, _mass(d)])
	_check(d.relief.is_empty(), "구원군이 길 위에서 사라졌다")
	if not agg.is_empty():
		agg["n"] += 1
		agg["kept"] += 0 if res["win"] else 1
		agg["retreat"] += 1 if res["retreat"] != "" else 0


## 싸움에 얽힌 우리 병력: 이웃 우리 성 + 싸우는 병력
func _mass(d) -> int:
	var n := 0
	for c in Game.neighbors(d.tgt["id"]):
		if c["f"] == d.tgt["f"]:
			n += c["tr"]
	if d.st.is_empty():
		return n + d.D["tr"]
	return n + (0 if d.st["win"] else roundi(d.st["dt"]))
