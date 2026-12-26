class_name Goals
extends RefCounted
## 나라의 목표: 나라마다 단기, 중기, 장기 목표를 하나씩 품는다. 설명은 docs/goals.md, 목록은 data/world/goals.json.
## 플레이어의 나라만 목표를 셈하고(나라를 명령하면 플레이어가, 아니면 왕이 고른다), 다른 나라는 땅을 노리는 뜻(aims)만 품는다.
## Game.goals = {f: 셈하는 나라, now: {단: 목표}, done: {id: 이룬 해}, sites: {명소: 세운 해, 0이면 아직}, ask: 급한 일, news: 알릴 글, aims: {나라: {to, stop, until, had}}}
## 자동 로드를 바로 부르지 않고 game.pack()을 쓴다 (Tech가 부르므로 자동 로드보다 먼저 읽힌다)

const FILE := "res://data/world/goals.json"
const SPANS := ["short", "mid", "long"]
const FIRST := 2             # 첫 목표를 묻는 계절. 길잡이가 끝날 무렵
const ASK_AGAIN := 4         # 나중으로 미루면 다시 묻기까지의 계절
const FRIEND := 40           # 벗으로 치는 관계
const HAND := 1.0            # 주인공이 한 번 거들 때 앞당겨지는 공사 (%)
const HANDS := 4             # 이만큼 거들면 이룰 때 공을 나누고, 엎어질 때 책임도 진다
const TIRED := 1             # 공사하는 동안 봄마다 내리는 민심
const PUSH_TR := 0.9         # 밀고 나가면 남는 군사
const HALT := 4              # 멈추는 계절
const HALT_LOSS := 0.85      # 멈추면 남는 공사
const CALM := 8              # 급한 일을 다시 묻기까지의 계절 (침입은 늘 묻는다)
const AIM_P := {"yeonui": 0.08, "cheonha": 0.2}   # 해마다 다른 나라가 땅을 노릴 확률. 실록에는 없다
const AIM_YEARS := 6         # 땅을 노리는 햇수
const AIM_REST := {"yeonui": 25, "cheonha": 8}   # 그 뒤 다시 노리기까지의 햇수
const AIM_FULL := 1.2
const AIM_LOW := 0.8         # 연의에서 플레이어의 나라가 처음의 이만큼으로 줄면 다른 나라도 더 노리지 않는다
const AIM_MAX := {"yeonui": 2, "cheonha": 5}     # 성을 이만큼 얻으면 그만둔다
const AIM_BOLD := 0.25       # 노리는 땅이 있는 나라가 더 호전적인 만큼

static var _d: Dictionary = {}
static var _by: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		for x in _d["goals"]:
			_by[x["id"]] = x
	return _d


## 자동 로드를 바로 부르는 스크립트는 쓸 때 읽는다. 찾아온 일(affairs.gd)이 이 스크립트를 부르고, 시험은 affairs.gd를 자동 로드보다 먼저 읽는다
static func _late(name: String) -> GDScript:
	return load("res://scripts/core/%s.gd" % name)


static func def(id: String) -> Dictionary:
	data()
	return _by.get(id, {})


static func fresh() -> Dictionary:
	return {"f": "", "now": {}, "done": {}, "sites": {}, "ask": {}, "ask_t": -99, "wait": {}, "last": {}, "news": [], "king": "", "seen": [], "aims": {}, "size": 0}


## 저장에서 읽는다. JSON의 수는 모두 실수라 정수로 되돌린다.
static func load_state(d: Dictionary) -> Dictionary:
	var out: Dictionary = fresh().merged(d, true)
	out["ask_t"] = int(out["ask_t"])
	out["size"] = int(out["size"])
	for k in ["done", "sites", "wait"]:
		for id in out[k]:
			out[k][id] = int(out[k][id])
	for s in out["now"]:
		for k in ["t", "due", "help", "halt", "had"]:
			out["now"][s][k] = int(out["now"][s][k])
	for f in out["aims"]:
		for k in ["stop", "until", "had"]:
			out["aims"][f][k] = int(out["aims"][f][k])
	return out


