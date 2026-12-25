class_name Woes
extends RefCounted
## 자연재해: 조짐 → 닥침 → 대응 → 뒤끝. 설명은 docs/woes.md, 값은 data/world/woes.json.
## Game.woes = [{id, k: 갈래, big, f: 나라, at: 닥치는 계절, st: wait | omen | on | after, cities, spread, left, soft, hist, ask, again}]
##   spread: 역병이 번질 수 있는 남은 계절, left: 뒤끝이 남은 계절, soft: 뒤끝의 세기(1 절반, 2 그대로), ask: 플레이어의 답을 기다린다
## 성에는 blight(다음 추수를 깎는 몫), shut(장터를 닫은 남은 계절), taxfree(다음 봄 세금을 걷지 않는다), works{dike, granary, clinic}, sick_t가 붙는다.

const FILE := "res://data/world/woes.json"
const FALSE_ALARM := 0.25     # 조짐만 보이고 지나가는 몫
const MAX_WORK := 3
const GUARD := 0.2            # 대비 시설 한 단계가 피해를 줄이는 몫
const FOOD_PER := 100.0       # 구휼: 인구 만 명에 드는 군량
const DOCTOR_PER := 25.0      # 의원 보내기: 인구 만 명에 드는 금
const WALL_PER := 60          # 성벽 고치기: 성 하나에 드는 금
const FOOD_PRICE := 4.0       # 이웃에게 금 1로 사는 군량
const HIST_MAX := 8           # 역사 속 재해에서 구휼할 성의 수
const IMMUNE := 8             # 역병을 앓은 성이 다시 앓지 않는 계절

static var _data: Dictionary = {}
static var _coast: Dictionary = {}
static var _coast_of := ""


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data

static func kind(w: Dictionary) -> Dictionary:
	return data()["kinds"][w["k"]]

static func title(w: Dictionary) -> String:
	return ("큰 %s" if w["big"] else "%s") % kind(w)["name"]

static func places(game, ids: Array) -> String:
	var ns: Array = ids.map(func(id): return game.cities[id]["name"])
	return "·".join(ns) if ns.size() <= 3 else "%s 등 %d곳" % ["·".join(ns.slice(0, 3)), ns.size()]


# ───────────── 대비 시설 ─────────────
static func level(c: Dictionary, k: String) -> int:
	return int(c.get("works", {}).get(k, 0))

static func work_def(k: String) -> Dictionary:
	for w in data()["works"]:
		if w["id"] == k:
			return w
	return {}

## 다음 단계를 짓는 데 드는 금. 다 지었으면 -1
static func work_cost(c: Dictionary, k: String) -> int:
	var n := level(c, k)
	return -1 if n >= MAX_WORK else int(data()["works_cost"][n])

static func can_build(game, c: Dictionary, k: String) -> bool:
	var cost := work_cost(c, k)
	return cost > 0 and game.purse(c)["gold"] >= cost

## 다음에 지을 만한 것: 가장 낮은 것부터. 다 지었으면 ""
static func next_work(c: Dictionary) -> String:
	var best := ""
	for w in data()["works"]:
		if level(c, w["id"]) < MAX_WORK and (best == "" or level(c, w["id"]) < level(c, best)):
			best = w["id"]
	return best

static func _guard(c: Dictionary, k: String) -> float:
	return 1.0 - GUARD * level(c, k) if k != "" else 1.0


# ───────────── 바닷가 ─────────────
## 바닷가 성: 둘레 0.4도 안에 바다가 있는 성
static func coastal(id: String) -> bool:
	if _coast_of != GameData.era_id:
		_coast_of = GameData.era_id
		_coast.clear()
	if not _coast.has(id):
		_coast[id] = _near_sea(GameData.city_def(id))
	return _coast[id]

static func _near_sea(c: Dictionary) -> bool:
	if c.is_empty():
		return false
	for i in 16:
		var a := TAU * i / 16.0
		var p := Vector2(c["lon"] + cos(a) * 0.4, c["lat"] + sin(a) * 0.4)
		if not GameData.map["land"].any(func(poly): return Geometry2D.is_point_in_polygon(p, _poly(poly))):
			return true
	return false

