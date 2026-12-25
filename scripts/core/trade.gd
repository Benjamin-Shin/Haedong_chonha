class_name Trade
extends RefCounted
## 교역로와 상단. 교역 조약(Pacts "trade")을 맺은 나라와 성에서 성으로 길을 열어 두면 해마다 봄에 저절로 벌어 온다.
## 설명은 docs/trade.md, 값과 물건은 data/world/trade.json.
## Game.trade = {routes: [{from, to, f: 상대 나라, want: 받아 올 것, grain: 군량도 싣는가, lost: 올해 끊긴 계절, cut: 다시 이어지는 계절, why, made}],
##   off: {나라: true} 플레이어가 길을 모두 닫은 나라, arms: 말과 쇠를 들여온 길의 수, last: 지난봄의 결과}

const FILE := "res://data/world/trade.json"
const OPEN_COST := 200       # 교역로 하나를 여는 금
const SEAT := 300            # 상업 이만큼에 한 자리
const PER_LAND := 2          # 한 나라와 열 수 있는 길
const SECOND := 0.7          # 같은 나라와 연 둘째 길의 벌이
const CAP := 0.25            # 다 합쳐 나라의 한 해 금 수입의 이만큼까지
const FOOD_FOR := 4.0        # 금 1 대신 받는 군량
const GRAIN := 2000          # 군량도 실을 때 한 해에 파는 양
const GRAIN_PRICE := 8.0     # 금 1을 받는 군량. 흉년인 나라에서는 절반만 주고도 받는다
const LORD_SHARE := 0.25     # 성주의 성에서 떠난 길은 이만큼이 성 창고로 간다
const GUARD := 5000          # 떠나는 항구에 병사가 이만큼 있으면 해적이 노리지 않는다
const PIRATE := 0.02
const STORM := 0.06          # 가을마다 바닷길 하나가 풍랑을 만날 몫

static var _d: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _d


static func fresh() -> Dictionary:
	return {"routes": [], "off": {}, "arms": 0, "last": {}}


static func want_def(k: String) -> Dictionary:
	return data()["wants"].filter(func(w): return w["id"] == k)[0]


# ───────────── 땅과 물건 ─────────────
static func land(cid: String) -> Dictionary:
	var c: Dictionary = GameData.city_def(cid)
	for l in data()["lands"]:
		var b: Array = l["box"]
		if c["lon"] >= b[0] and c["lon"] <= b[2] and c["lat"] >= b[1] and c["lat"] <= b[3]:
			return l
	return data()["lands"][-1]


## 이 성에서 지금 나는 물건의 이름
static func goods(game, cid: String) -> Array:
	var y: int = game.year()
	return land(cid)["goods"].filter(func(g): return y >= g["from"] and y <= g["to"]).map(func(g): return g["name"])


## 떠나는 성에서 실어 보내는 물건 둘: 받는 쪽에서 나지 않는 것부터
static func cargo(game, from: String, to: String) -> Array:
	var theirs := goods(game, to)
	var ours := goods(game, from)
	var out: Array = ours.filter(func(g): return not g in theirs)
	return (out if not out.is_empty() else ours).slice(0, 2)


static func hub(game, cid: String) -> bool:
	var r: Dictionary = GameData.rule("sea_trade")
	if r.get("hubs", {}).has(cid) and game.year() >= int(r.get("from", 0)):
		return true
	return GameData.era_id == "four_kingdoms" and data()["hubs"].any(func(h): return h["city"] == cid and game.year() >= h["from"] and game.year() <= h["to"])


static func _far(a: String, b: String) -> float:
	var x: Dictionary = GameData.city_def(a)
	var y: Dictionary = GameData.city_def(b)
	return Vector2(x["lon"], x["lat"]).distance_to(Vector2(y["lon"], y["lat"]))


static func by_sea(a: String, b: String) -> bool:
	return not b in GameData.adj[a] or GameData.sea.has(a + "|" + b)


