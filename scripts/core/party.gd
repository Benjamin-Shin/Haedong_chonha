class_name Party
extends RefCounted
## 계파: 한 우두머리를 따르는 벼슬아치의 모임. 설명은 docs/clan_mode.md.
##
## 저장하는 값은 people[x]["party"] = 우두머리 id 하나뿐이다 (우두머리는 자기 id). 명단과 세력은 늘 여기서 센다.
## 들고 나는 것은 친밀도(Bonds)로 정한다. 컴퓨터 인물의 계파는 플레이어가 사는 나라에만 만든다.

const JOIN_BOND := 50         # 끌어들이거나 받아 달라고 청할 수 있는 친밀도
const ASK_BOND := 40
const STAY_BOND := 30         # 이보다 멀어지면 떠날 수 있다
const NPC_MAX := 3            # 컴퓨터 계파의 수
const NPC_SHARE := 0.3        # 컴퓨터 계파 하나가 모을 수 있는 사람의 비율. 어느 편도 아닌 사람이 남아야 한다
const SEATS := 30             # 조정을 움직이는 자리의 수
const NPC_BOND := 60          # 컴퓨터 우두머리가 쌓는 친밀도의 끝. 더 높으면 플레이어가 사람을 빼낼 수 없다
const WEIGHT := [0, 1, 2, 5, 8, 0]   # 관직 단계마다 조정에서 갖는 무게


# ───────────── 조회 ─────────────
static func _fit(game, g: Dictionary) -> bool:
	return g["st"] == "act" and game.facs.has(g["f"]) and game.facs[g["f"]]["ruler"] != g["id"]


## 이 사람이 따르는 우두머리. 계파가 없거나 우두머리가 죽었거나 나라가 갈렸으면 "".
static func leader_of(game, id: String) -> String:
	if not game.people.has(id):
		return ""
	var g: Dictionary = game.people[id]
	var l: String = g.get("party", "")
	if l == "" or not game.people.has(l) or not _fit(game, g):
		return ""
	var h: Dictionary = game.people[l]
	return l if _fit(game, h) and h["f"] == g["f"] and h.get("party", "") == l else ""


## 우두머리를 포함한 계파 사람들.
static func members(game, lead: String) -> Array:
	if lead == "":
		return []
	return game.people.values().filter(func(g): return g.get("party", "") == lead and leader_of(game, g["id"]) == lead)


static func weight(game, g: Dictionary) -> int:
	game.pv(g)
	return WEIGHT[clampi(int(g["off"]), 0, 5)] + int(g.get("hon", 0)) + (1 if Court.is_lord(game, g) else 0)


## 계파가 조정에서 차지하는 몫 (0~1). 군주를 뺀 벼슬아치 가운데 가장 무거운 SEATS자리에 견준다.
## 모두에 견주면 인물 규모를 크게 골랐을 때 하급 관리 수백 명에 묻혀 몫이 늘 몇 %에 머문다.
static func share(game, lead: String) -> float:
	if lead == "" or not game.people.has(lead):
		return 0.0
	var ws: Array = []
	var ours := 0
	for g in game.gens_of(game.people[lead]["f"]):
		if not _fit(game, g):
			continue
		var w := weight(game, g)
		ws.append(w)
		if leader_of(game, g["id"]) == lead:
			ours += w
	ws.sort()
	var all := 0
	for w in ws.slice(maxi(0, ws.size() - SEATS)):
		all += w
	return minf(1.0, ours / float(all)) if all > 0 else 0.0


## 그 나라의 계파: [{lead, men, share}], 세력이 큰 순.
static func parties(game, f: String) -> Array:
	var seen := {}
	for g in game.gens_of(f):
		var l := leader_of(game, g["id"])
		if l != "":
			seen[l] = seen.get(l, []) + [g]
	var out: Array = []
	for l in seen:
		if seen[l].size() >= 2:
			out.append({"lead": l, "men": seen[l], "share": share(game, l)})
	out.sort_custom(func(a, b): return a["share"] > b["share"])
	return out


static func title(game, lead: String) -> String:
	return "" if lead == "" else "%s의 계파" % game.people[lead]["name"]


## 내가 따르는(또는 이끄는) 계파의 우두머리와 그 몫. 혼자면 0.
static func my_share(game, id: String) -> float:
	var l := leader_of(game, id)
	return share(game, l) if l != "" and members(game, l).size() >= 2 else 0.0


