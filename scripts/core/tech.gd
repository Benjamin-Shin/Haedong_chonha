class_name Tech
extends RefCounted
## 기술: 시대마다 여섯 가지를 한 번에 하나씩 연구하거나, 가진 나라에게서 배워 온다. 설명은 docs/tech.md, 자료는 data/world/tech.json.
## Game.tech = {f: 플레이어의 나라, own: {기술: 얻은 해. 0이면 옛 시대부터 누구나 쓰던 것이라 따로 효과가 없다}, at: {기술: 퍼진 성들. 없으면 온 나라},
##   now: 연구하는 기술("" 없음), who: 맡은 사람, part: {기술: 쌓인 계절}, paid: {기술: true}, help: 주인공이 도운 횟수}
## 컴퓨터 나라는 연구하지 않고 역사의 해에 얻는다.

const FILE := "res://data/world/tech.json"
const ERAS := ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]
const COST := 300            # 연구를 시작할 때 나라 창고에서 나가는 금
const LATE := 25             # 플레이어가 역사보다 이만큼 늦으면 저절로 들어온다
const LEAD := 8              # 왕이 역사의 해보다 이만큼 먼저 연구를 시작한다
const EARLY := [[200, 4.0], [100, 3.0], [30, 2.0]]   # 역사보다 이만큼 이르면 이 배로 오래 걸린다
const LEARN := 2.0           # 교역이나 동맹, 혼인으로 배울 나라가 있을 때
const EXPERT := 2.0          # 그 기술의 역사 인물이 우리나라에 있을 때
const BOOKS := 0.15          # 책과 장인을 들여오는 교역로 하나마다 (둘까지)
const HELP := 0.4            # 주인공이 한 번 도울 때 쌓이는 계절
const LOCAL := ["harvest", "market", "drought", "flood", "typhoon", "plague", "loy", "fee", "winter"]   # 퍼진 성에서만 나는 효과
const NAMED := 4             # 기술자가 이만큼 도우면 이름을 남기고 벼슬을 얻는다
const MERIT := 12            # 맡은 사람이 얻는 공적
const ASK_WAIT := 4          # 연구를 건의한 뒤 다시 건의할 때까지의 계절

static var _d: Dictionary = {}
static var _by: Dictionary = {}
static var _by_fx: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		for x in _d["techs"]:
			_by[x["id"]] = x
			for k in x["fx"]:
				_by_fx[k] = _by_fx.get(k, []) + [x]
	return _d


static func fresh() -> Dictionary:
	return {"f": "", "own": {}, "at": {}, "now": "", "who": "", "part": {}, "paid": {}, "help": 0}


static func def(id: String) -> Dictionary:
	data()
	return _by[id]


static func of_era(era: String) -> Array:
	return data()["techs"].filter(func(x): return x["era"] == era)


static func _old(game, x: Dictionary) -> bool:
	return ERAS.find(x["era"]) < ERAS.find(game.era_id)


# ───────────── 누가 가졌는가 ─────────────
## 이 나라가 역사대로라면 이 기술을 얻는 해. 저절로 얻지 않으면 9999
static func due(x: Dictionary, f: String) -> int:
	if f in x.get("no", []):
		return 9999
	return maxi(1, int(x.get("have", {}).get(f, x["year"] if x.get("late", true) else 9999)))


static func has(game, f: String, id: String) -> bool:
	if f == game.tech["f"]:
		return game.tech["own"].has(id)
	var x := def(id)
	if ERAS.find(x["era"]) > ERAS.find(game.era_id):
		return false
	return due(x, f) <= game.year() or (not f in x.get("no", []) and game.year() >= int(x["year"]) - 10 and expert(game, x, f) != "")


## 이 나라에서 일하는, 그 기술의 역사 인물. 없으면 ""
static func expert(game, x: Dictionary, f: String) -> String:
	for id in x.get("who", []):
		if game.people.has(id) and game.people[id]["st"] == "act" and game.people[id]["f"] == f:
			return id
	return ""