# ───────────── 자리와 길 ─────────────
## 이 성에서 이 나라로 떠날 때 닿는 성. 없으면 ""
static func landing(game, from: String, f: String) -> String:
	var best := ""
	var score := -1.0
	for c in game.cities_of(f):
		var id: String = c["id"]
		if not (id in GameData.adj[from] or (Woes.coastal(from) and Woes.coastal(id))):
			continue
		var s: float = c["comm"] / (1.0 + _far(from, id) / 8.0)
		if s > score:
			score = s
			best = id
	return best


## 이 성이 품을 수 있는 교역로의 수. 항구나 국경의 성만 품는다.
static func seats(game, c: Dictionary) -> int:
	if not (Woes.coastal(c["id"]) or game.neighbors(c["id"]).any(func(o): return o["f"] != c["f"])):
		return 0
	var n := int(c["comm"] / SEAT) + (1 if hub(game, c["id"]) else 0)
	return n + int(Tech.k(game, c["f"], "seat")) if n > 0 else 0


static func used(game, cid: String) -> int:
	return game.trade["routes"].filter(func(r): return r["from"] == cid).size()


## 새 길을 떠나보낼 수 있는 성들. 자리가 하나도 없는 작은 나라는 상업이 가장 큰 성에 한 자리를 준다.
static func ports(game, f: String = "") -> Array:
	var mine: Array = game.cities_of(game.player)
	var out: Array = mine.filter(func(c): return seats(game, c) > used(game, c["id"]))
	if out.is_empty() and mine.all(func(c): return seats(game, c) == 0) and game.trade["routes"].is_empty():
		out = mine.filter(func(c): return Woes.coastal(c["id"]) or game.neighbors(c["id"]).any(func(o): return o["f"] != c["f"]))
		out.sort_custom(func(a, b): return a["comm"] > b["comm"])
		if f != "":
			out = out.filter(func(c): return landing(game, c["id"], f) != "")
		out = out.slice(0, 1)
	if f != "":
		out = out.filter(func(c): return landing(game, c["id"], f) != "" and not game.trade["routes"].any(func(r): return r["from"] == c["id"] and r["f"] == f))
	out.sort_custom(func(a, b): return a["comm"] > b["comm"])
	return out


## 교역 조약을 맺은 나라들
static func partners(game) -> Array:
	return GameData.faction_ids().filter(func(f): return f != game.player and game.facs[f]["alive"] and Pacts.has(game, game.player, f, "trade"))


static func with(game, f: String) -> Array:
	return game.trade["routes"].filter(func(r): return r["f"] == f)


## 길을 열 수 없는 까닭. 열 수 있으면 ""
static func block(game, f: String) -> String:
	if not Pacts.has(game, game.player, f, "trade"):
		return "교역 약속이 없습니다. 「외교」에서 먼저 맺어야 합니다."
	if with(game, f).size() >= PER_LAND:
		return "한 나라와는 길을 둘까지만 엽니다."
	if ports(game, f).is_empty():
		return "떠나보낼 자리가 없습니다. 항구나 국경에 있는 성의 상업 %d마다 한 자리가 생깁니다." % SEAT
	return ""


static func open(game, from: String, f: String, want: String = "gold", free: bool = false) -> Dictionary:
	var to := landing(game, from, f)
	if to == "" or (not free and game.facs[game.player]["gold"] < OPEN_COST):
		return {}
	if not free:
		game.facs[game.player]["gold"] -= OPEN_COST
	var r := {"from": from, "to": to, "f": f, "want": want, "grain": false, "lost": 0, "cut": 0, "why": "", "made": 0, "since": game.t}
	game.trade["routes"].append(r)
	game.trade["off"].erase(f)
	game.add_log("%s에서 %s의 %s(으)로 가는 교역로가 열렸다." % [game.cities[from]["name"], game.fname(f), game.cities[to]["name"]], "good")
	return r


static func close(game, r: Dictionary) -> void:
	game.trade["routes"].erase(r)
	if with(game, r["f"]).is_empty():
		game.trade["off"][r["f"]] = true