# ───────────── 플레이어 ─────────────
## 계파를 이끌 수 있는 처지인가: 중급 관리 이상이거나 성주. 남의 계파에 들어 있으면 먼저 나와야 한다.
static func can_lead(game) -> bool:
	var my := Bonds.me(game)
	if my == "" or not _fit(game, game.people[my]):
		return false
	var g: Dictionary = game.pv(game.people[my])
	return (int(g["off"]) >= 2 or Court.is_lord(game, g)) and leader_of(game, my) in ["", my]


## 끌어들일 수 있는 상대인가 (같은 나라의 벼슬아치이고, 아직 내 사람이 아니고, 다른 계파의 우두머리가 아니다).
static func target(game, id: String) -> bool:
	var my := Bonds.me(game)
	if my == "" or id == my or not _fit(game, game.people[id]) or game.people[id]["f"] != game.people[my]["f"]:
		return false
	var l := leader_of(game, id)
	return l != my and not (l == id and members(game, id).size() >= 2)


static func can_invite(game, id: String) -> bool:
	return can_lead(game) and target(game, id) and Bonds.can_talk(game, id) and Bonds.bond(game, id, Bonds.me(game)) >= JOIN_BOND


static func invite_chance(game, id: String) -> int:
	var my := Bonds.me(game)
	var g: Dictionary = game.people[id]
	var h: Dictionary = game.people[my]
	var p: float = 45 + (Bonds.bond(game, id, my) - JOIN_BOND) * 1.2 + (Speech.rank(game, h) - Speech.rank(game, g)) * 0.5
	if g["clan"] != null and g["clan"] == h["clan"]:
		p += 15
	if int(g["loy"]) >= 95:
		p -= 15   # 임금만 바라보는 사람은 파당을 꺼린다
	var l := leader_of(game, id)
	if l != "" and l != id:
		p -= 10 + maxi(0, Bonds.bond(game, id, l)) * 0.6
	return clampi(roundi(p), 3, 95)


static func invite(game, id: String) -> String:
	if not can_invite(game, id):
		return ""
	var my := Bonds.me(game)
	var g: Dictionary = game.people[id]
	var p := invite_chance(game, id)
	var old := leader_of(game, id)
	Bonds._spend(game, id)
	if randi_range(1, 100) > p:
		Bonds.add(game, id, my, -3)
		return Bonds._done(game, "%s이(가) 계파에 드는 것을 사양했다. (친밀도 -3)" % g["name"], "bad", Bonds._quote(game, id, "party_no"))
	var said := Bonds._quote(game, id, "party_yes")
	game.people[my]["party"] = my
	g["party"] = my
	var note := ""
	if old != "" and old != id:
		Bonds.add(game, old, my, -10)
		note = " %s이(가) 이 일을 마음에 담았다." % game.people[old]["name"]
	var n := members(game, my).size()
	if n == 2:
		game.add_chron("%s, 자기 계파를 이루다." % game.people[my]["name"], "turn")
	return Bonds._done(game, "%s이(가) 우리 계파에 들었다. (모두 %d명, 조정의 %d%%)%s" % [g["name"], n, roundi(share(game, my) * 100), note], "good", said)


## 다른 사람의 계파에 들기를 청할 수 있는가: 상대가 우두머리이고 나는 계파가 없다.
static func joinable(game, id: String) -> bool:
	var my := Bonds.me(game)
	return my != "" and _fit(game, game.people[my]) and game.people[id]["f"] == game.people[my]["f"] and leader_of(game, my) == "" \
		and leader_of(game, id) == id and members(game, id).size() >= 2


static func can_join(game, id: String) -> bool:
	return joinable(game, id) and Bonds.can_talk(game, id) and Bonds.bond(game, id, Bonds.me(game)) >= ASK_BOND


static func join(game, id: String) -> String:
	if not can_join(game, id):
		return ""
	var my := Bonds.me(game)
	Bonds._spend(game, id)
	game.people[my]["party"] = id
	Bonds.add(game, id, my, 5)
	return Bonds._done(game, "%s에 들었다. 해마다 뒤를 봐주어 공적이 조금 오른다. (친밀도 +5)" % title(game, id), "good", Bonds._quote(game, id, "party_take"))


