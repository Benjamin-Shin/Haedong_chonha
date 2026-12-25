class_name Naval
extends Skirmish
## 해전: 바다 칸 위에서 배를 움직여 싸운다. 차례와 책략, 일기토는 Skirmish를 그대로 쓰고 바다, 배, 이기고 짐만 바꾼다.
## 왼쪽(a)이 바다를 건너려는 함대, 오른쪽(d)이 막는 함대다. 자료는 data/ships.json, 설명은 docs/naval.md.
##
## D["terrain"] = {naval: true, water(open|isles|strait|bay), flow(물살의 첫 방향), storm(태풍이 오는 차례), moored(묶인 배), name}

## 배의 역할: 큰 배 > 빠른 배 > 돌격선 > 큰 배. board = 붙어서 올라탈 때 곱하는 값
const SHIPS := {
	"big": {"mark": "큰", "move": 3, "range": 2, "atk": 1.0, "def": 1.2, "gate": 0.0, "beats": ["fast"]},
	"ram": {"mark": "돌", "move": 4, "range": 1, "atk": 1.2, "def": 1.05, "gate": 0.0, "beats": ["big"]},
	"fast": {"mark": "쾌", "move": 5, "range": 2, "atk": 0.85, "def": 0.9, "gate": 0.0, "beats": ["ram"]},
}
const ROLE_NAMES := {"big": "큰 배", "ram": "돌격선", "fast": "빠른 배"}
const SEA_TURNS := 12
const ROUT := 0.35           # 처음의 이 아래로 줄면 흩어진다
const SEA_HIT := 0.6         # 배는 땅의 군사보다 더디게 무너진다. 물살과 태풍이 바뀔 만큼 싸움이 이어진다
const LUCK := 0.2            # 자동 판정의 바람 운
const RING := 0.1            # 에워싸기: 함께 칠 수 있는 배 하나마다 (셋까지)
const RING_MAX := 3
const FLOW := 0.2            # 물살을 타고 칠 때 더하고, 거스를 때 빼는 몫
const FLOW_TURNS := 4        # 물살이 바뀌는 사이
const LURED := 1.25
const STORM := 0.08          # 태풍이 차례마다 공격 함대에서 앗아 가는 몫
const MOORED := 3            # 묶인 배가 움직이지 못하는 차례
const SORTIE := 0.5          # 성의 군사 가운데 배에 오르는 몫
const HELP := 0.25           # 이웃 바닷가 성이 보태는 몫
const HELP_KEEP := 3000
const MIN_FLEET := 1500
const HOME := 0.85           # 달아난 함대가 데려오는 군사

var flow := 0                # 물살의 방향: 1이면 오른쪽(막는 쪽)으로, -1이면 왼쪽으로


# ───────────── 수군 ─────────────
static func data(game) -> Dictionary:
	return game.ships_data()


static func ship(game, id: String) -> Dictionary:
	var u: Dictionary = data(game)["units"][id]
	var out: Dictionary = SHIPS[u["role"]].duplicate()
	out.merge(u, true)
	out["id"] = id
	return out


## 이 나라가 지금 띄울 수 있는 배: 역할 → 배 id들 (새것이 앞)
static func fleet(game, f: String) -> Dictionary:
	var out := {}
	for r in data(game)["roster"]:
		if Troops._fits(r, f, game.era_id, game.year()):
			var kind: String = data(game)["units"][r["unit"]]["role"]
			out[kind] = [r["unit"]] + (out.get(kind, []) if r.get("also", false) else [])
	return out


static func navy(game, f: String) -> float:
	var k := 1.0
	for r in data(game)["navy"]:
		if Troops._fits(r, f, game.era_id, game.year()):
			k = float(r["k"])
	return k


## 수군 명장이 이끄는 함대는 그만큼 강하다. 명장이 아니면 1
static func admiral(game, gid: String) -> float:
	return float(data(game)["admirals"].get(game.era_id, {}).get(gid, 1.0))


## [공격 함대, 막는 함대]의 힘에 곱하는 값. 약한 쪽을 1로 둔다
static func sea_edge(game, a: Dictionary, d: Dictionary) -> Array:
	var ka := navy(game, a["f"]) * admiral(game, a["g"])
	var kd := navy(game, d["f"]) * admiral(game, d["g"])
	return [ka / minf(ka, kd), kd / minf(ka, kd)]


