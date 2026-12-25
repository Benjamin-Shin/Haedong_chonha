class_name Travel
extends RefCounted
## 관리 이동: 군사 없이 사람만, 여러 성을 지나 먼 우리 성으로 옮긴다. 설명은 docs/travel.md.
## 길을 떠난 사람에게는 people[id]["trip"] = {f: 섬기는 나라, from: 떠난 성, at: 지금 머무는 성, to: 가는 성}이 붙는다.
## 떠난 사람도 어느 성엔가 있으므로 "c"는 늘 at과 같다. 다른 일(부름, 함락 …)로 "c"나 섬기는 나라가 바뀌면 이동은 저절로 무효가 된다 (on).

const STEP := 3   # 한 계절에 지나는 성의 수
const RAIL := 6   # 철도가 놓인 나라
const HAUL := 3   # 철도로 부대가 한 번에 지나는 성의 수


## 길을 가는 중인가. 길 위의 사람은 어느 성에서도 일하지 않는다 (Game.gens_in이 뺀다).
static func on(g: Dictionary) -> bool:
	return g.has("trip") and g["st"] == "act" and g["trip"]["at"] == g["c"] and g["trip"]["f"] == g["f"]


# ───────────── 길 찾기 ─────────────
## 이 나라 사람이 지날 수 있는 성인가: 우리 성, 동맹과 종주국·속국의 성
static func open(game, f: String, cid: String) -> bool:
	var o: String = game.cities[cid]["f"]
	return o == f or game.bonded(f, o)


## 맞닿은 성의 id들
static func near(game, cid: String) -> Array:
	return game.neighbors(cid).map(func(c): return c["id"])


## from에서 갈 수 있는 성마다의 거리 {성: 칸 수}
static func reach(game, f: String, from: String) -> Dictionary:
	var dist := {from: 0}
	var queue: Array = [from]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		for n in near(game, id):
			if not dist.has(n) and open(game, f, n):
				dist[n] = dist[id] + 1
				queue.append(n)
	return dist


## 가장 짧은 길: 지나는 성들 (떠나는 성은 빼고 닿는 성까지). 길이가 같으면 우리 성을 먼저 지난다. 길이 없으면 [].
static func route(game, f: String, from: String, to: String) -> Array:
	var dist := reach(game, f, from)
	if from == to or not dist.has(to):
		return []
	var out: Array = [to]
	while dist[out[0]] > 1:
		var back: Array = near(game, out[0]).filter(func(n): return dist.get(n, -1) == dist[out[0]] - 1)
		var own: Array = back.filter(func(n): return game.cities[n]["f"] == f)
		out.push_front((back if own.is_empty() else own)[0])
	return out


static func step(game, f: String) -> int:
	return RAIL if Tech.k(game, f, "rail") > 0 else STEP


static func seasons(steps: int, pace: int = STEP) -> int:
	return ceili(steps / float(pace))


## 부대가 곧바로 옮겨 갈 수 있는 우리 성들: 맞닿은 성, 철도가 있으면 이어진 우리 성을 셋까지
static func haul(game, src: Dictionary) -> Array:
	var f: String = src["f"]
	var dist := {src["id"]: 0}
	var queue: Array = [src["id"]]
	var far := HAUL if Tech.k(game, f, "rail") > 0 else 1
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if dist[id] < far:
			for n in near(game, id):
				if not dist.has(n) and game.cities[n]["f"] == f:
					dist[n] = dist[id] + 1
					queue.append(n)
	return dist.keys().slice(1)


## 이 성에서 사람을 보낼 수 있는 우리 성들
static func targets(game, src: Dictionary) -> Array:
	return reach(game, src["f"], src["id"]).keys().filter(func(id): return id != src["id"] and game.cities[id]["f"] == src["f"])


## 앞으로 몇 계절 뒤에 닿는가. 길이 끊겼으면 0
static func left(game, g: Dictionary) -> int:
	return seasons(route(game, g["f"], g["trip"]["at"], g["trip"]["to"]).size(), step(game, g["f"]))


# ───────────── 떠나기와 멈추기 ─────────────
## 성의 명령 횟수는 쓰지 않는다. 걸음은 계절이 끝날 때 옮긴다 (season).
static func cmd_go(game, src: Dictionary, dst: Dictionary, gids: Array) -> String:
	var path := route(game, src["f"], src["id"], dst["id"])
	var who: Array = game.gens_in(src["id"], src["f"]).filter(func(g): return g["id"] in gids)
	if path.is_empty() or who.is_empty() or dst["f"] != src["f"]:
		return ""
	for g in who:
		g["trip"] = {"f": g["f"], "from": src["id"], "at": src["id"], "to": dst["id"]}
	_after(game, who)
	return Josa.fix("%s이(가) %s에서 %s(으)로 길을 떠났다. %d칸, %d계절 뒤 도착." % [names(who), src["name"], dst["name"], path.size(), seasons(path.size(), step(game, src["f"]))])