## 계파를 나온다. 우두머리면 계파를 해산한다. 남은 사람들과 조금 멀어진다.
static func leave(game) -> String:
	var my := Bonds.me(game)
	var l := leader_of(game, my)
	if l == "":
		return ""
	if l == my:
		for g in members(game, my):
			g["party"] = ""
			Bonds.add(game, g["id"], my, -10)
		return Bonds._done(game, "계파를 해산했다. 따르던 사람들이 섭섭해한다. (친밀도 -10)", "info")
	game.people[my]["party"] = ""
	Bonds.add(game, l, my, -15)
	return Bonds._done(game, "%s에서 나왔다. (%s과(와)의 친밀도 -15)" % [title(game, l), game.people[l]["name"]], "info")


# ───────────── 세월 ─────────────
## 주인공이 바뀌면 새 주인공과 친한 사람만 남는다. Bonds.inherit 다음에 부른다.
static func inherit(game, old: String, heir: String) -> void:
	if old == heir or not game.people.has(old) or game.people[old].get("party", "") != old:
		return
	var stay := 0
	var fit: bool = _fit(game, game.people[heir])
	for g in game.people.values():
		if g.get("party", "") != old or g["id"] == heir:
			continue
		var follows: bool = fit and _fit(game, g) and g["f"] == game.people[heir]["f"] and Bonds.bond(game, g["id"], heir) >= STAY_BOND
		g["party"] = heir if follows else ""
		stay += 1 if follows else 0
	game.people[heir]["party"] = heir if stay > 0 else ""
	if stay > 0:
		game.add_log(Offices.josa("계파 사람 %d명이 %s을(를) 새 우두머리로 받들었다." % [stay, game.people[heir]["name"]]), "good")


## 우두머리가 사라진 계파는 가장 무게 있는 사람이 잇고, 이을 사람이 없으면 흩어진다.
static func _mend(game) -> void:
	var lost := {}
	for g in game.people.values():
		var l: String = g.get("party", "")
		if l == "" or leader_of(game, g["id"]) == l:
			continue
		# 죽은 주인공의 계파는 line_head에서 자손이 잇는다
		if l == game.hero and game.people.has(l) and not _fit(game, game.people[l]) and game.people[l]["st"] == "dead":
			continue
		g["party"] = ""
		if _fit(game, g) and l != g["id"]:
			lost[l] = lost.get(l, []) + [g]
	for l in lost:
		var f: String = game.people[l]["f"] if game.people.has(l) else ""
		var men: Array = lost[l].filter(func(g): return g["f"] == f)
		if men.size() < 2 or game.facs.get(f, {}).get("ruler", "") == l:
			continue
		men.sort_custom(func(a, b): return Speech.rank(game, a) + a["infl"] * 0.1 > Speech.rank(game, b) + b["infl"] * 0.1)
		var h: Dictionary = men[0]
		for g in men:
			g["party"] = h["id"]
		if f == game.player:
			game.add_log(Offices.josa("%s이(가) %s의 뒤를 이어 계파를 이끈다." % [h["name"], game.people[l]["name"]]), "info")


## 해마다: 떠날 사람은 떠나고, 우두머리는 영향력을 얻고, 컴퓨터 인물의 계파가 사람을 모은다.
static func yearly(game, quiet: bool = false) -> void:
	_mend(game)
	if not game.facs.has(game.player) or not game.facs[game.player]["alive"]:
		return
	var f: String = game.player
	var my := Bonds.me(game)
	# 떠나는 사람
	for g in game.gens_of(f):
		var l := leader_of(game, g["id"])
		if l == "" or l == g["id"] or g["id"] == my:
			continue
		if Bonds.bond(game, g["id"], l) < STAY_BOND and randf() < 0.5:
			g["party"] = ""
			if l == my and not quiet:
				game.add_log(Offices.josa("%s이(가) 마음이 멀어져 우리 계파를 떠났다." % g["name"]), "bad")
	_npc(game, f, my, quiet)
	if quiet:
		return
	for p in parties(game, f):
		var h: Dictionary = game.pv(game.people[p["lead"]])
		h["infl"] = mini(100, h["infl"] + mini(5, p["men"].size() - 1))
	var l := leader_of(game, my) if my != "" else ""
	if l != "" and l != my:
		game._gain(game.people[my], 3, 0)
		Bonds.add(game, l, my, 2)
		game.add_log(Offices.josa("%s이(가) 뒤를 봐주어 공적이 3 올랐다." % game.people[l]["name"]), "info")
	elif l == my and share(game, my) >= 0.4 and members(game, my).size() >= 3:
		game.people[my]["loy"] = maxi(0, game.people[my]["loy"] - 3)
		game.add_log("우리 계파가 커지자 왕이 경계하는 눈치다. (충성 -3)", "bad")


