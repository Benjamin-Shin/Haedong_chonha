class_name AI
extends RefCounted
## 컴퓨터 세력의 한 계절 행동. 플레이어 외의 모든 세력은 이 규칙으로 움직인다.

const GRACE_TURNS := 4   # 시작 후 1년은 플레이어를 공격하지 않는다


static func run(game, f: String) -> void:
	var F: Dictionary = game.facs[f]
	if not F["alive"]:
		return
	var agg: float = GameData.faction_def(f)["aggression"]
	var attacks = 0
	# 재야 인물 등용
	for c in game.cities_of(f):
		for g in game.free_in(c["id"]):
			if randf() < 0.35:
				g["st"] = "act"; g["f"] = f; g["loy"] = 70
				game.add_log("%s이(가) %s에 등용되었다." % [g["name"], F["name"]])
	var mine: Array = game.cities_of(f)
	mine.shuffle()
	for c in mine:
		var guard = 0
		while c["f"] == f and c["used"] < game.max_act(c) and guard < 5:
			guard += 1
			var foes: Array = game.neighbors(c["id"]).filter(func(o): return o["f"] != f)
			if not foes.is_empty() and attacks < 1 and randf() < agg:
				var pick = _choose_target(game, f, c, foes)
				if not pick.is_empty():
					game.attack(c, pick["city"], pick["gen"], pick["n"])
					attacks += 1
					continue
			_develop(game, F, c, foes)
	_reinforce_front(game, f)


static func _choose_target(game, f: String, c: Dictionary, foes: Array) -> Dictionary:
	var n = int(c["tr"] * 0.7)
	if n < 3000:
		return {}
	var best = {}
	for o in foes:
		if game.allied(f, o["f"]) or game.get_rel(f, o["f"]) >= 35:
			continue
		if o["f"] == game.player and game.t < GRACE_TURNS:
			continue
		var g: String = game.best_gen(c["id"], f)
		var p = Battle.odds(game, {"g": g, "tr": n, "train": c["train"]},
			{"g": game.best_gen(o["id"], o["f"]), "tr": o["tr"], "train": o["train"], "def": o["def"]}, 16)
		if p > 0.72 and (best.is_empty() or p > best["p"]):
			best = {"city": o, "gen": g, "n": n, "p": p}
	return best


static func _develop(game, F: Dictionary, c: Dictionary, foes: Array) -> void:
	var threat = 0
	for o in foes:
		if not game.allied(c["f"], o["f"]):
			threat += o["tr"]
	var r = ""
	if c["tr"] < maxi(6000, int(threat * 0.8)) and F["gold"] >= 300 and c["pop"] > 20000:
		r = game.cmd_recruit(c, mini(5000, game.recruit_max(c)))
	if r == "" and c["train"] < 70:
		r = game.cmd_train(c)
	if r == "" and c["loy"] < 50:
		r = game.cmd_relief(c)
	if r == "":
		var k = "def" if not foes.is_empty() and c["def"] < 700 else ("agri" if c["agri"] <= c["comm"] else "comm")
		r = game.cmd_dev(c, k)
	if r == "":
		r = game.cmd_train(c)
	if r == "":
		c["used"] = 9


## 적과 맞닿지 않은 후방 도시의 병력을 전선으로 보낸다.
static func _reinforce_front(game, f: String) -> void:
	for c in game.cities_of(f):
		if c["tr"] < 4000 or game.neighbors(c["id"]).any(func(o): return o["f"] != f):
			continue
		var front: Array = game.neighbors(c["id"]).filter(func(o):
			return o["f"] == f and game.neighbors(o["id"]).any(func(x): return x["f"] != f))
		if front.is_empty():
			continue
		front.sort_custom(func(a, b): return a["tr"] < b["tr"])
		var n = int((c["tr"] - 2000) * 0.6)
		c["tr"] -= n
		front[0]["tr"] += n