## 플레이어의 나라가 정해지거나 바뀌었을 때, 지금까지의 역사로 가진 기술을 채운다.
static func settle(game) -> void:
	var T: Dictionary = fresh()
	T["f"] = game.player
	for x in data()["techs"]:
		if _old(game, x) or x["era"] == game.era_id:
			if due(x, game.player) <= game.year():
				T["own"][x["id"]] = 0 if _old(game, x) else due(x, game.player)
	game.tech = T


## 시대를 넘길 때: 스스로 가진 기술은 효과까지 그대로 이어지고, 쌓던 연구는 남는다.
static func carry(game, old: Dictionary) -> void:
	settle(game)
	for id in old.get("own", {}):
		game.tech["own"][id] = old["own"][id]
	game.tech["part"] = old.get("part", {}).duplicate()
	game.tech["paid"] = old.get("paid", {}).duplicate()


# ───────────── 효과 ─────────────
static func _on(game, x: Dictionary, f: String, cid: String) -> bool:
	if f != game.tech["f"]:
		return x["era"] == game.era_id and has(game, f, x["id"])
	var T: Dictionary = game.tech
	return int(T["own"].get(x["id"], 0)) != 0 and (cid == "" or not T["at"].has(x["id"]) or cid in T["at"][x["id"]])


## 더하는 효과의 합. cid를 주면 그 성에 퍼진 것만 센다.
static func k(game, f: String, key: String, cid: String = "") -> float:
	data()
	var s := 0.0
	for x in _by_fx.get(key, []):
		if _on(game, x, f, cid):
			s += float(x["fx"][key])
	return s + Goals.k(game, f, key)


## 곱하는 효과(재해의 피해, 풍랑)의 곱
static func mul(game, f: String, key: String, cid: String = "") -> float:
	data()
	var m := 1.0
	for x in _by_fx.get(key, []):
		if _on(game, x, f, cid):
			m *= float(x["fx"][key])
	return m * Goals.mul(game, f, key)


static func war(game, f: String) -> float:
	return k(game, f, "war") if f != "" and game.facs.has(f) else 0.0


# ───────────── 연구 ─────────────
## 플레이어가 손수 고르는가. 아니면 컴퓨터 왕이 역사의 해에 맞추어 고른다.
static func _by_hand(game) -> bool:
	return game.commands_nation() and not game.skipping


## 지금 연구할 수 있는 것: 이 시대까지의 기술 가운데 없는 것. 이 시대의 것이 앞선다.
static func open(game) -> Array:
	return data()["techs"].filter(func(x): return x["era"] == game.era_id and not has(game, game.player, x["id"]) and not game.player in x.get("no", []))


## 이 기술을 가르쳐 줄 나라: 교역, 동맹, 혼인으로 이어졌고 우리와 싸우지 않는 나라. 없으면 ""
static func teacher(game, id: String) -> String:
	var me: String = game.player
	for f in game.facs:
		if f == me or not game.facs[f]["alive"] or not has(game, f, id):
			continue
		if game.phases.any(func(ph): return [ph["attacker"], ph["target"]] in [[f, me], [me, f]]):
			continue
		if ["trade", "ally", "marriage"].any(func(p): return Pacts.has(game, me, f, p)):
			return f
	return ""


## 역사보다 이른 만큼 더 걸리는 배수
static func early(game, x: Dictionary) -> float:
	for e in EARLY:
		if int(x["year"]) - game.year() > e[0]:
			return e[1]
	return 1.0


## 맡을 만한 사람 여섯: 그 기술의 역사 인물, 그다음 지력이 높은 순
static func scholars(game, x: Dictionary) -> Array:
	var out: Array = game.gens_of(game.player).filter(func(g): return not Pacts.held(game, g))
	var star := expert(game, x, game.player)
	out.sort_custom(func(a, b): return a["s"][2] + (1000 if a["id"] == star else 0) > b["s"][2] + (1000 if b["id"] == star else 0))
	return out.slice(0, 6)