## 컴퓨터 인물의 계파: 도읍의 대신급 인물이 우두머리가 되어 친한 사람을 모은다.
static func _npc(game, f: String, my: String, quiet: bool) -> void:
	var men: Array = game.gens_of(f).filter(func(g): return _fit(game, g) and g["id"] != my)
	for g in men:
		game.pv(g)
	var limit: int = clampi(men.size() / 5, 0, NPC_MAX)
	var leads: Array = men.filter(func(g): return leader_of(game, g["id"]) == g["id"])
	if leads.size() < limit:
		var cand: Array = men.filter(func(g): return leader_of(game, g["id"]) == "" and (int(g["off"]) >= 3 or int(g.get("hon", 0)) >= 2) \
			and not leads.any(func(o): return o["clan"] != null and o["clan"] == g["clan"]))
		# 왕비·공주도 무리를 이끌 수 있지만 조정의 신하가 먼저다
		var pull := func(g) -> int: return weight(game, g) * 10 + int(g["infl"]) + int(g["s"][4]) - (60 if Speech.is_queen(g) else 0)
		cand.sort_custom(func(a, b): return pull.call(a) > pull.call(b))
		for g in cand:
			if leads.size() >= limit:
				break
			if leads.any(func(o): return o["clan"] != null and o["clan"] == g["clan"]):
				continue
			g["party"] = g["id"]
			leads.append(g)
	var room: int = maxi(2, roundi(men.size() * NPC_SHARE))
	for h in leads:
		var before := members(game, h["id"]).size()
		var pool: Array = []
		for g in men:
			if g["id"] == h["id"]:
				continue
			var l := leader_of(game, g["id"])
			if l == h["id"]:
				if Bonds.bond(game, g["id"], h["id"]) < NPC_BOND:
					Bonds.add(game, g["id"], h["id"], 3)   # 해마다 멀어지는 만큼은 챙긴다
			elif l == "" and not (g.get("left", "") == h["id"] and game.t - int(g.get("left_t", 0)) < 12):
				pool.append(g)
		pool.shuffle()
		# 해마다 두 사람과 사귄다. 같은 가문, 같은 성, 같은 문·무관을 먼저 찾는다
		var near := func(g) -> int:
			return (3 if g["clan"] != null and g["clan"] == h["clan"] else 0) + (2 if g["c"] == h["c"] else 0) + (1 if Offices.track(g) == Offices.track(h) else 0)
		pool.sort_custom(func(a, b): return near.call(a) > near.call(b))
		for g in pool.slice(0, 2):
			var v := Bonds.bond(game, g["id"], h["id"])
			if v < NPC_BOND:
				v = Bonds.add(game, g["id"], h["id"], 8 + int(h["s"][4]) / 10 + near.call(g) * 3)
			if members(game, h["id"]).size() < room and v >= STAY_BOND + 5 and randf() < 0.7:
				g["party"] = h["id"]
		var after := members(game, h["id"]).size()
		if before < 2 and after >= 2 and not quiet:
			game.add_log(Offices.josa("%s을(를) 따르는 무리가 생겼다." % h["name"]), "info")


## 시작할 때 이미 있던 계파를 만들어 둔다.
static func setup(game) -> void:
	for g in game.people.values():
		g.erase("party")
		g.erase("bond")   # 아직 플레이어가 맺은 사이는 없다
	for i in 4:
		yearly(game, true)


## 우두머리가 왕위에 오르면 계파 사람들은 공신이 되고 계파는 끝난다. 실패하면 함께 다친다.
static func usurped(game, men: Array, won: bool) -> void:
	for g in men:
		g["party"] = ""
		if g["st"] != "act":
			continue
		game.pv(g)
		if won:
			g["merit"] += 30
			g["loy"] = 100
		else:
			g["loy"] = maxi(0, g["loy"] - 10)
			g["off"] = maxi(1, int(g["off"]) - 1)
