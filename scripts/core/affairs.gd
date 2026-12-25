class_name Affairs
extends RefCounted
## 찾아오는 일: 계절마다 벼슬아치인 주인공에게 0~2가지 일이 오고, 일손(hero_ap) 하나를 들여 답을 고른다. 설명은 docs/affairs.md.
##
## 일의 목록은 data/world/affairs.json(어느 시대에나)과 data/<시대>/affairs.json(그 시대만)에 있다.
## 시대의 파일이 있는 시대에서만 돈다. 정무 보좌의 공적과 승진에 드는 햇수·큰일도 그때만 바뀐다.
## 저장하는 값은 game.affairs 하나다. cards(지금 놓인 일), seen(언제 왔나), picks(무엇을 골랐나), later(돌아올 뒤끝),
## scale(저울, -100 왼쪽 ~ 100 오른쪽), big(해낸 큰일의 수), since(지금 벼슬에 오른 계절)

const COUNT_P := [0.25, 0.45, 0.30]   # 한 계절에 오는 일의 수: 없음, 하나, 둘
const COOLDOWN := 20                  # 같은 일이 다시 오기까지의 계절
const BIG_P := 0.2                    # 큰일이 뽑힐 몫
const DUTY := [2, 4]                  # 한 계절의 첫 정무 보좌·출전·순찰이 주는 공적
const DUTY_MORE := 1                  # 같은 계절에 또 하면
const DUTY_LOY := [3, 1]              # 그때 머무는 성의 민심: 한 계절의 첫 번째, 두 번째부터
const YEARS := [2, 4, 5, 5]           # 벼슬 단계마다 머물러야 하는 햇수
const BIG_NEED := {2: 1, 3: 3}        # 대신, 재상에 오르기까지 해내야 하는 큰일
const LEAN := 40                      # 저울이 이만큼 기울면 그쪽 길이 열린다
const STATS := {"lead": 0, "war": 1, "int": 2, "pol": 3, "cha": 4}
const STAT_NAMES := ["통솔", "무력", "지력", "정치", "매력"]
## 답하지 않고 계절을 넘겼을 때 잃는 것
const MISS := {"king": {"king": -4}, "people": {"pop": -2}, "any": {"who": -4},
	"foe": {"house": -3}, "grudge": {"house": -2}, "kin": {"house": -6}, "friend": {"house": -3}, "suitor": {"house": -4}}
## 가문 사이의 일을 가져오는 자리 (Houses.callers)
const HOUSES := ["foe", "grudge", "kin", "friend", "suitor"]
const NEAR := 8                       # near가 붙은 일은 승진까지 남은 계절이 이보다 적을 때만 온다

static var _packs: Dictionary = {}


# ───────────── 자료 ─────────────
## 이 시대의 일 묶음. 시대의 파일이 없으면 {}
static func pack() -> Dictionary:
	# autoload의 이름을 바로 쓰면 이 스크립트에 기대는 court.gd까지 시험(--script)에서 읽히지 않는다
	var data: Node = Engine.get_main_loop().root.get_node("GameData")
	var era: String = data.era_id
	if not _packs.has(era):
		var path := "res://data/%s/affairs.json" % data.era_def(era)["dir"]
		var out := {}
		if FileAccess.file_exists(path):
			var a: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/affairs.json"))
			var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			out = {"scale": b["scale"], "cards": a["cards"] + b["cards"], "after": a["after"].merged(b["after"])}
			var pp := path.replace("affairs.json", "peril.json")
			if FileAccess.file_exists(pp):
				out["peril"] = JSON.parse_string(FileAccess.get_file_as_string(pp))
				out["cards"] += out["peril"]["cards"]
		_packs[era] = out
	return _packs[era]

static func def(id: String) -> Dictionary:
	for c in pack().get("cards", []):
		if c["id"] == id:
			return c
	return {}

## 이 판에서 도는가: 가문이나 인물로 놀고, 일 묶음이 있는 시대
static func on(game) -> bool:
	return game.mode != "nation" and game.hero != "" and not pack().is_empty()

## 지금 일을 받을 처지인가: 왕이 아닌 벼슬아치이고, 길 위나 붙잡힌 몸이 아니다
static func eligible(game) -> bool:
	if not on(game) or game.over or game.skipping or not game.people.has(game.hero) or game.hero_is_ruler():
		return false
	var g: Dictionary = game.people[game.hero]
	return g["st"] == "act" and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"] and game.cities.has(g["c"]) \
		and not Travel.on(g) and int(g.get("held_t", 0)) <= game.t


