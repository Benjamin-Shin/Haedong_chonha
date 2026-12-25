class_name Princes
extends RefCounted
## 왕실의 후계 다툼: 왕자들의 네 점수, 편들기와 중립, 왕이 죽은 뒤의 결판, 궁중의 난. 설명은 docs/princes.md.
##
## 주인공이 벼슬하는 나라에서만 돈다. 주인공이 왕이면 태자는 「후계」(heirs.gd)에서 세운다.
## 상태는 Game.houses["crown"]에 담겨 함께 저장된다.
##   king 지금 왕, side 편든 왕자 ("" = 중립, 주인공 자신이면 직접 겨룬다), push {왕자: 우리가 보탠 힘}
##   help_y 힘을 보탠 해, plead_y 왕에게 말한 해, seen 알렸는가, told {new, text} 새 왕을 알리는 창에 붙일 글

const MAX := 4
const RIGHT := [50, 38, 28, 20]   # 태어난 순서의 명분
const KIN_RIGHT := 15             # 왕의 형제와 조카
const NAMED := 40                 # 역사에서 왕위를 이은 사람은 태자로 세워져 있다. 천하에서는 보태지 않는다
const LUCK := 8                   # 결판의 운 (위아래로)
const HELP_COST := 100
const HELP := 6
const HELP_MAX := 30
const TURN_FAME := 10             # 편을 바꾸면 잃는 명성
const FILL_AGE := 38              # 왕이 이 나이를 넘으면 기록에 없는 왕자가 나타날 수 있다
const WIDE := 45                  # 점수 차이가 이보다 작으면 난이 날 수 있다


static func _st(game) -> Dictionary:
	var f: String = game.people[game.hero]["f"]
	var king: String = game.facs[f]["ruler"] if game.facs.has(f) else ""
	var s: Dictionary = game.houses.get("crown", {})
	if s.get("king", "") != king:
		s = {"king": king, "side": "", "push": {}, "help_y": -9999, "plead_y": -9999, "seen": false, "told": s.get("told", {})}
		game.houses["crown"] = s
	return s


static func side(game) -> String:
	return game.houses.get("crown", {}).get("side", "")


## 주인공이 왕을 섬기는 벼슬아치나 왕족인가
static func on(game) -> bool:
	if not Houses.on(game) or game.over or game.skipping or not game.people.has(game.hero):
		return false
	var g: Dictionary = game.people[game.hero]
	if g["st"] != "act" or not game.facs.has(g["f"]) or not game.facs[g["f"]]["alive"]:
		return false
	var king: String = game.facs[g["f"]]["ruler"]
	return king != "" and king != game.hero and game.people.has(king) and game.people[king]["royal"]


## 기록에 나오는 다음 왕. 아직 나타나지 않았어도 왕이 천수를 누리는 동안 나타날 사람이면 그 사람이다. 기록이 끊겼으면 "".
static func record(game, f: String, king: String) -> String:
	for g in game.royals_of(f, king):
		if not g.get("fic", false) and g["id"] != king:
			return g["id"]
	if not game.people.has(king):
		return ""
	var due := ""
	for g in game.people.values():
		if g["royal"] and g["st"] == "wait" and not g.get("fic", false) and g["f"] == f and g["clan"] == game.people[king]["clan"] and int(g["a"]) <= int(game.people[king]["d"]) \
				and (due == "" or int(g["a"]) < int(game.people[due]["a"])):
			due = g["id"]
	return due


## 왕위를 두고 다투는 나라인가. 실록에서는 기록에 있는 왕들이 역사대로 잇는다. 주인공이 왕족이면 직접 겨룰 수 있다.
static func open(game, f: String, king: String) -> bool:
	return unsettled(game, f, king) or is_prince(game, f, king)


## 역사에 묶이지 않은 자리인가: 실록이 아니거나, 이 왕실의 기록이 끊겼다
static func unsettled(game, f: String, king: String) -> bool:
	if game.fixity != "silrok":
		return true
	return not game.people.values().any(func(g): return g["royal"] and not g.get("fic", false) and g["id"] != king and g["f"] == f and g["st"] in ["act", "wait"] and g["clan"] == game.people[king]["clan"])


