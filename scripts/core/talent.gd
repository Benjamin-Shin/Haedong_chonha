class_name Talent
extends RefCounted
## 재야 인물의 흐름(생겨나고, 성 사이를 떠돌고, 등용된다)과, 성주가 사람을 구하는 두 길
## (왕에게 인재를 청함, 이웃 성의 재야를 수소문함). 설명은 docs/offices.md.

const FREE_SHARE := 0.3       # 새로 나타나는 사람 가운데 벼슬 대신 재야로 시작하는 몫
const FIRST_SHARE := 0.15     # 첫 계절에, 붐비는 성의 낮은 벼슬아치 가운데 재야로 물러나는 몫
const CROWD := 5              # 이만큼 모인 성의 사람만 벼슬을 버린다 (모자란 성을 더 비우지 않는다)
const LEAVE_P := 0.03         # 해마다 붐비는 성의 벼슬아치가 물러날 확률 (충성이 낮으면 네 배)
const LEAVE_LOY := 90         # 충성이 이 이상이면 물러나지 않는다
const WANDER_P := 0.35        # 계절마다 이웃 성으로 옮겨 갈 확률
const STAY := 4               # 부름을 받고 온 재야가 머무는 계절 수

const HIRE_P := [0.15, 0.05]  # 컴퓨터 나라가 재야 한 사람을 등용할 확률 (계절마다): 사람이 셋보다 적은 성, 넉넉한 성

const SEEK_COST := 50         # 수소문: 성의 금
const SEEK_REACH := 2         # 수소문이 닿는 거리 (성과 성 사이의 걸음)

const WAIT_YES := 4           # 왕이 사람을 보낸 뒤 다시 청하기까지의 계절 수
const WAIT_NO := 2            # 거절당한 뒤
const KINDS := {"mil": ["장수", "군사를 이끌 사람", [0, 1]], "civ": ["문관", "고을 살림을 맡을 사람", [2, 3]]}
const YES := ["그 성에 사람이 모자란다는 말은 들었다. 보내 줄 터이니 잘 쓰라.", "그대의 청이 옳다. 쓸 만한 사람을 보내겠다.", "성을 비워 둘 수는 없지. 데려가 쓰라."]
const NO := {
	"none": ["보내고 싶어도 보낼 사람이 없다."],
	"full": ["그 성에는 이미 사람이 넉넉하지 않은가."],
	"far": ["그대를 아직 잘 모른다. 공으로 먼저 보이라."],
	"any": ["도읍에도 사람이 모자란다. 지금 있는 사람으로 해 보라.", "생각해 보겠다. 다음에 다시 말하라."],
}


# ───────────── 재야의 흐름 ─────────────
static var _named_in := ""
static var _named: Dictionary = {}

## 분기점과 사건에 이름이 나오는 인물. 이들은 역사대로 자기 나라에 나아간다.
static func _in_history(id: String) -> bool:
	var at: String = GameData.era_id + "|" + GameData.variant + "|" + str(GameData.mod_events.keys())
	if _named_in != at:
		_named_in = at
		_named = {}
		_collect([GameData.forks, GameData.forced_events, GameData.life_events, GameData.life_scenarios])
	return _named.has(id)

static func _collect(v: Variant) -> void:
	if v is String:
		_named[v] = true
	elif v is Array:
		for x in v:
			_collect(x)
	elif v is Dictionary:
		for x in v.values():
			_collect(x)

## 벼슬을 떠나도 되는 사람인가: 왕족, 주인공과 그 가문·계파, 역사 사건의 인물은 빠진다.
static func _may_leave(game, g: Dictionary) -> bool:
	if g["royal"] or g["id"] == game.hero or _in_history(g["id"]):
		return false
	if game.mode != "nation" and (str(g["clan"]) == game.lead or Party.leader_of(game, g["id"]) != "" and Party.leader_of(game, g["id"]) == Party.leader_of(game, game.hero)):
		return false
	return true

## 새로 나타나는 사람이 벼슬 대신 재야로 시작하는가
static func starts_free(game, g: Dictionary) -> bool:
	return randf() < FREE_SHARE and _may_leave(game, g)

