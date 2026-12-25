class_name Peril
extends RefCounted
## 벼슬길의 위기: 조짐 → 추국 → 판결(무사, 강등, 낙향, 귀양, 처형)과, 처형된 뒤 먼 친족이 가문을 잇고 억울함을 푸는 길. 설명은 docs/peril.md.
##
## 글과 일은 data/<시대>/peril.json에 있고, 그 파일이 있는 시대에서만 돈다. 일은 찾아오는 일(affairs.gd)의 카드로 놓인다.
## 저장하는 값은 game.peril 하나다. stage("" | omen | trial), cause(까닭), by(고발한 사람), event(역사의 사건), at(추국이 열리는 계절),
## heat(혐의 0~100), dodged(답하지 않고 넘긴 횟수), risk(목숨을 건 답을 골랐나), own(죄를 인정했나), last(지난 위기가 끝난 계절),
## out(귀양·낙향: {kind, until, off, t}), stain(풀리지 않은 억울함: {who, name, clean}), king·king_t(지금 왕과 그가 선 계절), patron·patron_off

const RATE := [0.0, 0.05, 0.08, 0.12, 0.15]   # 벼슬 단계마다 한 해에 위기를 만날 확률
const QUIET := 16             # 한 번 겪은 뒤 다시 오기까지의 계절
const NEW_KING := 8           # 새 왕이 선 뒤 앞 왕의 사람을 가리는 계절
const FRIENDS := 2            # 친한 사람이 이만큼 있으면 조짐을 한 계절 일찍 안다
const FRIEND_BOND := 30
const HEAT := 48              # 처음 혐의
const OPENED := {"impeach": 12, "other": 20}   # 추국이 열리면 증언이 모여 느는 혐의
const MISSED := [15, 25]      # 조짐, 추국에 답하지 않으면 느는 혐의
const LINES := [28, 38, 48, 62]   # 혐의가 이만큼 되면: 한 칸 강등, 한 단계 강등, 낙향, 귀양
const DEATH_HEAT := 70
const DEATH_P := 0.5
const EXILE := [8, 20]        # 귀양살이의 계절 (가장 짧게, 가장 길게)
const CLEAR_P := 0.25         # 억울함을 풀 기회가 한 계절에 올 확률
const CLEAR_KING := 25        # 새 왕이 서면 저절로 풀리는 몫
const CLEAR_FAME := 30


# ───────────── 자료와 상태 ─────────────
static func pack() -> Dictionary:
	return Affairs.pack().get("peril", {})

static func on(game) -> bool:
	return Affairs.on(game) and not pack().is_empty()

static func fresh() -> Dictionary:
	return {"hero": "", "stage": "", "cause": "", "by": "", "event": "", "at": 0, "heat": 0, "dodged": 0, "risk": false, "own": false,
		"last": -99, "clear_t": -99, "seen": [], "out": {}, "stain": {}, "king": "", "king_t": -99, "patron": "", "patron_off": 0}

static func load_state(d: Dictionary) -> Dictionary:
	var out := fresh().merged(d, true)
	for k in ["at", "heat", "dodged", "last", "clear_t", "king_t", "patron_off"]:
		out[k] = int(out[k])
	for k in ["until", "off", "t"]:
		if out["out"].has(k):
			out["out"][k] = int(out["out"][k])
	if out["stain"].has("clean"):
		out["stain"]["clean"] = int(out["stain"]["clean"])
	return out

static func exiled(game, g: Dictionary) -> bool:
	return g["id"] == game.hero and game.peril["hero"] == game.hero and game.peril["out"].get("kind", "") == "exile" and g["st"] == "free"

## 이 카드를 받을 처지인가: 귀양지에서는 귀양살이의 일만, 그 밖에는 여느 일처럼
static func can_take(game, card: Dictionary) -> bool:
	if game.people.has(game.hero) and exiled(game, game.people[game.hero]):
		return kind(card) == "exile" and not game.over
	return Affairs.eligible(game)

## 이 카드가 위기의 어느 걸음인가: omen | trial | exile | clear, 여느 일이면 ""
static func kind(card: Dictionary) -> String:
	return "" if card.get("after", false) else Affairs.def(card["id"]).get("peril", "")

static func _king(game) -> String:
	return game.facs.get(game.people[game.hero]["f"], {}).get("ruler", "")

