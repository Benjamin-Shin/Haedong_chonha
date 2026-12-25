class_name Prowl
extends RefCounted
## 컴퓨터 나라의 염탐: 이웃 나라가 우리 성에 첩자를 보낸다. 실패하면 우리가 안다. 설명은 docs/spy.md.
## 상태는 Game.prowl에 담겨 함께 저장된다.
##   t 마지막으로 첩자가 온 계절, ask 처분을 기다리는 일 {k: "fled"|"caught", c: 성, w: 알아챈 사람, f: 보낸 나라, who: 첩자, home: 첩자가 있던 성},
##   news 왕이 처분한 일을 주인공에게 알리는 글, eyes {우리 성: {f: 엿본 나라, until}}

const RATE := 0.15
const REST := 4               # 첩자가 다녀간 뒤 다음 첩자까지 적어도 이만큼
const EDGE := 0.04            # 엿본 성을 칠 때 더하는 승산
const RANSOM := 200
const FREED := 8              # 돌려보냈을 때 관계
const FREED_FAITH := 2
const SOLD := -3
const GRILLED := -8


static func fresh() -> Dictionary:
	return {"t": -REST, "ask": {}, "news": "", "eyes": {}}


# ───────────── 첩자가 오다 ─────────────
static func season(game) -> void:
	if not game.prowl["ask"].is_empty():
		answer(game, king_pick(game))   # 답하지 않고 넘긴 일은 나라에서 알아서 한다
	if game.skipping or game.over or game.t < Difficulty.v(game, "fight", "grace") or game.t - int(game.prowl["t"]) < REST or randf() >= RATE:
		return
	var ways := targets(game)
	if ways.is_empty():
		return
	var w: Dictionary = ways.pick_random()
	var men := agents(game, w["f"])
	if not men.is_empty():
		come(game, w["f"], w["c"], men.pick_random()["id"])


## 첩자가 올 수 있는 길 [{f, c}]: 우리를 칠 수 있는 이웃 나라와, 그 나라와 맞닿은 우리 성
static func targets(game) -> Array:
	var out: Array = []
	for c in game.cities_of(game.player):
		for o in game.neighbors(c["id"]):
			var f: String = o["f"]
			if f == game.player or game.facs[f]["ruler"] == "" or game.no_strike(f, game.player) or game.at_peace(f, game.player) or game.get_rel(f, game.player) >= 35:
				continue
			if not out.any(func(x): return x["f"] == f and x["c"] == c["id"]):
				out.append({"f": f, "c": c["id"]})
	return out


## 그 나라가 보낼 만한 사람 다섯, 지력이 높은 순. 왕은 가지 않는다
static func agents(game, f: String) -> Array:
	var out: Array = game.gens_of(f).filter(func(g): return g["st"] == "act" and g["id"] != game.facs[f]["ruler"] and not Travel.on(g) and not Pacts.held(game, g))
	out.sort_custom(func(a, b): return a["s"][2] > b["s"][2])
	return out.slice(0, 5)


## 첩자가 뜻을 이룰 가망(%). 우리가 보낼 때와 같은 셈이고, 난이도는 거꾸로 든다
static func chance(game, g: Dictionary, cid: String) -> int:
	return clampi(roundi(Spy.skill(g) - Spy.GUARD[Spy.guard(game, cid)]["cut"] - Difficulty.v(game, "dip", "spy")), 5, 90)


## 첩자 한 사람이 다녀간다. 성공하면 우리는 모른다
static func come(game, f: String, cid: String, gid: String) -> void:
	game.prowl["t"] = game.t
	if randi_range(1, 100) <= chance(game, game.people[gid], cid):
		game.prowl["eyes"][cid] = {"f": f, "until": game.t + Spy.LAST}
		return
	var w := Spy.watcher(game, cid)
	if not w.is_empty():
		game._gain(w, Spy.MERIT, 0)
	game.prowl["ask"] = {"k": "caught" if randf() < Spy.CAUGHT else "fled", "c": cid, "w": w.get("id", ""), "f": f, "who": gid, "home": game.people[gid]["c"]}
	if game.commands_nation():
		game.add_log(story(game), "bad")
		return
	# 나라를 다스리지 않으면 왕이 처분한다. 그 성의 성주이거나 그 성에 머무는 주인공에게는 창으로도 알린다
	var near: bool = game.people.has(game.hero) and game.people[game.hero]["c"] == cid
	var said := story(game)
	game.add_log(said, "bad")
	var done := answer(game, king_pick(game))
	if near:
		game.prowl["news"] = said if done == "" else "%s\n%s" % [said, done]