## 왕위를 이을 수 있는 핏줄: 왕족과, 왕족으로 적혀 있지 않은 왕의 자녀 (예: 이성계의 아들들)
static func blood(game, f: String, king: String) -> Array:
	var out: Array = game.royals_of(f, king)
	for g in game.people.values():
		if g["father"] == king and g["st"] == "act" and g["f"] == f and not g in out:
			out.append(g)
	return out.filter(func(g): return g["id"] != king and game.age(g) >= Heirs.ADULT and g["clan"] == game.people[king]["clan"])


static func is_prince(game, f: String, king: String) -> bool:
	return blood(game, f, king).any(func(g): return g["id"] == game.hero)


## 왕위를 다투는 사람들. 합이 큰 순으로 많아야 넷이고, 태자와 주인공과 우리가 편든 사람은 늘 든다.
## 하나마다 {id, right, able, back, trust, sum, named}
static func rivals(game, f: String, king: String) -> Array:
	var ls := blood(game, f, king)
	var rec := record(game, f, king)
	if rec != "" and not ls.any(func(g): return g["id"] == rec):
		ls.append(game.people[rec])
	var sons: Array = ls.filter(func(g): return g["father"] == king)
	Heirs._by_age(game, sons)
	var ids: Array = sons.map(func(g): return g["id"])
	var out: Array = ls.map(func(g): return _score(game, king, g, ids.find(g["id"]), g["id"] == rec and game.fixity != "cheonha"))
	out.sort_custom(func(a, b): return a["sum"] > b["sum"] or a["sum"] == b["sum"] and a["id"] < b["id"])
	var must: Array = [rec, game.hero, side(game)]
	var top: Array = out.filter(func(r): return r["id"] in must)
	for r in out:
		if top.size() >= MAX:
			break
		if not r in top:
			top.append(r)
	top.sort_custom(func(a, b): return a["sum"] > b["sum"] or a["sum"] == b["sum"] and a["id"] < b["id"])
	return top


static func _score(game, king: String, g: Dictionary, order: int, rec: bool) -> Dictionary:
	var right: int = RIGHT[mini(order, RIGHT.size() - 1)] if order >= 0 else KIN_RIGHT
	if g.get("gender", "m") == "f":
		right -= 15
	if rec:
		right += NAMED
	var able := 0
	for v in g["s"]:
		able += int(v)
	able = roundi(able / 5.0)
	var back: int = int(g.get("off", 0)) * 8 + mini(15, int(g.get("fame", 0)) / 8)
	var l := Party.leader_of(game, g["id"]) if g["st"] == "act" else ""
	if l != "" and Party.members(game, l).size() >= 2:
		back += roundi(Party.share(game, l) * 40)
	if side(game) == g["id"]:
		back += weight(game)
	back += int(game.houses.get("crown", {}).get("push", {}).get(g["id"], 0))
	var trust: int = (Bonds.bond(game, king, g["id"]) + Bonds.bond(game, g["id"], king)) / 2
	var r := {"id": g["id"], "right": clampi(right, 0, 100), "able": clampi(able, 0, 100), "back": clampi(back, 0, 100), "trust": clampi(trust, 0, 100), "named": rec}
	r["sum"] = r["right"] + r["able"] + r["back"] + r["trust"]
	return r


## 우리가 편들면 보태지는 지지: 벼슬과 계파의 몫. 스스로 겨루면 이미 자기 점수에 들어 있다.
static func weight(game) -> int:
	var g: Dictionary = game.pv(game.people[game.hero])
	return 0 if side(game) == game.hero else 3 + int(g["off"]) * 4 + roundi(Party.my_share(game, game.hero) * 20)


static func _here(game) -> Array:
	var f: String = game.people[game.hero]["f"]
	return [f, game.facs[f]["ruler"]]


## 「왕위 다툼」을 열 수 있는가: 다툴 사람이 둘 이상일 때
static func live(game) -> bool:
	if not on(game):
		return false
	var h := _here(game)
	return open(game, h[0], h[1]) and rivals(game, h[0], h[1]).size() >= 2


static func list(game) -> Array:
	var h := _here(game)
	return rivals(game, h[0], h[1])


# ───────────── 할 일 ─────────────
static func can_side(game, id: String) -> bool:
	if not live(game) or id == side(game):
		return false
	var h := _here(game)
	return id == "" or game.hero_ap > 0 and list(game).any(func(r): return r["id"] == id) and (id == game.hero or unsettled(game, h[0], h[1]))