# ───────────── 상태 ─────────────
static func fresh() -> Dictionary:
	return {"hero": "", "cards": [], "seen": {}, "picks": {}, "later": [], "scale": 0, "big": 0, "off": 0, "since": 0, "duty_t": -1, "rung": 0, "path": ""}

## 불러온 값의 수를 정수로 되돌린다 (JSON은 모두 실수로 읽는다)
static func load_state(d: Dictionary) -> Dictionary:
	var out := fresh().merged(d, true)
	for k in ["scale", "big", "off", "since", "duty_t", "rung"]:
		out[k] = int(out[k])
	for k in ["seen", "picks"]:
		for id in out[k]:
			out[k][id] = int(out[k][id])
	for l in out["later"]:
		l["t"] = int(l["t"])
	return out

## 주인공이 바뀌었으면 새로 시작하고(저울은 절반을 물려받는다), 벼슬이 바뀌었으면 머문 햇수를 다시 센다.
static func sync(game) -> void:
	if not on(game) or not game.people.has(game.hero):
		return
	var g: Dictionary = game.pv(game.people[game.hero])
	var a: Dictionary = game.affairs
	if a["hero"] != game.hero:
		var lean: int = a["scale"] / 2 if a["hero"] != "" else 0
		a = fresh()
		a["hero"] = game.hero
		a["scale"] = lean
		a["big"] = BIG_NEED[2] if g["off"] >= 3 else 0
		a["off"] = int(g["off"])
		a["since"] = game.t
		game.affairs = a
	elif a["off"] != int(g["off"]):
		a["off"] = int(g["off"])
		a["rung"] = 0
		a["since"] = game.t


# ───────────── 승진 ─────────────
## 지금 벼슬(큰 단계)에 모두 머물러야 하는 계절 수
static func stay(game) -> int:
	return (YEARS[clampi(int(game.affairs["off"]), 0, 3)] - (1 if int(game.affairs["scale"]) <= -LEAN else 0)) * 4

## 그 가운데 남은 계절 수
static func wait_left(game) -> int:
	return maxi(0, int(game.affairs["since"]) + stay(game) - game.t)

static func big_left(game) -> int:
	return maxi(0, BIG_NEED.get(int(game.affairs["off"]), 0) - int(game.affairs["big"]))

## 공적 말고 다른 조건이 찼는가. 주인공이 아니거나 이 시대에 돌지 않으면 늘 참
static func may_rise(game, g: Dictionary) -> bool:
	if not on(game) or g["id"] != game.hero:
		return true
	sync(game)
	var fav := Ladder.favor(game, g)
	return wait_left(game) == 0 and big_left(game) == 0 and Ladder.next(game).is_empty() and (fav.is_empty() or fav[0] >= fav[1])

## 다음 벼슬까지 남은 것. 화면에 늘 보여 주는 목표다. 더 오를 데가 없으면 ""
static func goal(game) -> String:
	sync(game)
	var g: Dictionary = game.pv(game.people[game.hero])
	var off := int(g["off"])
	if g["st"] != "act" or off >= 4 or game.hero_is_ruler():
		return ""
	var nx := Ladder.next(game)
	if not nx.is_empty():
		return " · ".join(["공적 %d/%d" % [g["merit"], nx[1]]] + _years(nx[2]))
	var out: Array = ["공적 %d/%d" % [g["merit"], Court.next_merit(game, g)]]
	var fav := Ladder.favor(game, g)
	if not fav.is_empty():
		out.append("왕과 친밀도 %d/%d" % fav)
	if BIG_NEED.has(off):
		out.append("큰일 %d/%d" % [mini(int(game.affairs["big"]), BIG_NEED[off]), BIG_NEED[off]])
	return " · ".join(out + _years(wait_left(game)))

static func _years(w: int) -> Array:
	if w <= 0:
		return []
	return ["%d년 더 머물기" % ceili(w / 4.0) if w > 3 else "%d계절 더 머물기" % w]

