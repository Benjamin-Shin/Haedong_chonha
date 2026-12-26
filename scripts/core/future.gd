class_name Future
extends RefCounted
## 미래(2030~2130)에만 있는 규칙: 세 가지 위기, 기술, 달 기지, 화성 도시, 통일(가상 역사에서는 동아시아 연합), 결산 점수.
## 회사와 가문은 corp.gd가 그대로 맡고, 여기 함수들은 Corp를 받아 c.fut에 담긴 상태를 고친다. 자료는 data/era_future/future.json, 설명은 docs/future.md.

const DIR := "res://data/era_future/"
const MOON_YEAR := 2050
const MARS_YEAR := 2075
const GROW := {"pop": 3.2, "ai": 3.0, "climate": 3.0}       # 해마다 커지는 위기 (2050년까지. 그 뒤는 절반)
const SLOW := {"pop": ["care", "long"], "ai": ["mind", "accord"], "climate": ["capture", "fusion", "tide"]}
const SLOW_BY := 1.0             # 기술 하나가 늦추는 크기
const PAIN := 40.0               # 위기가 이보다 높으면 해를 끼친다
const COLLAPSE := 85.0
const CRISIS_COST := 2.0
const MOON_COST := [14.0, 22.0, 32.0, 46.0]
const TOWN_YEAR := 2105         # 이해부터 달 기지를 네 단계(마을)까지 키운다
const MOON_SPREAD := 0.35        # 다른 자리를 하나 가질 때마다 기지 값이 비싸지는 몫
const MOON_PAY := 0.5            # 기지 한 단계가 계절마다 버는 돈 (scale의 몇 배)
const SHARE_INFL := 12
const SHIP_COST := 9.0
const SHIP_TIME := 3             # 화성까지 걸리는 계절
const SHIP_GAIN := 7.0
const CREW := 400
const WORK_COST := 4.0
const WORK_GAIN := 2.4
const CITY_PEOPLE := 10000       # 스스로 살아가는 도시의 사람 수
const FULL := 100.0
const UNION_NEED := [3, 3, 4, 4, 5]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "future.json"))
	return _data

## 이 세상(실제 역사 또는 가상 역사)에서 일어날 수 있는 미래의 사건
static func events(variant: String) -> Array:
	var world := "real" if variant == "" else variant
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "corp_events.json"))["events"].filter(func(e): return e.get("world", world) == world)

static func on(c: Corp) -> bool:
	return not c.fut.is_empty()

static func _of(list: String, id: String) -> Dictionary:
	for x in data()[list]:
		if x["id"] == id:
			return x
	return {}

static func tech_def(id: String) -> Dictionary:
	return _of("techs", id)

static func site_def(id: String) -> Dictionary:
	return _of("sites", id)

static func union_def(c: Corp) -> Dictionary:
	return data()["unions"]["unify" if c.variant == "" else "league"]


static func start(c: Corp, fame: float) -> void:
	c.fut = {"crisis": {}, "tech": {}, "done": [], "used": {}, "sites": {}, "first_moon": "", "fame": fame, "won": [], "mood": 45.0,
		"union": {"stage": 0, "pt": 0}, "mars": {"people": 0, "water": 0.0, "food": 0.0, "power": 0.0, "factory": 0.0, "ships": [], "sent": 0, "sent_at": -1}}
	for k in data()["crises"]:
		c.fut["crisis"][k["id"]] = float(k["start"])

## 저장을 읽은 뒤: 통일로 열린 도시를 지도에 다시 연다.
static func reopen(c: Corp) -> void:
	if on(c):
		for i in c.fut["union"]["stage"]:
			_open(c, i)

static func _open(c: Corp, i: int) -> void:
	var o: Dictionary = union_def(c)["stages"][i]["open"]
	for id in o:
		c.open_city(id, float(o[id][0]), bool(o[id][1]))

static func has(c: Corp, need: String) -> bool:
	match need:
		"":
			return true
		"moon":
			return on(c) and moon_levels(c, c.me) > 0
		"mars":
			return on(c) and c.fut["mars"]["people"] > 0
		"old":
			return c.year() - c.start_year >= 100
	return false

static func done(c: Corp, id: String) -> bool:
	return on(c) and id in c.fut["done"]