## 주인공이 바뀌었으면 위기는 끝나고, 풀리지 않은 억울함만 남는다
static func sync(game) -> void:
	var p: Dictionary = game.peril
	if p["hero"] == game.hero:
		return
	var n := fresh()
	n["hero"] = game.hero
	n["stain"] = p["stain"]
	n["last"] = game.t - QUIET / 2
	n["king"] = _king(game)
	game.peril = n


# ───────────── 계절 ─────────────
## 찾아오는 일(Affairs.season)이 카드를 새로 놓기 전에 부른다. left는 지난 계절에 답하지 않은 카드들이다.
static func season(game, left: Array) -> void:
	if not on(game) or not game.people.has(game.hero):
		return
	sync(game)
	var p: Dictionary = game.peril
	var g: Dictionary = game.pv(game.people[game.hero])
	var crowned := _crowned(game)
	if g["st"] == "free" and not p["out"].is_empty():
		_away(game, g, crowned)
		return
	p["out"] = {}
	if crowned and not p["stain"].is_empty():
		_clean(game, CLEAR_KING)
	if not Affairs.eligible(game):
		# 왕이 되었거나 나라를 떠났으면 따지는 이도 없다. 길 위에서는 기다린다
		if g["st"] != "act" or game.hero_is_ruler():
			p["stage"] = ""
		return
	for card in left:
		var k := kind(card)
		if k in ["omen", "trial"] and p["stage"] == k:
			p["dodged"] += 1
			p["heat"] = mini(100, p["heat"] + MISSED[0 if k == "omen" else 1])
			if k == "trial":
				game.add_log(judge(game), "bad")
				return
			game.add_log("나를 둘러싼 소문에 아무 답도 하지 않았다. 혐의가 %d(으)로 늘었다." % p["heat"], "bad")
	if p["stage"] == "":
		_maybe(game, g)
	if p["stage"] == "omen" and game.t >= p["at"]:
		_open(game)
	if p["stage"] != "":
		_put(game, p["stage"])
	elif not p["stain"].is_empty() and game.t - p["clear_t"] >= 4 and randf() < CLEAR_P:
		p["clear_t"] = game.t
		_put(game, "clear")

## 왕이 바뀌었는가. 바뀌었으면 적어 둔다
static func _crowned(game) -> bool:
	var p: Dictionary = game.peril
	var now := _king(game)
	if now == "" or now == p["king"]:
		return false
	var changed: bool = p["king"] != ""
	p["king"] = now
	if changed:
		p["king_t"] = game.t
	return changed

## 위기의 걸음에 맞는 카드 하나를 놓는다. 까닭이나 사건이 적힌 카드가 먼저다
static func _put(game, step: String) -> void:
	var p: Dictionary = game.peril
	var ds: Array = Affairs.pack()["cards"].filter(func(d): return d.get("peril", "") == step)
	if step in ["omen", "trial"]:
		ds = ds.filter(func(d): return p["cause"] in d["cause"])
	var last: String = p.get("card", "")
	if ds.size() > 1:
		ds = ds.filter(func(d): return d["id"] != last)
	if ds.is_empty():
		return
	var id: String = ds.pick_random()["id"]
	p["card"] = id
	game.affairs["cards"].append({"id": id, "who": p["by"] if step in ["omen", "trial"] else "", "other": Affairs._person(game, "peer") if step != "exile" else "", "city": game.people[game.hero]["c"]})


# ───────────── 조짐 ─────────────
static func _maybe(game, g: Dictionary) -> void:
	var p: Dictionary = game.peril
	var ev := _event(game, g)
	if ev != "":
		start(game, "event", ev)
		return
	if game.t - p["last"] < QUIET or not game.recall.is_empty() or not game.plot.is_empty():
		_mind_patron(game)
		return
	if _mind_patron(game) and randf() < 0.25:
		start(game, "guilt")
		return
	var ws := weights(game, g)
	var sum := 0.0
	for k in ws:
		sum += ws[k]
	if randf() >= sum / 4.0:
		return
	var r := randf() * sum
	for k in ws:
		r -= ws[k]
		if r <= 0.0:
			start(game, k)
			return

## 까닭마다 한 해에 위기가 올 확률
static func weights(game, g: Dictionary) -> Dictionary:
	var p: Dictionary = game.peril
	var lean := int(game.affairs["scale"])
	var base: float = RATE[clampi(int(g["off"]), 0, 4)] * Difficulty.v(game, "court", "rival")
	var out := {"impeach": base * (1.0 if lean <= -Affairs.LEAN else 0.5)}
	out["frame"] = base * (0.5 + Party.my_share(game, g["id"]))
	if game.t - p["king_t"] <= NEW_KING and lean <= -15:
		out["newking"] = base * 1.5
	return out