static func _poly(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pts:
		out.append(Vector2(q[0], q[1]))
	return out


# ───────────── 살피기 ─────────────
## 이 성에 보이는 재해 (조짐, 닥친 것, 뒤끝). 없으면 {}
static func at_city(game, cid: String) -> Dictionary:
	for w in game.woes:
		if w["st"] != "wait" and cid in w["cities"]:
			return w
	return {}

## 이 나라가 겪는 재해 가운데 눈에 보이는 것
static func of(game, f: String) -> Array:
	return game.woes.filter(func(w): return w["f"] == f and w["st"] != "wait")

static func label(w: Dictionary) -> String:
	match w["st"]:
		"omen": return "%s 조짐" % kind(w)["name"]
		"after": return "%s 뒤끝" % kind(w)["name"]
	return title(w)


# ───────────── 한 계절 ─────────────
## 계절이 바뀔 때, 세금과 추수보다 먼저 부른다.
static func season(game) -> void:
	for c in game.cities.values():
		if c.has("shut"):
			c["shut"] -= 1
			if c["shut"] <= 0:
				c.erase("shut")
	for w in game.woes.duplicate():
		_step(game, w)
	if game.season() == 0:
		for f in game.facs:
			if game.facs[f]["alive"]:
				_roll(game, f)


static func _step(game, w: Dictionary) -> void:
	if w.get("ask", false):
		answer(game, w, _ai_pick(game, w))   # 답하지 않고 넘긴 재해는 고을 관리들이 알아서 한다
		if not w in game.woes:
			return
	w["cities"] = w["cities"].filter(func(id): return game.cities.has(id) and game.cities[id]["f"] == w["f"])
	if w["cities"].is_empty():
		game.woes.erase(w)
		return
	var ours: bool = w["f"] == game.player
	match w["st"]:
		"wait", "omen":
			var K := kind(w)
			if game.t >= w["at"]:
				if w["st"] == "omen" and not w.get("again", false) and randf() < FALSE_ALARM:
					if ours:
						game.add_log("%s: %s." % [places(game, w["cities"]), K["pass"]], "good")
					game.woes.erase(w)
				else:
					_strike(game, w)
			elif game.t >= w["at"] - 1 and not K.get("sudden", false) and w["st"] == "wait":
				w["st"] = "omen"
				if ours:
					game.add_log("%s: %s." % [places(game, w["cities"]), K["omen"]], "bad")
		"on", "after":
			if w["spread"] > 0:
				_spread(game, w)
			if w["st"] == "after":
				_ache(game, w)
			w["left"] -= 1
			if w["left"] <= 0:
				game.woes.erase(w)


## 봄마다: 이 나라에 올해 재해가 들지 정한다. 이미 겪는 중이면 건너뛴다.
static func _roll(game, f: String) -> void:
	if game.woes.any(func(w): return w["f"] == f):
		return
	var mine: Array = game.cities_of(f)
	if mine.is_empty():
		return
	var R: Dictionary = data()["rate"]
	var m := clampf(mine.size() / 5.0, 0.4, 1.0)
	if f == game.player:
		m *= Difficulty.v(game, "woe", "rate")
	var r := randf()
	var big: bool = r < R["big"] * m and game.year() - int(game.big_woe.get(f, -99)) >= int(R["gap"])
	if not big and r >= (R["big"] + R["small"]) * m:
		return
	var ks: Dictionary = data()["kinds"]
	var bag: Array = []
	for k in ks:
		for i in int(ks[k]["weight"]):
			bag.append(k)
	var k: String = bag.pick_random()
	var spots: Array = mine.filter(func(c): return not ks[k].get("coast", false) or coastal(c["id"]))
	if spots.is_empty():
		return
	var s := int(ks[k]["season"])
	begin(game, f, k, big, spots.pick_random()["id"], s if s >= 0 else randi_range(1, 4))


## 재해 하나를 예고한다. 이번 계절에서 wait계절 뒤에 닥친다.
static func begin(game, f: String, k: String, big: bool, center: String, wait: int) -> Dictionary:
	var w := {"id": "%s_%s_%d" % [k, center, game.t], "k": k, "big": big, "f": f, "at": game.t + wait, "st": "wait",
		"cities": _area(game, f, k, center, 2 if big else 1), "spread": 0, "left": 0, "soft": 0}
	if big:
		game.big_woe[f] = game.year()
	if wait == 1 and not data()["kinds"][k].get("sudden", false):
		w["st"] = "omen"
		if f == game.player:
			game.add_log("%s: %s." % [places(game, w["cities"]), data()["kinds"][k]["omen"]], "bad")
	game.woes.append(w)
	return w


## 재해가 덮는 성: 가운데 성에서 같은 나라의 성으로 steps칸까지. 작은 재해는 세 곳까지.
static func _area(game, f: String, k: String, center: String, steps: int) -> Array:
	var coast: bool = data()["kinds"][k].get("coast", false)
	var out: Array = [center]
	var edge: Array = [center]
	for i in steps:
		var next: Array = []
		for id in edge:
			for o in game.neighbors(id):
				if o["f"] == f and not o["id"] in out and (not coast or coastal(o["id"])):
					out.append(o["id"])
					next.append(o["id"])
		edge = next
	return out.slice(0, 3 if steps == 1 else 10)


static func _strike(game, w: Dictionary) -> void:
	var ours: bool = w["f"] == game.player
	w["st"] = "on"
	w["left"] = 4 if w["big"] else 2
	if w["k"] == "plague":
		w["spread"] = w["left"]
	for id in w["cities"]:
		_hurt(game, w, game.cities[id])
	var K := kind(w)
	game.add_log("%s: %s." % [places(game, w["cities"]), K["hit"]], "bad" if ours else "")
	if not w["big"]:
		return
	if ours or w["cities"].size() >= 4:
		game.add_chron("%s, %s에 %s이(가) 들다." % [game.fname(w["f"]), places(game, w["cities"]), title(w)], "fiction")
	if ours and not game.skipping:
		_tell(game, w)
	decide(game, w)


## 피해 한 번. 대비 시설과 난이도가 줄이거나 키운다.
static func _hurt(game, w: Dictionary, c: Dictionary) -> void:
	var K := kind(w)
	var e: Dictionary = K["big" if w["big"] else "small"]
	var m := _guard(c, K["guard"])
	if c["f"] == game.player:
		m *= Difficulty.v(game, "woe", "harm")
	if w.get("again", false):
		m *= 0.6
	m *= Tech.mul(game, c["f"], w["k"], c["id"])
	if e.has("blight"):
		c["blight"] = clampf(maxf(float(c.get("blight", 0.0)), e["blight"] * m), 0.0, 0.9)
	c["loy"] = maxi(0, c["loy"] - roundi(e.get("loy", 0) * m))
	for k in ["pop", "tr", "def", "comm"]:
		if e.has(k):
			c[k] = roundi(c[k] * (1.0 - e[k] * m))
	if w["k"] == "plague":
		c["sick_t"] = game.t


## 역병은 길과 교역로를 따라 번진다. 국경도 넘는다.
static func _spread(game, w: Dictionary) -> void:
	w["spread"] -= 1
	for id in w["cities"].duplicate():
		var c: Dictionary = game.cities[id]
		if c.has("shut") or randf() > 0.3 * _guard(c, "clinic"):
			continue
		var to: Array = (game.neighbors(id) + Trade.joined(game, id)).filter(func(o): return not o.has("shut") and game.t - int(o.get("sick_t", -99)) > IMMUNE)
		if to.is_empty():
			continue
		var o: Dictionary = to.pick_random()
		_hurt(game, w, o)
		if o["f"] == game.player:
			game.add_log("역병이 %s에서 %s(으)로 번졌다." % [c["name"], o["name"]], "bad")
		if o["f"] == w["f"]:
			w["cities"].append(o["id"])
		else:
			game.woes.append({"id": "plague_%s_%d" % [o["id"], game.t], "k": "plague", "big": false, "f": o["f"], "at": game.t, "st": "on",
				"cities": [o["id"]], "spread": mini(1, w["spread"]), "left": 2, "soft": 0})


## 뒤끝: 돌보지 못한 성에서 민심이 내리고, 사람이 떠나고, 도적이 인다.
static func _ache(game, w: Dictionary) -> void:
	var ours: bool = w["f"] == game.player
	for id in w["cities"]:
		var c: Dictionary = game.cities[id]
		c["loy"] = maxi(0, c["loy"] - w["soft"])
		if c["loy"] < 50:
			var near: Array = game.neighbors(id)
			var best: Dictionary = near.reduce(func(a, b): return b if b["loy"] > a["loy"] else a) if not near.is_empty() else {}
			if not best.is_empty() and best["loy"] > c["loy"]:
				var n := roundi(c["pop"] * 0.01 * w["soft"])
				c["pop"] -= n
				best["pop"] += n
				if ours and n > 0:
					game.add_log("%s의 백성 %d명이 %s(으)로 떠났다." % [c["name"], n, best["name"]], "bad")
		if c["loy"] < 35 and randf() < 0.3:
			c["tr"] = roundi(c["tr"] * 0.95)
			c["comm"] = roundi(c["comm"] * 0.97)
			if ours:
				game.add_log("%s에서 굶주린 이들이 도적이 되어 일어났다." % c["name"], "bad")


## 재해를 겪는 성을 구휼하면 그 성의 뒤끝이 가신다 (Game.cmd_relief가 부른다)
static func soothe(game, c: Dictionary) -> void:
	for w in game.woes.duplicate():
		if w["st"] == "after" and c["id"] in w["cities"]:
			w["cities"].erase(c["id"])
			if w["cities"].is_empty():
				game.woes.erase(w)


# ───────────── 대응 ─────────────
## 큰 재해에 누가 답하는가. 나라를 명령하면 플레이어가, 성주면 자기 성만 플레이어가, 나머지는 그 나라의 왕이 정한다.
static func decide(game, w: Dictionary) -> void:
	if w["f"] == game.player and not game.skipping:
		if game.commands_nation():
			w["ask"] = true
			return
		var own: Dictionary = game.fief()
		if not own.is_empty() and own["id"] in w["cities"]:
			var mine := w.duplicate(true)
			mine["id"] += "_fief"
			mine["cities"] = [own["id"]]
			mine["ask"] = true
			game.woes.append(mine)
			w["cities"].erase(own["id"])
			if w["cities"].is_empty():
				game.woes.erase(w)
				return
	var pick := _ai_pick(game, w)
	answer(game, w, pick)
	if w["f"] == game.player and not game.skipping:
		game.add_log("왕의 결정: %s." % said(pick), "info")


## 고른 대응을 풀어 쓴 말
static func said(id: String) -> String:
	return {"open": "창고를 열어 굶주린 이를 먹인다", "half": "창고를 절반만 연다", "tax": "세금을 덜어 준다", "buy": "이웃 나라에서 곡식을 사 온다",
		"doctor": "의원과 약재를 보낸다", "shut": "길을 막는다", "wall": "무너진 성벽을 고친다", "leave": "손을 쓰지 않는다",
		"few": "가장 어려운 성에만 창고를 연다", "beg": "왕에게 도움을 청한다"}[id]


static func _purse(game, w: Dictionary) -> Dictionary:
	return game.purse(game.cities[w["cities"][0]])

## 이 재해를 다 먹이는 데 드는 군량
static func food_need(game, w: Dictionary) -> int:
	var n := 0.0
	for id in w["cities"]:
		var c: Dictionary = game.cities[id]
		n += c["pop"] / 10000.0 * FOOD_PER * _guard(c, "granary")
	return maxi(50, roundi(n))

static func _doctor_cost(game, w: Dictionary) -> int:
	var n := 0.0
	for id in w["cities"]:
		n += game.cities[id]["pop"] / 10000.0 * DOCTOR_PER
	return maxi(30, roundi(n))

## 곡식을 팔 나라: 사이가 20 이상(교역 약속이 있으면 0 이상)이고 군량이 넉넉한 나라 가운데 가장 사이좋은 나라
static func seller(game, w: Dictionary) -> String:
	var need := food_need(game, w)
	var best := ""
	for f in game.facs:
		if f == w["f"] or not game.facs[f]["alive"] or game.facs[f]["food"] < need * 2 or game.get_rel(w["f"], f) < (0 if Pacts.has(game, w["f"], f, "trade") else 20):
			continue
		if best == "" or game.get_rel(w["f"], f) > game.get_rel(w["f"], best):
			best = f
	return best


## 고를 수 있는 대응: [{id, text, ok}]. ok가 false면 금이나 군량이 모자란다.
static func options(game, w: Dictionary) -> Array:
	var P := _purse(game, w)
	var out: Array = []
	var fief: bool = game.cities[w["cities"][0]].has("store") and w["f"] == game.player and not game.commands_nation()
	if fief and not w.get("begged", false):
		var hope := Relief.chance(game, _doctor_cost(game, w), 0) if w["k"] == "plague" else Relief.chance(game, 0, food_need(game, w))
		out.append({"id": "beg", "text": ("왕에게 의원과 약재를 청한다" if w["k"] == "plague" else "왕에게 곡식을 청한다") + " · 들어줄 가망 %d%% (나라 곳간에서 나간다)" % hope, "ok": true})
	if w["k"] == "plague":
		var d := _doctor_cost(game, w)
		out.append({"id": "doctor", "text": "의원과 약재를 보낸다 · 금 %d (번지지 않고 민심 +5)" % d, "ok": P["gold"] >= d})
		out.append({"id": "shut", "text": "길을 막는다 · 네 계절 동안 장터 세금이 없다 (번지지 않지만 뒤끝이 조금 남는다)", "ok": true})
	else:
		var need := food_need(game, w)
		out.append({"id": "open", "text": "창고를 연다 · 군량 %d (민심 +10, 뒤끝이 없다)" % need, "ok": P["food"] >= need})
		out.append({"id": "half", "text": "절반만 연다 · 군량 %d (민심 +4, 뒤끝이 조금 남는다)" % (need / 2), "ok": P["food"] >= need / 2})
		if w["cities"].size() >= 3:
			var m := food_need(game, {"cities": neediest(game, w)})
			out.append({"id": "few", "text": "가장 어려운 성에만 연다: %s · 군량 %d (그 성은 민심 +10, 나머지는 돌보지 못한다)" % [places(game, neediest(game, w)), m], "ok": P["food"] >= m})
		if w["k"] == "quake":
			var g: int = WALL_PER * w["cities"].size()
			out.append({"id": "wall", "text": "성벽부터 고친다 · 금 %d (무너진 성벽을 절반 되살린다, 뒤끝이 조금 남는다)" % g, "ok": P["gold"] >= g})
		out.append({"id": "tax", "text": "세금을 덜어 준다 · 다음 봄 세금을 걷지 않는다 (민심 +5, 뒤끝이 조금 남는다)", "ok": true})
		var s := seller(game, w)
		if s != "":
			var cost := roundi(need / FOOD_PRICE)
			out.append({"id": "buy", "text": "%s에서 곡식을 사 온다 · 금 %d (민심 +10, 관계 +5, 뒤끝이 없다)" % [game.fname(s), cost], "ok": P["gold"] >= cost})
	out.append({"id": "leave", "text": "내버려 둔다 (다섯 계절 동안 민심이 내리고 사람이 떠난다)", "ok": true})
	return out


## 민심이 낮은 순서로 절반
static func neediest(game, w: Dictionary) -> Array:
	var ids: Array = w["cities"].duplicate()
	ids.sort_custom(func(a, b): return game.cities[a]["loy"] < game.cities[b]["loy"])
	return ids.slice(0, ceili(ids.size() / 2.0))


## 플레이어의 나라를 다스리는 컴퓨터 왕은 성격대로 돕는다 (relief.md)
static func _king_pick(game, w: Dictionary, ok: Dictionary) -> String:
	var aid: float = Royal.def(game, w["f"])["aid"]
	if w["k"] == "plague":
		return "doctor" if ok["doctor"] and randf() < aid else "shut"
	for id in ["open", "half", "tax"]:
		if ok[id] and randf() < aid:
			return id
	return "leave"


## 컴퓨터가 고르는 대응: 창고가 넉넉하면 열고, 모자라면 덜 드는 길로
static func _ai_pick(game, w: Dictionary) -> String:
	var ok := {}
	for o in options(game, w):
		ok[o["id"]] = o["ok"]
	if w["f"] == game.player and not game.commands_nation():
		return _king_pick(game, w, ok)
	if w["k"] == "plague":
		return "doctor" if ok["doctor"] and randf() < 0.7 else "shut"
	var P := _purse(game, w)
	if ok["open"] and P["food"] > food_need(game, w) * 2 and randf() < 0.8:
		return "open"
	if ok.get("buy", false) and randf() < 0.5:
		return "buy"
	return "half" if ok["half"] and randf() < 0.5 else ("tax" if randf() < 0.6 else "leave")


static func answer(game, w: Dictionary, id: String) -> void:
	w.erase("ask")
	w["cities"] = w["cities"].filter(func(x): return game.cities[x]["f"] == w["f"])
	if w["cities"].is_empty():
		game.woes.erase(w)
		return
	var P := _purse(game, w)
	if id == "beg":
		var sick: bool = w["k"] == "plague"
		var got := Relief.beg(game, _doctor_cost(game, w) if sick else 0, 0 if sick else food_need(game, w))
		w["reply"] = got["text"]
		if not got["ok"]:
			w["begged"] = true
			w["ask"] = true
			return
		id = "doctor" if sick else "open"
		P = {"gold": 1 << 30, "food": 1 << 30}   # 나라 곳간에서 이미 나갔다
	elif id == "few":
		var rest := w.duplicate(true)
		w["cities"] = neediest(game, w)
		rest["id"] += "_rest"
		rest["cities"] = rest["cities"].filter(func(x): return not x in w["cities"])
		game.woes.append(rest)
		answer(game, rest, "leave")
		id = "open"
	var need := food_need(game, w)
	var loy := 0
	w["soft"] = 0
	match id:
		"open":
			P["food"] = maxi(0, P["food"] - need)
			loy = 10
		"half":
			P["food"] = maxi(0, P["food"] - need / 2)
			loy = 4
			w["soft"] = 1
		"wall":
			P["gold"] = maxi(0, P["gold"] - WALL_PER * w["cities"].size())
			loy = 3
			w["soft"] = 1
			for cid in w["cities"]:
				game.raise_dev(game.cities[cid], "def", roundi(game.cities[cid]["def"] * 0.2))
		"tax":
			loy = 5
			w["soft"] = 1
			for cid in w["cities"]:
				game.cities[cid]["taxfree"] = true
		"buy":
			var s := seller(game, w)
			var cost := roundi(need / FOOD_PRICE)
			P["gold"] = maxi(0, P["gold"] - cost)
			if s != "":
				game.facs[s]["food"] -= need
				game.facs[s]["gold"] += cost
				Pacts.move(game, w["f"], s, 5, "곡식 장사")
			loy = 10
		"doctor":
			P["gold"] = maxi(0, P["gold"] - _doctor_cost(game, w))
			loy = 5
			w["spread"] = 0
		"shut":
			w["spread"] = 0
			w["soft"] = 1
			for cid in w["cities"]:
				game.cities[cid]["shut"] = 4
		_:
			w["soft"] = 2
	for cid in w["cities"]:
		var c: Dictionary = game.cities[cid]
		c["loy"] = clampi(c["loy"] + loy, 0, 100)
	_second_year(game, w)
	if w["soft"] == 0:
		game.woes.erase(w)
		return
	w["st"] = "after"
	w["left"] = 5 if w["soft"] == 2 else 3


## 고려와 조선의 큰 가뭄은 이태를 간다 (기록에 이어진 흉년이 많다). 이듬해에는 약하게 다시 든다.
static func _second_year(game, w: Dictionary) -> void:
	if w["k"] != "drought" or w.get("again", false) or w.get("hist", false) or not GameData.era_id in ["goryeo", "joseon"]:
		return
	game.woes.append({"id": w["id"] + "_2", "k": "drought", "big": true, "f": w["f"], "at": w["at"] + 4, "st": "wait",
		"cities": w["cities"].duplicate(), "spread": 0, "left": 0, "soft": 0, "again": true})


# ───────────── 알리기 ─────────────
static func _tell(game, w: Dictionary) -> void:
	var K := kind(w)
	var lines: Array = []
	for s in K["scene"]:
		lines.append({"who": "", "name": "", "portrait": "", "text": game.fill_text(s, {"cities": places(game, w["cities"])})})
	if w.get("again", false):
		lines[0]["text"] = "지난해의 흉년이 가시기도 전에 또 비가 오지 않는다."
	game.stories.append({"id": "woe_" + w["k"], "art": ["woe_" + w["k"]], "title": title(w), "date": game.date_str(), "lines": lines,
		"fiction": true, "bg": "", "outcome": ""})


## 역사 속 재해(forced_events의 calamity에 "woe")가 닥친 뒤 대응을 묻는다. 피해는 사건이 이미 주었으므로 더하지 않는다.
## def = {k: 갈래, hurt: true면 이 재해의 피해도 준다}. cities를 주지 않으면 민심이 가장 낮은 성부터 HIST_MAX곳.
static func from_history(game, f: String, def: Dictionary, only: Array) -> void:
	var cs: Array = game.cities_of(f).filter(func(c): return only.is_empty() or c["id"] in only)
	if cs.is_empty():
		return
	cs.sort_custom(func(a, b): return a["loy"] < b["loy"])
	var w := {"id": "%s_hist_%d" % [def["k"], game.t], "k": def["k"], "big": true, "f": f, "at": game.t, "st": "on", "hist": true,
		"cities": cs.slice(0, HIST_MAX).map(func(c): return c["id"]), "spread": 0, "left": 4, "soft": 0}
	game.big_woe[f] = game.year()
	if def.get("hurt", false):
		for id in w["cities"]:
			_hurt(game, w, game.cities[id])
		if w["k"] == "plague":
			w["spread"] = 4
	game.woes.append(w)
	decide(game, w)
