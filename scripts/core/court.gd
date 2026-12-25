class_name Court
extends RefCounted
## 조정의 인사: 성주 임명, 왕의 부름(공적을 높이 산 것이거나 누군가의 모함), 명예 관등.
## 대신(3)·재상(4)은 도읍의 자리라서 성주와 함께 맡을 수 없다. 설명은 docs/offices.md.

const HON_PAY := 20            # 성주가 명예 관등 한 단계마다 더 받는 녹봉
const PROBE_COST := 100        # 부름의 까닭을 알아보는 값
const QUIET := 12              # 모함이 한 번 지나간 뒤 다시 생기기까지의 계절 수
const BREAK_MERIT := 110       # 진골이 아닌 신라 사람이 왕의 특명을 받는 공적과 명성
const BREAK_FAME := 60


# ───────────── 성주 ─────────────
## 도읍 밖의 성을 맡고 있는가
static func is_lord(game, g: Dictionary) -> bool:
	return g["st"] == "act" and game.cities.has(g["c"]) and game.cities[g["c"]]["f"] == g["f"] \
		and game.capital(g["f"]) != g["c"] and game.governor(g["c"]) == g["id"]

## 임명된 성주가 아직 그 성에 있으면 그 사람, 아니면 ""
static func appointed(game, cid: String) -> String:
	var id: String = game.cities[cid].get("lord", "")
	if id == "" or not game.people.has(id):
		return ""
	var g: Dictionary = game.people[id]
	return id if g["st"] == "act" and not Travel.on(g) and g["c"] == cid and g["f"] == game.cities[cid]["f"] else ""

## 성주를 바꾼다. new_id를 비우면 알맞은 사람을 고른다. 주인공이 그 성의 성주였으면 도읍으로 옮긴다.
## 새 성주의 id를 돌려준다 (마땅한 사람이 없으면 "").
static func replace_lord(game, cid: String, new_id: String = "") -> String:
	var c: Dictionary = game.cities[cid]
	var old: String = game.governor(cid)
	var cap: String = game.capital(c["f"])
	if new_id == "":
		new_id = _pick_lord(game, cid, old)
	if old == game.hero and old != "" and cap != cid:
		game.people[old]["c"] = cap
		game.people[old].erase("trip")
	c["lord"] = new_id
	if new_id != "":
		game.people[new_id]["c"] = cid
		game.people[new_id].erase("trip")
		game.add_log(Offices.josa("%s이(가) %s의 새 성주가 되었다." % [game.people[new_id]["name"], c["name"]]), "info")
	game.sync_fief()   # 성 창고를 닫거나 연다
	return new_id

static func _pick_lord(game, cid: String, old: String) -> String:
	var f: String = game.cities[cid]["f"]
	var best := ""
	var top := -1.0
	for g in game.gens_of(f):
		if g["id"] in [old, game.hero, game.facs[f]["ruler"]] or Travel.on(g):
			continue
		# 다른 성을 비워 두고 데려오지는 않는다
		if g["c"] != cid and game.gens_in(g["c"], f).size() < 2:
			continue
		var sc: float = g["s"][0] + g["s"][3] + randf() * 30 + (15 if g["c"] == cid else 0)
		if sc > top:
			top = sc
			best = g["id"]
	return best


# ───────────── 승진과 명예 관등 ─────────────
## 도읍 밖에서 다음 부름(또는 명예 관등)을 받는 데 필요한 공적
static func honor_need(g: Dictionary) -> int:
	var hon: int = g.get("hon", 0)
	return 55 + 25 * hon if hon < 5 else (250 if hon == 5 else 400)

## 화면에 보일 다음 승진 공적
static func next_merit(game, g: Dictionary) -> int:
	if g["off"] == 2:
		if Offices.capped(game, g):
			return BREAK_MERIT
		if is_lord(game, g):
			return honor_need(g)
	return game.MERIT_UP[clampi(g["off"], 0, 4)]