## 플레이어가 이 사람의 이동을 멈출 수 있는가: 우리 성에 머무는 동안, 나라를 다스리거나 그 성의 성주이거나 주인공 자신일 때
static func can_stop(game, g: Dictionary) -> bool:
	if not on(g) or g["f"] != game.player or game.cities[g["c"]]["f"] != g["f"]:
		return false
	return game.commands_nation() or g["id"] == game.hero or game.controlled_cities().any(func(c): return c["id"] == g["c"])


static func stop(game, g: Dictionary) -> String:
	if not can_stop(game, g):
		return ""
	g.erase("trip")
	_after(game, [g])
	return Josa.fix("%s이(가) 길을 멈추고 %s에 머문다." % [g["name"], game.cities[g["c"]]["name"]])


## 스스로 정한 일이므로 사건 화면으로 다시 알리지 않고, 성 창고를 닫거나 연다
static func _after(game, who: Array) -> void:
	if who.any(func(g): return g["id"] == game.hero):
		Posting.seen(game)
		game.sync_fief()


## 이 나라에서 길을 가는 사람들
static func travellers(game, f: String) -> Array:
	return game.people.values().filter(func(g): return g["f"] == f and on(g))


static func names(who: Array) -> String:
	var out := ", ".join(who.slice(0, 5).map(func(g): return g["name"]))
	return out if who.size() <= 5 else out + " 외 %d명" % (who.size() - 5)


# ───────────── 계절마다 ─────────────
static func season(game) -> void:
	var came := {}   # 닿은 성 -> 사람들
	for g in game.people.values():
		if not g.has("trip"):
			continue
		if not on(g):
			_broken(game, g)
			continue
		var trip: Dictionary = g["trip"]
		var to: String = trip["to"]
		var lost: bool = game.cities[to]["f"] != g["f"]
		var path := [] if lost else route(game, g["f"], trip["at"], to)
		if path.is_empty():
			var why := "%s이(가) 남의 땅이 되어" % game.cities[to]["name"] if lost else "%s(으)로 가는 길이 끊겨" % game.cities[to]["name"]
			_halt(game, g, why)
			continue
		var next: String = path[mini(step(game, g["f"]), path.size()) - 1]
		g["c"] = next
		trip["at"] = next
		if next == to:
			Posting.note(game, g["id"], "%s에서 길을 떠나 %s에 도착했다." % [game.cities[trip["from"]]["name"], game.cities[to]["name"]])
			g.erase("trip")
			if g["f"] == game.player:
				came[to] = came.get(to, []) + [g]
	for id in came:
		game.add_log("%s이(가) %s에 도착했다." % [names(came[id]), game.cities[id]["name"]], "good")


## 더 갈 수 없다. 머물던 성이 우리 성이면 그곳에 남고, 아니면 가장 가까운 우리 성으로 간다.
static func _halt(game, g: Dictionary, why: String) -> void:
	g.erase("trip")
	if game.cities[g["c"]]["f"] != g["f"]:
		g["c"] = haven(game, g["f"], g["c"])
	var msg := Josa.fix("%s %s이(가) 이동을 멈추고 %s에 머문다." % [why, g["name"], game.cities[g["c"]]["name"]])
	Posting.note(game, g["id"], msg)
	if g["f"] == game.player:
		game.add_log(msg, "bad")
		if game.commands_nation():
			game.travel_news.append(msg)


## 부름, 함락, 귀순 같은 다른 일로 자리가 바뀌어 이동이 무효가 되었다. 남의 성에 홀로 남지 않게만 한다.
static func _broken(game, g: Dictionary) -> void:
	g.erase("trip")
	if g["st"] == "act" and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"] and game.cities.has(g["c"]) and game.cities[g["c"]]["f"] != g["f"]:
		g["c"] = haven(game, g["f"], g["c"])


## 남의 땅까지 세어 가장 가까운 우리 성. 하나도 없으면 있던 성
static func haven(game, f: String, from: String) -> String:
	var seen := {from: true}
	var queue: Array = [from]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if game.cities[id]["f"] == f:
			return id
		for n in near(game, id):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return from