## 명성은 높을수록 천천히 오른다 (잃을 때는 그대로).
static func add_fame(c: Corp, v: float) -> void:
	if v > 0:
		v *= clampf(1.2 - c.fut["fame"] / 100.0, 0.2, 1.0)
	c.fut["fame"] = clampf(c.fut["fame"] + v, 0, 100)

## 한 계절에 한 번만 하는 일인지 (key마다)
static func used(c: Corp, key: String) -> bool:
	return int(c.fut["used"].get(key, -1)) == c.t

## 결재와 돈을 쓴다. 쓸 수 없으면 까닭을, 썼으면 ""를 돌려준다.
static func _spend(c: Corp, key: String, cost: float) -> String:
	if c.ap <= 0:
		return "이번 계절의 결재를 다 썼다."
	if used(c, key):
		return "이번 계절에 이미 한 일이다."
	if cost > c.means(c.firm()):
		return "돈이 모자란다. 필요한 돈 %s, 쓸 수 있는 돈 %s." % [Corp.money(cost), Corp.money(c.means(c.firm()))]
	c._spend_ap()
	c._pay(c.firm(), cost)
	c.fut["used"][key] = c.t
	return ""


# ───────────── 회사에 미치는 힘 ─────────────
static func demand(c: Corp, id: String) -> float:
	if not on(c):
		return 1.0
	var cr: Dictionary = c.fut["crisis"]
	var v: float = 1.0 - maxf(0, cr["ai"] - PAIN) / 100.0 * 0.12
	if id in _of("crises", "pop")["inds"]:
		v *= 1.0 - maxf(0, cr["pop"] - PAIN) / 100.0 * 0.25
	for k in cr:
		if cr[k] >= COLLAPSE:
			v *= 0.94
	return v * (1.0 + 0.02 * c.fut["union"]["stage"])

static func margin(c: Corp, f: Dictionary) -> float:
	if f["id"] != c.me or not on(c):
		return 0.0
	return 0.01 * (int(done(c, "mind")) + int(done(c, "fusion")) + int(done(c, "accord")))

## 의학이 늘려 준 수명 (죽을 확률을 셈할 때 나이에서 뺀다)
static func longer(c: Corp) -> float:
	return clampf((c.year() - 2000) * 0.06, 0, 6) + (5.0 if done(c, "long") else 0.0)

static func moon_income(c: Corp, fid: String) -> float:
	if not on(c):
		return 0.0
	var v := 0.0
	for id in c.fut["sites"]:
		var s: Dictionary = c.fut["sites"][id]
		if s["firm"] == fid:
			v += s["lv"] * (2.0 if id == "tranq" else 1.0)
	return v * MOON_PAY * c.scale()


# ───────────── 위기 ─────────────
static func relief(c: Corp) -> float:
	return 6.0 + c.chair_stat(c.firm(), 4) / 25.0

static func act_crisis(c: Corp, id: String) -> Dictionary:
	var why := _spend(c, "crisis_" + id, CRISIS_COST * c.scale())
	if why != "":
		return c._r(false, why)
	effect(c, "crisis", {id: -relief(c)})
	add_fame(c, 0.4)
	c.firm()["rep"] = minf(100, c.firm()["rep"] + 2)
	return c._r(true, "%s 위기를 %d(으)로 낮추었다." % [_of("crises", id)["name"], roundi(c.fut["crisis"][id])])

static func growth(c: Corp, id: String) -> float:
	var v: float = GROW[id] - SLOW_BY * SLOW[id].filter(func(x): return done(c, x)).size()
	return v * (1.0 if c.year() < 2050 else 0.5) * Difficulty.v(c, "crisis", "harm")