## 플레이어의 나라가 정해지거나 바뀌었을 때. 이 나라가 세울 명소는 목표를 이루어야 선다.
static func settle(game) -> void:
	var S: Dictionary = game.goals
	if S["f"] == game.player:
		return
	if S["f"] != "":
		# 나라를 옮겼다. 앞 나라에 남긴 효과는 두고 오고, 아직 세우지 않은 명소는 역사대로 선다
		S["done"] = {}
		for id in S["sites"].keys():
			if S["sites"][id] == 0:
				S["sites"].erase(id)
	S["f"] = game.player
	S["now"] = {}
	S["ask"] = {}
	S["wait"] = {}
	S["king"] = game.facs[game.player]["ruler"] if game.facs.has(game.player) else ""
	S["size"] = game.cities_of(game.player).size()
	for d in data()["goals"]:
		if d.has("site") and d["era"] == game.era_id and game.player in d["f"] and int(d["site_year"]) > game.year() and not S["sites"].has(d["site"]):
			S["sites"][d["site"]] = 0


## 시대를 넘길 때: 이룬 목표의 효과와 명소는 이어지고, 하던 목표는 새로 정한다.
static func carry(game, old: Dictionary) -> void:
	game.goals = fresh()
	for k in ["done", "sites"]:
		game.goals[k] = old.get(k, {}).duplicate()
	settle(game)


## 이 명소가 선 해. 목표와 상관없으면 -1, 아직 세우지 않았으면 0
static func site_year(game, id: String) -> int:
	return int(game.goals["sites"].get(id, -1))


# ───────────── 셈 ─────────────
static func _sum(game, f: String, key: String) -> float:
	var n := 0.0
	for c in game.cities_of(f):
		n += c[key]
	return n


## 조건을 재는 값
static func metric(game, f: String, need: Dictionary) -> float:
	match need["k"]:
		"loy": return _sum(game, f, "loy") / maxf(1, game.cities_of(f).size())
		"agri", "comm", "tr": return _sum(game, f, need["k"])
		"dev": return _sum(game, f, "agri") + _sum(game, f, "comm")
		"food": return game.facs[f]["food"]
		"cities", "survive": return game.cities_of(f).size()
		"techs": return game.tech["own"].size()
		"friends": return game.facs.keys().filter(func(o): return o != f and game.facs[o]["alive"] and game.get_rel(f, o) >= FRIEND).size()
		"own", "hold": return need["ids"].filter(func(id): return game.cities.has(id) and game.cities[id]["f"] == f).size()
		"gone": return need["fs"].filter(func(o): return not game.facs.has(o) or not game.facs[o]["alive"]).size()
	return 0.0


## base에서 시작해 닿아야 할 값
static func target(need: Dictionary, base: float) -> float:
	match need["k"]:
		"work": return 100.0
		"own", "hold": return need["ids"].size()
		"gone": return need["fs"].size()
		"survive": return ceilf(base * 0.9)
	return minf(ceilf(base * float(need.get("x", 1.0)) + float(need.get("add", 0))), float(need.get("cap", 1e12)))


## [지금 값, 닿아야 할 값]
static func progress(game, G: Dictionary) -> Array:
	var d := def(G["id"])
	return [G["part"] if d["need"]["k"] == "work" else metric(game, game.goals["f"], d["need"]), G["goal"]]


static func _met(game, G: Dictionary) -> bool:
	var p := progress(game, G)
	return p[0] >= p[1] - 0.01


## 공사에 드는 금 (한 해 금 수입에서)
static func cost(game, d: Dictionary) -> int:
	return roundi(Royal.income(game, game.player)["gold"] * float(d["work"]["y"]) / 10.0) * 10 if d.has("work") else 0


## 이룬 목표가 나라에 남긴 효과의 합. 기술의 효과와 같은 낱말이고 Tech.k가 함께 더한다.
static func k(game, f: String, key: String) -> float:
	if f != game.goals["f"]:
		return 0.0
	var s := 0.0
	for id in game.goals["done"]:
		s += float(def(id).get("keep", {}).get(key, 0.0))
	return s


static func mul(game, f: String, key: String) -> float:
	var m := 1.0
	if f == game.goals["f"]:
		for id in game.goals["done"]:
			m *= float(def(id).get("mul", {}).get(key, 1.0))
	return m


## 공사에 걸리는 계절
static func seasons(game, d: Dictionary) -> int:
	if not d.has("work"):
		return 0
	return int(d["work"].get("book_n", d["work"]["n"]) if _by_book(game, d) else d["work"]["n"])


# ───────────── 고르기 ─────────────
static func _named(d: Dictionary) -> bool:
	return d.has("f")