## 플레이어가 이 길을 정할 수 있는가: 나라를 명령하거나, 떠나는 성의 성주다
static func mine(game, r: Dictionary) -> bool:
	var own: Dictionary = game.fief()
	return game.commands_nation() or (not own.is_empty() and own["id"] == r["from"])


# ───────────── 벌이 ─────────────
## 나라가 한 해에 거두는 금 (교역을 뺀 것)
static func yearly(game, f: String) -> int:
	var n := 0
	for c in game.cities_of(f):
		var i: Dictionary = game.city_income(c)
		n += i["market"] * 4 + i["tax"]
	return n


## 한 해를 온전히 다닌 길의 벌이를 금으로 친 값. 다 합친 상한은 worths가 맞춘다.
static func _raw(game, r: Dictionary) -> float:
	var both: float = game.cities[r["from"]]["comm"] + game.cities[r["to"]]["comm"]
	var v := 300.0 + 200.0 * clampf(both / 1200.0, 0.0, 1.0)
	if hub(game, r["from"]) or hub(game, r["to"]):
		v *= 1.1
	if with(game, r["f"]).find(r) > 0:
		v *= SECOND
	for l in data()["laws"]:      # 역사 속 제한 (일본이 발해 사신의 횟수를 줄인 일)
		if game.facts.has(l["fact"]) and [game.player, r["f"]] in [[l["a"], l["b"]], [l["b"], l["a"]]]:
			v *= l["k"]
	return v * (1.0 + Tech.k(game, game.player, "trade")) * Difficulty.v(game, "purse", "income")


## 길마다 한 해의 벌이(금으로 친 값). 다 합쳐 나라 수입의 4분의 1을 넘지 않게 고루 줄인다.
static func worths(game) -> Array:
	var rs: Array = game.trade["routes"]
	var raw: Array = rs.map(func(r): return _raw(game, r))
	var sum: float = raw.reduce(func(s, v): return s + v, 0.0)
	var k := minf(1.0, yearly(game, game.player) * CAP / maxf(1.0, sum))
	return raw.map(func(v): return v * k)


## 이미 상한에 닿아 길을 더 열어도 벌이가 늘지 않는가
static func full(game) -> bool:
	return game.trade["routes"].reduce(func(s, r): return s + _raw(game, r), 0.0) >= yearly(game, game.player) * CAP and not game.trade["routes"].is_empty()


static func best_at(r: Dictionary) -> bool:
	return land(r["to"])["best"] == r["want"]


## 이 길이 올봄에 가져올 것: {gold, food, dev, loy, arms}. share는 한 해 가운데 이어진 몫.
static func yield_of(r: Dictionary, v: float, share: float) -> Dictionary:
	var out := {"gold": 0, "food": 0, "dev": 0, "loy": 0, "arms": 0}
	var x := v * share * (1.2 if best_at(r) else 1.0)
	match r["want"]:
		"gold": out["gold"] = roundi(x)
		"food": out["food"] = roundi(x * FOOD_FOR)
		"arms": out["arms"] = 1 if share >= 0.5 else 0
		"books": out["dev"] = roundi(x / 40.0)
		"silk": out["loy"] = roundi(x / 80.0)
	return out


## 들어올 것을 적는 말. shown이면 고른 언어로 (기록에 남길 때는 한국어 그대로)
static func yield_text(y: Dictionary, shown: bool = false) -> String:
	var a: Array = []
	if y["gold"] > 0: a.append("금 %d" % y["gold"])
	if y["food"] > 0: a.append("군량 %d" % y["food"])
	if y["arms"] > 0: a.append("징병 값 -%d%%" % (15 * mini(2, y["arms"])))
	if y["dev"] > 0: a.append("농업과 상업 +%d" % y["dev"])
	if y["loy"] > 0: a.append("민심 +%d" % y["loy"])
	return ", ".join(a.map(func(x): return I18n.t(x) if shown else x)) if not a.is_empty() else "없음"


## 말과 쇠가 덜어 주는 몫 (0, 0.15, 0.3)
static func arms(game, f: String) -> float:
	return minf(2.0, float(game.trade.get("arms", 0))) * 0.15 if f == game.player else 0.0