## 한 계절에 쌓이는 몫과 그 까닭 {v, rows: [[까닭, 배수]]}
static func speed(game, x: Dictionary, who: String) -> Dictionary:
	var iq: int = game.people[who]["s"][2] if game.people.has(who) else 40
	var rows: Array = [["맡은 사람의 지력 %d" % iq, 0.4 + iq * 0.008]]
	var star := expert(game, x, game.player)
	if star != "":
		rows.append(["%s의 솜씨" % game.people[star]["name"], EXPERT])
	var f := teacher(game, x["id"])
	if f != "":
		rows.append(["%s에게 배움" % game.fname(f), LEARN])
	var b := mini(2, game.trade["routes"].filter(func(r): return r["want"] == "books" and int(r["cut"]) <= game.t).size())
	if b > 0:
		rows.append(["책과 장인", 1.0 + BOOKS * b])
	var s := k(game, game.player, "study")
	if s > 0:
		rows.append(["인쇄", 1.0 + s])
	var e := early(game, x)
	if e > 1.0:
		rows.append(["아직 이른 기술", 1.0 / e])
	return {"v": rows.reduce(func(m, r): return m * r[1], 1.0), "rows": rows}


## 앞으로 걸릴 계절
static func left(game, x: Dictionary, who: String) -> int:
	return maxi(1, ceili((float(x["work"]) - float(game.tech["part"].get(x["id"], 0.0))) / speed(game, x, who)["v"]))


## 연구를 시작할 수 없는 까닭. 할 수 있으면 ""
static func block(game, id: String) -> String:
	if not open(game).any(func(x): return x["id"] == id):
		return "지금은 연구할 수 없습니다."
	if not game.tech["paid"].has(id) and game.facs[game.player]["gold"] < COST:
		return "나라 창고에 금 %d이(가) 있어야 시작합니다." % COST
	return ""


static func start(game, id: String, who: String) -> bool:
	if block(game, id) != "":
		return false
	var T: Dictionary = game.tech
	if not T["paid"].has(id):
		game.facs[game.player]["gold"] -= COST
		T["paid"][id] = true
	if T["now"] != id:
		T["help"] = 0
	T["now"] = id
	T["who"] = who
	game.add_log("%s이(가) %s 연구를 맡았다." % [game.people[who]["name"] if game.people.has(who) else "나라의 장인들", def(id)["name"]], "info")
	return true


# ───────────── 계절마다 ─────────────
static func season(game) -> void:
	if game.over or not game.facs.has(game.player):
		return
	var T: Dictionary = game.tech
	if T["f"] != game.player:
		settle(game)   # 섬기는 나라가 바뀌었다
		T = game.tech
	if game.season() == 0:
		_spring(game)
	elif game.season() == 3:
		for c in game.cities.values():
			if c["loy"] < 80:
				c["loy"] = mini(80, c["loy"] + int(k(game, c["f"], "winter", c["id"])))
	_come(game)
	if T["now"] == "" and not _by_hand(game):
		_king(game)
	if T["now"] == "":
		return
	var x := def(T["now"])
	_keeper(game, x)
	T["part"][x["id"]] = float(T["part"].get(x["id"], 0.0)) + float(speed(game, x, T["who"])["v"])
	if T["part"][x["id"]] >= float(x["work"]):
		gain(game, x["id"], "study")


## 봄: 익힌 기술이 이웃 성으로 퍼지고, 민심이 오르고, 드는 금을 낸다.
static func _spring(game) -> void:
	var T: Dictionary = game.tech
	for id in T["at"].keys():
		var at: Array = T["at"][id]
		var mine: Array = game.cities_of(game.player)
		var next: Array = mine.filter(func(c): return not c["id"] in at and game.neighbors(c["id"]).any(func(o): return o["id"] in at) and (c["comm"] >= 200 or randf() < 0.5))
		var rest: Array = mine.filter(func(c): return not c["id"] in at)
		if next.is_empty() and not rest.is_empty() and randf() < 0.5:
			rest.sort_custom(func(a, b): return a["comm"] > b["comm"])
			next = [rest[0]]   # 떨어진 땅에는 늦게 닿는다
		for c in next:
			at.append(c["id"])
		if rest.size() == next.size():
			T["at"].erase(id)
			game.add_log("%s이(가) 온 나라에 퍼졌다." % def(id)["name"], "good")
	for f in game.facs:
		if not game.facs[f]["alive"]:
			continue
		var fee := 0.0
		for c in game.cities_of(f):
			var up := int(k(game, f, "loy", c["id"]))
			if up > 0:
				c["loy"] = mini(100, c["loy"] + up)
			fee += k(game, f, "fee", c["id"])
		game.facs[f]["gold"] = maxi(0, game.facs[f]["gold"] - roundi(fee))