## 지금 이 나라가 품을 수 있는 목표인가. 이미 이루었거나 닿을 수 없는 것은 뺀다.
static func fit(game, d: Dictionary) -> bool:
	var S: Dictionary = game.goals
	var f: String = game.player
	if d.has("only") or S["done"].has(d["id"]) or S["last"].get(d["span"], "") == d["id"]:
		return false
	if _named(d) and (not f in d["f"] or d["era"] != game.era_id or game.year() < d["years"][0] or game.year() > d["years"][1]):
		return false
	var need: Dictionary = d["need"]
	if need["k"] == "work":
		return not d.has("site") or site_year(game, d["site"]) <= 0
	if need["k"] == "gone" and need["fs"].any(func(o): return not game.facs.has(o)):
		return false
	var now := metric(game, f, need)
	var to := target(need, now)
	match need["k"]:
		"hold": return now >= to
		"agri", "comm", "dev":
			var top := 0.0
			for c in game.cities_of(f):
				for key in (["agri", "comm"] if need["k"] == "dev" else [need["k"]]):
					top += game.dev_cap(c["id"], key)
			return to <= top * 0.95
		"techs": return to <= now + _late("tech").open(game).size()
		"cities": return not _prey(game, f).is_empty()
		"loy": return to >= now + 3
	return now < to


## 갈래마다 하나씩, 많으면 셋. 그 나라의 목표가 먼저고 한 해 동안은 같은 셋이 나온다.
static func offers(game, span: String) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%s" % [game.year(), span, game.goals["last"].get(span, "")])
	for kind in ["in", "art", "land"]:
		var ok: Array = data()["goals"].filter(func(d): return d["span"] == span and d["kind"] == kind and fit(game, d))
		var own: Array = ok.filter(_named)
		if not own.is_empty():
			ok = own
		if not ok.is_empty():
			out.append(ok[rng.randi() % ok.size()])
	return out


static func take(game, id: String) -> void:
	var d := def(id)
	var S: Dictionary = game.goals
	var base := metric(game, S["f"], d["need"])
	var n: int = maxi(int(data()["spans"][d["span"]]["years"]) * 4, roundi(seasons(game, d) * 1.5))
	S["now"][d["span"]] = {"id": id, "t": game.t, "due": game.t + n, "base": base, "goal": target(d["need"], base), "part": 0.0,
		"cost": cost(game, d), "help": 0, "halt": 0, "had": game.cities_of(S["f"]).size()}
	S["last"][d["span"]] = id
	S["wait"].erase(d["span"])
	game.add_log("나라의 %s 목표를 세웠다: %s" % [data()["spans"][d["span"]]["name"], d["name"]], "info")


## 이번 계절에 플레이어에게 물을 단. 없으면 ""
static func empty_span(game) -> String:
	if not game.commands_nation() or game.over or game.t < FIRST:
		return ""
	for s in SPANS:
		if not game.goals["now"].has(s) and game.t >= int(game.goals["wait"].get(s, 0)) and not offers(game, s).is_empty():
			return s
	return ""


static func later(game, span: String) -> void:
	game.goals["wait"][span] = game.t + ASK_AGAIN


# ───────────── 한 계절 ─────────────
static func season(game) -> void:
	if not game.facs.has(game.player) or not game.facs[game.player]["alive"]:
		return
	settle(game)
	var S: Dictionary = game.goals
	if not S["ask"].is_empty():
		answer(game, "push")   # 답하지 않고 넘긴 급한 일
	for s in SPANS:
		if S["now"].has(s):
			_step(game, s)
	_crisis(game)
	if not game.commands_nation():
		_king(game)
	if game.season() == 0:
		_aims(game)


static func _step(game, span: String) -> void:
	var S: Dictionary = game.goals
	var G: Dictionary = S["now"][span]
	var d := def(G["id"])
	if d["need"]["k"] == "work" and game.t >= G["halt"]:
		var n := float(seasons(game, d))
		var due: float = G["cost"] / n
		var paid: int = Royal.spend(game, S["f"], roundi(due))[0]
		# 실록의 왕이 세우는 것은 곳간이 비어도 역사대로 올라간다
		var part: float = 1.0 if due <= 0 or _by_book(game, d) else paid / due
		G["part"] = minf(100.0, G["part"] + 100.0 / n * part)
		if game.season() == 0:
			for c in game.cities_of(S["f"]):
				c["loy"] = maxi(0, c["loy"] - TIRED)
	var kept: bool = d["need"]["k"] in ["hold", "survive"]
	if kept:
		if not _met(game, G):
			_fail(game, span)
		elif game.t >= G["due"] or d["need"]["k"] == "survive" and game.t > G["t"] and _invaders(game).is_empty():
			_win(game, span)
	elif _met(game, G):
		_win(game, span)
	elif game.t >= G["due"]:
		_fail(game, span)