## 한 왕자의 편에 선다. 주인공 자신이면 왕위에 나선다. ""이면 손을 뗀다.
static func take_side(game, id: String) -> String:
	if not can_side(game, id):
		return ""
	var s := _st(game)
	var old: String = s["side"]
	var msg := ""
	if old != "":
		var me: Dictionary = game.pv(game.people[game.hero])
		me["fame"] = maxi(0, int(me["fame"]) - TURN_FAME)
		if old != game.hero:
			Bonds.add(game, old, game.hero, -30)
		msg = " 뜻을 바꾸어 명성을 %d 잃었다." % TURN_FAME
	s["side"] = id
	if id == "":
		return _say(game, "왕위를 다투는 일에서 손을 뗐다." + msg, "info")
	game.hero_ap -= 1
	for r in list(game):
		if r["id"] != id and r["id"] != game.hero:
			Bonds.add(game, r["id"], game.hero, -10)
	if id == game.hero:
		return _say(game, "왕위에 뜻을 두었다. 다른 왕족들이 경계한다." + msg)
	Bonds.add(game, id, game.hero, 20)
	return _say(game, "%s의 편에 섰다. 다른 왕자들과는 멀어졌다.%s" % [game.people[id]["name"], msg])


static func can_help(game) -> bool:
	return live(game) and side(game) != "" and game.hero_ap > 0 and int(_st(game)["help_y"]) != game.year() \
		and int(_st(game)["push"].get(side(game), 0)) < HELP_MAX and int(game.pv(game.people[game.hero])["gold"]) >= HELP_COST


## 금을 들여 사람을 모은다. 한 해에 한 번.
static func help(game) -> String:
	if not can_help(game):
		return ""
	var s := _st(game)
	game.hero_ap -= 1
	game.people[game.hero]["gold"] -= HELP_COST
	s["help_y"] = game.year()
	s["push"][s["side"]] = mini(HELP_MAX, int(s["push"].get(s["side"], 0)) + HELP)
	if s["side"] != game.hero:
		Bonds.add(game, s["side"], game.hero, 4)
	if s["side"] == game.hero:
		return _say(game, "나를 따르는 사람을 모았다. 지지 +%d." % HELP)
	return _say(game, "%s을(를) 따르는 사람을 모았다. 지지 +%d." % [game.people[s["side"]]["name"], HELP])


static func can_plead(game) -> bool:
	return live(game) and side(game) != "" and game.hero_ap > 0 and int(_st(game)["plead_y"]) != game.year()


## 왕 앞에서 우리 쪽의 공을 말한다. 왕이 주인공을 믿을수록 잘 듣는다. 한 해에 한 번.
static func plead(game) -> String:
	if not can_plead(game):
		return ""
	var s := _st(game)
	var king: String = s["king"]
	game.hero_ap -= 1
	s["plead_y"] = game.year()
	if s["side"] == game.hero:
		Bonds.add(game, king, game.hero, 8)
		return _say(game, "왕을 가까이 모셨다. 왕의 신임이 올랐다.")
	var v := clampi(4 + Bonds.bond(game, king, game.hero) / 10, 2, 12)
	Bonds.add(game, king, s["side"], v)
	return _say(game, "왕에게 %s의 됨됨이를 말했다. 왕의 마음이 %d만큼 기울었다." % [game.people[s["side"]]["name"], v])


# ───────────── 결판 ─────────────
## 왕이 죽어 자리가 빌 때 누가 잇는가. 다툼이 없으면 "" (Game.succeed). usual은 다툼이 없으면 이을 사람.
static func decide(game, f: String, king: String, usual: String) -> String:
	if not Houses.on(game) or game.skipping or king == "" or king == game.hero or not game.people.has(game.hero):
		return ""
	var me: Dictionary = game.people[game.hero]
	if me["st"] != "act" or me["f"] != f or not game.people[king]["royal"]:
		return ""
	if not unsettled(game, f, king) and side(game) != game.hero:
		return ""   # 실록에서는 주인공이 나설 때만 역사가 바뀐다
	var ls: Array = rivals(game, f, king).filter(func(r): return game.people[r["id"]]["st"] == "act")
	# 뜻을 밝히지 않은 주인공은 다투지 않는다. 역사나 핏줄의 차례로 왕위가 돌아오면 받는다
	if side(game) != game.hero and usual != game.hero:
		ls = ls.filter(func(r): return r["id"] != game.hero)
	if ls.size() < 2:
		return ""
	for r in ls:
		r["at"] = int(r["sum"]) + randi_range(-LUCK, LUCK)
	ls.sort_custom(func(a, b): return a["at"] > b["at"])
	var s: Dictionary = game.houses.get("crown", {})
	s["fight"] = {"win": ls[0]["id"], "lose": ls[1]["id"], "gap": int(ls[0]["at"]) - int(ls[1]["at"])}
	game.houses["crown"] = s
	return ls[0]["id"]