## 역사의 해가 되어 저절로 들어오는 기술. 플레이어가 나라를 명령하면 LATE년 늦고, 컴퓨터 왕이면 제때다.
static func _come(game) -> void:
	var wait := LATE if _by_hand(game) else 0
	for x in open(game):
		if due(x, game.player) + wait <= game.year():
			gain(game, x["id"], "late" if wait > 0 else "time")


## 컴퓨터 왕은 역사의 해가 가까운 것부터 연구시킨다.
static func _king(game) -> void:
	if game.facs[game.player]["gold"] < COST * 2:
		return
	var xs: Array = open(game).filter(func(x): return due(x, game.player) - LEAD <= game.year())
	if xs.is_empty():
		return
	xs.sort_custom(func(a, b): return due(a, game.player) < due(b, game.player))
	var who := scholars(game, xs[0]).filter(func(g): return g["id"] != game.hero)
	start(game, xs[0]["id"], who[0]["id"] if not who.is_empty() else "")


## 맡은 사람이 죽거나 떠나면 다른 사람이 잇는다.
static func _keeper(game, x: Dictionary) -> void:
	var T: Dictionary = game.tech
	if T["who"] != "" and game.people.has(T["who"]) and game.people[T["who"]]["st"] == "act" and game.people[T["who"]]["f"] == game.player:
		return
	var had: bool = T["who"] != ""
	var next := scholars(game, x)
	T["who"] = next[0]["id"] if not next.is_empty() else ""
	if had and T["who"] != "":
		game.add_log("%s 연구를 %s이(가) 이어 맡았다." % [x["name"], game.people[T["who"]]["name"]], "info")


## 기술을 얻는다. how: study 연구해서, late 늦게 저절로, time 역사의 해에
static func gain(game, id: String, how: String) -> void:
	var T: Dictionary = game.tech
	var x := def(id)
	T["own"][id] = game.year()
	var local: bool = x["fx"].keys().any(func(e): return e in LOCAL)
	if local:
		T["at"][id] = [game.capital(game.player)]
	T["part"].erase(id)
	T["paid"].erase(id)
	var mine: bool = T["now"] == id
	var who: String = T["who"] if mine else ""
	var help := int(T["help"]) if mine else 0
	if mine:
		T["now"] = ""
		T["who"] = ""
		T["help"] = 0
	var name: String = game.fname(game.player)
	if how != "study":
		game.add_log("%s이(가) 나라에 들어왔다. %s" % [x["name"], x["effect"]], "good")
		return
	if who != "":
		game._gain(game.people[who], MERIT, 10)
	game.add_log("%s을(를) 익혔다. %s" % [x["name"], x["effect"]], "good")
	var ahead: int = int(x["year"]) - game.year()
	game.add_chron("%s이(가) %s을(를) 익히다." % [name, x["name"]], "fiction" if absi(ahead) > 10 else "turn")
	if game.skipping:
		return
	var whom: String = game.people[who]["name"] if who != "" else "장인들"
	var lines: Array = [x["story"],
		("%s이(가) 마침내 %s 솜씨를 익혔다. 도읍에서 이웃 고을로 해마다 퍼져 나간다." if local else "%s이(가) 마침내 %s 솜씨를 익혔다.") % [whom, x["name"]], x["effect"]]
	if x.has("cost"):
		lines.append(x["cost"])
	var g: Dictionary = game.people.get(game.hero, {})
	if help >= NAMED and g.get("st", "") == "civ" and g["cls"] == "artisan":
		g["st"] = "act"; g["f"] = game.player; g["cls"] = "noble"; g["off"] = 1; g["loy"] = 80; g["trk"] = "civ"; g["bone"] = "평민 출신"
		g["fame"] = mini(999, g["fame"] + 20)
		game.add_chron("%s, %s의 공으로 %s의 벼슬을 얻다." % [g["name"], x["name"], name], "turn")
		lines.append("%s의 손이 닿지 않은 곳이 없었다. 왕이 그 이름을 듣고 벼슬을 내렸다." % g["name"])
	game.stories.append({"id": "tech_" + id, "art": ["tech_" + id, "tech_" + str(x["era"])], "title": x["name"], "date": game.date_str(),
		"lines": lines.map(func(s): return {"who": "", "name": "", "portrait": "", "text": s}), "fiction": absi(ahead) > 10, "bg": "", "outcome": ""})


