class_name Spy
extends RefCounted
## 첩보: 다른 나라 성의 사정은 가려져 있고, 사람을 보내 알아내야 보인다. 설명은 docs/spy.md.
## 상태는 Game.intel {성 id: {f: 그때의 주인, until: 이 계절 전까지 보인다, tried: 마지막으로 사람을 보낸 계절}}에 담겨 함께 저장된다.
## 화면은 남의 성의 병력·살림·사람을 보이기 전에 늘 sees를 묻는다. 규칙(싸움, 컴퓨터 나라)은 이 상태를 보지 않는다.
## 컴퓨터 나라가 우리 성을 염탐하는 일은 prowl.gd에 있다.

const COST := 100
const LAST := 4               # 알아낸 것이 보이는 계절 수
const AFTER_BATTLE := 1       # 쳐 본 성은 그 계절이 끝날 때까지 보인다
const HELD := 2               # 붙잡힌 사람이 돌아오기까지의 계절 (Pacts.held)
const CAUGHT := 0.5           # 실패했을 때 붙잡힐 확률
const ANGER := -8             # 붙잡혔을 때 관계
const MERIT := 3
## 경계: 그 성에서 가장 높은 지력이 이 값 이상이면 그 단계. 가망에서 cut을 뺀다
const GUARD := [
	{"from": 0, "name": "허술함", "cut": 0},
	{"from": 60, "name": "보통", "cut": 12},
	{"from": 75, "name": "삼엄함", "cut": 26},
	{"from": 88, "name": "매우 삼엄함", "cut": 42},
]
const FAR := 4                # 우리 땅에서 한 칸 더 멀 때마다
const FAR_MAX := 28
const SHOWN := 8              # 창에 보이는 사람 수
const RATIOS := [0.25, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0]   # 모르는 나라의 군사는 이렇게 뭉뚱그려 견준다


# ───────────── 무엇이 보이는가 ─────────────
## 이 성의 병력과 살림, 사람이 플레이어에게 보이는가
static func sees(game, cid: String) -> bool:
	return open(game, cid) or left(game, cid) > 0


## 첩보 없이도 보이는 성: 우리 성, 동맹과 속국의 성, 주인공이 머무는 성
static func open(game, cid: String) -> bool:
	var f: String = game.cities[cid]["f"]
	if f == game.player or game.allied(game.player, f) or game.lord_of(f) == game.player:
		return true
	return game.mode != "nation" and game.people.has(game.hero) and game.people[game.hero]["st"] in ["act", "free", "civ"] and game.people[game.hero]["c"] == cid


## 알아낸 것이 앞으로 몇 계절 더 보이는가. 성의 주인이 바뀌면 쓸모없어진다
static func left(game, cid: String) -> int:
	var x: Dictionary = game.intel.get(cid, {})
	return maxi(0, int(x.get("until", 0)) - game.t) if x.get("f", "") == game.cities[cid]["f"] else 0


static func reveal(game, cid: String, seasons: int) -> void:
	var until: int = game.t + maxi(seasons, left(game, cid))
	var x: Dictionary = game.intel.get(cid, {})
	x["f"] = game.cities[cid]["f"]
	x["until"] = until
	game.intel[cid] = x


## 이 나라의 성을 모두 보고 있는가
static func knows(game, f: String) -> bool:
	return game.cities_of(f).all(func(c): return sees(game, c["id"]))


## 우리 군사가 그 나라 군사의 몇 배인가. 다 알지 못하면 뭉뚱그린 값
static func ratio(game, f: String) -> float:
	var r: float = game.total_troops(game.player) / maxf(1.0, game.total_troops(f))
	if knows(game, f):
		return r
	var best: float = RATIOS[0]
	for x in RATIOS:
		if absf(log(maxf(r, 0.01) / x)) < absf(log(maxf(r, 0.01) / best)):
			best = x
	return best


## 나라의 병력을 적는 말: 아는 나라는 수, 모르는 나라는 소문
static func army_text(game, f: String) -> String:
	if knows(game, f):
		var n: int = game.total_troops(f)
		return "%.1f만" % (n / 10000.0) if n >= 10000 else str(n)
	var r := ratio(game, f)
	if r <= 0.5: return "우리보다 훨씬 많다는 소문"
	if r < 1.0: return "우리보다 많다는 소문"
	if r == 1.0: return "우리와 비슷하다는 소문"
	if r < 3.0: return "우리보다 적다는 소문"
	return "우리보다 훨씬 적다는 소문"


## 모르는 성을 칠 때 어림하는 병력과 성벽: 남의 성들의 가운데 값
static func guess(game) -> Dictionary:
	var out := {}
	for k in ["tr", "def"]:
		var all: Array = game.cities.values().filter(func(c): return c["f"] != game.player).map(func(c): return c[k])
		all.sort()
		out[k] = all[all.size() / 2] if not all.is_empty() else 0
	return out


# ───────────── 사람을 보내기 ─────────────
## 그 성에서 지력이 가장 높은 사람. 없으면 {}
static func watcher(game, cid: String) -> Dictionary:
	var out := {}
	for g in game.gens_in(cid, game.cities[cid]["f"]):
		if out.is_empty() or g["s"][2] > out["s"][2]:
			out = g
	return out


static func guard(game, cid: String) -> int:
	var g := watcher(game, cid)
	var lv := 0
	for i in GUARD.size():
		if not g.is_empty() and g["s"][2] >= GUARD[i]["from"]:
			lv = i
	return lv


