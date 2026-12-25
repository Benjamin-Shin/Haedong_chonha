class_name AI
extends RefCounted
## 컴퓨터 세력의 한 계절 행동. 플레이어 외의 모든 세력은 이 규칙으로 움직인다.

const WORKS_RICH := 2000 # 나라 금이 이만큼은 있어야 재해 대비 시설을 짓는다
const ARMY_SHARE := 0.2  # 나라 전체 병력이 인구의 이 비율을 넘으면 더 뽑지 않는다


static func run(game, f: String) -> void:
	var F: Dictionary = game.facs[f]
	if not F["alive"]:
		return
	var agg: float = GameData.faction_def(f)["aggression"]
	# 군주의 통솔이 높을수록 공세적으로 나온다 (통솔 60 기준 ±)
	var r: String = F["ruler"]
	if r != "" and game.people.has(r):
		agg = clampf(agg + (game.people[r]["s"][0] - 60) / 200.0, 0.1, 0.9)
	agg = minf(0.9, agg + Goals.bold(game, f))   # 땅을 노리는 뜻을 품었다
	var attacks = 0
	var raids := int(Difficulty.v(game, "fight", "raids"))   # 한 계절의 출진. 두 번째부터는 플레이어의 나라만 노린다
	# 재야 인물 등용
	Talent.ai_hire(game, f)
	var mine: Array = game.cities_of(f)
	mine.shuffle()
	for c in mine:
		if c.has("store"):
			continue   # 주인공이 성주로 다스리는 성은 주인공이 명령한다
		var guard = 0
		while c["f"] == f and c["used"] < game.max_act(c) and guard < 5:
			guard += 1
			var foes: Array = game.neighbors(c["id"]).filter(func(o): return o["f"] != f)
			var prey: Array = foes if attacks == 0 else (foes.filter(func(o): return o["f"] == game.player) if attacks < raids else [])
			if not prey.is_empty() and randf() < agg:
				var pick = _choose_target(game, f, c, prey, agg)
				if not pick.is_empty():
					await game.attack(c, pick["city"], pick["gen"], pick["n"], pick.get("tactic", "front"))
					attacks += 1
					continue
			develop(game, F, c, foes)
	_reinforce_front(game, f)
	if randf() < agg:
		_stage(game, f)


## 공격 대상 고르기. 호전적인 세력일수록 낮은 승산에도 출진한다 (공격성 0.5 → 승산 72% 이상).
## 컴퓨터 장수의 전술: 쓸 수 있는 것 중 먹힐 확률이 가장 높은 것. 반반도 안 되면 정면 공격
static func _pick_tactic(game, g: String, dg: String, ter: Dictionary) -> String:
	var best := "front"
	var bp := 0.5
	for t in Battle.tactics_for(game, g, ter):
		if t == "front":
			continue
		var p: float = Battle.tactic_chance(game, g, dg, t)
		if p > bp:
			best = t; bp = p
	return best


## 컴퓨터 나라의 성은 바다 건너 군락을 먼저 치지 않는다. 삼국이 일본열도로 쳐들어간 일이 없고, 성벽 낮은 군락이 금세 사라지지 않게.
static func _far_village(from: String, to: String) -> bool:
	return GameData.is_village(to) and not GameData.is_village(from) and GameData.sea.has(from + "|" + to)


static func _choose_target(game, f: String, c: Dictionary, foes: Array, agg: float) -> Dictionary:
	var full = int(c["tr"] * 0.7)
	var need = 0.80 - agg * 0.16
	if full < 3000:
		return {}
	var best = {}
	for o in foes:
		if game.no_strike(f, o["f"]) or (game.get_rel(f, o["f"]) >= 35 and Pacts.called(game, f) != o["f"] and not Goals.aims_at(game, f, o["f"])) or game.at_peace(f, o["f"]):
			continue
		if _far_village(c["id"], o["id"]):
			continue
		if o["f"] == game.player and game.t < Difficulty.v(game, "fight", "grace"):
			continue
		# 바다 건너 노략질은 배에 실을 만큼만, 몇 해에 한 번 나선다 (era.json rules.sea_raid)
		var n: int = full
		var raid: Dictionary = game.sea_raid(f, c["id"], o["id"])
		if not raid.is_empty():
			if not game.raid_ready(raid):
				continue
			n = mini(full, int(raid["troops"]))
		var g: String = game.best_gen(c["id"], f)
		var dg: String = game.best_gen(o["id"], o["f"])
		var ter: Dictionary = game.battlefield(c["id"], o["id"])
		var tac: String = _pick_tactic(game, g, dg, ter)
		var p = Battle.odds(game, {"g": g, "f": f, "tr": n, "train": c["train"], "tactic": tac},
			{"g": dg, "f": o["f"], "tr": o["tr"] + game.aid_total(game.aid_for(o, f)), "train": o["train"], "def": o["def"], "terrain": ter}, 16)
		var bonus: float = game.dammul_bonus(f, o["id"])
		if o["f"] == game.player:
			bonus += Difficulty.v(game, "fight", "bold")
			if Prowl.eyes(game, f, o["id"]):
				bonus += Prowl.EDGE
		if Goals.aims_at(game, f, o["f"]):
			bonus += 0.1
		if o["f"] == Pacts.called(game, f):
			bonus += 0.12   # 동맹의 부름을 받아 함께 치러 나선다
		if p > need - bonus and (best.is_empty() or p + bonus > best["p"]):
			best = {"city": o, "gen": g, "n": n, "p": p + bonus, "tactic": tac}
	return best