static func _crises(c: Corp) -> void:
	var cr: Dictionary = c.fut["crisis"]
	for id in cr:
		cr[id] = clampf(cr[id] + growth(c, id), 0, 100)
		if cr[id] >= COLLAPSE:
			add_fame(c, -1)
	for f in c.alive_firms():
		f["labor"] = clampf(f["labor"] - maxf(0, cr["pop"] - PAIN) / 20.0 - maxf(0, cr["ai"] - PAIN) / 10.0, 0, 100)
	if c.rng.randf() < maxf(0, cr["climate"] - PAIN) / 140.0 * Difficulty.v(c, "crisis", "rate"):
		effect(c, "flood", 0.12)
	if c.year() == 2050:
		var avg: float = (cr["pop"] + cr["ai"] + cr["climate"]) / 3.0
		var good := avg < 45.0
		add_fame(c, 15 if good else (5 if avg < 65.0 else 0))
		c._chron("2050년의 결산. 세 위기의 평균 %d." % roundi(avg), "turn")
		c.stories.append({"id": "future_2050", "title": "스무 해의 결산", "date": c.date_str(), "lines": [
			"인구 감소 %d, 일자리 %d, 기후 %d. 평균 %d입니다." % [roundi(cr["pop"]), roundi(cr["ai"]), roundi(cr["climate"]), roundi(avg)],
			"거리에 아이들이 돌아왔고 바다는 둑을 넘지 않았습니다. 사람들은 이 가문의 이름을 함께 기억합니다." if good else ("간신히 버텼습니다. 물결은 느려졌지만 멈추지 않았습니다." if avg < 65.0 else "세 물결이 한꺼번에 덮쳤습니다. 비어 가는 도시에서 사람들은 하늘을 올려다봅니다."),
			"이제 위기는 전보다 천천히 자랍니다. 달이 열렸습니다."]})


## 2100년의 중간 결산. 2101년 봄에 점수를 돌아보고 남은 30년을 연다.
static func century(c: Corp) -> void:
	var r := result(c)
	c._chron("2100년의 중간 결산. %d점, '%s'." % [r["sum"], r["title"]], "turn")
	c.stories.append({"id": "future_2100", "title": "세기를 넘어", "date": c.date_str(), "lines": [
		"2100년이 저물었습니다. 기술 %d, 영향력 %d, 가문 명성 %d. 모두 %d점입니다." % [r["scores"][0], r["scores"][1], r["scores"][2], r["sum"]],
		"%s의 꿈은 이미 이루었습니다. 이제 남은 것은 붉은 별입니다." % union_def(c)["name"] if "union" in c.fut["won"] else ("화성의 도시는 아직 지구의 손을 놓지 못했습니다." if c.fut["mars"]["people"] > 0 else "붉은 별에는 아직 우리 불빛이 없습니다."),
		"이야기는 %d년까지 이어집니다. 새 기술 넷이 차례로 열리고, %d년부터는 달 기지를 마을로 키울 수 있습니다." % [c.end_year, TOWN_YEAR]]})


# ───────────── 기술 ─────────────
## 연구할 수 없는 까닭. 할 수 있으면 "".
static func tech_block(c: Corp, id: String) -> String:
	var d := tech_def(id)
	if done(c, id):
		return "이미 끝냈다"
	if c.year() < int(d["from"]):
		return "%d년부터" % int(d["from"])
	for r in d["req"]:
		if not done(c, r):
			return "먼저 %s" % tech_def(r)["name"]
	return ""

static func tech_cost(c: Corp, id: String) -> float:
	return float(tech_def(id)["cost"]) * c.scale() * 0.5

## 연구 한 번에 나아가는 걸음
static func tech_step(c: Corp, id: String) -> float:
	var f := c.firm()
	var v: float = 0.7 + (c.chair_stat(f, 2) - 50) / 150.0
	var mine: Array = c.businesses(f)
	var hit: Array = tech_def(id)["inds"].filter(func(i): return i in mine)
	if not hit.is_empty():
		v += 0.35 + maxf(0, c.rel(f, hit[0]) - 1.0) * 0.5
	return v * (1.25 if perk(c, "far") else 1.0)

static func act_tech(c: Corp, id: String) -> Dictionary:
	var d := tech_def(id)
	var why := tech_block(c, id)
	if why != "":
		return c._r(false, "%s: %s." % [d["name"], why])
	why = _spend(c, "tech_" + id, tech_cost(c, id))
	if why != "":
		return c._r(false, why)
	var p: float = c.fut["tech"].get(id, 0.0) + tech_step(c, id)
	c.fut["tech"][id] = p
	if p < float(d["steps"]) - 0.01:
		return c._r(true, "%s 연구가 %d%%까지 나아갔다." % [d["name"], roundi(p / d["steps"] * 100)])
	c.fut["done"].append(id)
	add_fame(c, 2)
	c._chron("%s, '%s' 기술을 완성하다." % [c.firm()["name"], d["name"]], "turn")
	return c._r(true, "'%s' 기술을 완성했다! %s." % [d["name"], d["effect"]])


# ───────────── 달 ─────────────
static func moon_levels(c: Corp, fid: String) -> int:
	var n := 0
	for s in c.fut["sites"].values():
		if s["firm"] == fid:
			n += s["lv"]
	return n