## 우리 땅에서 이 성까지의 칸 수
static func steps(game, cid: String) -> int:
	var seen := {cid: 0}
	var queue: Array = [cid]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if game.cities[id]["f"] == game.player:
			return seen[id]
		for n in game.neighbors(id):
			if not seen.has(n["id"]):
				seen[n["id"]] = seen[id] + 1
				queue.append(n["id"])
	return 99


## 첩보 솜씨: 경계와 거리를 빼기 전의 가망(%)
static func skill(g: Dictionary) -> float:
	return 60 + (g["s"][2] - 60) * 0.6


## 뜻을 이룰 가망(%). 경계는 단계로만 들어가므로, 이 수로 그 성 사람의 지력을 알아낼 수는 없다
static func chance(game, g: Dictionary, cid: String) -> int:
	var p: float = skill(g) - GUARD[guard(game, cid)]["cut"] - mini(FAR_MAX, maxi(0, steps(game, cid) - 1) * FAR)
	return clampi(roundi(p + Difficulty.v(game, "dip", "spy")), 5, 90)


## 첩보를 시킬 처지인가: 나라를 다스리거나, 성주이거나, 벼슬아치
static func eligible(game) -> bool:
	if game.over or game.skipping:
		return false
	return game.commands_nation() or game.people.has(game.hero) and game.people[game.hero]["st"] == "act" and not Travel.on(game.people[game.hero])


## 보낼 수 있는 사람, 지력이 높은 순. 왕은 온 나라에서, 성주는 맡은 성에서 고르고, 다른 벼슬아치는 스스로 간다. 성주와 왕은 자리를 비우지 못한다
static func agents(game) -> Array:
	if not eligible(game):
		return []
	var who: Array = []
	var own: Array = game.controlled_cities()
	if game.commands_nation():
		who = game.gens_of(game.player).filter(func(g): return g["st"] == "act" and g["id"] != game.facs[game.player]["ruler"])
	elif not own.is_empty():
		who = game.gens_in(own[0]["id"], own[0]["f"]).filter(func(g): return g["id"] != game.hero)
	else:
		who = [game.people[game.hero]]
	who = who.filter(func(g): return not Travel.on(g) and not Pacts.held(game, g) and int(g.get("spy_t", -1)) != game.t)
	who.sort_custom(func(a, b): return a["s"][2] > b["s"][2])
	return who.slice(0, SHOWN)


## 비용이 나가는 주머니: 나라 창고, 성주의 성 창고, 벼슬아치의 재산
static func purse(game) -> Dictionary:
	var own: Array = game.controlled_cities()
	return game.purse(own[0]) if not own.is_empty() else game.pv(game.people[game.hero])


## 지금 이 성에 사람을 보낼 수 없는 까닭. 보낼 수 있으면 ""
static func block(game, cid: String) -> String:
	if not eligible(game):
		return "벼슬이 있어야 첩보를 할 수 있습니다."
	if int(game.intel.get(cid, {}).get("tried", -1)) == game.t:
		return "이번 계절에는 이미 이 성에 사람을 보냈습니다."
	if purse(game)["gold"] < COST:
		return "금이 모자랍니다. 금 %d이(가) 있어야 합니다." % COST
	if agents(game).is_empty():
		return "보낼 사람이 없습니다. 왕과 성주는 자리를 비울 수 없고, 한 사람은 한 계절에 한 번만 갑니다."
	return ""


## 보내서 결과까지 치른다: {ok, text}. 할 수 없으면 {}
static func send(game, cid: String, gid: String) -> Dictionary:
	if open(game, cid) or block(game, cid) != "" or not agents(game).any(func(g): return g["id"] == gid):
		return {}
	var g: Dictionary = game.people[gid]
	var c: Dictionary = game.cities[cid]
	var p := chance(game, g, cid)
	purse(game)["gold"] -= COST
	g["spy_t"] = game.t
	if not game.intel.has(cid):
		game.intel[cid] = {}
	game.intel[cid]["tried"] = game.t
	var ok: bool = randi_range(1, 100) <= p
	var msg := ""
	if ok:
		reveal(game, cid, LAST)
		game._gain(g, MERIT, 0)
		msg = "%s이(가) %s의 사정을 알아냈다. %d계절 동안 병력과 살림, 사람이 보인다." % [g["name"], c["name"], LAST]
	else:
		var w := watcher(game, cid)
		if guard(game, cid) >= 1:
			msg = "지력이 높은 %s이(가) 눈치채 %s이(가) %s에서 아무것도 알아내지 못했다." % [w["name"], g["name"], c["name"]]
		else:
			msg = "%s이(가) %s에서 아무것도 알아내지 못했다." % [g["name"], c["name"]]
		if randf() < CAUGHT:
			g["held_t"] = game.t + HELD
			if gid == game.hero:
				game.hero_ap = 0
			Pacts.move(game, game.player, c["f"], ANGER, "붙잡힌 첩자")
			msg = "%s\n%s" % [msg, "%s에 붙잡혀 %d계절 뒤에야 돌아온다. 그동안 첩보나 사신을 맡지 못한다. 관계 %d" % [game.fname(c["f"]), HELD, ANGER]]
	msg = Josa.fix(msg)
	for line in msg.split("\n"):
		game.add_log(line, "good" if ok else "bad")
	game.changed.emit()
	return {"ok": ok, "text": msg}
