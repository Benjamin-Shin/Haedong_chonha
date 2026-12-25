class_name Campaign
extends RefCounted
## 왕에게 올리는 출전 건의: 칠 성과 군사가 떠날 우리 성을 골라 청하고, 왕이 받아들이면 그 자리에서 진짜 출진이 된다.
## 설명은 docs/offices.md의 「왕에게 출전 건의하기」.

const WAIT_YES := 4          # 받아들여진 뒤 다시 청할 수 있을 때까지의 계절
const WAIT_NO := 2           # 거절된 뒤
const SHARE := 0.7           # 떠나는 성의 군사 가운데 데려가는 몫 (컴퓨터 나라의 공격과 같다)
const LEVY_REACH := 2        # 군사를 보태는 우리 성까지의 걸음
const LEVY_KEEP := 5000      # 보태는 성에 남기는 군사 (이웃한 적이 많으면 더 남긴다)
const ENOUGH := 1.6          # 지키는 힘(군사·성벽·지형)의 이만큼을 모으면 더 부르지 않는다
const MIN_TROOPS := 3000     # 이보다 적은 군사로는 나서지 않는다
const BLIND := 10            # 사정을 모르는 성을 치자고 할 때 깎이는 가망 (spy.gd)
const HOPELESS := 0.3        # 승산이 이보다 낮으면 왕이 듣지 않는다
const SIMS := 24             # 승산을 어림하는 모의 싸움 수
## 왕의 대답 (말투는 건의와 같다)
const YES := ["과인도 그 성을 마음에 두고 있었다. 군사를 내어라.", "그대의 말이 옳다. 북을 울려라!", "때가 왔다. 곧 출진하라."]
const NO := {
	"weak": ["이길 수 없는 싸움에 군사를 보낼 수는 없다.", "저들의 군사와 성벽을 보고도 그런 말을 하는가."],
	"ally": ["맹약을 맺은 나라를 어찌 먼저 치겠는가.", "믿음을 저버리면 누가 우리와 손을 잡겠는가."],
	"peace": ["모처럼 얻은 평화를 깨고 싶지 않다.", "그 나라와는 다툴 까닭이 없다."],
	"food": ["군량이 모자란다. 굶으며 싸울 수는 없다.", "창고부터 채운 뒤에 말하라."],
	"far": ["그대를 아직 잘 모른다. 공으로 먼저 보이라.", "큰일이다. 가벼이 정할 수 없다. 물러가라."],
	"blind": ["저 성의 형편도 모르고 군사를 낼 수는 없다. 먼저 알아보라.", "군사가 얼마인지도 모르는 성을 치자는 말인가."],
	"any": ["들었다. 그러나 이번에는 군사를 움직이지 않겠다.", "다른 신하들의 뜻도 들어 보겠다."],
}


## 청할 처지인가: 나라를 섬기는 벼슬아치. 성주도 다른 성에서 떠나는 출전을 청할 수 있다.
static func eligible(game) -> bool:
	if game.mode != "clan" or game.over or game.skipping or not game.people.has(game.hero) or game.hero_is_ruler():
		return false
	var g: Dictionary = game.pv(game.people[game.hero])
	return g["st"] == "act" and not Travel.on(g) and g["off"] >= 1 and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"] and game.facs[g["f"]]["ruler"] != ""


## 다시 청할 수 있을 때까지 남은 계절 수
static func wait(game) -> int:
	return maxi(0, int(game.people[game.hero].get("war_t", 0)) - game.t)


## 주인공이 직접 군사를 이끌 수 있는가. 성주는 맡은 성을 비우지 못한다.
static func can_lead(game) -> bool:
	return eligible(game) and not game.controlled_cities().any(func(c): return game.governor(c["id"]) == game.hero)