## 우리 계파의 우두머리가 벼슬에서 떨어졌는가
static func _mind_patron(game) -> bool:
	var p: Dictionary = game.peril
	var was: String = p["patron"]
	var fell: bool = was != "" and game.people.has(was) and (game.people[was]["st"] == "free" or game.people[was]["st"] == "act" and int(game.people[was].get("off", 0)) < p["patron_off"])
	var now := Party.leader_of(game, game.hero)
	p["patron"] = now if now != game.hero else ""
	p["patron_off"] = int(game.people[now].get("off", 0)) if now != "" else 0
	return fell

## 올해 이 계절에 조정을 뒤엎은 역사의 사건에 휘말리는가. 그때의 왕이 그대로 앉아 있을 때만 일어난다
static func _event(game, g: Dictionary) -> String:
	for e in pack()["events"]:
		if int(e["year"]) != game.year() or int(e["season"]) != game.season() or e["id"] in game.peril["seen"] or g["f"] != e["f"] or _king(game) != e["king"]:
			continue
		game.peril["seen"].append(e["id"])
		var lean := int(game.affairs["scale"])
		var side: bool = e["side"] == "any" or e["side"] == "right" and lean >= 10 or e["side"] == "left" and lean <= -10
		if g["off"] >= 2 and side and game.peril["stage"] == "" and randf() < e["p"] * Difficulty.v(game, "court", "rival"):
			return e["id"]
	return ""

static func event_def(id: String) -> Dictionary:
	for e in pack()["events"]:
		if e["id"] == id:
			return e
	return {}

static func start(game, cause: String, event := "") -> void:
	var p: Dictionary = game.peril
	var g: Dictionary = game.pv(game.people[game.hero])
	var by := Court._rival(game, g)
	if by == "" and cause == "frame":
		cause = "impeach"
	var friends := 0
	for o in game.gens_of(g["f"]):
		if o["id"] != g["id"] and Bonds.bond(game, o["id"], g["id"]) >= FRIEND_BOND:
			friends += 1
	var king := _king(game)
	var love: int = Bonds.bond(game, king, g["id"]) if king != "" else 0
	p["stage"] = "omen"
	p["cause"] = cause
	p["event"] = event
	p["by"] = by
	p["at"] = game.t + (2 if friends >= FRIENDS else 1)
	p["dodged"] = 0
	p["risk"] = false
	p["own"] = false
	p["heat"] = clampi(HEAT + int(pack()["causes"][cause]["heat"]) + randi_range(-5, 10) - mini(8, int(g["fame"]) / 40) - mini(6, int(g["infl"]) / 15) - clampi(love / 5, -8, 8), 20, 90)
	game.add_log(cause_text(game), "bad")
	game.add_log("혐의 %d." % p["heat"], "bad")

## 까닭을 한 문장으로
static func cause_text(game) -> String:
	var p: Dictionary = game.peril
	if p["event"] != "":
		return event_def(p["event"])["text"]
	return Josa.fix(pack()["causes"][p["cause"]]["text"].format({"who": Affairs._name(game, p["by"]) if p["by"] != "" else "아는 이"}))

static func _open(game) -> void:
	var p: Dictionary = game.peril
	p["stage"] = "trial"
	p["heat"] = mini(100, p["heat"] + OPENED.get(p["cause"], OPENED["other"]))
	var g: Dictionary = game.people[game.hero]
	var text := Josa.fix("%s\n\n이번 계절이 가기 전에 「찾아온 일」에서 답해야 합니다. 답하지 않으면 혐의가 늘어난 채로 판결이 납니다.\n\n혐의: %d" % [cause_text(game), p["heat"]])
	game.stories.append({"id": "peril", "art": [], "title": "죄를 묻는 자리에 불려 가다", "date": game.date_str(),
		"lines": [{"who": g["id"], "name": g["name"], "portrait": game.portrait(g["id"]), "text": text, "plain": true}]})