# ───────────── 주인공이 돕는 일 ─────────────
## 주인공이 연구를 도울 수 있는가: 맡은 사람 본인, 또는 우리나라 성에 사는 기술자
static func can_help(game) -> bool:
	var g: Dictionary = game.people.get(game.hero, {})
	if g.is_empty() or game.tech["now"] == "" or game.tech["f"] != game.player:
		return false
	if g["st"] == "civ" and g["cls"] == "artisan":
		return game.cities.has(g["c"]) and game.cities[g["c"]]["f"] == game.player
	return g["st"] == "act" and game.tech["who"] == game.hero


static func help(game) -> String:
	var T: Dictionary = game.tech
	var x := def(T["now"])
	var g: Dictionary = game.pv(game.people[game.hero])
	T["help"] = int(T["help"]) + 1
	T["part"][x["id"]] = float(T["part"].get(x["id"], 0.0)) + HELP
	if g["st"] == "act":
		game._gain(g, 2, 1)
		return "%s 연구를 돌보았다. 공적 +2" % x["name"]
	g["gold"] += 20
	g["fame"] += 2
	return "%s 연구를 도와 금 20을 받았다. 명성 %d" % [x["name"], g["fame"]]


## 벼슬아치가 왕에게 연구를 건의할 처지인가
static func can_ask(game) -> bool:
	if game.mode != "clan" or game.over or not game.people.has(game.hero) or game.hero_is_ruler() or game.tech["f"] != game.player:
		return false
	var g: Dictionary = game.pv(game.people[game.hero])
	return g["st"] == "act" and not Travel.on(g) and g["off"] >= 1 and g["f"] == game.player and game.facs[g["f"]]["ruler"] != ""


static func ask_wait(game) -> int:
	return maxi(0, int(game.people[game.hero].get("tech_t", 0)) - game.t)


## 왕이 받아들일 가망(%)
static func ask_odds(game, id: String) -> int:
	var g: Dictionary = game.people[game.hero]
	if block(game, id) != "":
		return 0
	var p: float = 25 + g["off"] * 8 + g["infl"] * 0.1 + mini(50, g["merit"]) * 0.2 + Bonds.bond(game, game.facs[g["f"]]["ruler"], g["id"]) * 0.3
	p += (g["s"][2] - 60) * 0.4
	if game.tech["now"] != "":
		p -= 25   # 하던 연구를 멈추게 하는 일이다
	if early(game, def(id)) > 1.0:
		p -= 15
	return clampi(roundi(p), 5, 90)


## 건의를 올린다. 받아들여지면 주인공이 연구를 맡는다. 화면에 보일 글을 돌려준다.
static func ask(game, id: String) -> String:
	if not can_ask(game) or ask_wait(game) > 0:
		return ""
	var g: Dictionary = game.people[game.hero]
	var odds := ask_odds(game, id)
	g["tech_t"] = game.t + ASK_WAIT
	var x := def(id)
	var king: String = game.people[game.facs[g["f"]]["ruler"]]["name"]
	if odds <= 0 or randi_range(1, 100) > odds:
		var no := "%s 연구 건의가 받아들여지지 않았다." % x["name"]
		game.add_log(no, "info")
		return "%s: \"%s\"\n\n%s" % [king, ["뜻은 좋으나 지금은 때가 아니다.", "그런 재주가 나라에 무슨 보탬이 되겠는가.", "들었다. 다음에 다시 말하라."].pick_random(), no]
	start(game, id, game.hero)
	return "%s: \"%s\"\n\n%s" % [king, ["그대가 맡아 이루어 보라.", "과인도 궁금하던 일이다. 창고를 열겠다."].pick_random(), Josa.fix("%s이(가) %s 연구를 맡았다. 다 이루면 공적 %d을(를) 얻는다." % [g["name"], x["name"], MERIT])]