## 이 자리가 돕는 것을 우리가 얻는가 (우리 자리이거나 함께 쓰는 자리)
static func perk(c: Corp, id: String) -> bool:
	var s: Dictionary = c.fut["sites"].get(id, {})
	return not s.is_empty() and (s["firm"] == c.me or s.get("share", false))

## 새 자리에는 한 해에 한 번만 내릴 수 있다. 그사이 다른 기업도 자리를 잡는다.
static func land_block(c: Corp, id: String) -> String:
	if not c.fut["sites"].has(id) and c.t < int(c.fut["used"].get("land", -99)) + 4:
		return "새 자리에는 한 해에 한 번만 내릴 수 있다"
	return ""

static func moon_block(c: Corp) -> String:
	if c.year() < MOON_YEAR:
		return "달 기지는 %d년부터 세울 수 있다" % MOON_YEAR
	if not done(c, "lander"):
		return "'달 착륙선' 기술이 있어야 한다"
	return ""

## 기지를 키울 수 있는 가장 높은 단계
static func moon_max(c: Corp) -> int:
	return MOON_COST.size() if c.year() >= TOWN_YEAR else MOON_COST.size() - 1

static func moon_cost(c: Corp, id: String, fid: String = "") -> float:
	var who := fid if fid != "" else c.me
	var other: int = c.fut["sites"].keys().filter(func(x): return x != id and c.fut["sites"][x]["firm"] == who).size()
	return MOON_COST[mini(c.fut["sites"].get(id, {"lv": 0})["lv"], MOON_COST.size() - 1)] * (1.0 + MOON_SPREAD * other) * c.scale()

static func act_moon(c: Corp, id: String) -> Dictionary:
	var why := moon_block(c)
	var s: Dictionary = c.fut["sites"].get(id, {})
	if why == "":
		why = land_block(c, id)
	if why == "" and not s.is_empty():
		if s["firm"] != c.me:
			why = "다른 기업의 자리다"
		elif s["lv"] >= moon_max(c):
			why = "기지가 이미 가장 크다" if c.year() >= TOWN_YEAR else "다음 단계는 %d년부터 키울 수 있다" % TOWN_YEAR
	if why != "":
		return c._r(false, why + ".")
	why = _spend(c, "moon_" + id, moon_cost(c, id))
	if why != "":
		return c._r(false, why)
	if s.is_empty():
		c.fut["used"]["land"] = c.t
	_settle(c, c.firm(), id)
	return c._r(true, "%s 기지를 %d단계로 키웠다." % [site_def(id)["name"], c.fut["sites"][id]["lv"]] if not s.is_empty() else "%s에 우리 기지를 세웠다." % site_def(id)["name"])

static func _settle(c: Corp, f: Dictionary, id: String) -> void:
	var nm: String = site_def(id)["name"]
	if c.fut["sites"].has(id):
		c.fut["sites"][id]["lv"] += 1
		return
	c.fut["sites"][id] = {"firm": f["id"], "lv": 1}
	var mine: bool = f["id"] == c.me
	c._chron("%s, 달의 %s에 기지를 세우다." % [f["name"], nm], "turn" if mine else "")
	c._log("%s이(가) 달의 %s에 기지를 세웠다." % [f["name"], nm], "good" if mine else "")
	if mine:
		add_fame(c, 3)
	if c.fut["first_moon"] == "":
		c.fut["first_moon"] = f["id"]
		add_fame(c, 10 if mine else 0)
		c.stories.append({"id": "future_moon", "title": "달의 첫 불빛", "date": c.date_str(), "lines": [
			"%s의 착륙선이 %s에 내려앉았습니다. 달의 밤에 처음으로 사람이 사는 불빛이 켜졌습니다." % [f["name"], nm],
			"우리 가문의 이름이 달의 첫 장부에 적혔습니다." if mine else "첫 자리는 빼앗겼습니다. 그러나 달은 넓고, 좋은 자리는 아직 남아 있습니다."]})

static func deal_cost(c: Corp, id: String) -> float:
	var v := 0.0
	for i in c.fut["sites"][id]["lv"]:
		v += MOON_COST[i]
	return v * 1.7 * c.scale()