## 이 나라가 우리 성의 사정을 알고 있는가
static func eyes(game, f: String, cid: String) -> bool:
	var x: Dictionary = game.prowl["eyes"].get(cid, {})
	return game.cities[cid]["f"] == game.player and x.get("f", "") == f and int(x["until"]) > game.t


# ───────────── 알려지고, 처분하다 ─────────────
## 들킨 첩자를 알리는 글. 달아났으면 어느 나라가 보냈는지 모른다
static func story(game) -> String:
	var a: Dictionary = game.prowl["ask"]
	var c: String = game.cities[a["c"]]["name"]
	var w: String = game.people[a["w"]]["name"] if game.people.has(a["w"]) else ""
	var s := ""
	if a["k"] == "fled":
		s = "%s이(가) %s에 숨어든 첩자를 알아챘으나 놓쳤다. 누가 보냈는지는 알 수 없다." % [w, c] if w != "" else "%s에 숨어든 첩자가 들켜 달아났다. 누가 보냈는지는 알 수 없다." % c
	else:
		var who: String = game.people[a["who"]]["name"]
		s = "%s이(가) %s에 숨어든 %s의 첩자 %s을(를) 붙잡았다." % [w, c, game.fname(a["f"]), who] if w != "" else "%s에 숨어든 %s의 첩자 %s이(가) 붙잡혔다." % [c, game.fname(a["f"]), who]
	return Josa.fix(s)


static func options(game) -> Array:
	var a: Dictionary = game.prowl["ask"]
	return [
		{"id": "free", "text": "돌려보낸다 (관계 +%d, 신의 +%d)" % [FREED, FREED_FAITH], "ok": true},
		{"id": "sell", "text": "몸값으로 금 %d을(를) 받는다 (관계 %d)" % [RANSOM, SOLD], "ok": game.facs[a["f"]]["gold"] >= RANSOM},
		{"id": "grill", "text": "가두고 캐묻는다 (%s의 사정을 %d계절 동안 안다, 관계 %d)" % [game.cities[_home(game)]["name"], Spy.LAST, GRILLED], "ok": true}]


## 캐물어 알아낼 성: 첩자가 있던 성. 그 사이 주인이 바뀌었으면 그 나라의 도읍
static func _home(game) -> String:
	var a: Dictionary = game.prowl["ask"]
	return a["home"] if game.cities[a["home"]]["f"] == a["f"] else game.capital(a["f"])


static func king_pick(game) -> String:
	var a: Dictionary = game.prowl["ask"]
	if game.get_rel(game.player, a["f"]) >= 10:
		return "free"
	return "sell" if game.facs[a["f"]]["gold"] >= RANSOM else "grill"


## 처분하고 결과를 적은 글을 돌려준다. 달아난 첩자나 그 사이 망한 나라의 첩자면 ""
static func answer(game, id: String) -> String:
	var a: Dictionary = game.prowl["ask"]
	if a.is_empty() or a["k"] == "fled" or not game.facs[a["f"]]["alive"]:
		game.prowl["ask"] = {}
		return ""
	var g: Dictionary = game.people[a["who"]]
	var n: String = game.fname(a["f"])
	var msg := ""
	game.meet(a["who"], "우리 성에서 붙잡힌 첩자")
	match id:
		"sell":
			game.facs[a["f"]]["gold"] -= RANSOM
			game.facs[game.player]["gold"] += RANSOM
			Pacts.move(game, game.player, a["f"], SOLD, "몸값을 치른 첩자")
			msg = "%s에서 몸값으로 금 %d을(를) 받고 %s을(를) 돌려보냈다." % [n, RANSOM, g["name"]]
		"grill":
			var home := _home(game)
			g["held_t"] = game.t + Spy.HELD
			Spy.reveal(game, home, Spy.LAST)
			Pacts.move(game, game.player, a["f"], GRILLED, "가둔 첩자")
			msg = "%s을(를) 캐물어 %s의 사정을 알아냈다. %d계절 동안 보인다." % [g["name"], game.cities[home]["name"], Spy.LAST]
		_:
			Pacts.move(game, game.player, a["f"], FREED, "돌려보낸 첩자")
			Pacts.faith(game, game.player, FREED_FAITH)
			msg = "%s을(를) %s(으)로 돌려보냈다." % [g["name"], n]
	game.prowl["ask"] = {}
	msg = Josa.fix(msg)
	game.add_log(msg, "info")
	return msg