## 나중에 세워질 나라(발해, 후백제 …)의 사람은 고향에서 때를 기다린다
static func _waits(game, g: Dictionary) -> bool:
	if g.get("barred", false):
		return true   # 역적의 자손이라 벼슬길이 막혔다 (peril.gd)
	return game.facs.has(g["f"]) and not game.facs[g["f"]]["alive"] and GameData.faction_def(g["f"]).get("spawn_only", false)

## 성마다 있는 벼슬아치 수. 사람이 수천 명이라 성마다 세지 않고 한 번에 센다.
static func _staff(game) -> Dictionary:
	var n := {}
	for g in game.people.values():
		if g["st"] == "act" and game.cities.has(g["c"]) and game.cities[g["c"]]["f"] == g["f"] and not Travel.on(g):
			n[g["c"]] = int(n.get(g["c"], 0)) + 1
	return n

## 계절마다 부른다: 봄이면 몇 사람이 벼슬을 버리고, 재야는 이웃 성으로 옮겨 간다.
static func season(game) -> void:
	var staff := _staff(game)
	var first: bool = not game.fired.has("_talent")   # 새 판, 새 시대, 이 기능이 없던 때의 저장
	game.fired["_talent"] = true
	if first or game.season() == 0:
		_resign(game, staff, first)
	_wander(game, staff)

static func _resign(game, staff: Dictionary, first: bool) -> void:
	var gone: Array = []
	for g in game.people.values():
		if g["st"] != "act" or int(staff.get(g["c"], 0)) < CROWD or not _may_leave(game, g) or Travel.on(g):
			continue
		game.pv(g)
		if g["off"] >= 3 or g["loy"] >= LEAVE_LOY or game.cities[g["c"]].get("lord", "") == g["id"]:
			continue
		var p := LEAVE_P * (4.0 if g["loy"] < 60 else 1.0)
		if first and g["off"] == 1:
			p = FIRST_SHARE
		if randf() < p:
			g["st"] = "free"
			staff[g["c"]] -= 1
			if g["f"] == game.player:
				gone.append(g["name"])
	if not gone.is_empty() and not game.skipping:
		game.add_log("벼슬을 버리고 재야로 물러난 사람: %s." % _names(gone), "info")

static func _wander(game, staff: Dictionary) -> void:
	var mine := {}
	for c in game.controlled_cities():
		mine[c["id"]] = true
	if game.mode != "nation" and game.people.has(game.hero):
		mine[game.people[game.hero]["c"]] = true
	var came: Array = []
	for g in game.people.values():
		if g["st"] != "free" or g["id"] == game.hero or not game.cities.has(g["c"]) or _staying(game, g) or _waits(game, g):
			continue
		if randf() >= WANDER_P:
			continue
		var to := _next(game, g, staff)
		if to == "":
			continue
		g["c"] = to
		if mine.has(to):
			came.append("%s(%s)" % [g["name"], game.cities[to]["name"]])
	if not came.is_empty() and not game.skipping:
		game.add_log("떠돌던 재야가 찾아왔다: %s." % _names(came), "info")

## 부름을 받고 와서 아직 머무는 중인가. 시대가 바뀌면 계절을 0부터 다시 세므로 너무 먼 값은 버린다.
static func _staying(game, g: Dictionary) -> bool:
	var left: int = int(g.get("stay_t", 0)) - game.t
	return left > 0 and left <= STAY

## 다음에 갈 성: 섬기던 나라의 땅과 사람이 모자란 성을 더 찾고, 바닷길은 꺼린다.
static func _next(game, g: Dictionary, staff: Dictionary) -> String:
	var from: String = g["c"]
	var sum := 0.0
	var ws: Array = []
	for id in GameData.adj[from]:
		var w := 1.0
		if game.cities[id]["f"] == g["f"]:
			w *= 3.0
		if int(staff.get(id, 0)) < 3:
			w *= 1.5
		if GameData.sea.has(from + "|" + id):
			w *= 0.2
		ws.append(w)
		sum += w
	var r := randf() * sum
	for i in ws.size():
		r -= ws[i]
		if r <= 0:
			return GameData.adj[from][i]
	return ""

static func _names(a: Array) -> String:
	return ", ".join(a.slice(0, 3)) + (" 외 %d명" % (a.size() - 3) if a.size() > 3 else "")