static func _win(game, span: String) -> void:
	var S: Dictionary = game.goals
	var G: Dictionary = S["now"][span]
	var d := def(G["id"])
	var f: String = S["f"]
	S["now"].erase(span)
	if not d.has("only"):
		S["done"][d["id"]] = game.year()
	var w: Dictionary = d.get("win", {})
	game.facs[f]["gold"] += roundi(Royal.income(game, f)["gold"] * float(w.get("gold_y", 0.0)))
	for c in game.cities_of(f):
		c["loy"] = mini(100, c["loy"] + int(w.get("loy", 0)))
		c["train"] = mini(100, c["train"] + int(w.get("train", 0)))
	var up: Dictionary = d.get("gain", {})
	for c in game.cities_of(f):
		if up.get("at", c["id"]) == c["id"]:
			for key in ["agri", "comm", "def"]:
				game.raise_dev(c, key, int(up.get(key, 0)))
	if d.has("site"):
		S["sites"][d["site"]] = game.year()
	game.add_log("나라의 목표를 이루었다: %s" % d["name"], "good")
	if span != "short":
		game.add_chron("%s, 나라의 목표를 이루다: %s." % [game.fname(f), d["name"]], "turn")
	_share(game, G, true)
	_tell(game, "나라의 목표를 이루었습니다", "%s\n\n%s\n\n%s" % [d["name"], d["why"], reward(game, d)], span)


static func _fail(game, span: String) -> void:
	var S: Dictionary = game.goals
	var G: Dictionary = S["now"][span]
	var d := def(G["id"])
	S["now"].erase(span)
	if span != "long":
		for g in game.gens_of(S["f"]):
			if g["id"] != game.facs[S["f"]]["ruler"] and g["id"] != game.hero:
				g["loy"] = maxi(0, g["loy"] - 2)
	game.add_log("나라의 목표를 이루지 못했다: %s" % d["name"], "bad")
	_share(game, G, false)
	_tell(game, "나라의 목표를 이루지 못했습니다", "%s\n\n%s" % [d["name"], "다음 왕이 이어받거나 잊을 일로 남았습니다." if span == "long" else "왕의 체면이 깎여 신하들의 충성이 2씩 내렸습니다."], span)


## 창으로 알릴 것. 벼슬아치에게 단기 목표는 소식으로만 전한다.
static func _tell(game, title: String, text: String, span: String) -> void:
	if not game.skipping and (game.commands_nation() or span != "short"):
		game.goals["news"].append([title, text])


## 거든 주인공은 이루면 공을 나누고, 못 이루면 책임을 진다.
static func _share(game, G: Dictionary, ok: bool) -> void:
	if G["help"] < HANDS or game.mode == "nation" or not game.people.has(game.hero) or game.hero_is_ruler():
		return
	var g: Dictionary = game.pv(game.people[game.hero])
	if g["st"] != "act" or g["f"] != game.goals["f"]:
		return
	if ok:
		g["merit"] += 10
		g["fame"] += 5
		Affairs.deed(game, game.hero)
		game.add_log("나라의 목표를 도운 공으로 공적이 10, 명성이 5 올랐다.", "good")
	else:
		g["merit"] = maxi(0, g["merit"] - 5)
		game.add_log("나라의 목표를 맡았던 책임을 져 공적이 5 내렸다.", "bad")


## 주인공이 나랏일을 거들었다. 공사가 있으면 앞당긴다.
static func hand(game, part: float = HAND) -> void:
	if game.mode == "nation" or not game.people.has(game.hero) or game.people[game.hero]["f"] != game.goals["f"] or game.hero_is_ruler():
		return
	for s in game.goals["now"]:
		var G: Dictionary = game.goals["now"][s]
		if part > 0:
			G["help"] += 1
		if def(G["id"])["need"]["k"] == "work" and s == "mid":
			if not _by_book(game, def(G["id"])):
				G["part"] = clampf(G["part"] + part, 0.0, 100.0)


## 한창인 중기 공사가 있는가 (찾아온 일의 카드가 본다)
static func building(game) -> bool:
	return game.goals["now"].has("mid") and def(game.goals["now"]["mid"]["id"]).has("work")