## 이 길로 나설 군사: {n(모두), levy: {성 id: 보태는 군사}}. 나설 수 없으면 n이 0.
## 왕이 일으키는 싸움이라 두 걸음 안의 우리 성들이 지킬 군사를 남기고 보탠다.
static func _muster(game, src: Dictionary, tgt: Dictionary) -> Dictionary:
	var none := {"n": 0, "levy": {}}
	var own: Array = game.controlled_cities()
	# 주인공이 다스리는 성은 스스로 출진을 명령한다
	if src["used"] >= game.max_act(src) or own.has(src):
		return none
	var n := int(src["tr"] * SHARE)
	var raid: Dictionary = game.sea_raid(src["f"], src["id"], tgt["id"])
	if not raid.is_empty():
		n = mini(n, int(raid["troops"])) if game.raid_ready(raid) else 0
		return {"n": n, "levy": {}} if n >= MIN_TROOPS else none
	# 넉넉히 이길 만큼만 모은다. 온 나라의 군사가 한 성에 몰려 다른 국경이 비지 않게.
	# 사정을 모르는 성은 어림한 군사와 성벽으로 셈한다. 모으는 군사의 수로 그 성의 병력이 새지 않게
	var known: bool = Spy.sees(game, tgt["id"])
	var foe: Dictionary = {"tr": tgt["tr"] + game.aid_total(game.aid_for(tgt, src["f"])), "def": tgt["def"]} if known else Spy.guess(game)
	var need := maxi(MIN_TROOPS, int(foe["tr"] * (1.0 + foe["def"] / Battle.WALL_DIV) \
		* Battle.terrain_mult(game.battlefield(src["id"], tgt["id"])) * ENOUGH))
	n = mini(n, need)
	var levy := {}
	var near: Array = [src["id"]]
	for step in LEVY_REACH:
		for at in near.duplicate():
			for o in game.neighbors(at):
				if o["f"] == src["f"] and not o["id"] in near:
					near.append(o["id"])
	for id in near.slice(1):
		var c: Dictionary = game.cities[id]
		if own.has(c) or n >= need:
			continue
		# 칠 성은 이 싸움에 매이므로 그 성의 군사는 위협으로 세지 않는다
		var foes: Array = game.neighbors(id).filter(func(o): return o["f"] != c["f"] and o["id"] != tgt["id"])
		var k := int((c["tr"] - maxi(LEVY_KEEP, int(AI.threat_to(game, c, foes) * 0.45))) * SHARE)
		k = mini(k, need - n)
		if k >= 500:
			levy[id] = k
			n += k
	return {"n": n, "levy": levy} if n >= MIN_TROOPS else none


## 주인공이 나서지 않을 때 군사를 이끌 장수. 없으면 ""
static func general(game, src: Dictionary) -> String:
	var best := ""
	var top := -1.0
	for g in game.gens_in(src["id"], src["f"]):
		var v: float = g["s"][0] * 1.2 + g["s"][1]
		if g["id"] != game.hero and v > top:
			top = v; best = g["id"]
	return best


## 고를 수 있는 길: [{src, tgt, n(군사 모두), levy(보태는 성), gen, tactic, known(사정을 아는 성인가), odds(승산. 모르면 0.5), sum(가망 %), why}]. 가망이 높은 순.
static func routes(game) -> Array:
	var out: Array = []
	if not eligible(game):
		return out
	var f: String = game.people[game.hero]["f"]
	for src in game.cities_of(f):
		for tgt in game.neighbors(src["id"]):
			if tgt["f"] == f:
				continue
			var m := _muster(game, src, tgt)
			if m["n"] > 0:
				var p := plan(game, src, tgt, m["n"], general(game, src))
				p["levy"] = m["levy"]
				out.append(p)
	out.sort_custom(func(a, b): return a["sum"] > b["sum"] or a["sum"] == b["sum"] and a["odds"] > b["odds"])
	return out


static func plan(game, src: Dictionary, tgt: Dictionary, n: int, gen: String) -> Dictionary:
	var dg: String = game.best_gen(tgt["id"], tgt["f"])
	var ter: Dictionary = game.battlefield(src["id"], tgt["id"])
	var tac: String = AI._pick_tactic(game, gen, dg, ter)
	var known: bool = Spy.sees(game, tgt["id"])
	var odds: float = 0.5 if not known else Battle.odds(game, {"g": gen, "f": src["f"], "tr": n, "train": src["train"], "tactic": tac},
		{"g": dg, "f": tgt["f"], "tr": tgt["tr"] + game.aid_total(game.aid_for(tgt, src["f"])), "train": tgt["train"], "def": tgt["def"], "terrain": ter}, SIMS)
	var p := {"src": src["id"], "tgt": tgt["id"], "n": n, "gen": gen, "tactic": tac, "known": known, "odds": odds}
	p.merge(weigh(game, src, tgt, n, odds))
	return p


## 왕이 받아들일 가망(%)과, 거절한다면 그 까닭
static func weigh(game, src: Dictionary, tgt: Dictionary, n: int, odds: float) -> Dictionary:
	var g: Dictionary = game.people[game.hero]
	var f: String = g["f"]
	var F: Dictionary = game.facs[f]
	var king: Dictionary = game.people[F["ruler"]]
	var far: float = Bonds.bond(game, F["ruler"], g["id"]) * 0.3
	# 호전적인 나라일수록, 통솔이 높은 왕일수록 싸움을 마다하지 않는다
	var bold: float = (GameData.faction_def(f)["aggression"] - 0.5) * 40 + (king["s"][0] - 60) * 0.2
	var sum: float = 14 + g["off"] * 6 + g["infl"] * 0.1 + Party.my_share(game, g["id"]) * 20 + mini(50, g["merit"]) * 0.15 + far + bold
	sum += (odds - 0.6) * 60
	var tie := 0.0
	var why := "any" if far >= 6 else "far"
	if game.no_strike(f, tgt["f"]):
		tie = -40; why = "ally"
	elif game.at_peace(f, tgt["f"]) or game.get_rel(f, tgt["f"]) >= 35:
		tie = -25; why = "peace"
	elif game.get_rel(f, tgt["f"]) <= -30:
		tie = 8
	if AI._far_village(src["id"], tgt["id"]):
		tie -= 20   # 바다 건너 군락까지 군사를 보내는 일은 꺼린다
	sum += tie + game.dammul_bonus(f, tgt["id"]) * 100
	if F["food"] < game.total_troops(f) / game.UPKEEP_DIV * 4 + n / 20.0:
		sum -= 20
		why = "food" if tie >= 0 else why
	if not Spy.sees(game, tgt["id"]):
		sum -= BLIND
		why = "blind" if tie >= 0 else why
	elif odds < 0.5:
		why = "weak"
	return {"sum": 0 if odds < HOPELESS else clampi(roundi(sum), 5, 85), "why": why}