## 컴퓨터 나라의 등용. 사람이 모자란 성일수록 서두르고, 남의 나라를 섬기던 사람에게는 더디다.
## 주인공은 스스로 벼슬길을 고르고, 주인공이 성주인 성(store)의 재야는 주인공이 부른다.
static func ai_hire(game, f: String) -> void:
	var free: Array = game.people.values().filter(func(g): return g["st"] == "free" and g["id"] != game.hero and not g.get("barred", false) \
		and game.cities.has(g["c"]) and game.cities[g["c"]]["f"] == f and not game.cities[g["c"]].has("store"))
	for g in free:
		var c: Dictionary = game.cities[g["c"]]
		var p: float = HIRE_P[0 if game.gens_in(c["id"], f).size() < 3 else 1]
		if g["f"] != f and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"]:
			p *= 0.5
		if randf() < p:
			g["st"] = "act"; g["f"] = f; g["loy"] = 70
			if f == game.player:
				game.add_log("%s이(가) %s에서 등용되었다." % [g["name"], c["name"]])


# ───────────── 수소문: 이웃 성의 재야를 부른다 ─────────────
## 부를 수 있는 재야: [{g, step, p(%)}], 가망이 높은 순
static func seekable(game, c: Dictionary) -> Array:
	var step := {c["id"]: 0}
	var line: Array = [c["id"]]
	while not line.is_empty():
		var at: String = line.pop_front()
		if step[at] >= SEEK_REACH:
			continue
		for id in GameData.adj[at]:
			if not step.has(id):
				step[id] = step[at] + 1
				line.append(id)
	var out: Array = []
	for g in game.people.values():
		if g["st"] == "free" and g["id"] != game.hero and int(step.get(g["c"], 0)) > 0 and not _waits(game, g):
			out.append({"g": g, "step": step[g["c"]], "p": seek_chance(game, c, g, step[g["c"]])})
	out.sort_custom(func(a, b): return a["p"] > b["p"])
	return out

static func seek_chance(game, c: Dictionary, g: Dictionary, step: int) -> int:
	var my := Bonds.me(game)
	var p: float = 25 + game.best(c["id"], c["f"], 4) * 0.5 - (step - 1) * 12
	if my != "":
		p += Bonds.bond(game, g["id"], my) * 0.4
	if g["f"] != c["f"] and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"]:
		p -= 10
	return clampi(roundi(p), 5, 95)

static func cmd_seek(game, c: Dictionary, gid: String) -> String:
	if c["used"] >= game.max_act(c) or game.purse(c)["gold"] < SEEK_COST:
		return ""
	var hit: Array = seekable(game, c).filter(func(x): return x["g"]["id"] == gid)
	if hit.is_empty():
		return ""
	var g: Dictionary = hit[0]["g"]
	game.purse(c)["gold"] -= SEEK_COST
	c["used"] += 1
	if randf() * 100 >= hit[0]["p"]:
		return Offices.josa("%s에 사람을 보냈지만 %s은(는) 오지 않았다." % [game.cities[g["c"]]["name"], g["name"]])
	g["c"] = c["id"]
	g["stay_t"] = game.t + STAY
	game.meet(gid, "%s(으)로 부름" % c["name"])
	return Offices.josa("%s이(가) 부름을 듣고 %s에 왔다. 한 해쯤 머물 것이니 그 안에 등용할 수 있다." % [g["name"], c["name"]])


# ───────────── 왕에게 인재를 청한다 ─────────────
## 도읍 밖의 성을 맡은 주인공 성주만 청한다. 왕은 스스로 옮기면 된다.
static func eligible(game) -> bool:
	if game.mode != "clan" or game.over or game.skipping or not game.people.has(game.hero) or game.hero_is_ruler():
		return false
	var g: Dictionary = game.pv(game.people[game.hero])
	return Court.is_lord(game, g) and game.facs[g["f"]]["alive"] and game.facs[g["f"]]["ruler"] != ""

## 다시 청할 수 있을 때까지 남은 계절 수
static func wait(game) -> int:
	var left: int = int(game.people[game.hero].get("ask_t", 0)) - game.t
	return left if left > 0 and left <= WAIT_YES else 0