# ───────────── 판결 ─────────────
## 처형까지 갈 수 있는 자리인가: 죄가 무겁고, 조짐과 추국을 모두 외면했거나 목숨을 건 답을 골랐을 때만
static func deadly(game) -> bool:
	var p: Dictionary = game.peril
	return pack()["causes"][p["cause"]]["grave"] and not p["own"] and (p["dodged"] >= 2 or p["risk"]) and p["heat"] >= DEATH_HEAT

## 판결을 내리고 글을 돌려준다
static func judge(game) -> String:
	var p: Dictionary = game.peril
	var g: Dictionary = game.pv(game.people[game.hero])
	var heat: int = p["heat"]
	var die: bool = deadly(game) and randf() < DEATH_P
	if p["own"]:
		heat = maxi(heat, LINES[0])
	p["stage"] = ""
	p["last"] = game.t
	if heat < LINES[0]:
		g["fame"] = mini(999, int(g["fame"]) + 8)
		_grudge(game, -10)
		game.add_chron("%s, 죄를 벗다." % g["name"], "turn")
		return "죄가 없다는 판결이 났다. 끝까지 버틴 일이 알려져 명성이 8 올랐다."
	_grudge(game, -25)
	if die:
		condemn(game, g["id"])
		game.kill_gen(g["id"], "역적으로 몰려 처형되었다")
		return "역적이라는 판결이 났다. %s은(는) 처형되고 재산은 나라에 거두어졌다. 함께 살던 자녀는 벼슬길이 막혔다." % g["name"]
	if heat < LINES[2]:
		if heat < LINES[1] and Ladder.on(game):
			if Ladder.demote(game):
				Posting.note(game, g["id"], "죄를 물어 한 칸 낮추라는 판결이 났다.")
		else:
			g["off"] = maxi(1, int(g["off"]) - 1)
			g["merit"] = int(g["merit"]) / 2
			Posting.note(game, g["id"], "죄를 물어 벼슬을 낮추라는 판결이 났다.")
		Affairs.sync(game)
		return "벼슬을 낮추라는 판결이 났다."
	var off := maxi(1, int(g["off"]) - 1)
	if heat < LINES[3]:
		_send(game, g, "home", 0, off)
		return "벼슬을 거두고 고향으로 돌려보내라는 판결이 났다. 명성이 높으면 왕이 다시 부를 것이다."
	var n := clampi(EXILE[0] + (heat - LINES[3]) / 4 + randi_range(0, 4), EXILE[0], EXILE[1])
	g["gold"] = int(g["gold"]) * 7 / 10
	_send(game, g, "exile", n, off)
	return "먼 고을로 귀양을 보내라는 판결이 났다. %s에서 %d계절을 지내야 한다. 재산도 열에 셋을 빼앗겼다." % [game.cities[g["c"]]["name"], n]

static func _grudge(game, v: int) -> void:
	var by: String = game.peril["by"]
	if by != "" and game.people.has(by) and game.peril["cause"] == "frame":
		Houses.with(game, by, v, "모함을 당함")

## 스스로 물러난다
static func retire(game) -> String:
	var g: Dictionary = game.pv(game.people[game.hero])
	game.peril["stage"] = ""
	game.peril["last"] = game.t
	_send(game, g, "home", 0, int(g["off"]))
	return "벼슬을 내놓고 고향으로 돌아갔다. 더는 죄를 묻는 이가 없었다."

static func _send(game, g: Dictionary, how: String, n: int, off: int) -> void:
	var cap: String = game.capital(g["f"])
	var to: String = g["home"] if how == "home" and g["home"] != null and game.cities.has(g["home"]) and game.cities[g["home"]]["f"] == g["f"] else ""
	if to == "":
		to = _far(game, g["f"], cap)
	if Court.is_lord(game, g):
		Court.replace_lord(game, g["c"])
	g["st"] = "free"
	g["off"] = off
	g["merit"] = int(g["merit"]) / 2
	g["infl"] = int(g["infl"]) / 2
	g["c"] = to
	g.erase("trip")
	game.peril["out"] = {"kind": how, "until": game.t + n, "off": off, "t": game.t}
	game.sync_fief()
	var why := "%s(으)로 귀양을 갔다." % game.cities[to]["name"] if how == "exile" else "벼슬을 떠나 %s(으)로 내려갔다." % game.cities[to]["name"]
	Posting.note(game, g["id"], why)
	game.add_chron(Josa.fix("%s, %s" % [g["name"], why]), "fork")