## 해마다 하는 승진. 중급에서 대신으로 오르는 길만 여기서 가르고, 나머지는 공적이 차면 오른다.
static func promote(game, g: Dictionary) -> void:
	var off: int = g["off"]
	if off >= 4 or g["merit"] < game.MERIT_UP[off]:
		return
	if not Affairs.may_rise(game, g):
		return
	if off == 2:
		if Offices.capped(game, g) and not _break_bone(game, g):
			return
		if g["c"] != game.capital(g["f"]):
			if g["id"] == game.hero and is_lord(game, g):
				return   # 주인공 성주는 왕의 부름(season)에서 스스로 고른다
			if g["id"] != game.hero:
				if g.get("hon", 0) < 5 and g["merit"] >= honor_need(g):
					g["merit"] -= honor_need(g)
					g["hon"] = g.get("hon", 0) + 1
				return
	g["merit"] -= game.MERIT_UP[off]
	g["off"] = off + 1
	g["infl"] = mini(100, g["infl"] + 5)
	if g["id"] == game.hero:
		var from: String = g["c"]
		if g["off"] >= 3:
			g["c"] = game.capital(g["f"])
		var post := Offices.post(game, g)
		var why := "공이 쌓여 %s에 올랐다." % Offices.court_post(g["f"], Offices.track(g), g["off"], game.year())
		if g["c"] != from:
			why += " 도읍에서 일하는 자리라 %s을(를) 떠나 도읍 %s(으)로 갔다." % [game.cities[from]["name"], game.cities[g["c"]]["name"]]
		Posting.note(game, g["id"], why)
		game.add_log("%s, %s에 올랐다." % [g["name"], post], "good")
		game.add_chron(Offices.josa("%s, %s의 %s에 오르다." % [g["name"], game.fname(g["f"]), post]), "turn")

## 진골이 아니면 아찬에서 막힌다. 공적이 쌓이면 중위(중아찬~사중아찬)를 받고, 아주 큰 공을 세우면 왕의 특명으로 진골에 든다.
static func _break_bone(game, g: Dictionary) -> bool:
	if g["merit"] >= BREAK_MERIT and g["fame"] >= BREAK_FAME:
		g["bone"] = "진골"
		g["hon"] = 1
		if g["id"] == game.hero:
			game.add_log("왕의 특명으로 진골에 들었다. 이제 대아찬 위로 오를 수 있다.", "good")
			game.add_chron("%s, 왕의 특명으로 진골에 들다." % g["name"], "fork")
		return true
	var hon := clampi(1 + (g["merit"] - 55) / 20, 1, Offices.LOW_HON_MAX)
	if hon > g.get("hon", 0):
		g["hon"] = hon
		if g["id"] == game.hero:
			game.add_log(Offices.josa("골품에 막혀 대아찬에는 오르지 못하고 %s을(를) 받았다." % Offices.grade(game, g)), "info")
	return false


# ───────────── 왕의 부름 ─────────────
## 계절마다: 성주인 주인공을 왕이 부를 일이 있는지 본다. 생기면 game.recall에 담고 화면이 묻는다.
static func season(game) -> void:
	if not game.recall.is_empty():
		answer(game, "stay")   # 답하지 않고 계절을 넘겼다
	if game.mode != "clan" or game.skipping or not game.people.has(game.hero):
		return
	var g: Dictionary = game.people[game.hero]
	if g["st"] != "act" or not game.facs.has(g["f"]) or not game.facs[g["f"]]["alive"] or game.hero_is_ruler():
		return
	if Travel.on(g):
		return   # 길을 가는 동안에는 부르지 않는다
	game.pv(g)
	var cap: String = game.capital(g["f"])
	if not is_lord(game, g):
		if g["off"] >= 3 and g["c"] != cap:
			g["c"] = cap
			var why := Offices.josa("%s의 일을 보러 도읍 %s(으)로 갔다." % [Offices.court_post(g["f"], Offices.track(g), g["off"], game.year()), game.cities[cap]["name"]])
			game.add_log(why, "info")
			Posting.note(game, g["id"], why)
		return
	game.cities[g["c"]]["lord"] = g["id"]
	if g["off"] >= 3:
		start(game, "merit", g["off"])
	elif g["off"] == 2 and not Offices.capped(game, g) and g.get("hon", 0) < Offices.HON_MAX and g["merit"] >= honor_need(g) and Affairs.may_rise(game, g):
		start(game, "merit", 4 if g.get("hon", 0) >= 3 else 3)
	elif game.t - game.recall_t >= QUIET and randf() < scheme_chance(game, g):
		start(game, "scheme", 3)