static func deal_chance(c: Corp, id: String, buy: bool) -> float:
	var f := c.firm()
	var r := c.firm(c.fut["sites"][id]["firm"])
	var p: float = (0.2 if buy else 0.35) + (c.chair_stat(f, 3) - 60) / 200.0 + f["rep"] / 400.0
	p += 0.2 if c.in_laws(c.me, r["id"]) else 0.0
	p += 0.3 if r["distress"] > 0 else 0.0
	return clampf(p, 0.05, 0.9)

## 다른 기업의 자리를 함께 쓰자고 하거나(buy=false, 영향력을 쓴다) 사들인다.
static func act_deal(c: Corp, id: String, buy: bool) -> Dictionary:
	var why := moon_block(c)
	var f := c.firm()
	var s: Dictionary = c.fut["sites"].get(id, {})
	if why == "" and (s.is_empty() or s["firm"] == c.me):
		why = "흥정할 상대가 없다"
	if why == "" and not buy and s.get("share", false):
		why = "이미 함께 쓰고 있다"
	if why == "" and not buy and f["infl"] < SHARE_INFL:
		why = "영향력이 %d 있어야 한다" % SHARE_INFL
	if why == "" and buy and deal_cost(c, id) > c.means(f):
		why = "돈이 모자란다. %s이(가) 든다" % Corp.money(deal_cost(c, id))
	if why != "":
		return c._r(false, why + ".")
	why = _spend(c, "deal_" + id, 0.0)
	if why != "":
		return c._r(false, why)
	var r := c.firm(s["firm"])
	if not buy:
		f["infl"] -= SHARE_INFL
	if c.rng.randf() >= deal_chance(c, id, buy):
		return c._r(false, "%s이(가) 고개를 저었다." % r["name"])
	if buy:
		c._pay(f, deal_cost(c, id))
		r["cash"] += deal_cost(c, id)
		s["firm"] = c.me
		s.erase("share")
		c._chron("%s, %s의 달 기지 %s을(를) 사들이다." % [f["name"], r["name"], site_def(id)["name"]], "turn")
		return c._r(true, "%s 기지를 사들였다." % site_def(id)["name"])
	s["share"] = true
	add_fame(c, 2)
	c._chron("%s과(와) %s, 달의 %s을(를) 함께 쓰기로 하다." % [f["name"], r["name"], site_def(id)["name"]], "turn")
	return c._r(true, "%s을(를) %s과(와) 함께 쓰기로 했다." % [site_def(id)["name"], r["name"]])

static func _rival_moon(c: Corp) -> void:
	var sites: Dictionary = c.fut["sites"]
	# 무너진 기업의 자리는 다시 빈다
	for id in sites.keys():
		if not c.firm(sites[id]["firm"])["alive"]:
			sites.erase(id)
	if c.year() < MOON_YEAR:
		return
	for f in c.rivals():
		if c.rng.randf() >= 0.22:
			continue
		var own: Array = sites.keys().filter(func(id): return sites[id]["firm"] == f["id"] and sites[id]["lv"] < moon_max(c))
		var free: Array = data()["sites"].map(func(s): return s["id"]).filter(func(id): return not sites.has(id))
		var id: String = ""
		if not free.is_empty() and (own.is_empty() or c.rng.randf() < 0.3):
			id = c._pick(free)
		elif not own.is_empty():
			id = c._pick(own)
		if id != "" and moon_cost(c, id, f["id"]) * 0.5 < f["cash"]:
			f["cash"] -= moon_cost(c, id, f["id"]) * 0.5
			_settle(c, f, id)


# ───────────── 화성 ─────────────
## 두 별이 가까워지는 계절: 2075년 봄부터 스물여섯 달(8과 3분의 2계절)에 한 번
static func window(c: Corp) -> bool:
	return next_window(c) == 0

## 다음 창까지 남은 계절 수. 이번 계절이면 0
static func next_window(c: Corp) -> int:
	var s := (c.year() - MARS_YEAR) * 4 + c.season()
	var k := 0
	while k * 26 / 3 < s:
		k += 1
	return k * 26 / 3 - s

static func mars_block(c: Corp) -> String:
	if c.year() < MARS_YEAR:
		return "화성으로는 %d년부터 갈 수 있다" % MARS_YEAR
	if not done(c, "mars"):
		return "'화성 배' 기술이 있어야 한다"
	return ""

static func slots(c: Corp) -> int:
	return 3 + moon_levels(c, c.me) / 3 + (2 if done(c, "torch") else 0) + (3 if done(c, "yard") else 0)