static func sea_edge_text(game, a: Dictionary, d: Dictionary) -> String:
	var out: Array = []
	for x in [a, d]:
		if admiral(game, x["g"]) > 1.0:
			out.append("수군 명장 %s (병력이 %d%% 많은 셈)" % [game.people[x["g"]]["name"], roundi((admiral(game, x["g"]) - 1.0) * 100)])
	var ka := navy(game, a["f"])
	var kd := navy(game, d["f"])
	if absf(ka / kd - 1.0) > 0.01:
		out.append("%s의 수군이 앞선다 (병력이 %d%% 많은 셈)" % [game.fname(a["f"] if ka > kd else d["f"]), roundi((maxf(ka, kd) / minf(ka, kd) - 1.0) * 100)])
	return Josa.fix("\n".join(out))


## 성 앞바다의 생김새
static func water_of(game, from: String, to: String) -> String:
	for kind in ["strait", "isles", "bay"]:
		if to in data(game)["waters"][kind] or kind != "bay" and from in data(game)["waters"][kind]:
			return kind
	return "open"


## 막으러 나갈 수 있는 함대: {n, g(이끄는 장수), from: [{c, n}]}. 이웃한 바닷가 우리 성의 배도 온다.
static func muster(game, tgt: Dictionary) -> Dictionary:
	var parts: Array = [{"c": tgt["id"], "n": int(tgt["tr"] * SORTIE)}]
	var ports: Array = game.neighbors(tgt["id"]).filter(func(c): return c["f"] == tgt["f"] and game.is_port(c["id"]))
	for c in ports:
		var k := int((c["tr"] - HELP_KEEP) * HELP)
		if k >= 300:
			parts.append({"c": c["id"], "n": k})
	# 이 성과 이웃 바닷가 성에 수군 명장이 있으면 그가 이끈다
	var g: String = game.best_gen(tgt["id"], tgt["f"])
	for c in [tgt] + ports:
		for x in game.gens_in(c["id"], c["f"]):
			if admiral(game, x["id"]) > admiral(game, g):
				g = x["id"]
	return {"n": parts.reduce(func(s, p): return s + p["n"], 0), "g": g, "from": parts}


static func force(game, x: Dictionary) -> float:
	return Battle.power(x["tr"], Battle.stats_of(game, x["g"]), x["train"]) * navy(game, x["f"]) * admiral(game, x["g"])


## 자동 판정: {win(공격 함대가 뚫었는가), at, dt, rounds}
static func auto(game, a: Dictionary, d: Dictionary) -> Dictionary:
	var at: float = a["tr"]
	var dt: float = d["tr"]
	var rounds: Array = []
	var add := func(text: String, key: bool): rounds.append({"at": at, "dt": dt, "def": 0.0, "key": key, "text": Josa.fix(text)})
	var edge := sea_edge(game, a, d)
	var sa: Array = Battle.stats_of(game, a["g"])
	var sd: Array = Battle.stats_of(game, d["g"])
	add.call("해전! %s의 함대 %d명과 %s의 함대 %d명이 바다에서 만났다." % [game.fname(a["f"]), int(at), game.fname(d["f"]), int(dt)], true)
	var win := false
	var wind := 1.0 + randf_range(-LUCK, LUCK)
	for i in SEA_TURNS:
		var hit: float = Battle.power(at, sa, a["train"]) * 0.09 * randf_range(0.75, 1.25) * edge[0] * wind
		var got: float = Battle.power(dt, sd, d["train"]) * 0.09 * randf_range(0.75, 1.25) * edge[1]
		at = maxf(0.0, at - got)
		dt = maxf(0.0, dt - hit)
		if dt < d["tr"] * ROUT or at < a["tr"] * ROUT:
			win = at / a["tr"] > dt / d["tr"]
			break
	add.call("%s의 함대가 이겼다. 공격군 %d명, 수비군 %d명을 잃었다." % [game.fname(a["f"] if win else d["f"]), int(a["tr"] - at), int(d["tr"] - dt)], true)
	return {"win": win, "at": at * (1.0 if win else HOME), "dt": dt * (HOME if win else 1.0), "rounds": rounds}


static func odds(game, a: Dictionary, d: Dictionary, n: int = 40) -> float:
	var w := 0
	for i in n:
		w += 1 if auto(game, a, d)["win"] else 0
	return float(w) / n


