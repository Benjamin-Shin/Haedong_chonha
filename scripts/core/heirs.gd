class_name Heirs
extends RefCounted
## 우리 가문의 후계: 후보의 네 점수, 후계자 정하기, 자녀 교육과 성격, 가문 어른의 권한, 갈라서는 형제. 설명은 docs/heirs.md.
##
## 상태는 Game.houses["line"]에 담겨 함께 저장되고 시대를 넘는다.
##   named 세워 둔 후계자, named_y 세운 해, out [후계에서 뺀 자녀], calm {달랜 자녀: 해}
## 사람마다 붙는 값: temper(성격, 가상 인물만), school({kind, by, v, done}), adopt(양자), blood(양자의 낳은 아버지), heir_y(함께 지내거나 일을 맡긴 해)
## 역적의 자손에게 붙는 barred는 peril.gd만 바꾼다. 여기서는 읽기만 한다.

const MAX := 4               # 견주는 후보
const ADULT := 20
const SCHOOL := [6, 15]      # 스승을 붙일 수 있는 나이
const GROWN := 16            # 배움이 끝나는 나이
const TEMPER_AGE := 12
const RIGHT := [50, 38, 28, 20]   # 태어난 순서의 명분
const NAMED := 40            # 후계자로 세우면 얻는 명분
const CHANGE_WAIT := 2       # 후계자를 다시 바꾸려면 기다릴 해
const CHANGE_FAME := 15
const FEE := 30              # 집안 밖의 스승에게 드리는 금
const SOOTHE_COST := 150
const BRANCH_COST := 200
const ADOPT_COST := 100
const TEACH_BOND := 40       # 이만큼 가까우면 집안 밖의 사람도 스승이 되어 준다
const TEMPERS := {
	"mild": ["온순함", "밀려나도 형제를 잘 따른다"],
	"ambit": ["야심", "밀려나면 갈라서기 쉽다"],
	"stern": ["강직함", "세워 둔 후계자는 따르지만, 정하지 않으면 다툰다"],
	"greed": ["욕심", "밀려나면 몫을 바란다"],
}
const SPLIT := {"mild": -0.2, "ambit": 0.2, "greed": 0.1}
const SCORES := ["명분", "능력", "지지", "신임"]


static func _line(game) -> Dictionary:
	if not game.houses.has("line"):
		game.houses["line"] = {"named": "", "named_y": -99, "out": [], "calm": {}}
	return game.houses["line"]


static func on(game) -> bool:
	return Houses.on(game) and game.people.has(game.hero) and game.people[game.hero]["st"] != "dead"


static func is_out(game, id: String) -> bool:
	return id in game.houses.get("line", {}).get("out", [])


static func named(game) -> String:
	return game.houses.get("line", {}).get("named", "")


static func _able(game, g: Dictionary) -> bool:
	return g["st"] in ["act", "free", "civ"] and not g.get("barred", false) and not is_out(game, g["id"]) and not _gone(game, g)


## 갈라져 나가 딴 집안이 된 자손인가
static func _gone(game, g: Dictionary) -> bool:
	return g["clan"] != game.lead and str(g["clan"]).begins_with("br_")


# ───────────── 자녀와 후보 ─────────────
## 이 사람의 살아 있는 자녀. 태어난 차례대로.
static func kids(game, id: String) -> Array:
	var out: Array = game.people.values().filter(func(g): return g["father"] == id and g["st"] != "dead" and game.age(g) >= 0 and not _gone(game, g))
	_by_age(game, out)
	return out


static func _by_age(game, ls: Array) -> void:
	var pos := {}
	for g in ls:
		pos[g["id"]] = pos.size()   # 같은 해에 났으면 명단에 먼저 적힌 쪽이 형이다
	ls.sort_custom(func(a, b): return [int(a["a"]), pos[a["id"]]] < [int(b["a"]), pos[b["id"]]])