## 도읍에서 먼 우리 성 가운데 하나
static func _far(game, f: String, cap: String) -> String:
	var cs: Array = game.cities_of(f).filter(func(c): return c["id"] != cap)
	if cs.is_empty() or not game.cities.has(cap):
		return cap
	var pos: Dictionary = Engine.get_main_loop().root.get_node("GameData").city_pos
	var o: Vector2 = pos[cap]
	cs.sort_custom(func(a, b): return o.distance_to(pos[a["id"]]) > o.distance_to(pos[b["id"]]))
	return cs[randi() % mini(5, cs.size())]["id"]


# ───────────── 귀양과 낙향 ─────────────
static func _away(game, g: Dictionary, crowned: bool) -> void:
	var o: Dictionary = game.peril["out"]
	if not game.facs.has(g["f"]) or not game.facs[g["f"]]["alive"]:
		game.peril["out"] = {}   # 죄를 물은 나라가 사라졌다
		return
	if o["kind"] == "home":
		if game.season() == 0 and game.t - o["t"] >= 4 and randf() < 0.1 + int(g["fame"]) / 250.0:
			_back(game, g, "왕이 이름을 기억하고 다시 불렀다.")
		return
	if crowned and randf() < 0.6:
		_back(game, g, "새 왕이 서면서 죄인들을 풀어 주었다.")
	elif game.t >= int(o["until"]):
		_back(game, g, "귀양에서 풀려났다.")
	else:
		_put(game, "exile")

static func _back(game, g: Dictionary, why: String) -> void:
	g["st"] = "act"
	g["off"] = maxi(1, int(game.peril["out"]["off"]))
	g["c"] = game.capital(g["f"])
	g["loy"] = maxi(60, int(g["loy"]))
	game.peril["out"] = {}
	game.peril["last"] = game.t
	Affairs.sync(game)
	game.affairs["since"] = game.t
	Posting.note(game, g["id"], why)
	game.add_log(why, "good")
	game.add_chron("%s, 다시 벼슬길에 서다." % g["name"], "turn")

## 귀양에서 풀릴 날을 당긴다
static func shorten(game, n: int) -> void:
	var o: Dictionary = game.peril["out"]
	if o.has("until"):
		o["until"] = int(o["until"]) - n


# ───────────── 처형된 뒤 ─────────────
## 역적으로 죽을 사람의 집안에 금을 긋는다. 죽이기(kill_gen) 바로 앞에 부른다: 자녀가 뒤를 잇지 못하고 먼 친족이 잇는다
static func condemn(game, id: String) -> void:
	if not on(game) or id != game.hero:
		return
	sync(game)
	var g: Dictionary = game.people[id]
	game.peril["stain"] = {"who": id, "name": g["name"], "clean": 0}
	for k in _line(game, id):
		k["barred"] = true
		if k["st"] == "act":
			k["st"] = "free"
			k["off"] = 1
			k["c"] = _far(game, g["f"], game.capital(g["f"]))
			k.erase("trip")