# ───────────── 바다 ─────────────
func _open() -> Dictionary:
	turns = int(field.get("turns", SEA_TURNS))
	flow = int(field.get("flow", 0))
	var rounds: Array = []
	var t := sea_edge_text(game, A, D)
	for x in t.split("\n", false):
		rounds.append({"text": x})
	if field.has("storm"):
		rounds.append({"text": "%d차례부터 태풍이 공격 함대를 덮친다." % int(field["storm"])})
	if field.has("moored"):
		rounds.append({"text": "막는 배들은 밧줄로 서로 묶여 %d차례 동안 움직이지 못한다." % MOORED})
	return {"rounds": rounds, "at": float(A["tr"]), "dt": float(D["tr"]), "def": 0.0, "walls": false, "edge": sea_edge(game, A, D), "tactic_ok": true}


func water() -> String:
	return str(field.get("water", "open"))


func _build_map() -> void:
	_rng.seed = hash(str(field.get("name", src["id"] + "~" + tgt["id"])))
	for y in H:
		var row: Array = []
		row.resize(W)
		row.fill("water")
		grid.append(row)
	match water():
		"strait":
			# 가운데로 갈수록 좁아지는 물목. 좁은 곳에 물살이 흐른다
			for x in W:
				var pinch := 3 if x in range(6, 12) else (2 if x in range(4, 14) else 1)
				for y in H:
					var wob := _rng.randi_range(0, 1) if x in range(4, 14) else 0
					if y < pinch - wob or y >= H - pinch + wob:
						grid[y][x] = "land"
					elif x in range(4, 14):
						grid[y][x] = "current"
			if flow == 0:
				flow = 1 if _rng.randf() < 0.5 else -1
			_strew("shoal", 4)
		"isles":
			_strew("isle", 7)
			_strew("shoal", 5)
		"bay":
			for y in H:
				for x in range(W - 1, W):
					grid[y][x] = "land"
				if y in [0, H - 1]:
					for x in range(W - 5, W):
						grid[y][x] = "land"
			_strew("isle", 2)
			_strew("shoal", 4)
		_:
			_strew("isle", 2)
			_strew("shoal", 5)
	# 섬이 물길을 막으면 가운데를 튼다
	if not _joined():
		for x in range(2, W - 2):
			grid[6][x] = "current" if grid[6][x] == "current" else "water"


func _strew(kind: String, n: int) -> void:
	for i in n:
		var p := Vector2i(_rng.randi_range(4, W - 5), _rng.randi_range(1, H - 2))
		if grid[p.y][p.x] == "water" or kind == "shoal" and grid[p.y][p.x] == "current":
			grid[p.y][p.x] = kind


func _joined() -> bool:
	return _way(Vector2i(0, 6)).has(Vector2i(W - 3, 6))


## 이 칸에서 바닷길로 이어진 칸마다의 걸음
func _way(goal: Vector2i) -> Dictionary:
	var d := {goal: 0}
	var line: Array = [goal]
	while not line.is_empty():
		var p: Vector2i = line.pop_front()
		for dv in DIRS:
			var q: Vector2i = p + dv
			if inside(q) and not d.has(q) and TERRAIN[terrain_at(q)]["foot"] < BLOCK:
				d[q] = d[p] + 1
				line.append(q)
	return d


func gate_rows() -> Array:
	return []