static func slots_left(c: Corp) -> int:
	var m: Dictionary = c.fut["mars"]
	return slots(c) - (m["sent"] if m["sent_at"] == c.t else 0)

## 기술과 달의 자리가 살림 하나를 몇 배로 돕는가. ship이면 배로 보낼 때
static func boost(c: Corp, id: String, ship: bool) -> float:
	var v := 1.0
	var by: Dictionary = {"water": ["ice", "shack"], "food": ["soil", ""], "power": ["fusion", "peak"], "factory": ["forge", "storm"], "people": ["", "tube"]}
	if by[id][0] != "" and done(c, by[id][0]):
		v += 0.5
	if ship and by[id][1] != "" and perk(c, by[id][1]):
		v += 0.2
	return v

static func ship_load(c: Corp, id: String) -> float:
	return (CREW if id == "people" else SHIP_GAIN) * boost(c, id, true)

static func act_launch(c: Corp, id: String, n: int) -> Dictionary:
	var why := mars_block(c)
	if why == "" and not window(c):
		why = "지금은 화성이 너무 멀다. %d계절 뒤에 문이 열린다" % next_window(c)
	if why == "" and (n < 1 or n > slots_left(c)):
		why = "이번에 더 보낼 수 있는 배는 %d척이다" % slots_left(c)
	if why != "":
		return c._r(false, why + ".")
	why = _spend(c, "ship_" + id, SHIP_COST * c.scale() * n)
	if why != "":
		return c._r(false, why)
	var m: Dictionary = c.fut["mars"]
	m["sent"] = n + (m["sent"] if m["sent_at"] == c.t else 0)
	m["sent_at"] = c.t
	if m["ships"].is_empty() and m["people"] == 0:
		c._chron("%s의 배가 화성을 향해 떠나다." % c.firm()["name"], "turn")
	m["ships"].append({"kind": id, "load": ship_load(c, id) * n, "at": c.t + SHIP_TIME})
	return c._r(true, "%s을(를) 실은 배 %d척이 화성으로 떠났다. 세 계절 뒤에 닿는다." % [sys_name(id), n])

static func sys_name(id: String) -> String:
	return "사람" if id == "people" else _of("systems", id)["name"]

static func work_gain(c: Corp, id: String) -> float:
	var m: Dictionary = c.fut["mars"]
	return WORK_GAIN * (1.0 + m["factory"] / 100.0) * boost(c, id, false) * clampf(m["people"] / 1500.0, 0.3, 1.0)

static func act_work(c: Corp, id: String) -> Dictionary:
	var m: Dictionary = c.fut["mars"]
	if m["people"] <= 0:
		return c._r(false, "화성에 아직 사람이 없다.")
	if m[id] >= 130:
		return c._r(false, "%s은(는) 더 키울 수 없다." % sys_name(id))
	var why := _spend(c, "work_" + id, WORK_COST * c.scale())
	if why != "":
		return c._r(false, why)
	m[id] = minf(130, m[id] + work_gain(c, id))
	return c._r(true, "화성의 %s이(가) %d이(가) 되었다." % [sys_name(id), roundi(m[id])])

## 가장 낮은 살림
static func weakest(c: Corp) -> float:
	var m: Dictionary = c.fut["mars"]
	return minf(minf(m["water"], m["food"]), minf(m["power"], m["factory"]))

static func city_ready(c: Corp) -> bool:
	return weakest(c) >= FULL and c.fut["mars"]["people"] >= CITY_PEOPLE