## 왕이 보낼 수 있는 사람: 성주·왕족·대신이 아니고, 떠나도 그 성에 두 사람은 남는 사람.
static func spare(game, kind: String) -> Array:
	var h: Dictionary = game.people[game.hero]
	var staff := _staff(game)
	var lords := {}
	for c in game.cities_of(h["f"]):
		lords[game.governor(c["id"])] = true
	return game.gens_of(h["f"]).filter(func(g): return g["c"] != h["c"] and not Travel.on(g) and int(staff.get(g["c"], 0)) >= 3 and not g["royal"] \
		and not lords.has(g["id"]) and game.pv(g)["off"] <= 2 and Offices.track(g) == kind)

## 왕이 들어줄 가망: {sum(%), others(성에 있는 다른 벼슬아치), spare, far}
static func weigh(game, kind: String) -> Dictionary:
	var g: Dictionary = game.people[game.hero]
	var others: int = game.gens_in(g["c"], g["f"]).size() - 1
	var n: int = spare(game, kind).size()
	var need: int = [22, 10, -8][others] if others < 3 else -30
	if game.neighbors(g["c"]).any(func(o): return o["f"] != g["f"] and not game.no_strike(o["f"], g["f"])):
		need += 6
	var far: float = Bonds.bond(game, game.facs[g["f"]]["ruler"], g["id"]) * 0.3
	var sum: float = 20 + need + far + mini(60, g["merit"]) * 0.3 + g["infl"] * 0.1 + int(g.get("hon", 0)) * 2 \
		+ Party.my_share(game, g["id"]) * 20 + mini(12, n)
	return {"sum": 0 if n == 0 else clampi(roundi(sum), 5, 95), "others": others, "spare": n, "far": far}

## 청을 올린다. 화면에 보일 글(왕의 말 + 결과)을 돌려준다.
## 누구를 보낼지는 왕이 고른다. 들어줄 마음이 클수록 나은 사람을 보내고, 홀로 지키는 성에는 넉넉하면 둘을 보낸다.
static func ask(game, kind: String) -> String:
	if not eligible(game) or wait(game) > 0 or not KINDS.has(kind):
		return ""
	var h: Dictionary = game.people[game.hero]
	var c: Dictionary = game.cities[h["c"]]
	var w := weigh(game, kind)
	if randi_range(1, 100) > w["sum"]:
		h["ask_t"] = game.t + WAIT_NO
		var why := "none" if w["spare"] == 0 else ("full" if w["others"] >= 3 else ("far" if w["far"] < 6 else "any"))
		return _done(game, NO[why].pick_random(), "%s에 %s을(를) 보내 달라는 청이 받아들여지지 않았다." % [c["name"], KINDS[kind][0]], "info")
	h["ask_t"] = game.t + WAIT_YES
	c["lord"] = h["id"]   # 새로 온 사람의 벼슬이 더 높아도 성주는 그대로다
	var pool := spare(game, kind)
	var st: Array = KINDS[kind][2]
	var rows: Array = []
	for i in (2 if w["others"] == 0 and w["spare"] >= 8 else 1):
		pool.shuffle()
		var best: Dictionary = pool[0]
		for g in pool.slice(0, 1 + w["sum"] / 25):
			if g["s"][st[0]] + g["s"][st[1]] > best["s"][st[0]] + best["s"][st[1]]:
				best = g
		pool.erase(best)
		rows.append("%s · %s · %s에서 옴 · 통%d 무%d 지%d 정%d 매%d" % ([best["name"], Offices.label(game, best), game.cities[best["c"]]["name"]] + best["s"]))
		best["c"] = c["id"]
		game.meet(best["id"], "%s에 함께 부임" % c["name"])
	return _done(game, YES.pick_random(), "왕이 %s에 %s %d명을 보냈다: %s." % [c["name"], KINDS[kind][0], rows.size(), ", ".join(rows.map(func(r): return r.split(" · ")[0]))], "good",
		"\n\n" + "\n".join(rows) + "\n\n이제 %s에서 계절마다 명령을 %d번 내릴 수 있다." % [c["name"], game.max_act(c)])

static func _done(game, king: String, msg: String, kind: String, more: String = "") -> String:
	msg = Offices.josa(msg)
	var r: String = game.facs[game.people[game.hero]["f"]]["ruler"]
	game.add_log(msg, kind)
	game.changed.emit()
	return "%s: \"%s\"\n\n%s%s" % [game.people[r]["name"], king, msg, more]