# ───────────── 함대 ─────────────
func _build_units(sd: String, troops_n: float, info: Dictionary, city: Dictionary, _tactic: String) -> void:
	var f: String = info.get("f", city["f"])
	var gids: Array = info.get("gens", []).duplicate()
	if info["g"] != "" and not info["g"] in gids:
		gids.push_front(info["g"])
	if not info.has("gens"):
		var more: Array = game.gens_in(city["id"], f)
		more.sort_custom(func(x, y): return x["s"][0] + x["s"][1] > y["s"][0] + y["s"][1])
		for g in more:
			if not g["id"] in gids:
				gids.append(g["id"])
	var kinds := fleet(game, f)
	var set_fleet: Array = info.get("fleet", [])
	var n: int = set_fleet.size() if not set_fleet.is_empty() else clampi(ceili(troops_n / 2000.0), 3, MAX_UNITS)
	var weight := 0.0
	for i in n:
		weight += _share(i)
	var used := {}
	for i in n:
		var gid: String = gids[i] if i < gids.size() else ""
		var kind := ""
		if i < set_fleet.size():
			kind = set_fleet[i]
		else:
			var r: String = ["big", "fast", "ram", "big", "ram", "fast"][i]
			kind = kinds[r][mini(used.get(r, 0), kinds[r].size() - 1)]
			used[r] = used.get(r, 0) + 1
		var s: Array = Battle.stats_of(game, gid) if gid != "" else [50, 50, 40, 40, 40]
		var tr := troops_n * _share(i) / weight
		units.append({"id": units.size(), "side": sd, "gid": gid, "name": game.people[gid]["name"] if gid != "" else "", "type": "", "spec": {},
			"s": s, "tr": tr, "max": tr, "cap": tr, "train": float(info["train"]), "f": f, "pos": Vector2i.ZERO, "moved": false, "acted": false, "lead": i == 0,
			"mp": int(s[2] / 8), "stun": false, "dueled": false, "routs": 0, "home": Vector2i.ZERO, "fired": -9, "lured": -9})
		units[-1]["mp_max"] = units[-1]["mp"]
		set_kind(units[-1], kind)
	var spots := start_spots(sd)
	var ours: Array = units.filter(func(u): return u["side"] == sd)
	for i in ours.size():
		ours[i]["pos"] = spots[i]
		ours[i]["home"] = spots[i]


func set_kind(u: Dictionary, kind: String) -> void:
	u["spec"] = ship(game, kind)
	u["type"] = u["spec"]["role"]
	if u["gid"] == "":
		u["name"] = u["spec"]["name"]


func kinds_for(u: Dictionary) -> Array:
	var out: Array = []
	var r := fleet(game, u["f"])
	for role_id in SHIPS:
		for id in r.get(role_id, []):
			var most := int(data(game)["units"][id].get("few", 99))
			if units.filter(func(o): return o != u and o["side"] == u["side"] and o["spec"]["id"] == id).size() < most:
				out.append(id)
	return out


func start_spots(sd: String, _tactic: String = "") -> Array:
	var out: Array = []
	var far := 1 if water() == "bay" else 0
	for p in [Vector2i(0, 6), Vector2i(1, 4), Vector2i(1, 8), Vector2i(1, 5), Vector2i(1, 7), Vector2i(0, 3)]:
		out.append(_near_free(p if sd == "a" else Vector2i(W - 1 - far - p.x, p.y), out))
	return out


func _near_free(p: Vector2i, taken: Array) -> Vector2i:
	for r in W:
		for y in H:
			for x in W:
				var q := Vector2i(x, y)
				if dist(p, q) == r and not q in taken and TERRAIN[terrain_at(q)]["foot"] < BLOCK:
					return q
	return p


func deploy_zone() -> Array:
	var out: Array = []
	for y in H:
		for x in W:
			if (x <= 2 if me == "a" else x >= W - 4) and TERRAIN[terrain_at(Vector2i(x, y))]["foot"] < BLOCK:
				out.append(Vector2i(x, y))
	return out


# ───────────── 움직임과 싸움 ─────────────
func step_cost(_u: Dictionary, p: Vector2i) -> int:
	return TERRAIN[terrain_at(p)]["foot"]


func tied(u: Dictionary) -> bool:
	return u["side"] == "d" and field.has("moored") and turn <= MOORED


func reach(u: Dictionary) -> Dictionary:
	return {u["pos"]: u["pos"]} if tied(u) else super(u)


func gate_targets(_u: Dictionary, _p: Vector2i) -> Array:
	return []


## 이 배를 함께 칠 수 있는 우리 배의 수 (u를 빼고 셋까지)
func ring(u: Dictionary, v: Dictionary) -> int:
	return mini(RING_MAX, alive(u["side"]).filter(func(o): return o["id"] != u["id"] and can_hit(o, o["pos"], v["pos"])).size())


## 물살을 타면 1, 거스르면 -1
func along(from: Vector2i, at: Vector2i) -> int:
	if flow == 0 or terrain_at(at) != "current" and terrain_at(from) != "current":
		return 0
	return signi(at.x - from.x) * flow