# ───────────── 계절마다 ─────────────
static func season(game) -> void:
	if game.over or not game.facs[game.player]["alive"]:
		return
	_check(game)
	if game.season() == 0:
		_spring(game)
	_auto(game)
	_trouble(game)


## 약속이 끝났거나 성을 잃은 길을 치우고, 닿는 성이 바뀐 길을 옮긴다.
static func _check(game) -> void:
	for r in game.trade["routes"].duplicate():
		var from: Dictionary = game.cities[r["from"]]
		var why := ""
		if not game.facs[r["f"]]["alive"] or not Pacts.has(game, game.player, r["f"], "trade"):
			why = "교역 약속이 없어져"
		elif from["f"] != game.player:
			why = "떠나는 성을 잃어"
		elif game.cities[r["to"]]["f"] != r["f"]:
			var to := landing(game, r["from"], r["f"])
			if to == "":
				why = "닿을 성이 없어져"
			else:
				r["to"] = to
		if why != "":
			game.trade["routes"].erase(r)
			game.add_log("%s %s에서 %s(으)로 가던 교역로가 끊겼다." % [why, from["name"], game.fname(r["f"])], "bad")


## 약속은 있는데 길이 없으면 하나를 저절로 연다 (플레이어가 닫은 나라는 빼고).
static func _auto(game) -> void:
	for f in partners(game):
		if game.trade["off"].has(f) or not with(game, f).is_empty():
			continue
		var from := ports(game, f)
		if not from.is_empty():
			open(game, from[0]["id"], f, "gold", true)
	if not game.commands_nation():
		var F: Dictionary = game.facs[game.player]
		var eat: int = game.cities_of(game.player).reduce(func(s, c): return s + game.city_income(c)["eat"], 0)
		for r in game.trade["routes"]:
			if not mine(game, r):
				r["want"] = "food" if F["food"] < eat * 3 else ("gold" if F["food"] > eat * 6 else r["want"])


## 끊긴 계절을 세고, 풍랑과 해적과 재해가 새로 길을 끊는다.
static func _trouble(game) -> void:
	for r in game.trade["routes"]:
		if int(r["cut"]) > game.t:
			r["lost"] = mini(4, int(r["lost"]) + 1)
			continue
		r["why"] = ""
		var n := 0
		var name: String = game.cities[r["from"]]["name"]
		for id in [r["from"], r["to"]]:
			var w: Dictionary = Woes.at_city(game, id)
			if game.cities[id].has("shut") or (not w.is_empty() and w["st"] == "on"):
				n = 2
				r["why"] = "재해"
		if n == 0 and game.phases.any(func(ph): return ph["target"] in [game.player, r["f"]]):
			n = 1
			r["why"] = "전쟁"
		if n == 0 and by_sea(r["from"], r["to"]):
			if game.season() == 2 and randf() < STORM * Tech.mul(game, game.player, "storm"):
				n = 1
				r["why"] = "풍랑"
			elif randf() < pirates(game, r):
				n = 2
				r["why"] = "해적"
		if n > 0:
			r["cut"] = game.t + n
			r["lost"] = mini(4, int(r["lost"]) + 1)
			game.add_log({"재해": "재해로 %s에서 %s(으)로 가는 교역로가 막혔다.", "전쟁": "전쟁으로 %s에서 %s(으)로 가는 교역로가 막혔다.",
				"풍랑": "%s에서 %s(으)로 가던 배가 풍랑을 만났다.", "해적": "%s에서 %s(으)로 가던 배가 해적에게 털렸다."}[r["why"]] % [name, game.fname(r["f"])], "bad")


## 이번 계절에 해적을 만날 몫. 떠나는 항구에 병사가 넉넉하면 노리지 않는다.
static func pirates(game, r: Dictionary) -> float:
	if game.cities[r["from"]]["tr"] >= GUARD:
		return 0.0
	for p in data()["pirates"]:
		if game.year() >= p["from"] and game.year() <= p["to"] and (not p.has("fact") or game.facts.has(p["fact"])):
			return p["rate"]
	return PIRATE