static func trouble(game, gap: int, lose: String) -> float:
	if gap >= WIDE:
		return 0.0
	var p: float = 0.1 + (WIDE - gap) * 0.01 + Heirs.SPLIT.get(game.people[lose].get("temper", ""), 0.0)
	return clampf(p * Difficulty.v(game, "court", "rival"), 0.0, 0.75)


## 새 왕이 섰다. 진 사람과 주인공의 뒷일을 정한다 (Game.succeed). 역사 사건으로 왕이 바뀌었을 때는 yearly가 부른다.
static func settle(game, f: String, now: String) -> void:
	if not Houses.on(game) or not game.people.has(game.hero) or game.people[game.hero]["f"] != f:
		return
	var s: Dictionary = game.houses.get("crown", {})
	var mine: String = s.get("side", "")
	var fight: Dictionary = s.get("fight", {})
	var out: Array = []
	var riot := false
	if fight.get("win", "") == now and now != "":
		var w: String = game.people[now]["name"]
		var lose: Dictionary = game.people[fight["lose"]]
		riot = randf() < trouble(game, fight["gap"], fight["lose"])
		if riot:
			out.append("%s과(와) %s의 사람들이 궁궐에서 부딪쳤다." % [w, lose["name"]])
			var cap: String = game.capital(f)
			if game.cities.has(cap):
				game.cities[cap]["loy"] = maxi(0, int(game.cities[cap]["loy"]) - 8)
			game.add_chron("%s의 궁중에 난이 일어나다. %s이(가) %s을(를) 누르고 왕위에 오르다. (가상)" % [game.fname(f), w, lose["name"]], "fork")
			if lose["id"] != game.hero:
				# 기록에 나오는 사람을 지어낸 난으로 죽이지 않는다
				if lose.get("fic", false) and randf() < 0.4:
					game.kill_gen(lose["id"], "왕위를 다투다 목숨을 잃었다")
				else:
					_banish(game, lose)
					out.append("%s은(는) 먼 고을로 쫓겨났다." % lose["name"])
		else:
			out.append("%s이(가) %s과(와) 다툰 끝에 왕위를 이었다." % [w, lose["name"]])
			Bonds.add(game, now, lose["id"], -25)
			Bonds.add(game, lose["id"], now, -25)
	if mine != "" and now != "":
		if mine == now:
			if now != game.hero:
				out.append(_reward(game, now))
		elif not fight.is_empty():
			out.append(_punish(game, now, riot))
		else:
			out.append("우리가 편든 %s은(는) 왕위에 오르지 못했다." % game.people[mine]["name"] if mine != game.hero else "왕위는 다른 사람에게 돌아갔다.")
	elif riot:
		out.append("어느 편에도 서지 않은 우리는 화를 입지 않았다.")
	game.houses["crown"] = {"king": now, "side": "", "push": {}, "help_y": -9999, "plead_y": -9999, "seen": false, "told": {}}
	if not out.is_empty():
		var text := Offices.josa(" ".join(out))
		game.houses["crown"]["told"] = {"new": now, "text": text}
		game.add_log(text, "bad" if mine != "" and mine != now else "info")


static func _reward(game, now: String) -> String:
	var g: Dictionary = game.pv(game.people[game.hero])
	g["merit"] = int(g["merit"]) + 25
	g["fame"] = mini(999, int(g["fame"]) + 15)
	g["infl"] = mini(100, int(g["infl"]) + 15)
	g["gold"] = int(g["gold"]) + 200
	Bonds.add(game, now, game.hero, 30)
	Houses.with(game, now, 15, "왕위에 오르도록 도움")
	if Affairs.on(game):
		Affairs.deed(game, game.hero)
	game.add_chron("%s, 새 왕을 세운 공신이 되다." % g["name"], "turn")
	return "%s은(는) 공신이 되었다. 공적 +25, 명성 +15, 영향력 +15, 금 +200." % g["name"]