## 뒤를 이을 수 있는 사람들: 어른이 된 자녀, 없으면 손주, 그 아래. 합이 큰 순으로 많아야 넷이고, 세워 둔 후계자는 늘 든다.
## 하나마다 {id, right, able, back, trust, sum}
static func rivals(game, id: String) -> Array:
	var gen: Array = [id]
	while not gen.is_empty():
		var next: Array = game.people.values().filter(func(g): return g["father"] in gen)
		var fit := next.filter(func(g): return _able(game, g))
		if not fit.is_empty():
			_by_age(game, fit)
			var out: Array = []
			for i in fit.size():
				out.append(_score(game, id, fit[i], i))
			out.sort_custom(func(a, b): return a["sum"] > b["sum"] or a["sum"] == b["sum"] and a["order"] < b["order"])
			var top := out.slice(0, MAX)
			for r in out.slice(MAX):
				if r["id"] == named(game):
					top[MAX - 1] = r
			return top
		gen = next.map(func(g): return g["id"])
	return []


static func _score(game, id: String, g: Dictionary, order: int) -> Dictionary:
	game.pv(g)
	var right: int = RIGHT[mini(order, RIGHT.size() - 1)]
	if g.get("gender", "m") == "f":
		right -= 15
	if g.get("adopt", false):
		right -= 8
	if named(game) == g["id"]:
		right += NAMED
	var able := 0
	for v in g["s"]:
		able += int(v)
	able = roundi(able / 5.0)
	var back: int = int(g["off"]) * 12 + mini(20, int(g["fame"]) / 5)
	if game.houses.get("weds", []).any(func(w): return w["who"] == g["id"]):
		back += 15   # 처가의 힘
	if g.get("party", "") != "" and g.get("party", "") == game.people[id].get("party", ""):
		back += 10
	var trust: int = (Bonds.bond(game, id, g["id"]) + Bonds.bond(game, g["id"], id)) / 2
	var r := {"id": g["id"], "order": order, "right": clampi(right, 0, 100), "able": clampi(able, 0, 100), "back": clampi(back, 0, 100), "trust": clampi(trust, 0, 100)}
	r["sum"] = r["right"] + r["able"] + r["back"] + r["trust"]
	return r


## 지금 이 사람이 세상을 떠나면 뒤를 이을 자손. 세워 둔 사람이 먼저고, 왕이 된 자녀, 점수가 가장 높은 사람의 차례다. 없으면 "".
static func choose(game, id: String) -> String:
	var ls := rivals(game, id)
	if ls.is_empty():
		return ""
	var f: String = game.people[id]["f"]
	var king: String = game.facs[f]["ruler"] if game.facs.has(f) else ""
	for want in [named(game), king]:
		if want != "" and ls.any(func(r): return r["id"] == want):
			return want
	return ls[0]["id"]


## 왕인 주인공이 세워 둔 태자. 왕위를 이을 수 없으면 "". (Game.succeed)
static func crown(game, f: String, prev: String) -> String:
	var n := named(game)
	if not Houses.on(game) or prev != game.hero or not game.people.has(n):
		return ""
	var g: Dictionary = game.people[n]
	return n if _able(game, g) and g["st"] == "act" and g["f"] == f else ""


# ───────────── 정하기와 달래기 ─────────────
static func can_name(game, id: String) -> bool:
	return on(game) and named(game) != id and rivals(game, game.hero).any(func(r): return r["id"] == id) \
		and (named(game) == "" or game.year() - int(_line(game)["named_y"]) >= CHANGE_WAIT)