func damage(u: Dictionary, v: Dictionary, from: Vector2i, at: Vector2i) -> float:
	var tu: Dictionary = u["spec"]
	var tv: Dictionary = v["spec"]
	var k := 1.0
	if v["type"] in tu["beats"]:
		k = float(tu.get("strong", 1.3))
	elif u["type"] in tv["beats"]:
		k = 0.8
	if dist(from, at) == 1:
		k *= 0.8 if tv.get("noboard", false) and not tu.get("noboard", false) else float(tu.get("board", 1.0))
	elif tu.get("powder", false):
		k *= float(weather_def().get("powder", 1.0))
	elif tu.get("shot", "") == "arrow":
		k *= float(weather_def().get("bow", 1.0))
	k *= 1.0 + RING * ring(u, v)
	k *= 1.0 + FLOW * along(from, at)
	if v.get("lured", -9) == turn:
		k *= LURED
	var guard: float = tv["def"] * TERRAIN[terrain_at(at)]["def"] * (0.75 + v["s"][0] / 240.0) * _edge(v)
	return minf(v["tr"], _force(u, from) * HIT * SEA_HIT * tu["atk"] * k / guard)


func arts_of(u: Dictionary) -> Array:
	return ["fire", "confuse", "rally", "lure"].filter(func(a): return u["gid"] != "" and u["s"][2] >= ARTS[a]["int"] and u["mp"] >= ARTS[a]["cost"] \
		and not (a == "fire" and weather_def().get("no_fire", false)))


func art_targets(u: Dictionary, a: String, p: Vector2i) -> Array:
	var out := super(u, a, p)
	return out.filter(func(o): return dist(p, o["pos"]) >= 2 and not tied(o)) if a == "lure" else out


func art_chance(u: Dictionary, a: String, v: Dictionary) -> float:
	if a == "lure":
		return clampf(0.6 + (u["s"][2] - v["s"][2]) / 100.0, 0.15, 0.95)
	return 0.95 if a == "fire" and tied(v) else super(u, a, v)


func art_amount(u: Dictionary, a: String, v: Dictionary) -> float:
	var n := super(u, a, v)
	return minf(v["tr"], n * (1.8 if tied(v) else 1.2)) if a == "fire" else n


# ───────────── 차례와 끝 ─────────────
func _fell() -> String:
	return "%s이(가) %s을(를) 가라앉혔다."


func stormy() -> bool:
	return field.has("storm") and turn >= int(field["storm"])


func _held() -> String:
	return "%d차례를 막아 내자 공격 함대가 뱃머리를 돌렸다"


func _check(ev: Array) -> void:
	if done:
		return
	if alive("d").is_empty() or leader("d")["tr"] <= 0.0:
		_end(true, "막던 함대의 대장선이 가라앉았다", ev)
	elif alive("a").is_empty() or leader("a")["tr"] <= 0.0:
		_end(false, "공격 함대의 대장선이 가라앉았다", ev)
	elif troops("d") < _start["d"] * ROUT:
		_end(true, "막던 함대가 크게 줄어 흩어졌다", ev)
	elif troops("a") < _start["a"] * ROUT:
		_end(false, "공격 함대가 크게 줄어 흩어졌다", ev)


## 새 차례: 물살이 배를 밀고, 때가 되면 거꾸로 흐른다. 태풍이 배를 부순다.
func _tide(ev: Array) -> void:
	if flow != 0:
		if (turn - 1) % FLOW_TURNS == 0:
			flow = -flow
			_say("물살이 거꾸로 돈다! 이제 %s 흐른다." % ("오른쪽으로" if flow > 0 else "왼쪽으로"), ev)
		var us := alive()
		us.sort_custom(func(x, y): return x["pos"].x * flow > y["pos"].x * flow)
		for u in us:
			if terrain_at(u["pos"]) == "current":
				_drift(u, u["pos"] + Vector2i(flow, 0), ev)
	if field.has("moored") and turn == MOORED + 1:
		_say("묶였던 배들이 밧줄을 끊고 움직이기 시작한다.", ev)
	if field.has("storm") and turn >= int(field["storm"]):
		if turn == int(field["storm"]):
			_say("태풍이 왔다! 공격 함대의 배가 서로 부딪쳐 부서진다.", ev)
		for u in alive("a"):
			var n: float = u["tr"] * STORM
			u["tr"] -= n
			u["cap"] -= n
			ev.append({"k": "drown", "v": u, "n": n})
		_check(ev)
	for u in units:      # 밀려난 자리가 새 제자리다
		u["home"] = u["pos"]