static func _punish(game, now: String, riot: bool) -> String:
	var g: Dictionary = game.pv(game.people[game.hero])
	Bonds.add(game, now, game.hero, -30)
	if not riot:
		g["off"] = maxi(1, int(g["off"]) - 1)
		g["merit"] = int(g["merit"]) / 2
		g["infl"] = maxi(0, int(g["infl"]) - 10)
		if Affairs.on(game):
			Affairs.sync(game)
		return "새 왕은 %s을(를) 멀리하고 벼슬을 낮추었다." % g["name"]
	if Peril.on(game):
		Peril.sync(game)
		Peril._send(game, g, "exile", randi_range(6, 12), maxi(1, int(g["off"]) - 1))
	else:
		_banish(game, g)
	return "%s은(는) 벼슬을 잃고 %s(으)로 쫓겨났다." % [g["name"], game.cities[g["c"]]["name"]]


## 벼슬을 거두고 도읍에서 먼 성으로 보낸다
static func _banish(game, g: Dictionary) -> void:
	game.pv(g)
	if Court.is_lord(game, g):
		Court.replace_lord(game, g["c"])
	g["c"] = Peril._far(game, g["f"], game.capital(g["f"]))
	g["st"] = "free"
	g["off"] = maxi(1, int(g["off"]) - 1)
	g["merit"] = int(g["merit"]) / 2
	g["infl"] = int(g["infl"]) / 2
	g.erase("trip")
	game.sync_fief()
	Posting.note(game, g["id"], "왕위 다툼에 져서 벼슬을 잃고 도읍에서 쫓겨났다.")


## 새 군주를 알리는 창에 붙일 글 (crown.gd)
static func told(game, now: String) -> String:
	var d: Dictionary = game.houses.get("crown", {}).get("told", {})
	return " " + d["text"] if d.get("new", "") == now and now != "" else ""


# ───────────── 해마다 ─────────────
static func yearly(game) -> void:
	if not Houses.on(game) or game.skipping or game.over or not game.people.has(game.hero):
		return
	var g: Dictionary = game.people[game.hero]
	if g["st"] != "act" or not game.facs.has(g["f"]):
		return
	var s: Dictionary = game.houses.get("crown", {})
	var king: String = game.facs[g["f"]]["ruler"]
	if s.get("king", king) != king and s.get("side", "") != "" and game.people[s["side"]]["f"] == g["f"]:
		settle(game, g["f"], king)   # 역사 사건으로 왕이 바뀌었다
	if not on(game):
		return
	s = _st(game)
	if s["side"] != "" and s["side"] != game.hero and (game.people[s["side"]]["st"] in ["dead", "free"] or game.people[s["side"]]["f"] != g["f"]):
		s["side"] = ""
	_fill(game, g["f"], king)
	if not s["seen"] and live(game):
		s["seen"] = true
		_say(game, "왕위를 두고 왕자들에게 사람이 모이고 있다. 주인공 화면의 「왕위 다툼」에서 편을 정할 수 있다.", "info")


## 기록이 적어 겨룰 왕자가 없으면 기록에 없는 왕자가 나타난다 (가상 인물). 왕 한 사람에 둘까지.
static func _fill(game, f: String, king: String) -> void:
	var k: Dictionary = game.people[king]
	if game.age(k) < FILL_AGE or not unsettled(game, f, king) or rivals(game, f, king).size() >= 3:
		return
	if game.people.values().filter(func(g): return g["father"] == king and g.get("fic", false)).size() >= 2 or randf() >= 0.35:
		return
	var n := randi_range(Heirs.ADULT, clampi(game.age(k) - 18, Heirs.ADULT, 28))
	var g: Dictionary = game._make_child(k, game.year() + 20 - n)
	if g["gender"] == "f":
		g["gender"] = "m"
		g["name"] = game._heir_name(str(g["clan"]), false)
	g["born"] = true
	g["st"] = "act"
	g["c"] = game.capital(f)
	g["d"] = maxi(int(g["d"]), game.year() + 15)
	g["temper"] = Heirs.TEMPERS.keys().pick_random()
	g["bio"] = "%s의 아들. 기록에 없는 가상의 왕자." % k["name"]


static func _say(game, msg: String, kind: String = "good") -> String:
	return Houses._said(game, msg, kind)