## 봄의 셈
static func _spring(game) -> void:
	var F: Dictionary = game.facs[game.player]
	var vs := worths(game)
	var sum := {"gold": 0, "food": 0, "dev": 0, "loy": 0, "arms": 0}
	var sold := 0
	for i in game.trade["routes"].size():
		var r: Dictionary = game.trade["routes"][i]
		var share: float = minf(4.0 - int(r["lost"]), game.t - int(r["since"])) / 4.0
		var y := yield_of(r, vs[i], share)
		var from: Dictionary = game.cities[r["from"]]
		if r.get("grain", false) and share > 0:
			var n := mini(roundi(GRAIN * share), maxi(0, F["food"] - spare(game)))
			var hungry: bool = Pacts.suffering(game, r["f"])
			F["food"] -= n
			sold += n
			y["gold"] += roundi(n / (GRAIN_PRICE / 2 if hungry else GRAIN_PRICE))
			if hungry and n >= GRAIN / 2:
				Pacts.move(game, game.player, r["f"], 4, "곡식 장사")
		for k in ["gold", "food"]:
			var to_lord: int = roundi(y[k] * LORD_SHARE) if from.has("store") else 0
			if to_lord > 0:
				from["store"][k] += to_lord
			F[k] += y[k] - to_lord
		game.facs[r["f"]]["gold"] += roundi(vs[i] * share / 2.0)
		if y["dev"] > 0:
			for id in {r["from"]: 1, game.capital(game.player): 1}:
				game.raise_dev(game.cities[id], "agri", y["dev"])
				game.raise_dev(game.cities[id], "comm", y["dev"])
		if y["loy"] > 0:
			var low: Array = game.cities_of(game.player)
			low.sort_custom(func(a, b): return a["loy"] < b["loy"])
			for c in low.slice(0, 3):
				c["loy"] = mini(100, c["loy"] + y["loy"])
			if F["ruler"] != "":
				game.people[F["ruler"]]["infl"] = mini(100, int(game.people[F["ruler"]].get("infl", 0)) + 2)
		r["made"] = y["gold"]
		r["lost"] = 0
		for k in sum:
			sum[k] += y[k]
	game.trade["arms"] = mini(2, sum["arms"])
	game.trade["last"] = sum.merged({"sold": sold, "n": vs.size()})
	if not vs.is_empty():
		var t := yield_text(sum)
		if t != "없음":
			game.add_log("교역로 %d곳에서 들어온 것: %s%s" % [vs.size(), t, " (군량 %d을(를) 팔았다)" % sold if sold > 0 else ""], "good")


## 팔지 않고 남겨 두는 군량: 병사가 한 해 먹을 몫
static func spare(game) -> int:
	return game.cities_of(game.player).reduce(func(s, c): return s + game.city_income(c)["eat"] * 4, 0)


## 역병이 번질 수 있는, 교역로로 이어진 성들
static func joined(game, cid: String) -> Array:
	var out: Array = []
	for r in game.trade["routes"]:
		if int(r["cut"]) > game.t:
			continue
		if r["from"] == cid: out.append(game.cities[r["to"]])
		elif r["to"] == cid: out.append(game.cities[r["from"]])
	return out


## 시대를 넘길 때: 이어진 나라와의 길만 잇는다. 성이 바뀌었으면 저절로 여는 길에 맡긴다.
static func carry(game, old: Dictionary, now_id: Callable) -> void:
	for r in old.get("routes", []):
		var f: String = now_id.call(r["f"])
		if f == "" or f == game.player or not game.cities.has(r["from"]) or not game.cities.has(r["to"]):
			continue
		if game.cities[r["from"]]["f"] == game.player and game.cities[r["to"]]["f"] == f and Pacts.has(game, game.player, f, "trade"):
			game.trade["routes"].append(r.merged({"f": f, "cut": 0, "lost": 0, "since": game.t - 4}, true))