## 이 사건을 들려주어도 되는가. 목표로 세우는 것의 이야기(forced_events의 goal)는 플레이어의 나라가 그 일을 했을 때만 나온다.
## {id, on: 짓는 동안에도 되는가}
static func tells(game, g: Dictionary) -> bool:
	if not game.goals["f"] in def(g["id"])["f"]:
		return true
	return game.goals["done"].has(g["id"]) or g.get("on", false) and game.goals["now"].values().any(func(G): return G["id"] == g["id"])


# ───────────── 급한 일 ─────────────
static func _invaders(game) -> Array:
	return game.phases.filter(func(p): return p["target"] == game.goals["f"])


## 큰 침입, 왕의 바뀜, 넓은 재해가 닥치면 하던 중기 목표를 어떻게 할지 묻는다.
static func _crisis(game) -> void:
	var S: Dictionary = game.goals
	var king: String = game.facs[S["f"]]["ruler"]
	var crowned: bool = S["king"] != "" and king != S["king"]
	var was: String = S["king"]
	S["king"] = king
	var why := ""
	var kind := ""
	for p in _invaders(game):
		if not p["id"] in S["seen"]:
			S["seen"].append(p["id"])
			kind = "war"
			why = "%s! %s의 원정군 %d명이 쳐들어왔다." % [p["name"], game.fname(p["attacker"]), p["army"]]
	if kind == "" and crowned and king != "":
		kind = "king"
		why = "%s의 시대가 끝나고 %s이(가) 왕위에 올랐다. 앞 왕이 벌인 일을 두고 조정이 갈라졌다." % [game.people[was]["name"] if game.people.has(was) else "앞 왕", game.people[king]["name"]]
	if kind == "" and game.t - S["ask_t"] >= CALM:
		var mine: int = game.cities_of(S["f"]).size()
		for w in _late("woes").of(game, S["f"]):
			if w["st"] != "omen" and w["st"] != "after" and w["cities"].size() >= maxi(3, mine / 3):
				kind = "woe"
				why = "%s이(가) 나라의 3분의 1이 넘는 고을을 덮쳤다." % _late("woes").label(w)
	# 실록의 왕이 역사대로 벌이는 일은 멈추지 않는다
	if kind == "" or not S["now"].has("mid") or _by_book(game, def(S["now"]["mid"]["id"])):
		return
	S["ask"] = {"kind": kind, "why": why}
	S["ask_t"] = game.t
	if not game.commands_nation():
		answer(game, _king_answer(game, kind))


## 고를 수 있는 답 [[id, 글]]
static func options(game) -> Array:
	var G: Dictionary = game.goals["now"]["mid"]
	var d := def(G["id"])
	var out: Array = [["push", "밀고 나간다 (일손을 빼지 않아 모든 성의 병력 -%d%%, 일은 그대로)" % roundi((1.0 - PUSH_TR) * 100)]]
	out.append(["halt", ("멈추고 막는다 (%d계절 쉬고 이룬 것의 %d%%를 잃는다. 기한도 그만큼 미룬다)" % [HALT, roundi((1.0 - HALT_LOSS) * 100)]) if d.has("work") else "멈추고 막는다 (%d계절을 잃지만 기한은 그대로)" % HALT])
	out.append(["drop", "버리고 새로 정한다 (들인 것을 모두 잃고 신하들의 충성 -4)"])
	return out


static func answer(game, id: String) -> String:
	var S: Dictionary = game.goals
	var A: Dictionary = S["ask"]
	S["ask"] = {}
	if A.is_empty() or not S["now"].has("mid"):
		return ""
	var G: Dictionary = S["now"]["mid"]
	var d := def(G["id"])
	var msg := ""
	match id:
		"push":
			for c in game.cities_of(S["f"]):
				c["tr"] = int(c["tr"] * PUSH_TR)
			msg = "%s, 멈추지 않고 밀고 나가기로 했다. 군사가 줄었다." % d["name"]
		"halt":
			G["halt"] = game.t + HALT
			if d.has("work"):
				G["part"] *= HALT_LOSS
				G["due"] += HALT
			msg = "%s, 잠시 멈추고 급한 일부터 막기로 했다." % d["name"]
		"drop":
			S["now"].erase("mid")
			for g in game.gens_of(S["f"]):
				if g["id"] != game.facs[S["f"]]["ruler"]:
					g["loy"] = maxi(0, g["loy"] - 4)
			msg = "%s, 하던 일을 버렸다. 앞장섰던 신하들이 돌아섰다." % d["name"]
			if A["kind"] == "war":
				take(game, "survive")
			if G["help"] >= HANDS:
				_blame(game)
	game.add_log(msg, "info")
	return Josa.fix(msg)