## 목표가 가리키는 다음 자리의 이름
static func goal_name(game) -> String:
	var g: Dictionary = game.people[game.hero]
	var nx := Ladder.next(game)
	if not nx.is_empty():
		return nx[0]
	var i := Ladder.first(g["f"], int(game.affairs["off"]) + 1)
	return Ladder.system(g["f"])["rungs"][i]["name"] if i >= 0 else game.OFFICES[int(game.affairs["off"]) + 1]

## 정무 보좌와 출전·순찰이 주는 [공적, 머무는 성의 민심]. 민심은 어느 시대에서나, 공적은 일 묶음이 있는 시대에서만 되풀이하면 준다.
static func duty(game) -> Array:
	var first: bool = int(game.affairs["duty_t"]) != game.t
	game.affairs["duty_t"] = game.t
	var merit: int = randi_range(4, 9)
	if on(game):
		merit = randi_range(DUTY[0], DUTY[1]) if first else DUTY_MORE
	return [merit, DUTY_LOY[0] if first else DUTY_LOY[1]]

## 카드 밖에서 세운 큰 공 (이긴 싸움, 사신으로 맺은 약속)
static func deed(game, id: String) -> void:
	if on(game) and id == game.hero:
		sync(game)
		game.affairs["big"] = int(game.affairs["big"]) + 1


# ───────────── 계절 ─────────────
static func season(game) -> void:
	if not on(game):
		return
	sync(game)
	var a: Dictionary = game.affairs
	var left: Array = a["cards"].filter(func(c): return not c.get("done", false))
	for card in left:
		if eligible(game) and not def(card["id"]).has("path") and Peril.kind(card) == "":
			var fx: Dictionary = MISS.get(def(card["id"]).get("from", ""), MISS["any"])
			_apply(game, card, fx)
			game.add_log("「%s」의 일은 그대로 지나갔다. %s" % [def(card["id"])["title"], fx_text(game, card, fx)], "info")
	a["cards"] = []
	if game.season() == 0:
		a["scale"] = int(a["scale"]) * 95 / 100
	Ladder.season(game)
	Peril.season(game, left)
	if eligible(game):
		_fork(game)
		_returns(game)
		draw(game)

## 갈림길에 섰는데 아직 고르지 않았으면 그 일을 놓는다. 일손이 들지 않고, 고를 때까지 계절마다 남는다
static func _fork(game) -> void:
	var a: Dictionary = game.affairs
	if a["path"] != "" or not Ladder.reached(game, Ladder.FORK_AT):
		return
	for d in pack()["cards"]:
		if d.has("path") and d["trk"] == Offices.track(game.people[game.hero]):
			a["cards"].append({"id": d["id"], "who": "", "other": "", "city": _city(game, "cap")})

## 때가 된 뒤끝을 하나 겪는다. 놓인 카드에 글과 함께 남는다
static func _returns(game) -> void:
	var a: Dictionary = game.affairs
	for l in a["later"]:
		if int(l["t"]) > game.t:
			continue
		a["later"].erase(l)
		var d: Dictionary = pack()["after"].get(l["id"], {})
		if d.is_empty() or not game.cities.has(l["city"]):
			return
		var card := {"id": l["id"], "who": l["who"], "other": l["other"], "city": l["city"], "house": l.get("house", ""), "done": true, "after": true}
		card["result"] = fill(game, card, d["text"]) + "\n" + _apply(game, card, d["fx"])
		a["cards"].append(card)
		game.add_log(d["title"] + ": " + fill(game, card, d["text"]), "bad")
		return

## 새 일을 놓는다. 큰 재해나 사신, 왕의 부름이 답을 기다리면 하나까지만
static func draw(game, at_least := 0) -> void:
	if not eligible(game):
		return
	var r := randf()
	var n := 0 if r < COUNT_P[0] else (1 if r < COUNT_P[0] + COUNT_P[1] else 2)
	n = maxi(n, at_least)
	if not game.recall.is_empty() or not game.plot.is_empty() or not game.dip["ask"].is_empty() or game.woes.any(func(w): return w.get("ask", false)):
		n = mini(n, 1)
	for i in n:
		var ready: Array = _ready(game)
		if ready.is_empty():
			return
		var bigs: Array = ready.filter(func(x): return x[0].has("big"))
		var small: Array = ready.filter(func(x): return not x[0].has("big"))
		var from: Array = bigs if small.is_empty() or not bigs.is_empty() and randf() < BIG_P else small
		var x: Array = _weighted(from)
		game.affairs["seen"][x[0]["id"]] = game.t
		game.affairs["cards"].append(x[1])