# ───────────── 상단 ─────────────
## 상인 주인공이 한 계절에 다녀오는 장삿길. 밑천을 걸고, 멀고 귀할수록 많이 남고 많이 잃는다.
const CARGO := [
	{"id": "daily", "name": "날마다 쓰는 물건", "gain": 0.7, "risk": 0.5, "min": 0},
	{"id": "goods", "name": "산물", "gain": 1.0, "risk": 1.0, "min": 0},
	{"id": "rare", "name": "귀한 물건", "gain": 1.6, "risk": 1.8, "min": 200},
]
const STAKES := [100, 200, 400, 600]


## 갈 수 있는 곳 여덟까지: 이웃 성과, 바닷가라면 배로 닿는 항구. 싸우는 나라로는 못 간다.
static func trips(game) -> Array:
	var g: Dictionary = game.pv(game.people[game.hero])
	var from: String = g["c"]
	var home: String = game.cities[from]["f"]
	var out: Array = []
	for id in game.cities:
		if id == from or not (id in GameData.adj[from] or (Woes.coastal(from) and Woes.coastal(id) and _far(from, id) < 12.0)):
			continue
		var f: String = game.cities[id]["f"]
		if f != home and game.phases.any(func(ph): return [ph["attacker"], ph["target"]] in [[f, home], [home, f]]):
			continue
		out.append(id)
	out.sort_custom(func(a, b): return _pull(game, from, a) > _pull(game, from, b))
	return out.slice(0, 8)


static func _pull(game, from: String, to: String) -> float:
	return game.cities[to]["comm"] + _far(from, to) * 30.0


## {gain: 잘 되었을 때 남는 몫, risk: 잃을 몫, name}
static func trip(game, to: String, kind: Dictionary) -> Dictionary:
	var g: Dictionary = game.pv(game.people[game.hero])
	var from: String = g["c"]
	var far := _far(from, to)
	var f: String = game.cities[to]["f"]
	var home: String = game.cities[from]["f"]
	var abroad: bool = f != home
	var gain: float = 0.10 + minf(0.25, far * 0.025) + game.cities[to]["comm"] / 4000.0 + g["s"][3] / 1000.0 + (0.05 if hub(game, to) or hub(game, from) else 0.0)
	var risk: float = 0.03 + minf(0.12, far * 0.012)
	if by_sea(from, to):
		risk += 0.04 if game.season() == 2 else 0.01
	if abroad and not Pacts.has(game, home, f, "trade"):
		risk += 0.05
	var name: String = kind["name"]
	if kind["id"] == "goods":
		var c := cargo(game, from, to)
		name = c[0] if not c.is_empty() else name
		if land(from)["id"] == land(to)["id"]:
			gain *= 0.7
	return {"gain": gain * kind["gain"] * Difficulty.v(game, "purse", "income"), "risk": minf(0.45, risk * kind["risk"]), "name": name}


static func go(game, to: String, kind: Dictionary, stake: int) -> String:
	var g: Dictionary = game.pv(game.people[game.hero])
	if game.hero_ap <= 0 or g["gold"] < stake or stake < kind["min"]:
		return "이번 계절에는 떠날 수 없다."
	game.hero_ap -= 1
	var p := trip(game, to, kind)
	var there: Dictionary = game.cities[to]
	var msg := ""
	if randf() < p["risk"]:
		var lost := roundi(stake * randf_range(0.4, 1.0))
		g["gold"] -= lost
		var how: String = "풍랑을 만나" if by_sea(g["c"], to) else "도적을 만나"
		msg = "%s(으)로 가던 길에 %s 금 %d을(를) 잃었다." % [there["name"], how, lost]
	else:
		var won := roundi(stake * p["gain"] * randf_range(0.6, 1.4))
		g["gold"] += won
		g["fame"] += 2 if kind["id"] == "rare" else 1
		if stake >= 400:
			g["infl"] = mini(100, g["infl"] + 1)
		game.raise_dev(game.cities[g["c"]], "comm", 2)
		game.raise_dev(there, "comm", 2)
		msg = "%s에 %s을(를) 팔아 금 %d을(를) 남겼다." % [there["name"], p["name"], won]
	game.add_log(msg, "info")
	game.changed.emit()
	return Josa.fix(msg)