## 뒤집힌 목표에 앞장섰던 주인공이 조정의 표적이 된다.
static func _blame(game) -> void:
	if Peril.on(game) and Affairs.eligible(game) and game.peril["stage"] == "" and game.peril["out"].is_empty():
		Peril.start(game, "goal")


# ───────────── 컴퓨터 왕 ─────────────
## 실록의 왕이 역사대로 벌이는 일인가
static func _by_book(game, d: Dictionary) -> bool:
	return game.fixity == "silrok" and d.has("hist") and not game.commands_nation()


## 왕이 빈 자리를 채운다. 실록이면 역사의 해를 따르고, 아니면 셋 가운데 하나를 고른다.
static func _king(game) -> void:
	var S: Dictionary = game.goals
	if game.t < FIRST or game.facs[S["f"]]["ruler"] == "":
		return
	for s in SPANS:
		if game.fixity == "silrok":
			# 역사의 해가 되면 하던 여느 일을 접고 그 일을 시작한다
			for d in data()["goals"]:
				if d["span"] == s and d.has("hist") and game.year() >= int(d["hist"]) and game.year() <= int(d["hist"]) + 3 and fit(game, d) and not _named(def(S["now"].get(s, {"id": "any_loy"})["id"])):
					S["now"].erase(s)
					take(game, d["id"])
		if S["now"].has(s) or game.season() != 0:
			continue
		var ok: Array = offers(game, s)
		if game.fixity == "silrok":
			ok = ok.filter(func(d): return not _named(d) and d["kind"] != "land" or d["id"] == "any_army")
		if not ok.is_empty():
			take(game, ok.pick_random()["id"])


static func _king_answer(game, kind: String) -> String:
	var r := randf()
	if kind == "king":
		return "drop" if r < 0.3 else "push"
	return "push" if r < 0.3 else ("halt" if r < 0.85 else "drop")


# ───────────── 땅을 노리는 뜻 ─────────────
## 이 나라가 칠 수 있는 이웃 나라. 동맹과 불가침은 뺀다. 컴퓨터 나라는 천하에서만 바다 건너를 노린다.
static func _prey(game, f: String, by_sea := true) -> Array:
	var out: Array = []
	var sea: Dictionary = {} if by_sea else Engine.get_main_loop().root.get_node("GameData").sea
	for c in game.cities_of(f):
		for o in game.neighbors(c["id"]):
			if not sea.has(c["id"] + "|" + o["id"]) and o["f"] != f and not o["f"] in out and game.facs.has(o["f"]) and game.facs[o["f"]]["alive"] and not game.no_strike(f, o["f"]):
				out.append(o["f"])
	return out


## a가 b의 땅을 노리는가. 그러면 시대의 오랜 평화(era.json rules.peace)도 a를 막지 못한다.
static func aims_at(game, a: String, b: String) -> bool:
	if _sated(game, a) or _spent(game, b):
		return false
	if game.goals["aims"].has(a):
		var x: Dictionary = game.goals["aims"][a]
		return x["to"] == b and game.t < x["stop"] and game.cities_of(a).size() < x["had"] + int(AIM_MAX.get(game.fixity, 0))
	if a != game.goals["f"] or game.fixity == "silrok" or game.commands_nation():
		return false
	return game.goals["now"].keys().any(func(s): return _wants(game, s, b))


## 우리 나라의 컴퓨터 왕이 세운 이 목표가 b의 땅을 노리는가
static func _wants(game, s: String, b: String) -> bool:
	var now: Dictionary = game.goals["now"][s]
	var d := def(now["id"])
	var aim = d.get("aim")
	if aim is Array:
		return b in aim
	return aim is String and aim == "ids" and game.cities_of(game.goals["f"]).size() < now["had"] + d["need"]["ids"].size() + int(AIM_MAX[game.fixity]) and d["need"]["ids"].any(func(id): return game.cities.has(id) and game.cities[id]["f"] == b)