## 후계자를 세운다. 처음은 값이 없고, 바꾸면 명성을 잃고 밀려난 사람의 마음이 크게 멀어진다.
static func name_heir(game, id: String) -> String:
	if not can_name(game, id):
		return ""
	var ls := rivals(game, game.hero)
	var ln := _line(game)
	var old: String = ln["named"]
	ln["named"] = id
	ln["named_y"] = game.year()
	ln["calm"].erase(id)
	var mine: int = ls.filter(func(r): return r["id"] == id)[0]["order"]
	var hurt: Array = []
	for r in ls:
		if r["id"] == id:
			continue
		var g: Dictionary = game.people[r["id"]]
		var v := -8 if r["order"] > mine else -16   # 형을 두고 아우를 세우면 더 서운해한다
		match g.get("temper", ""):
			"mild": v /= 2
			"ambit": v = v * 3 / 2
		if r["id"] == old:
			v -= 20
		Bonds.add(game, r["id"], id, v)
		Bonds.add(game, r["id"], game.hero, v / 2)
		hurt.append(g["name"])
	Bonds.add(game, id, game.hero, 10)
	var msg := "%s을(를) 후계자로 세웠다." % game.people[id]["name"]
	if old != "":
		var me: Dictionary = game.pv(game.people[game.hero])
		me["fame"] = maxi(0, int(me["fame"]) - CHANGE_FAME)
		msg += " 후계자를 바꾸어 명성을 %d 잃었다." % CHANGE_FAME
	game.add_chron("%s, 가문의 후계자가 되다." % game.people[id]["name"], "turn")
	msg = _say(game, msg)
	if not hurt.is_empty():
		msg += "\n마음이 멀어진 사람: %s" % ", ".join(hurt)
	return msg


## 세워 둔 후계자가 있고, 이 사람이 밀려난 후보인가
static func passed(game, id: String) -> bool:
	return named(game) != "" and named(game) != id and rivals(game, game.hero).any(func(r): return r["id"] == id)


static func calm(game, id: String) -> bool:
	return game.houses.get("line", {}).get("calm", {}).has(id)


static func can_pay(game, n: int) -> bool:
	return on(game) and int(game.pv(game.people[game.hero])["gold"]) >= n


## 밀려난 자녀에게 살림과 일거리를 떼어 준다.
static func soothe(game, id: String) -> String:
	if not passed(game, id) or calm(game, id) or not can_pay(game, SOOTHE_COST):
		return ""
	game.people[game.hero]["gold"] -= SOOTHE_COST
	game.pv(game.people[id])["gold"] += SOOTHE_COST
	_line(game)["calm"][id] = game.year()
	Bonds.add(game, id, named(game), 25)
	Bonds.add(game, id, game.hero, 10)
	return _say(game, "%s에게 살림과 일거리를 떼어 주었다. 후계자와의 사이가 풀렸다." % game.people[id]["name"])


## 따로 집안을 세울 수 있는 사람. 기록에 나오는 인물의 집안은 바꾸지 않고, 왕족과 벼슬 없는 낮은 신분은 갈라서지 않는다.
static func can_part(game, g: Dictionary) -> bool:
	game.pv(g)
	return Houses.on(game) and g.get("fic", false) and g["st"] == "act" and not g["royal"] and g["clan"] == game.lead \
		and (g["cls"] == "noble" or int(g["off"]) >= 1) and game.facs.has(g["f"]) and game.facs[g["f"]]["ruler"] != g["id"]


static func can_branch(game, id: String) -> bool:
	return passed(game, id) and can_part(game, game.people[id]) and can_pay(game, BRANCH_COST)


## 좋게 갈라져 나가 새 집안을 세운다.
static func branch(game, id: String) -> String:
	if not can_branch(game, id):
		return ""
	game.people[game.hero]["gold"] -= BRANCH_COST
	game.pv(game.people[id])["gold"] += BRANCH_COST
	var h := _part(game, id, 40, "분가")
	return _say(game, "%s이(가) 따로 나가 집안을 세웠다. 두 집안은 가깝게 지낸다. (사이 %+d)" % [game.people[id]["name"], Houses.ours(game, h)])


## 이 사람과 그 자손을 새 집안으로 떼어 낸다. 새 집안의 id를 돌려준다.
static func _part(game, id: String, tie: int, why: String) -> String:
	var g: Dictionary = game.pv(game.people[id])
	var clans: Dictionary = Engine.get_main_loop().root.get_node("GameData").clans
	var h := "br_" + id
	var old: Dictionary = clans.get(game.lead, {})
	var def := old.duplicate(true)
	def.merge({"id": h, "name": "%s의 집안" % g["name"], "desc": "%s에서 갈라져 나온 집안. 이 세계의 가상 집안." % old.get("name", ""), "custom": true, "sources": []}, true)
	clans[h] = def
	for x in [g] + Peril._line(game, id):
		x["clan"] = h
	g["off"] = maxi(2, int(g["off"]))   # 집안을 이끌고 조정에 나선다
	var ln := _line(game)
	ln["calm"].erase(id)
	if ln["named"] == id:
		ln["named"] = ""
	Houses.add(game, game.lead, h, tie, why)
	if not game.houses.has("names"):
		game.houses["names"] = {}
	game.houses["names"][h] = def["name"]
	return h