## 이번 계절에 모함을 당할 확률: 영향력과 명성이 크고 충성을 의심받을수록 높고, 왕이 슬기로우면 낮다
static func scheme_chance(game, g: Dictionary) -> float:
	var r: String = game.facs[g["f"]]["ruler"]
	var wise: int = game.people[r]["s"][2] if r != "" else 50
	var p: float = 0.012 + maxi(0, g["infl"] - 20) * 0.0006 + maxi(0, 80 - g["loy"]) * 0.0008 + g["fame"] / 5000.0
	# 큰 계파를 이끌면 시샘을 받는다
	if Party.leader_of(game, g["id"]) == g["id"]:
		p += Party.my_share(game, g["id"]) * 0.05
	return minf(0.08, p * (1.4 - wise / 125.0)) * Difficulty.v(game, "court", "rival") * (1.0 - 0.15 * Houses.way(game, "loyal"))

static func _rival(game, g: Dictionary) -> String:
	var best := ""
	var top := -1.0
	for o in game.gens_of(g["f"]):
		if o["id"] == g["id"] or o["clan"] == g["clan"] and str(g["clan"]) != "" or game.facs[g["f"]]["ruler"] == o["id"]:
			continue
		var m := Houses.malice(game, o["id"])
		if m <= 0.0:
			continue   # 사돈은 모함하지 않는다
		var sc: float = o["s"][2] + game.pv(o)["infl"] + randf() * 30 + (m - 1.0) * 40
		# 같은 계파는 모함하지 않고, 다른 계파의 우두머리는 앞장선다
		var l := Party.leader_of(game, o["id"])
		if l != "" and l == Party.leader_of(game, g["id"]):
			continue
		if l == o["id"]:
			sc += 25
		if Scheme.grudge(game, o["id"]):
			sc += 30
		if sc > top:
			top = sc
			best = o["id"]
	return best

## 부름을 만든다. kind: "merit"(공적) | "scheme"(모함). 모함은 셋에 하나꼴로 승진인 척한다.
static func start(game, kind: String, post: int) -> void:
	var g: Dictionary = game.people[game.hero]
	var by := ""
	if kind == "scheme":
		by = _rival(game, g)
		if by == "":
			return
	game.recall = {"kind": kind, "post": post, "by": by, "city": g["c"], "mask": kind == "scheme" and randf() < 0.35, "known": false, "probed": false}
	game.recall_t = game.t

## 부름의 글: [제목, 본문]. 까닭을 바로 말하지 않고 조짐만 보인다.
static func letter(game) -> Array:
	var r: Dictionary = game.recall
	var g: Dictionary = game.people[game.hero]
	var city: String = game.cities[r["city"]]["name"]
	var post := Offices.court_post(g["f"], Offices.track(g), int(r["post"]), game.year())
	var t := "%s에 왕의 사신이 왔다.\n\n" % city
	if r["kind"] == "merit" or r["mask"]:
		t += "\"그대의 공을 들었다. 도읍으로 와서 %s을(를) 맡으라. %s은(는) 다른 사람에게 맡기겠다.\"\n\n" % [post, city]
	else:
		t += "\"급히 의논할 일이 있다. 성은 두고 홀로 도읍으로 오라.\" 무슨 일인지는 적혀 있지 않다.\n\n"
	if r["kind"] == "merit":
		t += "사신은 임명장을 펴 보이고, 누구를 새 성주로 세우면 좋을지 그대의 뜻을 묻는다."
	elif r["mask"]:
		t += "그런데 사신은 임명장을 보여 주지 않고, 언제 떠날지만 거듭 묻는다."
	else:
		t += "사신은 눈을 맞추지 않는다. 요즘 도읍에서 누군가 왕을 자주 찾는다는 말이 들린다."
	if r["known"]:
		t += "\n\n[color=#e8b64a]알아낸 것:[/color] " + ("왕이 정말로 공을 높이 샀다." if r["kind"] == "merit" else
			"%s이(가) 그대가 딴마음을 품었다고 왕에게 고했다. %s을(를) 노리고 있다." % [game.people[r["by"]]["name"], city])
	elif r["probed"]:
		t += "\n\n도읍에 사람을 보냈지만 확실한 것은 알아내지 못했다."
	return ["왕의 부름 · %s" % game.date_str(), Offices.josa(t)]