## 땅을 노리는 뜻 때문에 a가 b를 칠 수 있는가. 노리는 쪽은 뜻을 품은 동안, 그 상대는 되받아치는 만큼만이다.
## 되받아치는 쪽도 노리는 쪽과 같은 수의 성을 얻으면 멈춘다. 그러지 않으면 북벌을 품은 수십 년 동안 청이 끝없이 밀고 내려온다.
static func opens(game, a: String, b: String) -> bool:
	return aims_at(game, a, b) or aims_at(game, b, a) and game.cities_of(b).size() > _had(game, b, a) - int(AIM_MAX.get(game.fixity, 0))


## b가 a의 땅을 노리기 시작했을 때 b의 성 수
static func _had(game, b: String, a: String) -> int:
	if game.goals["aims"].has(b):
		return int(game.goals["aims"][b]["had"])
	var out := 0
	for s in game.goals["now"]:
		if _wants(game, s, a):
			out = maxi(out, int(game.goals["now"][s]["had"]))
	return out


## 연의의 컴퓨터 왕은 처음보다 성이 다섯에 하나 넘게 늘면 더 욕심내지 않는다
static func _sated(game, f: String) -> bool:
	return game.fixity == "yeonui" and f == game.goals["f"] and game.goals["size"] > 0 and game.cities_of(f).size() >= game.goals["size"] * AIM_FULL


static func _spent(game, f: String) -> bool:
	return game.fixity == "yeonui" and f == game.goals["f"] and game.goals["size"] > 0 and game.cities_of(f).size() <= game.goals["size"] * AIM_LOW


static func bold(game, f: String) -> float:
	return AIM_BOLD if game.facs.keys().any(func(o): return aims_at(game, f, o)) else 0.0


## 봄마다 다른 나라가 땅을 노린다. 우리 나라의 컴퓨터 왕도 "near" 목표를 세웠으면 한 이웃을 고른다.
static func _aims(game) -> void:
	var A: Dictionary = game.goals["aims"]
	for f in A.keys():
		if game.t >= A[f]["until"]:
			A.erase(f)
	if game.fixity == "silrok" or game.commands_nation() and game.t < int(Difficulty.v(game, "fight", "grace")):
		return
	for f in game.facs:
		if not game.facs[f]["alive"] or A.has(f) or f == game.player and game.commands_nation():
			continue
		var p: float = AIM_P.get(game.fixity, 0.0)
		if f == game.goals["f"]:
			p = 1.0 if game.goals["now"].values().any(func(G): return str(def(G["id"]).get("aim", "")) == "near") else 0.0
		if randf() >= p:
			continue
		var foes: Array = _prey(game, f, game.fixity == "cheonha").filter(func(o): return game.total_troops(f) > game.total_troops(o) * 0.7)
		if game.fixity == "yeonui" and f != game.player:
			foes = foes.filter(func(o): return o == game.player)   # 연의에서 먼 나라끼리의 흥망은 역사를 따른다
		if foes.is_empty():
			continue
		foes.sort_custom(func(a, b): return game.total_troops(a) < game.total_troops(b))
		A[f] = {"to": foes[0], "stop": game.t + AIM_YEARS * 4, "until": game.t + (AIM_YEARS + int(AIM_REST[game.fixity])) * 4, "had": game.cities_of(f).size()}
		game.set_rel(f, foes[0], mini(game.get_rel(f, foes[0]), 0))
		if f == game.player or foes[0] == game.player:
			game.add_log("%s이(가) %s의 땅을 노리고 있다는 소문이 돈다." % [game.fname(f), game.fname(foes[0])], "bad" if foes[0] == game.player else "info")


# ───────────── 화면에 보일 글 ─────────────
## 이룬 중기와 장기 목표의 이름 (엔딩의 돌아보기)
static func kept(game) -> Array:
	return game.goals["done"].keys().filter(func(id): return def(id)["span"] != "short").map(func(id): return def(id)["name"])


static func _num(v: float) -> String:
	return str(floori(v)) if v < 10000 else "%.1f만" % (v / 10000.0)