static func _weighted(xs: Array) -> Array:
	var sum := 0.0
	for x in xs:
		sum += float(x[0].get("w", 1))
	var r := randf() * sum
	for x in xs:
		r -= float(x[0].get("w", 1))
		if r <= 0.0:
			return x
	return xs[-1]

## 지금 올 수 있는 일과 그 일에 나올 사람·성: [[일, 카드], ...]
static func _ready(game) -> Array:
	var a: Dictionary = game.affairs
	var g: Dictionary = game.pv(game.people[game.hero])
	var y: int = game.year()
	var cast := {}
	for role in ["patron", "rival", "senior", "junior", "peer"]:
		cast[role] = _person(game, role)
	var callers := Houses.callers(game)
	for role in HOUSES:
		cast[role] = callers.get(role, "")
	var mate := Houses.mate(game)
	var rung := Ladder.at(game, g)
	var out: Array = []
	for d in pack()["cards"]:
		if d.has("path") or d.has("peril"):
			continue
		var steps: Array = d.get("rung", [-1, 99])
		if rung < steps[0] or rung > steps[1] or d.has("on") and d["on"] != a["path"]:
			continue
		var years: Array = d.get("years", [0, 9999])
		var off: Array = d.get("off", [0, 4])
		var lean: Array = d.get("scale", [-100, 100])
		if y < years[0] or y > years[1] or g["off"] < off[0] or g["off"] > off[1] or a["scale"] < lean[0] or a["scale"] > lean[1]:
			continue
		if d.has("mood") and not Royal.fits(game, g["f"], d["mood"], d.get("topic", "")):
			continue
		if d.has("trk") and d["trk"] != Offices.track(g) or a["seen"].has(d["id"]) and game.t - a["seen"][d["id"]] < COOLDOWN:
			continue
		if a["cards"].any(func(c): return c["id"] == d["id"]):
			continue
		var card := {"id": d["id"], "who": cast.get(d["from"], ""), "other": cast.get(d.get("other", ""), ""), "city": _city(game, d.get("city", "here"))}
		if d["from"] in HOUSES and card["who"] != "":
			card["house"] = Houses.of(game, game.people[card["who"]])
		if d.has("mate"):
			card["mate"] = mate
			if mate == "":
				continue
		if d.has("goal") and not Goals.building(game):
			continue
		if d.has("near") and wait_left(game) > NEAR:
			continue
		if cast.has(d["from"]) and card["who"] == "" or d.has("other") and card["other"] == "":
			continue
		out.append([d, card])
	return out

## 그 자리에 맞는 사람. patron 우리 계파의 우두머리(없으면 윗사람), rival 다른 계파의 우두머리, senior 윗사람, junior 아랫사람, peer 비슷한 벼슬
static func _person(game, role: String) -> String:
	var me: Dictionary = game.people[game.hero]
	var mine := Party.leader_of(game, game.hero)
	if role == "patron" and mine != "" and mine != game.hero:
		return mine
	if role == "rival":
		var ls: Array = Party.parties(game, me["f"]).map(func(p): return p["lead"]).filter(func(l): return l != mine and l != game.hero)
		return ls.pick_random() if not ls.is_empty() else ""
	var ok: Array = game.gens_of(me["f"]).filter(func(o): return o["id"] != game.hero and o["st"] == "act" and game.facs[me["f"]]["ruler"] != o["id"] and o["clan"] != me["clan"])
	for o in ok:
		game.pv(o)
	match role:
		"patron", "senior": ok = ok.filter(func(o): return o["off"] >= maxi(2, me["off"]))
		"junior": ok = ok.filter(func(o): return o["off"] < me["off"] or o["off"] == 1)
		"peer": ok = ok.filter(func(o): return absi(o["off"] - me["off"]) <= 1)
	return ok.pick_random()["id"] if not ok.is_empty() else ""

static func _city(game, where: String) -> String:
	var me: Dictionary = game.people[game.hero]
	if where == "cap":
		return game.capital(me["f"])
	if where == "far":
		var cs: Array = game.cities_of(me["f"]).filter(func(c): return c["id"] != game.capital(me["f"]))
		if not cs.is_empty():
			return cs.pick_random()["id"]
	return me["c"]


# ───────────── 화면에 보일 글 ─────────────
static func _name(game, id: String) -> String:
	return game.people[id]["name"] if game.people.has(id) else ""