# ───────────── 가문의 어른 ─────────────
## 자녀를 후계에서 뺀다. 원한이 남는다.
static func bar(game, id: String) -> String:
	if not on(game) or is_out(game, id) or not rivals(game, game.hero).any(func(r): return r["id"] == id):
		return ""
	var ln := _line(game)
	ln["out"].append(id)
	if ln["named"] == id:
		ln["named"] = ""
	Bonds.add(game, id, game.hero, -50)
	return _say(game, "%s을(를) 후계에서 뺐다. 원망이 깊다." % game.people[id]["name"], "bad")


static func unbar(game, id: String) -> String:
	if not on(game) or not is_out(game, id):
		return ""
	_line(game)["out"].erase(id)
	Bonds.add(game, id, game.hero, 20)
	return _say(game, "%s을(를) 다시 후계에 넣었다." % game.people[id]["name"])


## 이을 사람이 아무도 없으면 뺐던 자녀라도 불러들인다. 부른 사람이 있으면 참 (Game.line_head)
static func recall(game) -> bool:
	var out: Array = game.houses.get("line", {}).get("out", [])
	var back := out.any(func(id): return game.people.has(id) and game.people[id]["st"] in ["act", "free", "civ"])
	out.clear()
	return back


static func can_adopt(game) -> bool:
	return on(game) and game.age(game.people[game.hero]) >= 30 and kids(game, game.hero).is_empty() and can_pay(game, ADOPT_COST)


## 양자로 들일 만한 친척: 가상 인물만. 기록에 나오는 사람의 아버지는 바꾸지 않는다.
static func adoptees(game) -> Array:
	var me: Dictionary = game.people[game.hero]
	var up: Array = []   # 주인공의 윗대는 양자가 될 수 없다
	var cur = me["father"]
	while cur != null and game.people.has(cur) and not cur in up:
		up.append(cur)
		cur = game.people[cur]["father"]
	var out: Array = game.people.values().filter(func(g):
		return g["clan"] == game.lead and g.get("fic", false) and g["id"] != game.hero and not g["id"] in up and g["st"] in ["wait", "act", "free", "civ"] \
			and not g.get("barred", false) and g["royal"] == me["royal"] and game.age(g) >= 1 and game.age(g) <= mini(30, game.age(me) - 15))
	out.sort_custom(func(a, b): return a["s"].reduce(func(m, v): return m + v, 0) > b["s"].reduce(func(m, v): return m + v, 0))
	return out.slice(0, 5)


## 양자를 들인다. id가 ""이면 먼 친족의 아이를 찾는다.
static func adopt(game, id: String) -> String:
	if not can_adopt(game) or id != "" and not adoptees(game).any(func(g): return g["id"] == id):
		return ""
	var me: Dictionary = game.pv(game.people[game.hero])
	me["gold"] -= ADOPT_COST
	var g: Dictionary
	if id == "":
		var years := randi_range(7, 13)
		g = game._make_child(me, game.year() + ADULT - years)
		g["born"] = true
		for i in 5:
			g["s"][i] = randi_range(40, 75)
		g["bio"] = "%s의 양자. 먼 친족의 집에서 온 가상의 인물." % me["name"]
	else:
		g = game.people[id]
		g["blood"] = g["father"]
		g["father"] = game.hero
	g["adopt"] = true
	game.add_chron("%s, %s의 양자가 되다." % [g["name"], me["name"]], "turn")
	return _say(game, "%d세 %s을(를) 양자로 맞았다." % [game.age(g), g["name"]])