## 이룰 조건을 한 줄로
static func need_text(game, d: Dictionary, G: Dictionary = {}) -> String:
	var need: Dictionary = d["need"]
	var base: float = G.get("base", metric(game, game.player, need))
	var to := target(need, base)
	var names := func(ids: Array): return ", ".join(ids.map(func(id): return game.cities[id]["name"] if game.cities.has(id) else game.fname(id)))
	match need["k"]:
		"loy": return "성의 평균 민심 %d" % to
		"food": return "나라 창고의 군량 %s" % _num(to)
		"agri": return "모든 성의 농업을 더해 %s" % _num(to)
		"comm": return "모든 성의 상업을 더해 %s" % _num(to)
		"dev": return "모든 성의 농업과 상업을 더해 %s" % _num(to)
		"tr": return "나라의 병력 %s" % _num(to)
		"cities": return "성 %d곳" % to
		"techs": return "익힌 기술 %d가지" % to
		"friends": return "관계가 %d 넘는 나라 %d곳" % [FRIEND, to]
		"own": return "이 성들을 모두 차지: %s" % names.call(need["ids"])
		"hold": return "기한까지 이 성들을 지키기: %s" % names.call(need["ids"])
		"gone": return "이 나라들이 사라짐: %s" % names.call(need["fs"])
		"survive": return "원정군이 물러갈 때까지 성 %d곳 지키기" % to
		"work": return "공사를 %d계절 동안 마치기 · 계절마다 금 %d" % [seasons(game, d), roundi(float(G.get("cost", cost(game, d))) / float(seasons(game, d)))]
	return ""


const KEEP_TEXT := {"harvest": "추수 +%d%%", "market": "장터 세금 +%d%%", "war": "싸움의 힘 +%d%%", "trade": "교역 +%d%%", "recruit": "징병 값 -%d%%"}
const MUL_TEXT := {"drought": "가뭄 피해 -%d%%", "flood": "물난리 피해 -%d%%", "plague": "역병 피해 -%d%%"}

static func reward(game, d: Dictionary) -> String:
	var out: Array = []
	var w: Dictionary = d.get("win", {})
	if w.has("gold_y"):
		out.append("금 +%d" % roundi(Royal.income(game, game.player)["gold"] * float(w["gold_y"])))
	if w.has("loy"):
		out.append("모든 성의 민심 +%d" % int(w["loy"]))
	if w.has("train"):
		out.append("모든 성의 훈련 +%d" % int(w["train"]))
	var up: Dictionary = d.get("gain", {})
	for key in [["agri", "농업", "모든 성의 농업 +%d"], ["def", "성벽", "모든 성의 성벽 +%d"]]:
		if up.has(key[0]):
			out.append("%s %s +%d" % [game.cities[up["at"]]["name"], key[1], int(up[key[0]])] if up.has("at") else key[2] % int(up[key[0]]))
	for key in d.get("keep", {}):
		out.append("봄마다 민심 +%d" % int(d["keep"][key]) if key == "loy" else KEEP_TEXT[key] % roundi(float(d["keep"][key]) * 100))
	for key in d.get("mul", {}):
		out.append(MUL_TEXT[key] % roundi((1.0 - float(d["mul"][key])) * 100))
	if d.has("site"):
		out.append("지도에 섬")
	return "%s: %s" % [I18n.t("얻는 것"), " · ".join(out.map(func(x): return I18n.t(x)))]


## 창에서 고를 때: 이룰 조건과 지금 값
static func ask_text(game, d: Dictionary) -> String:
	var out := "%s: %s" % [I18n.t("이룰 일"), I18n.t(need_text(game, d))]   # 앞말과 조건을 따로 옮긴다
	if d["need"]["k"] in ["loy", "food", "agri", "comm", "dev", "tr", "cities", "techs", "friends"]:
		out += " · " + I18n.t("지금 %s" % _num(metric(game, game.player, d["need"])))
	return out


## 목표 한 줄: "중기 · 황룡사 구층목탑 세우기\n40% · 6계절 남음"
static func line(game, span: String) -> String:
	var G: Dictionary = game.goals["now"][span]
	var d := def(G["id"])
	var p := progress(game, G)
	var how: String = "%d%%" % floori(p[0]) if d["need"]["k"] == "work" else "%s/%s" % [_num(p[0]), _num(p[1])]
	var left: int = G["due"] - game.t
	var rest := PackedStringArray([how, "%d년 남음" % (left / 4) if left >= 8 else "%d계절 남음" % left])
	if game.t < G["halt"]:
		rest.append("멈춤")
	return data()["spans"][span]["name"] + " · " + d["name"] + "\n" + " · ".join(Array(rest).map(func(x): return I18n.t(x)))


static func tip(game, span: String) -> String:
	var G: Dictionary = game.goals["now"][span]
	var d := def(G["id"])
	return "%s\n\n%s\n%s" % [d["why"], need_text(game, d, G), reward(game, d)]