static func _mars(c: Corp) -> void:
	var m: Dictionary = c.fut["mars"]
	for s in m["ships"].filter(func(x): return x["at"] <= c.t):
		var first: bool = s["kind"] == "people" and m["people"] == 0
		if s["kind"] == "people":
			m["people"] += int(s["load"])
		else:
			m[s["kind"]] = minf(130, m[s["kind"]] + s["load"])
		c._log("화성에 %s이(가) 닿았다." % sys_name(s["kind"]), "good")
		if first:
			add_fame(c, 10)
			c._chron("%s의 사람들, 화성에 내리다." % c.firm()["name"], "fork")
			c.stories.append({"id": "future_mars", "title": "붉은 땅의 첫 발자국", "date": c.date_str(), "lines": [
				"세 계절을 건너온 배의 문이 열렸습니다. 붉은 먼지 위에 발자국이 찍힙니다.",
				"이 사람들이 지구의 도움 없이 살게 되는 날, 그곳은 비로소 도시가 됩니다. 물·공기, 먹거리, 에너지, 공장이 모두 100이고 사람이 %d명을 넘어야 합니다." % CITY_PEOPLE]})
	m["ships"] = m["ships"].filter(func(x): return x["at"] > c.t)
	if c.season() != 0 or m["people"] <= 0:
		return
	# 해마다 낡고, 모자라면 떠나고, 넉넉하면 는다
	for s in ([] if done(c, "grove") else data()["systems"]):
		m[s["id"]] = maxf(0, m[s["id"]] * (1.0 - 0.03 * (1.0 - minf(1.0, m["factory"] / 200.0))))
	var room := int(weakest(c) * 100)
	if m["people"] > room:
		m["people"] = maxi(100, int(lerpf(m["people"], room, 0.3)))
		add_fame(c, -1)
		c._log("화성의 살림이 모자라 사람이 줄었다. 지금 살림으로는 %d명까지 산다." % room, "bad")
	elif done(c, "dome"):
		m["people"] = mini(maxi(room, m["people"]), int(m["people"] * (1.12 if done(c, "grove") else 1.07)) + 20)


# ───────────── 통일 또는 연합 ─────────────
static func union_stage(c: Corp) -> Dictionary:
	var i: int = c.fut["union"]["stage"]
	var st: Array = union_def(c)["stages"]
	return st[i] if i < st.size() else {}

static func union_block(c: Corp) -> String:
	var s := union_stage(c)
	if s.is_empty():
		return "이미 이루었다"
	if c.year() < int(s["from"]):
		return "%d년부터" % int(s["from"])
	if c.firm()["rep"] < s["rep"]:
		return "평판 %d이(가) 있어야 한다" % int(s["rep"])
	if c.firm()["infl"] < s["infl"]:
		return "영향력 %d이(가) 있어야 한다" % int(s["infl"])
	return ""

static func union_cost(c: Corp) -> float:
	return float(union_stage(c)["cost"]) * c.scale()

static func union_chance(c: Corp) -> float:
	var f := c.firm()
	return clampf(0.2 + f["infl"] / 250.0 + (c.chair_stat(f, 3) - 60) / 250.0 + (c.fut["mood"] - 50) / 150.0 - maxf(0, f["dirt"] - 25) / 100.0, 0.05, 0.9)

static func act_union(c: Corp) -> Dictionary:
	var why := union_block(c)
	if why != "":
		return c._r(false, why + ".")
	var s := union_stage(c)
	why = _spend(c, "union", union_cost(c))
	if why != "":
		return c._r(false, why)
	if c.rng.randf() >= union_chance(c):
		c.fut["mood"] = maxf(0, c.fut["mood"] - 3)
		return c._r(false, "'%s'의 이야기가 틀어졌다. 다시 만나자는 말만 남았다." % s["name"])
	var u: Dictionary = c.fut["union"]
	u["pt"] += 1
	if u["pt"] < UNION_NEED[u["stage"]]:
		return c._r(true, "'%s'이(가) 한 걸음 나아갔다 (%d/%d)." % [s["name"], u["pt"], UNION_NEED[u["stage"]]])
	_open(c, u["stage"])
	u["stage"] += 1
	u["pt"] = 0
	add_fame(c, 6)
	c._chron("%s의 길, '%s'을(를) 이루다." % [union_def(c)["name"], s["name"]], "fork")
	c.stories.append({"id": "future_union_%d" % u["stage"], "title": s["name"], "date": c.date_str(), "lines": s["done"]})
	if union_stage(c).is_empty():
		c.fut["won"].append("union")
		add_fame(c, 15)
		c.prompts.append({"kind": "union", "title": union_def(c)["win"], "text": "가문의 이름이 새 나라의 첫 장에 적혔습니다. 승리입니다.\n여기서 이야기를 마칠 수도 있고, %d년까지 화성을 향해 더 갈 수도 있습니다." % c.end_year,
			"options": ["여기서 마친다 · 승리로 결산한다", "화성까지 이어 간다 · 승리는 그대로 남는다"]})
	return c._r(true, "'%s'을(를) 이루었다!" % s["name"])

static func finish_union(c: Corp, i: int) -> String:
	if i == 0:
		c.over = "union"
	return ""