# ───────────── 가르치기 ─────────────
static func can_school(game, id: String) -> bool:
	var g: Dictionary = game.people[id]
	return on(game) and g["father"] == game.hero and not g.has("school") and game.age(g) >= SCHOOL[0] and game.age(g) <= SCHOOL[1]


## 이 능력(0~4)을 가르칠 스승: 주인공, 집안 어른, 가까운 사람. 그 능력이 높은 순.
static func teachers(game, kind: int) -> Array:
	var me: Dictionary = game.people[game.hero]
	var out: Array = game.people.values().filter(func(g):
		return g["id"] == game.hero or g["st"] in ["act", "free", "civ"] and game.age(g) >= ADULT and g["f"] == me["f"] \
			and (g["clan"] == game.lead or Bonds.bond(game, g["id"], game.hero) >= TEACH_BOND))
	out.sort_custom(func(a, b): return a["s"][kind] > b["s"][kind])
	return out.slice(0, 6)


static func fee(game, by: String) -> int:
	return 0 if game.people[by]["clan"] == game.lead else FEE


static func gain(v: int) -> int:
	return clampi(roundi((v - 40) / 7.0), 1, 8)


## 스승을 붙인다. 아이마다 한 번이고, 열여섯 살에 배움이 끝나며 오른다.
static func school(game, id: String, kind: int, by: String) -> String:
	if not can_school(game, id) or not teachers(game, kind).any(func(g): return g["id"] == by) or not can_pay(game, fee(game, by)):
		return ""
	game.people[game.hero]["gold"] -= fee(game, by)
	var v: int = game.people[by]["s"][kind]
	game.people[id]["school"] = {"kind": kind, "by": by, "v": v, "done": false}
	Bonds.add(game, id, by, 20)
	return _say(game, "%s이(가) %s에게 배우기 시작했다. 열여섯 살이 되면 %s이(가) %d 오른다." % [game.people[id]["name"], game.people[by]["name"], Bonds.STATS[kind], gain(v)])


## 스승을 붙일 수 있는 아이
static func pupils(game) -> Array:
	return kids(game, game.hero).filter(func(g): return can_school(game, g["id"])) if on(game) else []


# ───────────── 함께 지내기, 일 맡기기 ─────────────
## 주인공의 할 일을 한 번 쓴다. 자녀마다 한 해에 한 번.
static func can_spend(game, id: String) -> bool:
	var g: Dictionary = game.people[id]
	return on(game) and not game.over and game.hero_ap > 0 and g["father"] == game.hero and game.age(g) >= SCHOOL[0] and int(g.get("heir_y", -9999)) != game.year()


static func together(game, id: String) -> String:
	if not can_spend(game, id):
		return ""
	_spend(game, id)
	Bonds.add(game, id, game.hero, 10)
	Bonds.add(game, game.hero, id, 10)
	return _say(game, "%s과(와) 함께 지냈다. 서로 더 믿게 되었다." % game.people[id]["name"])


static func can_task(game, id: String) -> bool:
	return can_spend(game, id) and game.people[id]["st"] in ["act", "free", "civ"]


static func task(game, id: String) -> String:
	if not can_task(game, id):
		return ""
	_spend(game, id)
	var g: Dictionary = game.pv(game.people[id])
	var i := randi() % 5
	g["s"][i] = mini(99, int(g["s"][i]) + 1)
	g["fame"] = mini(999, int(g["fame"]) + 4)
	g["merit"] = int(g["merit"]) + (4 if g["st"] == "act" else 0)
	Bonds.add(game, game.hero, id, 4)
	return _say(game, "%s에게 집안의 일을 맡겼다. %s +1, 명성 +4." % [g["name"], Bonds.STATS[i]])


static func _spend(game, id: String) -> void:
	game.hero_ap -= 1
	game.people[id]["heir_y"] = game.year()