static func fill(game, card: Dictionary, text: String) -> String:
	# 위기의 카드는 마땅한 사람이 없어도 놓인다
	var named := func(id: String) -> String: return _name(game, id) if _name(game, id) != "" else "아는 이"
	return Josa.fix(text.format({"who": named.call(card["who"]), "other": named.call(card["other"]), "city": game.cities[card["city"]]["name"],
		"mate": _name(game, card.get("mate", "")), "house": Houses.name_of(game, card["house"]) if card.get("house", "") != "" else ""}))

static func title(card: Dictionary) -> String:
	return pack()["after"][card["id"]]["title"] if card.get("after", false) else def(card["id"])["title"]

static func is_big(card: Dictionary) -> bool:
	return not card.get("after", false) and def(card["id"]).has("big")

## 갈림길처럼 일손이 들지 않는 일인가
static func is_free(card: Dictionary) -> bool:
	return not card.get("after", false) and (def(card["id"]).has("path") or def(card["id"]).get("peril", "") == "trial")

## 누가 가져온 일인가
static func from(game, card: Dictionary) -> String:
	if card.get("after", false):
		return "지난 일의 뒤끝"
	match def(card["id"])["from"]:
		"peril": return def(card["id"])["by"]
		"king": return "왕의 명"
		"people": return "%s에서 온 소식" % game.cities[card["city"]]["name"]
		"patron": return "%s의 부탁" % _name(game, card["who"])
		"foe": return "맞수 가문 · %s" % Houses.name_of(game, card["house"])
		"grudge": return "원한이 있는 가문 · %s" % Houses.name_of(game, card["house"])
		"kin", "friend": return "가까운 가문 · %s" % Houses.name_of(game, card["house"])
		"suitor": return "혼담 · %s" % Houses.name_of(game, card["house"])
	return "%s의 일" % _name(game, card["who"])

## 카드 창의 글
static func body(game, card: Dictionary) -> String:
	var d := def(card["id"])
	var t := fill(game, card, d["text"])
	if d.get("peril", "") in ["omen", "trial"]:
		t = Peril.cause_text(game) + "\n\n" + t + "\n\n지금 혐의는 %d. 이대로면 판결은 「%s」이다." % [game.peril["heat"], Peril.outlook(game.peril["heat"])]
	if game.affairs["picks"].has(d["id"]):
		t += "\n\n지난번에는 「%s」 쪽을 골랐다." % fill(game, card, d["opts"][game.affairs["picks"][d["id"]]]["t"])
	return t

## 저울과 형편을 셈한 실제 값
static func real(game, card: Dictionary, fx: Dictionary) -> Dictionary:
	var out := fx.duplicate()
	if out.get("fame", 0) > 0 and int(game.affairs["scale"]) >= LEAN:
		out["fame"] = out["fame"] * 3 / 2
	if out.get("gold", 0) > 0:
		out["gold"] = roundi(out["gold"] * Difficulty.v(game, "purse", "income"))
	if out.has("patron") and Party.leader_of(game, game.hero) in ["", game.hero]:
		out.erase("patron")
	if card["who"] == "":
		out.erase("who")
	if card.get("house", "") == "":
		out.erase("house")
	if card["other"] == "":
		out.erase("other")
	return out

static func _part(game, card: Dictionary, k: String, v: int) -> String:
	match k:
		"merit": return "공적 %+d" % v
		"fame": return "명성 %+d" % v
		"gold": return "재산 금 %+d" % v
		"infl": return "영향력 %+d" % v
		"king": return "왕과 친밀도 %+d" % v
		"who": return "%s과(와) 친밀도 %+d" % [_name(game, card["who"]), v]
		"other": return "%s과(와) 친밀도 %+d" % [_name(game, card["other"]), v]
		"patron": return "%s과(와) 친밀도 %+d" % [_name(game, Party.leader_of(game, game.hero)), v]
		"pop": return "%s 민심 %+d" % [game.cities[card["city"]]["name"], v]
		"store": return "나라 창고 금 %+d" % v
		"army": return "나라 군량 %+d" % v
		"off": return "벼슬 %+d단계" % v
		"rung": return "벼슬 %+d칸" % v
		"big": return "큰일 %+d" % v
		"house": return "%s과(와) 집안 사이 %+d" % [Houses.name_of(game, card["house"]), v]
		"wed": return "%s의 혼인" % _name(game, card["mate"]) + " · " + "%s과(와) 집안 사이 %+d" % [Houses.name_of(game, card["house"]), Houses.wed_gain(game, card["house"])]
		"rise": return "%s의 공적 %+d" % [_name(game, card["who"]), v]
		"heat": return "혐의 %+d" % v
		"term": return "귀양살이 %+d계절" % v
		"clean": return "억울함 풀기 %+d" % v
		"goal": return "나라의 공사 %+d%%" % v
	return ""