# ───────────── 계절과 사건 ─────────────
static func season(c: Corp) -> void:
	if not on(c):
		return
	if c.season() == 0:
		_crises(c)
		_rival_moon(c)
		if c.year() == 2101:
			century(c)
		c.fut["mood"] = clampf(c.fut["mood"] + (50 - c.fut["mood"]) * 0.2 + c.rng.randf_range(-14, 14), 0, 100)
	_mars(c)
	if city_ready(c):
		c.fut["won"].append("mars")
		add_fame(c, 25)
		c._chron("화성의 도시, 스스로 살아가기 시작하다.", "fork")
		c.stories.append({"id": "future_mars_city", "title": "스스로 살아가는 도시", "date": c.date_str(), "lines": [
			"지구에서 오는 배가 늦었습니다. 그런데 아무도 묻지 않았습니다. 물은 얼음골에서, 빵은 붉은 밭에서, 부품은 그곳의 공장에서 나왔습니다.",
			"화성의 아이들이 지구를 '할아버지의 별'이라고 부릅니다. %s이(가) 심은 도시가 스스로 살아가기 시작했습니다." % c.firm()["name"]]})
		c.over = "mars"

## 사건의 효과 가운데 미래에만 있는 것 (corp.gd _apply)
static func effect(c: Corp, k: String, v: Variant) -> void:
	if not on(c):
		return
	match k:
		"crisis":
			for id in v:
				c.fut["crisis"][id] = clampf(c.fut["crisis"][id] + v[id] * (Difficulty.v(c, "crisis", "harm") if v[id] > 0 else 1.0), 0, 100)
		"fame":
			add_fame(c, v)
		"mood":
			c.fut["mood"] = clampf(c.fut["mood"] + v, 0, 100)
		"mars":
			var m: Dictionary = c.fut["mars"]
			for id in v:
				m[id] = maxi(100, int(m["people"] + v[id])) if id == "people" else clampf(m[id] + v[id], 0, 130)
		"flood":
			# 바닷가 도시 하나의 공장이 부서진다
			var ports := c.open_cities().filter(func(x): return c.city_def(x)["port"] and c.alive_firms().any(func(f): return f["plants"].any(func(p): return p["city"] == x)))
			if ports.is_empty():
				return
			var city: String = c._pick(ports)
			c._log("큰물이 %s을(를) 덮쳤다." % c.city_def(city)["name"])
			c.storm([city], v, "큰물")


# ───────────── 결산 ─────────────
## 100점씩 세 가지 [기술, 영향력, 가문 명성]
static func scores(c: Corp) -> Array:
	var f := c.firm()
	var m: Dictionary = c.fut["mars"]
	var city := (minf(100, m["water"]) + minf(100, m["food"]) + minf(100, m["power"]) + minf(100, m["factory"])) / 400.0
	# 2100년 뒤에 열리는 기술은 열린 해부터 셈에 넣는다. 그전의 점수가 깎이지 않게 한다
	var open: int = data()["techs"].filter(func(x): return int(x["from"]) <= maxi(2100, c.year())).size()
	var tech: float = c.fut["done"].size() * 65.0 / open + clampf((c.rel_avg(f) - 0.6) / 0.9, 0, 1) * 20.0 + city * 15.0
	var infl: float = [35, 28, 21, 14, 8, 4][mini(c.rank(c.me), 6) - 1] + f["infl"] * 0.25 + minf(20, moon_levels(c, c.me) * 3.0) + c.fut["union"]["stage"] * 4.0
	var fame: float = c.fut["fame"] * 0.8 + f["rep"] * 0.2
	return [clampi(roundi(tech), 0, 100), clampi(roundi(infl), 0, 100), clampi(roundi(fame), 0, 100)]

static func result(c: Corp) -> Dictionary:
	var f := c.firm()
	var s := scores(c)
	var sum: int = s[0] + s[1] + s[2]
	var title := "조용히 이어진 가문"
	if "mars" in c.fut["won"]:
		title = "두 별에 뿌리내린 가문"
	elif "union" in c.fut["won"]:
		title = "나라를 이은 가문" if c.variant == "" else "바다를 이은 가문"
	elif sum >= 220:
		title = "별을 물려준 가문"
	elif sum >= 160:
		title = "세기를 이끈 가문"
	elif sum >= 100:
		title = "이름을 지킨 가문"
	return {"rank": c.rank(c.me), "of": c.alive_firms().size(), "value": c.value(f), "legacy": c.value(f) * f["stake"] / 100.0, "gen": c.gen, "title": title, "scores": s, "sum": sum}