## 건의를 올린다: {yes, text(왕의 말 + 결과)}. 받아들여지면 이어서 march를 부른다. p는 routes가 준 길.
static func submit(game, p: Dictionary) -> Dictionary:
	if not eligible(game) or wait(game) > 0 or not _open(game, p):
		return {}
	var g: Dictionary = game.people[game.hero]
	var F: Dictionary = game.facs[g["f"]]
	var src: Dictionary = game.cities[p["src"]]
	var tgt: Dictionary = game.cities[p["tgt"]]
	var yes: bool = randi_range(1, 100) <= p["sum"]
	g["war_t"] = game.t + (WAIT_YES if yes else WAIT_NO)
	var msg := Offices.josa("%s의 건의로 %s에서 군사 %d명이 %s의 %s을(를) 치러 나선다." % [g["name"], src["name"], p["n"], game.fname(tgt["f"]), tgt["name"]] if yes \
		else "%s의 %s을(를) 치자는 건의가 받아들여지지 않았다." % [game.fname(tgt["f"]), tgt["name"]])
	game.add_log(msg, "good" if yes else "info")
	game.changed.emit()
	return {"yes": yes, "text": "%s: \"%s\"\n\n%s" % [game.people[F["ruler"]]["name"], (YES if yes else NO[p["why"]]).pick_random(), msg]}


static func _open(game, p: Dictionary) -> bool:
	var src: Dictionary = game.cities[p["src"]]
	var tgt: Dictionary = game.cities[p["tgt"]]
	return src["f"] == game.people[game.hero]["f"] and tgt["f"] != src["f"] and _muster(game, src, tgt)["n"] >= p["n"]


## 받아들여진 출전을 치른다. lead면 주인공이 군사를 이끈다. Game.attack의 결과에 더해
## res["note"](건의한 사람이 얻고 잃은 것)와 res["home"](주인공이 떠나온 성)을 담는다.
static func march(game, p: Dictionary, lead: bool) -> Dictionary:
	var g: Dictionary = game.people[game.hero]
	var king: String = game.facs[g["f"]]["ruler"]
	var home: String = g["c"]
	var gen: String = game.hero if lead and can_lead(game) else p["gen"]
	var tac: String = p["tactic"]
	var src: Dictionary = game.cities[p["src"]]
	var tgt: Dictionary = game.cities[p["tgt"]]
	if gen != p["gen"]:
		tac = AI._pick_tactic(game, gen, game.best_gen(tgt["id"], tgt["f"]), game.battlefield(src["id"], tgt["id"]))
	for id in p["levy"]:
		game.cities[id]["tr"] -= p["levy"][id]
		src["tr"] += p["levy"][id]
	var res: Dictionary = await game.attack(src, tgt, gen, p["n"], tac)
	res["home"] = home
	if g["st"] != "act":
		return res
	# 건의한 사람의 몫. 군사를 이끈 공은 Game.attack이 따로 준다
	if res["win"]:
		game._gain(g, 5, 3)
		g["infl"] = mini(100, g["infl"] + 3)
		Bonds.add(game, king, g["id"], 5)
		res["note"] = "출전을 건의한 공으로 공적 +5, 명성 +3, 영향력 +3. 왕과 더 가까워졌다."
	else:
		g["infl"] = maxi(0, g["infl"] - 3)
		Bonds.add(game, king, g["id"], -6)
		res["note"] = "싸움을 부추긴 책임으로 영향력 -3. 왕과 사이가 멀어졌다."
	game.add_log(res["note"], "good" if res["win"] else "bad")
	return res


## 주인공이 이끌어 성을 빼앗았는가. 그러면 그 성을 맡을지, 있던 자리로 돌아갈지 고른다 (settle).
static func can_settle(game, res: Dictionary) -> bool:
	var g: Dictionary = game.people[game.hero]
	return res["A"]["g"] == game.hero and res["win"] and not res["raid"] and not game.over and g["st"] == "act" and g["c"] == res["tgt"] \
		and game.cities[res["tgt"]]["f"] == g["f"] and game.cities[res["home"]]["f"] == g["f"]


static func settle(game, res: Dictionary, stay: bool) -> void:
	if not can_settle(game, res):
		return
	if stay:
		game.cities[res["tgt"]]["lord"] = game.hero
		Posting.note(game, game.hero, "왕이 그대에게 새로 얻은 성을 맡겼다.")
		game.sync_fief()
	else:
		game.people[game.hero]["c"] = res["home"]
	game.changed.emit()