## 얻고 잃는 것을 한 줄로. sign이 1이면 얻는 것만, -1이면 잃는 것만
static func fx_text(game, card: Dictionary, fx: Dictionary, sign := 0) -> String:
	var r := real(game, card, fx)
	var out: Array = []
	for k in r:
		# 혐의와 귀양살이는 줄어드는 것이 얻는 것이고, 다른 사람의 공적이 오르는 것은 우리에게는 잃는 것이다
		var good := signi(int(r[k])) * (-1 if k in ["heat", "term", "rise"] else 1)
		if k != "scale" and (sign == 0 or good == sign):
			out.append(Josa.fix(_part(game, card, k, int(r[k]))))
	return " · ".join(out)

static func chance(game, o: Dictionary) -> int:
	var t: Dictionary = o["try"]
	return clampi(roundi(t["base"] + (game.people[game.hero]["s"][STATS[t["s"]]] - 50) * 0.6), 10, 90)

static func option_text(game, card: Dictionary, o: Dictionary) -> String:
	# 앞말과 값을 따로 옮긴다. 한 줄로 두면 "잃는 것: 왕과 친밀도"가 사람 이름으로 읽힌다
	var row := func(head: String, fx: Dictionary, sign: int) -> String:
		var x := fx_text(game, card, fx, sign)
		return "" if x == "" else "\n%s: %s" % [I18n.t(head), I18n.t(x)]
	var t := fill(game, card, o["t"])
	t += row.call("얻는 것", o["fx"], 1) + row.call("잃는 것", o["fx"], -1)
	if o.has("try"):
		t += "\n잘될 가망 %d%% (%s)" % [chance(game, o), STAT_NAMES[STATS[o["try"]["s"]]]]
		t += row.call("잘되면", o["try"]["ok"]["fx"], 0) + row.call("안되면", o["try"]["no"]["fx"], 0)
	var lean: int = o["fx"].get("scale", 0)
	if lean != 0:
		t += "\n저울이 %s 쪽으로 기운다" % pack()["scale"]["left" if lean < 0 else "right"]
	if o.has("hint"):
		t += "\n" + o["hint"]
	if o.get("risk", false):
		t += "\n목숨을 건 답이다. 혐의가 %d 이상이면 처형될 수 있다" % Peril.DEATH_HEAT
	return t

## 재산이나 나라 창고, 군량이 모자라거나, 혼인할 사람이 그사이 짝을 찾았으면 고를 수 없다
static func can(game, o: Dictionary, card := {}) -> bool:
	var g: Dictionary = game.people[game.hero]
	if o["fx"].has("wed") and not Houses.singles(game).any(func(x): return x["id"] == card.get("mate", "")):
		return false
	var F: Dictionary = game.facs[g["f"]]
	return g["gold"] + mini(0, o["fx"].get("gold", 0)) >= 0 and F["gold"] + mini(0, o["fx"].get("store", 0)) >= 0 \
		and F["food"] + mini(0, o["fx"].get("army", 0)) >= 0

## 저울이 어디에 있는가
static func scale_text(game) -> String:
	var s: Dictionary = pack()["scale"]
	var v := int(game.affairs["scale"])
	if absi(v) < 5:
		return "저울: 어느 쪽도 아님"
	var side: String = s["left" if v < 0 else "right"]
	if absi(v) < LEAN:
		return "저울: %s 쪽 %d" % [side, absi(v)]
	return "저울: %s 쪽 %d (많이 기움)" % [side, absi(v)]


