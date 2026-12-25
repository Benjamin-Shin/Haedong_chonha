class_name Renown
extends RefCounted
## 나라별 인재: 어느 나라에 누가 있는지를 플레이어가 아는 만큼만 모은다. 창은 scripts/ui/talent_window.gd, 설명은 docs/talent_window.md.
## 우리 사람은 모두, 남의 사람은 사정을 아는 성(Spy.sees)에 있을 때만 보인다. 왕과 천하에 이름난 몇은 이름만 안다.

const FAMED := 3             # 나라마다 소문으로 이름이 알려지는 사람 수
const FAME_MIN := 370        # 다섯 능력을 더해 이만큼은 되어야 소문이 난다


## 살아 있는 나라: 우리나라가 먼저, 그다음은 성이 많은 순
static func nations(game) -> Array:
	var n := {}
	for f in GameData.faction_ids():
		if game.facs.has(f) and game.facs[f]["alive"]:
			n[f] = 0
	for c in game.cities.values():
		if n.has(c["f"]):
			n[c["f"]] += 1
	var out: Array = n.keys().filter(func(f): return n[f] > 0 or f == game.player)
	out.sort_custom(func(a, b):
		if (a == game.player) != (b == game.player):
			return a == game.player
		return n[a] > n[b] if n[a] != n[b] else a < b)
	return out


## 이 나라의 성 가운데 사정을 아는 성: [아는 수, 모두]. 성의 수는 지도에 늘 보인다
static func scope(game, f: String) -> Array:
	var all: Array = game.cities_of(f)
	return [all.filter(func(c): return Spy.sees(game, c["id"])).size(), all.size()]


static func total(g: Dictionary) -> int:
	return g["s"][0] + g["s"][1] + g["s"][2] + g["s"][3] + g["s"][4]


## 나라마다 아는 사람들: {나라: {known: [벼슬아치와 재야], named: [이름만 아는 사람]}}.
## 재야는 머무는 성의 나라에 넣는다. named의 차례로 능력을 짐작할 수 없게 왕 다음은 이름순이다
static func book(game, fs: Array) -> Dictionary:
	var out := {}
	var staff := {}
	for f in fs:
		out[f] = {"known": [], "named": []}
		staff[f] = []
	var sees := {}
	for id in game.cities:
		sees[id] = Spy.sees(game, id)
	for g in game.people.values():
		var at: bool = sees.get(g["c"], false)
		if g["st"] == "act" and out.has(g["f"]):
			staff[g["f"]].append(g)
			if at or g["f"] == game.player:
				out[g["f"]]["known"].append(g)
		elif g["st"] == "free" and at and out.has(game.cities[g["c"]]["f"]):
			out[game.cities[g["c"]]["f"]]["known"].append(g)
	for f in fs:
		if f == game.player:
			continue
		var king: String = game.facs[f]["ruler"]
		var top: Array = staff[f].filter(func(g): return g["id"] != king and total(g) >= FAME_MIN)
		top.sort_custom(func(a, b): return total(a) > total(b) if total(a) != total(b) else a["id"] < b["id"])
		top = top.slice(0, FAMED)
		top.sort_custom(func(a, b): return a["name"] < b["name"])
		if king != "" and game.people.has(king):
			top.push_front(game.people[king])
		out[f]["named"] = top.filter(func(g): return not sees.get(g["c"], false))
	return out