## 나라 병력이 인구에서 차지할 수 있는 몫. 시대 규칙 army_share에 적힌 나라는 그 값을 쓴다 ([[해, 몫], ...]이면 지난 해 가운데 마지막 것).
static func _army_share(game, f: String) -> float:
	var v = GameData.rule("army_share").get(f, ARMY_SHARE)
	if not v is Array:
		return float(v)
	var out := ARMY_SHARE
	for st in v:
		if game.year() >= int(st[0]):
			out = float(st[1])
	return out


## 이웃한 남의 성들이 이 성에 주는 위협 (병력). 한편인 나라는 세지 않는다.
static func threat_to(game, c: Dictionary, foes: Array) -> int:
	var threat = 0
	for o in foes:
		if not game.no_strike(c["f"], o["f"]):
			# 오랜 평화로 먼저 쳐들어오지 않는 이웃은 덜 두려워한다 (평화로운 국경에서 끝없이 군비를 늘리지 않게)
			threat += o["tr"] * (0.3 if game.at_peace(o["f"], c["f"]) else 1.0)
	return int(threat)


## 군량: 지금 병력을 6계절 이상 먹일 수 있는가. 그럴 때만 징병하고, 모자라면 농업부터.
static func well_fed(game, F: Dictionary, f: String) -> bool:
	return F["food"] > game.total_troops(f) / game.UPKEEP_DIV * 6


## 병력을 더 뽑아도 되는가. 나라 전체 병력은 인구의 일정한 몫(_army_share)을 넘지 않는다 (후방에서 뽑아 전선으로 보내고 또 뽑는 펌프를 막는다)
static func army_room(game, f: String) -> bool:
	var pop_total = 0
	for x in game.cities_of(f):
		pop_total += x["pop"]
	return game.total_troops(f) < pop_total * _army_share(game, f)


## 도시 하나의 명령 하나를 내정에 쓴다. 플레이어의 자동 내정도 이 규칙을 쓴다. 성주에게 맡긴 성은 steward.gd를 따른다.
static func develop(game, F: Dictionary, c: Dictionary, foes: Array) -> void:
	var threat := threat_to(game, c, foes)
	var r = ""
	var fed := well_fed(game, F, c["f"])
	var room := army_room(game, c["f"])
	if c["tr"] < maxi(6000, int(threat * 0.8)) and fed and room and F["gold"] >= 300 and c["pop"] > 20000:
		r = game.cmd_recruit(c, mini(5000, game.recruit_max(c)))
	if r == "" and c["train"] < 70:
		r = game.cmd_train(c)
	if r == "" and (c["loy"] < 50 or (c["loy"] < 70 and Woes.at_city(game, c["id"]).get("st", "") == "after")):
		r = game.cmd_relief(c)
	if r == "" and F["gold"] >= WORKS_RICH and randf() < 0.1:
		var k: String = Woes.next_work(c)
		r = game.cmd_works(c, k) if k != "" else ""
	if r == "":
		var k = "def" if not foes.is_empty() and c["def"] < 700 else ("agri" if c["agri"] <= c["comm"] or not fed else "comm")
		r = game.cmd_dev(c, k)
	if r == "":
		r = game.cmd_train(c)
	if r == "":
		c["used"] = 9


## 적과 맞닿지 않은 후방 도시의 병력을 전선으로 보낸다.
static func _reinforce_front(game, f: String) -> void:
	for c in game.cities_of(f):
		if c.has("store") or c["tr"] < 4000 or game.neighbors(c["id"]).any(func(o): return o["f"] != f):
			continue
		var front: Array = game.neighbors(c["id"]).filter(func(o):
			return o["f"] == f and game.neighbors(o["id"]).any(func(x): return x["f"] != f))
		if front.is_empty():
			continue
		front.sort_custom(func(a, b): return a["tr"] < b["tr"])
		var n = int((c["tr"] - 2000) * 0.6)
		c["tr"] -= n
		front[0]["tr"] += n


## 공세 준비: 가장 약한 적 성과 맞닿은 우리 성으로 이웃 성들의 남는 병력을 모은다.
## 이게 없으면 국경 성마다 병력이 고르게 쌓여 수십 년씩 아무 일도 일어나지 않는다.
static func _stage(game, f: String) -> void:
	var best = {}
	for c in game.cities_of(f):
		for o in game.neighbors(c["id"]):
			if o["f"] == f or game.no_strike(f, o["f"]) or (game.get_rel(f, o["f"]) >= 35 and Pacts.called(game, f) != o["f"] and not Goals.aims_at(game, f, o["f"])) or game.at_peace(f, o["f"]):
				continue
			if o["f"] == game.player and game.t < Difficulty.v(game, "fight", "grace"):
				continue
			if _far_village(c["id"], o["id"]):
				continue
			var ratio: float = float(o["tr"]) * (1.0 + o["def"] / 1000.0) / maxf(1.0, c["tr"])
			if best.is_empty() or ratio < best["ratio"]:
				best = {"c": c, "ratio": ratio}
	if best.is_empty():
		return
	var hub: Dictionary = best["c"]
	for o in game.neighbors(hub["id"]):
		if o["f"] != f:
			continue
		var threat = 0
		for x in game.neighbors(o["id"]):
			if x["f"] != f and not game.no_strike(f, x["f"]):
				threat += x["tr"]
		var keep = maxi(5000, int(threat * 0.45))
		if o["tr"] > keep + 2000:
			var n = int((o["tr"] - keep) * 0.5)
			o["tr"] -= n
			hub["tr"] += n