func helper() -> Dictionary:
	return {}


func can_retreat() -> bool:
	return role != "officer"


func retreat() -> Array:
	var ev: Array = []
	_end(me == "d", "함대가 뱃머리를 돌려 물러났다", ev)
	return ev


## 병력 결과. 진 쪽은 흩어진 배에서 군사 85%만 돌아온다
func result() -> Dictionary:
	var out := super()
	out["at"] = troops("a") * (1.0 if win else HOME)
	out["dt"] = troops("d") * (HOME if win else 1.0)
	return out


# ───────────── 컴퓨터의 수 ─────────────
func plan(u: Dictionary) -> Dictionary:
	var stay := {"u": u, "to": u["pos"], "path": [u["pos"]], "act": "wait"}
	if u["stun"]:
		return stay
	var foe: String = "d" if u["side"] == "a" else "a"
	var from := reach(u)
	var boss = leader(foe)
	# 막는 쪽은 힘이 모자라면 기다렸다가 닿는 적만 친다
	var press: float = 0.03 if u["side"] == "a" or troops("d") * _edge(leader("d")) > troops("a") * _edge(leader("a")) * 1.1 else 0.012
	var goal: Vector2i = u["pos"]
	var near := 99
	for o in alive(foe):
		if dist(u["pos"], o["pos"]) < near:
			near = dist(u["pos"], o["pos"])
			goal = o["pos"]
	var way := _way(goal)
	var best := stay
	var bs := -1e9
	for p in stops(u, from):
		var base: float = -absf(way.get(p, 40) - range_of(u, p)) * u["max"] * press
		base += (TERRAIN[terrain_at(p)]["def"] - 1.0) * u["max"] * 0.1
		# 닿을 만한 적이 많은 곳에 홀로 서지 않는다. 대장선은 더 조심한다
		var risk := 0
		for o in alive(foe):
			if dist(p, o["pos"]) <= int(o["spec"]["range"]) + 1:
				risk += 1
		base -= u["max"] * maxi(0, risk - 1) * (0.05 if u["lead"] else 0.015)
		if base > bs:
			bs = base
			best = {"u": u, "to": p, "act": "wait"}
		for v in targets(u, p):
			var fc := forecast(u, v, p)
			var sc: float = base + fc["deal"] - fc["take"] * 0.7 + (v["max"] * 0.35 if fc["deal"] >= v["tr"] * 0.98 else 0.0)
			if v == boss:
				sc += fc["deal"] * 0.5
			if sc > bs:
				bs = sc
				best = {"u": u, "to": p, "act": "strike", "v": v}
		for v in duel_targets(u, p):
			var sd2: float = base + (duel_chance(u, v) * v["tr"] - (1.0 - duel_chance(u, v)) * u["tr"] * 1.3) * 0.4
			if sd2 > bs:
				bs = sd2
				best = {"u": u, "to": p, "act": "duel", "v": v}
		for a in arts_of(u):
			for v in art_targets(u, a, p):
				var val := art_amount(u, a, v)
				if a == "confuse":
					val = v["tr"] * 0.22
				elif a == "lure":
					val = v["tr"] * 0.08 * alive(u["side"]).filter(func(o): return not o["acted"] and o != u).size()
				elif a != "rally" and val >= v["tr"]:
					val += v["max"] * 0.35
				var sa: float = base + val * art_chance(u, a, v) - u["max"] * 0.02
				if sa > bs:
					bs = sa
					best = {"u": u, "to": p, "act": "art", "v": v, "art": a}
	best["path"] = path_to(from, best["to"])
	return best


## 화면 위쪽에 보일 바다의 사정
func sea_text() -> String:
	var out: Array = [{"open": "넓은 바다", "isles": "섬 많은 바다", "strait": "좁은 물목", "bay": "만"}[water()]]
	if flow != 0:
		out.append("물살이 %s 흐른다 (%d차례 뒤 바뀜)" % ["오른쪽으로" if flow > 0 else "왼쪽으로", FLOW_TURNS - (turn - 1) % FLOW_TURNS])
	if field.has("storm"):
		out.append("태풍이 몰아친다" if stormy() else "%d차례 뒤 태풍" % (int(field["storm"]) - turn))
	if field.has("moored") and turn <= MOORED:
		out.append("막는 배들이 묶여 있다")
	return " · ".join(out)