# ───────────── 답 ─────────────
## 일을 맡아 답을 고른다. 결과 글을 돌려주고, 할 수 없으면 "".
static func answer(game, card: Dictionary, i: int) -> String:
	if card.get("done", false) or not card in game.affairs["cards"] or (game.hero_ap <= 0 and not is_free(card)) or not Peril.can_take(game, card):
		return ""
	var d := def(card["id"])
	if i < 0 or i >= d["opts"].size() or not can(game, d["opts"][i], card):
		return ""
	var o: Dictionary = d["opts"][i]
	if o.has("path"):
		game.affairs["path"] = o["path"]
	elif not is_free(card):
		game.hero_ap -= 1
	game.affairs["picks"][d["id"]] = i
	var fx: Dictionary = o["fx"].duplicate()
	var text: String = o.get("r", "")
	if o.has("try"):
		var res: Dictionary = o["try"]["ok" if randi_range(1, 100) <= chance(game, o) else "no"]
		text = res["r"]
		for k in res["fx"]:
			fx[k] = fx.get(k, 0) + res["fx"][k]
	if o.has("later") and randf() < o["later"]["p"]:
		var l: Dictionary = o["later"]
		game.affairs["later"].append({"t": game.t + randi_range(l["in"][0], l["in"][1]), "id": l["id"], "who": card["who"], "other": card["other"], "city": card["city"], "house": card.get("house", "")})
	text = fill(game, card, text)
	card["done"] = true
	card["result"] = text + "\n" + _apply(game, card, fx)
	game.add_log("「%s」 %s" % [d["title"], text], "good")
	if fx.get("big", 0) > 0:
		game.add_chron("%s, 「%s」의 일을 해내다." % [_name(game, game.hero), d["title"]], "turn")
	if fx.get("off", 0) < 0:
		Posting.note(game, game.hero, text)
	for id in [card["who"], card["other"]]:
		if id != "":
			game.meet(id, "「%s」의 일" % d["title"])
	if d.has("peril"):
		var more := Josa.fix(Peril.answered(game, card, o))
		if more != "":
			card["result"] += "\n\n" + more
			game.add_log(more, "info")
	var told: String = card["result"]
	game.changed.emit()
	return told

## 카드 없이 값만 바꾼다 (걷는 길이 해마다 주는 것)
static func apply_plain(game, fx: Dictionary) -> String:
	return _apply(game, {"who": "", "other": "", "city": game.people[game.hero]["c"]}, fx)

## 값을 바꾸고, 바뀐 것을 한 줄로 돌려준다
static func _apply(game, card: Dictionary, fx: Dictionary) -> String:
	var g: Dictionary = game.pv(game.people[game.hero])
	var r := real(game, card, fx)
	var rest := fx.duplicate()
	rest.erase("wed")   # 혼인은 Houses.join이 돌려준 글로 알린다
	var told := fx_text(game, card, rest)
	var king: String = game.facs[g["f"]]["ruler"]
	for k in r:
		var v := int(r[k])
		match k:
			"merit", "fame", "gold": g[k] = clampi(g[k] + v, 0, 999 if k == "fame" else 1 << 30)
			"infl": g["infl"] = clampi(g["infl"] + v, 0, 100)
			"king":
				if king != "":
					Bonds.add(game, king, game.hero, v)
			"who", "other": Bonds.add(game, card[k], game.hero, v)
			"patron": Bonds.add(game, Party.leader_of(game, game.hero), game.hero, v)
			"pop":
				var c: Dictionary = game.cities[card["city"]]
				c["loy"] = clampi(c["loy"] + v, 0, 100)
			"store": game.facs[g["f"]]["gold"] = maxi(0, game.facs[g["f"]]["gold"] + v)
			"army": game.facs[g["f"]]["food"] = maxi(0, game.facs[g["f"]]["food"] + v)
			"scale": game.affairs["scale"] = clampi(int(game.affairs["scale"]) + v, -100, 100)
			"big": game.affairs["big"] = int(game.affairs["big"]) + v
			"house": Houses.add(game, game.lead, card["house"], v, title(card))
			"wed": told += "\n" + Houses.join(game, card["mate"], card["house"])
			"rise": game.people[card["who"]]["merit"] += v
			"heat", "term", "clean": Peril.apply(game, k, v)
			"goal": Goals.hand(game, v)
			"off":
				g["off"] = maxi(1, g["off"] + v)
				g["merit"] /= 2
			"rung":
				if not Ladder.on(game):
					g["off"] = maxi(1, g["off"] + v)
				elif Ladder.demote(game):
					Posting.note(game, game.hero, "지난 일의 책임을 지고 한 칸 내려갔다.")
	sync(game)
	return told