## 고를 수 있는 답: [id, 글]
static func options(game) -> Array:
	var r: Dictionary = game.recall
	var out: Array = [["go", "도읍으로 간다"], ["stay", "사양하고 성에 남는다"]]
	if r["known"] and r["kind"] == "scheme":
		out.append(["plead", "왕에게 글을 올려 결백을 밝힌다"])
	if not r["probed"] and game.people[game.hero]["gold"] >= PROBE_COST:
		out.append(["probe", "까닭을 알아본다 · 금 %d" % PROBE_COST])
	return out

## 답을 처리하고 결과 글을 돌려준다. "probe"는 부름을 끝내지 않는다.
static func answer(game, id: String) -> String:
	var r: Dictionary = game.recall
	var g: Dictionary = game.pv(game.people[game.hero])
	if id == "probe":
		g["gold"] -= PROBE_COST
		r["probed"] = true
		r["known"] = randf() < 0.45 + g["s"][2] / 200.0 + g["infl"] / 400.0
		return ""
	game.recall = {}
	# 답을 미루는 사이 죽었거나 성을 잃었으면 부름도 없던 일이 된다
	if not is_lord(game, g) or g["c"] != r["city"]:
		return ""
	var msg := _answer_merit(game, g, r, id) if r["kind"] == "merit" else _answer_scheme(game, g, r, id)
	msg = Offices.josa(msg)
	Posting.note(game, g["id"], msg)
	game.add_log(msg, "info")
	game.changed.emit()
	return msg

static func _answer_merit(game, g: Dictionary, r: Dictionary, id: String) -> String:
	var post := int(r["post"])
	var city: String = game.cities[r["city"]]["name"]
	if g["off"] < 3:
		g["merit"] -= honor_need(g)
	if id == "go":
		g["off"] = post
		g["infl"] = mini(100, g["infl"] + 5)
		g["loy"] = mini(100, g["loy"] + 5)
		var heir := replace_lord(game, r["city"])
		var title := Offices.post(game, g)
		game.add_chron(Offices.josa("%s, 왕의 부름을 받아 %s의 %s이(가) 되다." % [g["name"], game.fname(g["f"]), title]), "turn")
		return "도읍으로 올라가 %s이(가) 되었다. %s" % [title, "%s은(는) %s이(가) 맡는다." % [city, game.people[heir]["name"]] if heir != "" else ""]
	_to_honor(g)
	var gr := Offices.grade(game, g)
	game.add_chron(Offices.josa("%s, 도읍의 벼슬을 사양하고 %s에 남아 %s을(를) 받다." % [g["name"], city, gr]), "turn")
	return "도읍의 벼슬을 사양했다. 왕은 그대를 %s에 그대로 두고 명예로 %s을(를) 내렸다." % [city, gr]

## 도읍의 자리를 명예 관등으로 바꾼다 (대신 → 2단계, 재상 → 4단계). 자리가 없었으면 한 단계 올린다.
static func _to_honor(g: Dictionary) -> void:
	var hon: int = g.get("hon", 0)
	g["hon"] = maxi(hon, 2 if g["off"] == 3 else 4) if g["off"] >= 3 else mini(Offices.HON_MAX, hon + 1)
	g["off"] = mini(g["off"], 2)