## 자손들
static func _line(game, id: String) -> Array:
	var out: Array = []
	var queue: Array = [id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for g in game.people.values():
			if g["father"] == cur:
				queue.append(g["id"])
				if g["st"] != "dead":
					out.append(g)
	return out

static func is_stain(game, id: String) -> bool:
	return game.peril["stain"].get("who", "") == id

## 화를 피한 먼 친족. 벼슬이 낮고 이름이 덜 알려진 사람이 먼저고, 아무도 없으면 가상의 인물이 나타난다
static func heir(game) -> String:
	var old: Dictionary = game.people[game.hero]
	var best := ""
	var low := 1 << 30
	for g in game.people.values():
		if g["clan"] != game.lead or not g["st"] in ["act", "free", "civ"] or g.get("barred", false) or g["royal"] or g["f"] != old["f"]:
			continue
		game.pv(g)
		var sc: int = int(g["off"]) * 100 + int(g["fame"]) + (80 if g["father"] == old["father"] and str(old["father"]) != "" else 0) + maxi(0, game.age(g) - 40) * 5
		if sc < low:
			low = sc
			best = g["id"]
	if best == "":
		best = _stranger(game, old)
	var h: Dictionary = game.pv(game.people[best])
	h["off"] = mini(1, int(h["off"]))
	h["merit"] = 0
	h["gold"] = mini(60, int(h["gold"]))
	Posting.note(game, game.hero, "화를 피한 먼 친족 %s이(가) 갑자기 가문을 떠맡았다." % h["name"])
	Posting.note(game, game.hero, "%s의 억울함을 풀 사람은 이제 하나뿐이다." % old["name"])
	return best

static func _stranger(game, old: Dictionary) -> String:
	var y: int = game.year()
	game.heir_n += 1
	var s: Array = []
	for i in 5:
		s.append(randi_range(35, 68))
	var h := {"id": "x%d" % game.heir_n, "name": game._heir_name(game.lead, false), "f": old["f"], "home": old["home"], "c": _far(game, old["f"], game.capital(old["f"])),
		"s": s, "a": y - randi_range(0, 6), "d": y + randi_range(28, 45), "royal": false, "unnamed": false, "gender": "m", "clan": game.lead, "father": "", "bd": null, "fic": true,
		"bio": "%s의 먼 친족. 가문이 화를 입은 뒤 시골에서 불려 나온 가상의 인물." % old["name"], "loy": 70, "st": "free"}
	game.people[h["id"]] = h
	return h["id"]

## 억울함이 풀린 몫을 더한다. 다 풀리면 이름을 되찾고 자녀의 길도 열린다
static func _clean(game, v: int) -> void:
	var st: Dictionary = game.peril["stain"]
	if st.is_empty():
		return
	st["clean"] = clampi(int(st["clean"]) + v, 0, 100)
	if st["clean"] < 100:
		return
	for g in game.people.values():
		g.erase("barred")
	var me: Dictionary = game.pv(game.people[game.hero])
	me["fame"] = mini(999, int(me["fame"]) + CLEAR_FAME)
	game.peril["stain"] = {}
	game.add_log("%s의 억울함이 풀렸다. 벼슬과 이름을 되찾고, 길이 막혔던 자녀들도 돌아왔다." % st["name"], "good")
	game.add_chron("%s, %s의 억울함을 풀다." % [me["name"], st["name"]], "fork")

## 이을 사람이 하나도 남지 않았으면 막혔던 자손의 길을 연다. 연 사람이 있으면 참
static func unbar(game) -> bool:
	var any := false
	for g in game.people.values():
		if g.get("barred", false) and g["clan"] == game.lead:
			g.erase("barred")
			any = true
	return any


# ───────────── 카드가 바꾸는 값과 화면의 글 ─────────────
## 카드의 답을 처리한다 (Affairs.answer가 값을 바꾼 뒤 부른다). 이어진 일의 글을 돌려준다
static func answered(game, card: Dictionary, o: Dictionary) -> String:
	var p: Dictionary = game.peril
	if o.get("risk", false):
		p["risk"] = true
	if o.get("own", false):
		p["own"] = true
	if o.get("retire", false):
		return retire(game)
	return judge(game) if kind(card) == "trial" else ""

static func apply(game, k: String, v: int) -> void:
	match k:
		"heat": game.peril["heat"] = clampi(game.peril["heat"] + v, 0, 100)
		"term": shorten(game, -v)
		"clean": _clean(game, v)

## 주인공 화면에 늘 보일 한두 줄. 없으면 ""
static func status(game) -> String:
	if not on(game) or not game.people.has(game.hero) or game.peril["hero"] != game.hero:
		return ""
	var p: Dictionary = game.peril
	var out: Array = []
	var o: Dictionary = p["out"]
	if exiled(game, game.people[game.hero]):
		out.append("귀양살이: 풀려나기까지 %d계절" % maxi(1, int(o["until"]) - game.t))
	elif o.get("kind", "") == "home" and game.people[game.hero]["st"] == "free":
		out.append("낙향: 명성이 높으면 봄에 왕이 다시 부른다")
	if p["stage"] == "omen":
		out.append("위기의 조짐: 혐의 %d · 추국까지 %d계절" % [p["heat"], maxi(1, p["at"] - game.t)])
	elif p["stage"] == "trial":
		out.append("추국: 혐의 %d · 이번 계절에 판결" % p["heat"])
	if not p["stain"].is_empty():
		out.append("가문의 목표: %s의 억울함 풀기 %d/100" % [p["stain"]["name"], int(p["stain"]["clean"])])
	return "\n".join(out)

## 지금 혐의로는 어떤 판결이 나는가
static func outlook(heat: int) -> String:
	if heat < LINES[0]: return "무사"
	if heat < LINES[2]: return "강등"
	if heat < LINES[3]: return "낙향"
	return "귀양"