# ───────────── 자리가 넘어갈 때 ─────────────
## 밀려난 후보가 갈라설 가망 (0~0.7). r은 그 사람의 점수, w는 이은 사람의 점수.
static func split_chance(game, r: Dictionary, w: Dictionary) -> float:
	var g: Dictionary = game.people[r["id"]]
	var p := 0.08 + clampf((30 - (int(w["sum"]) - int(r["sum"]))) * 0.006, 0.0, 0.3)
	p += clampf((30 - Bonds.bond(game, r["id"], w["id"])) * 0.005, -0.1, 0.25)
	p += SPLIT.get(g.get("temper", ""), 0.0)
	if g.get("temper", "") == "stern":
		p += -0.1 if named(game) == w["id"] else 0.1
	if calm(game, r["id"]):
		p -= 0.25
	return clampf(p * Difficulty.v(game, "court", "rival"), 0.0, 0.7)


## 주인공 old의 뒤를 h가 잇는다. 밀려난 형제 가운데 많아야 한 사람이 갈라선다. 주인공을 바꾸기 바로 앞에 부른다 (Game.line_head).
static func pass_on(game, old: String, h: String) -> void:
	if not Houses.on(game) or not game.people.has(old) or game.skipping:
		return
	var ls := rivals(game, old)
	var w: Array = ls.filter(func(r): return r["id"] == h)
	# 후계에서 뺀 자녀는 후보에 없지만 원망은 남아 있다
	var cut: Array = kids(game, old).filter(func(g): return is_out(game, g["id"]) and g["st"] == "act")
	if not w.is_empty():
		var worst: Array = []
		for g in cut:
			worst.append([0.5 * Difficulty.v(game, "court", "rival"), g["id"], -60])
		for r in ls:
			if r["id"] != h:
				worst.append([split_chance(game, r, w[0]), r["id"], -40])
		worst.sort_custom(func(a, b): return a[0] > b[0])
		for x in worst:
			var g: Dictionary = game.people[x[1]]
			if randf() >= x[0]:
				continue
			var text := ""
			if can_part(game, g):
				_part(game, x[1], x[2], "후계를 다투고 갈라섬")
				text = "%s이(가) 후계를 다투다 갈라져 나가 새 집안을 세웠다." % g["name"]
				game.add_chron("%s, 후계를 다투고 갈라서다." % g["name"], "fork")
			else:
				text = "%s이(가) 뒤를 이은 %s에게 등을 돌렸다." % [g["name"], game.people[h]["name"]]
			Bonds.add(game, x[1], h, -40)
			Bonds.add(game, h, x[1], -30)
			_say(game, text, "bad")
			Posting.note(game, old, text)
			break
	game.houses["line"] = {"named": "", "named_y": -99, "out": [], "calm": {}}


# ───────────── 해마다 ─────────────
static func yearly(game) -> void:
	if not on(game) or game.skipping or game.over:
		return
	var ln := _line(game)
	if ln["named"] != "" and (not game.people.has(ln["named"]) or game.people[ln["named"]]["st"] == "dead" or game.people[ln["named"]].get("barred", false)):
		ln["named"] = ""
		ln["calm"].clear()
	for g in game.people.values():
		if g["clan"] != game.lead or g["st"] == "dead":
			continue
		var n: int = game.age(g)
		# 기록에 나오는 사람의 성격은 지어내지 않는다
		if g.get("fic", false) and not g.has("temper") and n >= TEMPER_AGE:
			g["temper"] = TEMPERS.keys().pick_random()
			if g["father"] == game.hero and n < ADULT:
				_say(game, "%s의 성격이 드러났다. %s: %s." % [g["name"], TEMPERS[g["temper"]][0], TEMPERS[g["temper"]][1]], "info")
		var sc: Dictionary = g.get("school", {})
		if not sc.is_empty() and not sc["done"] and n >= GROWN:
			sc["done"] = true
			var k := int(sc["kind"])
			g["s"][k] = mini(99, int(g["s"][k]) + gain(int(sc["v"])))
			_say(game, "%s의 배움이 끝났다. %s +%d." % [g["name"], Bonds.STATS[k], gain(int(sc["v"]))])
		if g["father"] == game.hero and n == SCHOOL[0]:
			_say(game, "%s이(가) 여섯 살이 되었다. 「후계」에서 스승을 붙일 수 있다." % g["name"], "info")


static func _say(game, msg: String, kind: String = "good") -> String:
	return Houses._said(game, msg, kind)