static func _answer_scheme(game, g: Dictionary, r: Dictionary, id: String) -> String:
	var o: Dictionary = game.pv(game.people[r["by"]])
	var city: String = game.cities[r["city"]]["name"]
	var alive: bool = o["st"] == "act" and o["f"] == g["f"]
	if id in ["go", "plead"] or r["known"]:
		Houses.with(game, o["id"], -30, "모함을 당함")
	match id:
		"go":
			replace_lord(game, r["city"], o["id"] if alive else "")
			if randf() < 0.2 + g["loy"] / 400.0 + g["fame"] / 400.0 + g["s"][4] / 400.0:
				_expose(game, g, o)
				return "도읍에 가 보니 %s의 모함이었다. 왕 앞에서 결백을 밝혔지만 %s은(는) 이미 남의 손에 넘어갔다. 외직을 청하면 다시 성을 맡을 수 있다." % [o["name"], city]
			return _fall(game, g, "도읍에 가 보니 %s의 모함이었다. 왕은 해명을 듣지 않았고" % o["name"], city)
		"plead":
			var p := clampf(0.35 + g["s"][2] / 300.0 + g["infl"] / 400.0 + g["fame"] / 500.0 - o["s"][2] / 400.0 + Party.my_share(game, g["id"]) * 0.3, 0.1, 0.9)
			if randf() < p:
				_expose(game, g, o)
				g["loy"] = mini(100, g["loy"] + 5)
				return "왕이 글을 읽고 의심을 풀었다. %s은(는) 벌을 받았고, 그대는 %s에 남았다." % [o["name"], city]
			replace_lord(game, r["city"], o["id"] if alive else "")
			return _fall(game, g, "왕은 글을 믿지 않았고", city)
	if randf() < clampf(0.7 - g["loy"] / 250.0, 0.2, 0.7):
		replace_lord(game, r["city"], o["id"] if alive else "")
		return _fall(game, g, "부름에 응하지 않자 왕의 의심이 굳어졌고", city)
	g["loy"] = maxi(0, g["loy"] - 5)
	return "부름에 응하지 않았다. 다행히 왕은 더 묻지 않았지만 사이가 서먹해졌다."

static func _expose(game, g: Dictionary, o: Dictionary) -> void:
	o["infl"] = maxi(0, o["infl"] - 20)
	o["off"] = maxi(1, o["off"] - 1)
	g["fame"] += 8
	game.add_chron("%s, %s의 모함을 벗다." % [g["name"], o["name"]], "turn")

## 모함에 져서 성과 벼슬을 잃는다 (성은 부르는 쪽에서 이미 넘겼다)
static func _fall(game, g: Dictionary, why: String, city: String) -> String:
	g["off"] = maxi(1, g["off"] - 1)
	g["infl"] = maxi(0, g["infl"] - 10)
	g["loy"] = maxi(0, g["loy"] - 10)
	g["merit"] /= 2
	game.add_chron("%s, 모함으로 %s의 성주 자리를 잃다." % [g["name"], city], "fork")
	return "%s, 그대는 %s을(를) 잃고 도읍에서 %s(으)로 낮춰졌다." % [why, city, Offices.court_post(g["f"], Offices.track(g), g["off"], game.year())]


# ───────────── 외직 청하기 ─────────────
## 도읍의 벼슬아치가 성주로 나갈 수 있는가
static func can_ask_city(game, g: Dictionary) -> bool:
	return g["st"] == "act" and not Travel.on(g) and g["off"] >= 2 and not game.hero_is_ruler() and g["c"] == game.capital(g["f"]) and game.cities_of(g["f"]).size() > 1

## 외직을 청한다. 받아들여지면 다스리는 솜씨가 가장 모자란 성을 맡고, 도읍의 자리는 명예 관등으로 바뀐다.
static func ask_city(game, g: Dictionary) -> String:
	if randf() > 0.4 + g["fame"] / 300.0 + g["infl"] / 300.0:
		return "외직을 청했지만 왕이 허락하지 않았다."
	var cap: String = game.capital(g["f"])
	var best := ""
	var low := 9999
	for c in game.cities_of(g["f"]):
		if c["id"] == cap:
			continue
		var gov: String = game.governor(c["id"])
		var sc: int = 0 if gov == "" else game.people[gov]["s"][0] + game.people[gov]["s"][3]
		if sc < low:
			low = sc
			best = c["id"]
	if g["off"] >= 3:
		_to_honor(g)
	replace_lord(game, best, g["id"])
	game.add_chron(Offices.josa("%s, 외직을 청해 %s이(가) 되다." % [g["name"], Offices.post(game, g)]), "turn")
	return Offices.josa("왕이 허락해 %s이(가) 되었다." % Offices.label(game, g))
