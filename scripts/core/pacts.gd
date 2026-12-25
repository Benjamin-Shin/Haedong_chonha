class_name Pacts
extends RefCounted
## 외교: 기한 있는 조약, 신의, 관계의 까닭, 찾아오는 사신, 역사 속 원정과 외교. 설명은 docs/diplomacy.md.
## 상태는 Game.dip에 담겨 함께 저장된다.
##   pacts {나라쌍: {갈래: 끝나는 계절}}, trust {나라: 0~100}, why {나라쌍: {까닭: 값}}, gifts {나라: {n, t}},
##   calls {동맹: {on, until}}, late [{id, t}], ask {찾아온 사신}, ask_t, rumor {다가오는 원정}
## 동맹은 Game.ally가 바탕이다. 역사에서 온 동맹은 기한이 없고, 사신으로 맺은 동맹만 pacts에 기한을 적는다.

const KINDS := {
	"truce": {"name": "불가침", "years": 5, "desc": "서로 먼저 치지 않고 국경 다툼도 멎습니다."},
	"trade": {"name": "교역", "years": 10, "desc": "두 나라의 성 사이에 교역로를 열 수 있고, 사이가 천천히 좋아집니다. 길 하나는 저절로 열립니다."},
	"ally": {"name": "동맹", "years": 10, "desc": "서로 치지 않고, 이웃한 성이 공격받으면 원군을 보냅니다. 함께 치자고 부를 수도 있습니다."},
	"marriage": {"name": "왕실 혼인", "years": 25, "desc": "관계가 20 오르고 한 세대 동안 천천히 더 좋아집니다."},
}
const TRUST := 60            # 처음의 신의
const SHUNNED := 25          # 신의가 이보다 낮으면 아무도 조약을 맺지 않는다
const REVERED := 80          # 이만큼 높으면 작은 나라가 보호를 청한다
const GIFT := 200            # 친선 한 번의 금
const GRAIN := 2000          # 한 번에 보내는 곡식
const FORGET := 8            # 되풀이한 친선이 하나 잊히는 계절
const ASK_REST := 4          # 사신이 다녀간 뒤 다음 사신까지 적어도 이만큼
const ASK_RATE := 0.15
const HELD := 2              # 붙잡힌 사신이 돌아오기까지의 계절
const MISSION_REST := 4      # 사신으로 다녀온 뒤 다시 청할 때까지


# ───────────── 상태 ─────────────
static func fresh() -> Dictionary:
	return {"pacts": {}, "trust": {}, "why": {}, "gifts": {}, "calls": {}, "late": [], "ask": {}, "ask_t": 0, "rumor": {}}


static func _kv(game, a: String, b: String) -> Dictionary:
	return game.dip["pacts"].get(game.key(a, b), {})


## 이 조약이 살아 있는가. 동맹은 기한이 없는 것도 있다.
static func has(game, a: String, b: String, k: String) -> bool:
	if k == "ally":
		return game.allied(a, b)
	return int(_kv(game, a, b).get(k, -1)) > game.t


static func sign_pact(game, a: String, b: String, k: String) -> void:
	var id: String = game.key(a, b)
	if not game.dip["pacts"].has(id):
		game.dip["pacts"][id] = {}
	game.dip["pacts"][id][k] = game.t + int(KINDS[k]["years"]) * 4
	if k == "ally":
		game.ally[id] = true
		game.dip["pacts"][id].erase("truce")
	elif k == "marriage":
		move(game, a, b, 20, "왕실 혼인")
	if game.player in [a, b]:
		game.add_chron("%s, %s과(와) %s을(를) 맺다." % [game.fname(a), game.fname(b), KINDS[k]["name"]])


static func drop(game, a: String, b: String, k: String) -> void:
	var id: String = game.key(a, b)
	if game.dip["pacts"].has(id):
		game.dip["pacts"][id].erase(k)
		if game.dip["pacts"][id].is_empty():
			game.dip["pacts"].erase(id)
	if k == "ally":
		game.ally.erase(id)
		for f in [a, b]:
			game.dip["calls"].erase(f)


## 남은 햇수를 적는 말: "불가침 3년", "동맹"
static func list(game, a: String, b: String) -> Array:
	var out: Array = []
	for k in KINDS:
		if not has(game, a, b, k):
			continue
		var until := int(_kv(game, a, b).get(k, 0))
		out.append(KINDS[k]["name"] if until <= game.t else "%s %d년 남음" % [KINDS[k]["name"], ceili((until - game.t) / 4.0)])
	return out


# ───────────── 신의 ─────────────
static func trust(game, f: String) -> int:
	return int(game.dip["trust"].get(f, TRUST))


static func faith(game, f: String, d: int) -> void:
	var was := trust(game, f)
	game.dip["trust"][f] = clampi(was + d, 0, 100)
	if f == game.player and d <= -5:
		game.add_log("신의가 떨어졌다. %d → %d" % [was, trust(game, f)], "bad")


static func trust_word(n: int) -> String:
	if n >= REVERED: return "모두가 믿는다"
	if n >= 50: return "약속을 지키는 나라"
	if n >= SHUNNED: return "의심받는다"
	return "아무도 믿지 않는다"


# ───────────── 관계와 까닭 ─────────────
## 관계를 까닭과 함께 바꾼다. 끝(±100)에 막히면 실제로 바뀐 만큼만 적는다.
static func move(game, a: String, b: String, d: float, why: String) -> void:
	var was: int = game.get_rel(a, b)
	game.set_rel(a, b, was + d)
	var got: int = game.get_rel(a, b) - was
	if got == 0:
		return
	var id: String = game.key(a, b)
	if not game.dip["why"].has(id):
		game.dip["why"][id] = {}
	game.dip["why"][id][why] = int(game.dip["why"][id].get(why, 0)) + got


## 관계를 이룬 까닭들 [[까닭, 값]]. 적히지 않은 나머지는 "예부터의 사이"다. 큰 것부터.
static func reasons(game, a: String, b: String) -> Array:
	var out: Array = []
	var rest: int = game.get_rel(a, b)
	var w: Dictionary = game.dip["why"].get(game.key(a, b), {})
	for k in w:
		rest -= int(w[k])
		if int(w[k]) != 0:
			out.append([k, int(w[k])])
	if rest != 0:
		out.append(["예부터의 사이", rest])
	out.sort_custom(func(x, y): return absi(x[1]) > absi(y[1]))
	return out


# ───────────── 누가 이어지는가 ─────────────
static func borders(game, a: String, b: String) -> bool:
	return game.cities_of(a).any(func(c): return game.neighbors(c["id"]).any(func(o): return o["f"] == b))


## 사람과 물건이 오갈 수 있는가: 맞닿았거나 둘 다 바닷가에 성이 있다
static func linked(game, a: String, b: String) -> bool:
	return borders(game, a, b) or [a, b].all(func(f): return game.cities_of(f).any(func(c): return Woes.coastal(c["id"])))


static func trade_gold(game, a: String, b: String) -> int:
	var sums: Array = [a, b].map(func(f): return game.cities_of(f).reduce(func(s, c): return s + c["comm"], 0))
	return clampi(roundi(minf(sums[0], sums[1]) * 0.05), 40, 200)


static func suffering(game, f: String) -> bool:
	return Woes.of(game, f).any(func(w): return w.get("big", false) and w["st"] != "omen")


# ───────────── 사신 ─────────────
## 사신으로 보낼 만한 사람 다섯. 매력과 지력이 높은 순.
static func envoys(game, f: String) -> Array:
	var out: Array = game.gens_of(f).filter(func(g): return g["st"] == "act" and g["id"] != game.facs[f]["ruler"] and not Travel.on(g) and not held(game, g))
	out.sort_custom(func(a, b): return skill(a) > skill(b))
	return out.slice(0, 5)


static func skill(g: Dictionary) -> float:
	return g["s"][4] * 0.6 + g["s"][2] * 0.4


static func held(game, g: Dictionary) -> bool:
	return int(g.get("held_t", 0)) > game.t


## 받아들일 가망. 못 맺는 까닭이 있으면 why에 담고 p는 0. rows는 가망을 이루는 것들.
static func chance(game, me: String, f: String, k: String, who: String = "") -> Dictionary:
	var out := {"p": 0, "why": "", "rows": []}
	var name: String = game.fname(f)
	if has(game, me, f, k) and (k != "ally" or int(_kv(game, me, f).get(k, 0)) - game.t > 4 or not _kv(game, me, f).has(k)):
		out["why"] = "이미 맺은 약속입니다."
	elif trust(game, me) < SHUNNED:
		out["why"] = "우리의 신의가 %d보다 낮아 아무도 약속을 맺지 않습니다." % SHUNNED
	elif k in ["truce", "ally"] and (game.lord_of(f) == me or game.lord_of(me) == f):
		out["why"] = "종주국과 속국은 이미 서로 치지 않습니다."
	elif k == "truce" and game.allied(me, f):
		out["why"] = "동맹이면 이미 서로 치지 않습니다."
	elif k in ["truce", "ally"] and not game.phases.is_empty() and game.phases.any(func(ph): return ph["target"] in [me, f] and ph["attacker"] in [me, f]):
		out["why"] = "원정이 이어지는 동안에는 맺을 수 없습니다."
	elif k == "trade" and not linked(game, me, f):
		out["why"] = "맞닿은 땅도, 함께 쓸 바닷길도 없습니다."
	if out["why"] != "":
		return out
	var rel: int = game.get_rel(me, f)
	var g: Dictionary = game.people.get(who, {})
	var cha: float = skill(g) if not g.is_empty() else (game.people[game.facs[me]["ruler"]]["s"][4] if game.facs[me]["ruler"] != "" else 50)
	var rows: Array = []
	match k:
		"truce":
			rows.append(["바탕", 25])
			rows.append(["관계", rel * 0.6])
			var ratio: float = Spy.ratio(game, f) if me == game.player else game.total_troops(me) / maxf(1.0, game.total_troops(f))
			rows.append(["군사의 크기", clampf((ratio - 1.0) * 15, -20, 20)])
		"trade":
			rows.append(["바탕", 40])
			rows.append(["관계", rel * 0.6])
		"ally":
			rows.append(["관계", (rel - 30) * 1.6])
		"marriage":
			rows.append(["관계", (rel - 20) * 1.2])
	rows.append(["사신", cha / 5.0])
	rows.append(["우리의 신의", (trust(game, me) - TRUST) * 0.5])
	if me == game.player:
		rows.append(["난이도", Difficulty.v(game, "dip", "chance")])
	out["rows"] = rows.map(func(r): return [r[0], roundi(r[1])]).filter(func(r): return r[1] != 0)
	out["p"] = clampi(roundi(rows.reduce(func(s, r): return s + r[1], 0.0)), 0, 95)
	return out


## 되풀이한 친선은 절반씩 준다. 두 해에 하나씩 잊힌다.
static func gift_times(game, f: String) -> int:
	var g: Dictionary = game.dip["gifts"].get(f, {})
	return maxi(0, int(g.get("n", 0)) - (game.t - int(g.get("t", 0))) / FORGET)


static func _gifted(game, f: String) -> void:
	game.dip["gifts"][f] = {"n": gift_times(game, f) + 1, "t": game.t}


static func gift_gain(game, f: String, who: String = "") -> int:
	var g: Dictionary = game.people.get(who, {})
	var cha: float = skill(g) if not g.is_empty() else 60.0
	return maxi(1, roundi((11 + cha / 8.0) * pow(0.5, gift_times(game, f))))


static func grain_gain(game, f: String) -> int:
	return 15 if suffering(game, f) else 6


## 지금 이 나라에 할 수 있는 일 [{id, text, tip, ok}]. 화면의 고르개에 그대로 쓴다.
static func acts(game, f: String, who: String = "") -> Array:
	var me: String = game.player
	var F: Dictionary = game.facs[me]
	var out: Array = []
	out.append({"id": "gift", "text": "친선 · 금 %d · 관계 +%d" % [GIFT, gift_gain(game, f, who)], "ok": F["gold"] >= GIFT,
		"tip": "같은 나라에 되풀이하면 효과가 절반씩 줄고, 두 해가 지날 때마다 한 번씩 잊힙니다."})
	out.append({"id": "grain", "text": "곡식 보내기 · 군량 %d · 관계 +%d" % [GRAIN, grain_gain(game, f)], "ok": F["food"] >= GRAIN,
		"tip": "큰 재해를 겪는 나라에 보내면 관계가 크게 오르고 신의도 3 오릅니다."})
	for k in KINDS:
		if k in ["truce", "ally"] and (game.lord_of(f) == me or game.lord_of(me) == f):
			continue
		if has(game, me, f, k) and (k != "ally" or int(_kv(game, me, f).get(k, 0)) - game.t > 4 or not _kv(game, me, f).has(k)):
			if k != "marriage":
				out.append({"id": "break:" + k, "text": "%s 파기" % KINDS[k]["name"], "ok": true, "tip": "관계가 %d, 신의가 %d 떨어집니다." % [30 if k == "ally" else 15, 15 if k == "ally" else 10]})
			continue
		var c := chance(game, me, f, k, who)
		out.append({"id": k, "text": "%s 제안 · %d년 · 가망 %d%%" % [KINDS[k]["name"], KINDS[k]["years"], c["p"]], "ok": c["why"] == "",
			"tip": KINDS[k]["desc"] + ("\n" + c["why"] if c["why"] != "" else "\n" + rows_text(c["rows"]))})
	if game.allied(me, f):
		for x in joint_foes(game, f):
			out.append({"id": "joint:" + x, "text": "%s을(를) 함께 치자고 부르기 · 가망 %d%%" % [game.fname(x), joint_chance(game, f, x)], "ok": true,
				"tip": "받아들이면 한 해 동안 그 나라를 먼저 노립니다."})
	return out


static func rows_text(rows: Array) -> String:
	return ", ".join(rows.map(func(r): return "%s %+d" % [I18n.t(r[0]), r[1]]))


## 동맹이 함께 칠 수 있는 나라: 동맹과 맞닿고, 서로 묶인 약속이 없는 나라
static func joint_foes(game, f: String) -> Array:
	return GameData.faction_ids().filter(func(x): return x != f and x != game.player and game.facs[x]["alive"] and borders(game, f, x) \
		and not game.no_strike(f, x) and not game.no_strike(game.player, x) and not game.at_peace(f, x))


static func joint_chance(game, f: String, x: String) -> int:
	return clampi(roundi(35 + game.get_rel(game.player, f) * 0.4 - game.get_rel(f, x) * 0.5 + (trust(game, game.player) - TRUST) * 0.5 + Difficulty.v(game, "dip", "chance")), 0, 95)


## 이 동맹이 부름을 받아 노리는 나라. 없으면 ""
static func called(game, f: String) -> String:
	var c: Dictionary = game.dip["calls"].get(f, {})
	return c["on"] if not c.is_empty() and int(c["until"]) > game.t else ""


## 외교 한 번. 화면에 보일 글을 돌려준다. {ok: 뜻을 이루었는가, text}. 할 수 없으면 text만 있고 used가 없다.
static func act(game, f: String, id: String, who: String = "") -> Dictionary:
	var me: String = game.player
	var F: Dictionary = game.facs[me]
	var name: String = game.fname(f)
	var k := id.get_slice(":", 0)
	match k:
		"gift":
			if F["gold"] < GIFT:
				return {"text": "금이 부족하다."}
			F["gold"] -= GIFT
			var inc := gift_gain(game, f, who)
			move(game, me, f, inc, "예물")
			_gifted(game, f)
			return {"used": true, "ok": true, "text": "%s에 예물을 보냈다. 관계 +%d" % [name, inc]}
		"grain":
			if F["food"] < GRAIN:
				return {"text": "군량이 모자란다."}
			F["food"] -= GRAIN
			game.facs[f]["food"] += GRAIN
			var inc := grain_gain(game, f)
			if suffering(game, f):
				faith(game, me, 3)
			move(game, me, f, inc, "보낸 곡식")
			return {"used": true, "ok": true, "text": "%s에 군량 %d을(를) 보냈다. 관계 +%d" % [name, GRAIN, inc]}
		"break":
			var b := id.get_slice(":", 1) if ":" in id else "ally"
			if not has(game, me, f, b):
				return {"text": "그런 약속이 없다."}
			drop(game, me, f, b)
			move(game, me, f, -30 if b == "ally" else -15, "깨진 약속")
			faith(game, me, -15 if b == "ally" else -10)
			var msg := "%s과(와) 맺은 %s을(를) 깨뜨렸다." % [name, KINDS[b]["name"]]
			game.add_chron(msg, "fork")
			return {"used": true, "ok": true, "text": msg}
		"joint":
			var x := id.get_slice(":", 1)
			if not game.allied(me, f) or not x in joint_foes(game, f):
				return {"text": "지금은 함께 칠 수 없다."}
			if randf() * 100 < joint_chance(game, f, x):
				game.dip["calls"][f] = {"on": x, "until": game.t + 4}
				return {"used": true, "ok": true, "text": "%s이(가) %s을(를) 함께 치기로 했다. 한 해 동안 그 나라를 먼저 노린다." % [name, game.fname(x)]}
			return {"used": true, "ok": false, "text": "%s이(가) 군사를 내기 어렵다고 답했다." % name}
	if not KINDS.has(k):
		return {"text": ""}
	var c := chance(game, me, f, k, who)
	if c["why"] != "":
		return {"text": c["why"]}
	if randf() * 100 < c["p"]:
		sign_pact(game, me, f, k)
		return {"used": true, "ok": true, "text": "%s과(와) %s을(를) 맺었다! 기한은 %d년이다." % [name, KINDS[k]["name"], KINDS[k]["years"]]}
	move(game, me, f, -3, "거절한 제안")
	return {"used": true, "ok": false, "text": "%s이(가) %s 제안을 거절했다. (가망 %d%%)" % [name, KINDS[k]["name"], c["p"]]}


# ───────────── 싸움과 약속 ─────────────
## af가 df를 쳤다: 약속이 있었으면 깨지고 신의가 떨어진다.
static func struck(game, af: String, df: String) -> void:
	var lost := 0
	for k in ["ally", "truce", "trade"]:
		if has(game, af, df, k):
			lost += {"ally": 30, "truce": 25, "trade": 5}[k]
			if k != "ally":     # 동맹이 깨진 일은 attack이 따로 적는다
				game.add_log("%s이(가) %s과(와) 맺은 %s을(를) 깨뜨렸다!" % [game.fname(af), game.fname(df), KINDS[k]["name"]], "bad")
			drop(game, af, df, k)
	if suffering(game, df):
		lost += 10      # 흉년을 틈타 쳤다
	if lost > 0:
		faith(game, af, -lost)


# ───────────── 계절마다 ─────────────
static func season(game) -> void:
	if game.season() == 0:
		_spring(game)
	_expire(game)
	_rumor(game)
	if game.dip["ask"].is_empty():
		_visit(game)


static func _spring(game) -> void:
	for id in game.dip["pacts"]:
		var ab: PackedStringArray = id.split("|")
		if game.player in ab:
			continue      # 플레이어의 나라는 교역로로 번다 (trade.gd)
		if has(game, ab[0], ab[1], "trade") and game.facs[ab[0]]["alive"] and game.facs[ab[1]]["alive"]:
			var g := trade_gold(game, ab[0], ab[1])
			for f in ab:
				game.facs[f]["gold"] += g
	for f in game.dip["trust"].keys():
		if trust(game, f) < TRUST:
			game.dip["trust"][f] = mini(TRUST, trust(game, f) + 2)
	_court_pacts(game)


## 컴퓨터 나라끼리의 약속. 싸울 일이 없는 사이에서만 맺어 판도를 바꾸지 않는다.
static func _court_pacts(game) -> void:
	var ids: Array = GameData.faction_ids().filter(func(f): return game.facs[f]["alive"] and not (f == game.player and game.commands_nation()))
	for a in ids:
		for b in ids:
			if a >= b or game.get_rel(a, b) < 10 or (borders(game, a, b) and not game.at_peace(a, b) and not game.bonded(a, b)):
				continue
			var k := "trade" if randf() < 0.8 else "marriage"
			if randf() < 0.06 and not has(game, a, b, k) and linked(game, a, b):
				sign_pact(game, a, b, k)
				if game.player in [a, b]:
					game.add_log("%s과(와) %s이(가) %s을(를) 맺었다." % [game.fname(a), game.fname(b), KINDS[k]["name"]], "info")


static func _expire(game) -> void:
	for id in game.dip["pacts"].keys():
		var ab: PackedStringArray = id.split("|")
		var gone: bool = not (game.facs.has(ab[0]) and game.facs.has(ab[1]) and game.facs[ab[0]]["alive"] and game.facs[ab[1]]["alive"])
		for k in game.dip["pacts"][id].keys():
			if gone:
				drop(game, ab[0], ab[1], k)
			elif int(game.dip["pacts"][id][k]) <= game.t:
				# 끝까지 지킨 약속은 두 나라의 신의가 된다. 왕이 맡은 나라의 동맹은 사이가 좋으면 저절로 잇는다
				for f in ab:
					faith(game, f, 5 if k != "trade" else 2)
				if k == "ally" and not (game.player in ab and game.commands_nation()) and game.get_rel(ab[0], ab[1]) >= 30:
					game.dip["pacts"][id][k] = game.t + int(KINDS[k]["years"]) * 4
					continue
				drop(game, ab[0], ab[1], k)
				if game.player in ab:
					game.add_log("%s과(와) %s의 %s이(가) 기한을 다했다." % [game.fname(ab[0]), game.fname(ab[1]), KINDS[k]["name"]], "info")


## 계절마다 조약이 관계를 조금씩 움직인다 (Game._drift_relations가 부른다)
static func drift(game, a: String, b: String) -> void:
	if has(game, a, b, "trade") and game.get_rel(a, b) < 60 and randf() < 0.25:
		move(game, a, b, 1, "교역")
	if has(game, a, b, "marriage") and game.get_rel(a, b) < 70 and randf() < 0.5:
		move(game, a, b, 1, "왕실 혼인")


# ───────────── 찾아오는 사신 ─────────────
## 나라를 명령하면 플레이어가 answer로 답하고, 아니면 왕이 정한다. 한 해에 많아야 한 번.
static func _visit(game) -> void:
	if game.skipping or game.over or game.t - int(game.dip["ask_t"]) < ASK_REST or game.t - game.start_t < 4 or randf() >= ASK_RATE:
		return
	var me: String = game.player
	if not game.facs[me]["alive"] or game.phases.any(func(ph): return ph["target"] == me):
		return
	var asks: Array = []
	for f in GameData.faction_ids():
		if f != me and game.facs[f]["alive"] and game.facs[f]["ruler"] != "":
			for k in _wishes(game, f):
				asks.append({"f": f, "k": k})
	if asks.is_empty():
		return
	var ask: Dictionary = asks.pick_random()
	ask["who"] = envoys(game, ask["f"])[0]["id"] if not envoys(game, ask["f"]).is_empty() else ""
	game.dip["ask_t"] = game.t
	if game.commands_nation():
		game.dip["ask"] = ask
		return
	var yes: bool = ask["k"] != "grain" or game.facs[me]["food"] > GRAIN * 5
	if ask["k"] == "demand":
		yes = game.facs[me]["gold"] > demand_gold(game) * 4
	var said := answer(game, ask, "yes" if yes else "no")
	game.add_log("%s의 사신이 왔다. %s" % [game.fname(ask["f"]), said], "info")


## 이 나라가 지금 우리에게 바랄 만한 것
static func _wishes(game, f: String) -> Array:
	var me: String = game.player
	var out: Array = []
	var rel: int = game.get_rel(me, f)
	var near := borders(game, f, me)
	var ratio: float = game.total_troops(f) / maxf(1.0, game.total_troops(me))
	var free: bool = not game.no_strike(me, f)
	var good: bool = trust(game, me) >= SHUNNED
	if near and free and good and rel > -40 and rel < 35 and ratio < 1.3 and not game.at_peace(f, me):
		out.append("truce")
	if good and rel >= 0 and not has(game, me, f, "trade") and linked(game, me, f):
		out.append("trade")
	if good and near and rel >= 45 and free and game.lord_of(me) == "" and game.lord_of(f) == "":
		out.append("ally")
	if good and rel >= 40 and not has(game, me, f, "marriage"):
		out.append("marriage")
	if rel > -30 and suffering(game, f):
		out.append("grain")
	if near and trust(game, me) >= REVERED and ratio < 0.34 and rel >= 10 and game.lord_of(me) == "" and game.vassal_block(f) == "":
		out.append("protect")
	if near and free and rel < 0 and ratio > 1.8 and not game.at_peace(f, me) and game.t >= Difficulty.v(game, "fight", "grace"):
		out.append("demand")
	return out


static func demand_gold(game) -> int:
	return clampi(roundi(game.facs[game.player]["gold"] * 0.25 / 50.0) * 50, 200, 1000)


## 사신이 하는 말과 고를 수 있는 답 {text, opts: [{id, text, ok}]}
static func question(game, ask: Dictionary) -> Dictionary:
	var F: Dictionary = game.facs[game.player]
	var n: String = game.fname(ask["f"])
	var no := {"id": "no", "text": "돌려보낸다", "ok": true}
	match ask["k"]:
		"truce", "trade", "ally", "marriage":
			var K: Dictionary = KINDS[ask["k"]]
			return {"text": "%s의 사신이 %s을(를) 맺자고 청합니다. 기한은 %d년입니다.\n%s" % [n, K["name"], K["years"], K["desc"]], "opts": [
				{"id": "yes", "text": "받아들인다", "ok": true},
				{"id": "more", "text": "예물 금 %d을(를) 더 내라고 한다 (받아들일 가망 %d%%)" % [ask_price(game, ask), haggle_chance(game, ask)], "ok": true}, no]}
		"grain":
			return {"text": "큰 재해를 겪는 %s에서 사신이 와 군량 %d을(를) 청합니다." % [n, GRAIN], "opts": [
				{"id": "yes", "text": "군량 %d을(를) 보낸다 (관계 +15, 신의 +3)" % GRAIN, "ok": F["food"] >= GRAIN}, no]}
		"protect":
			return {"text": "%s에서 우리의 신의를 믿고 속국이 되어 보호받기를 청합니다. 해마다 봄에 조공을 바치겠다고 합니다." % n, "opts": [
				{"id": "yes", "text": "받아들인다", "ok": true}, no]}
	var g := demand_gold(game)
	return {"text": "%s의 사신이 강한 군사를 앞세워 금 %d을(를) 내라고 합니다. 내면 다섯 해 동안 서로 치지 않겠다고 합니다." % [n, g], "opts": [
		{"id": "yes", "text": "금 %d을(를) 준다 (불가침 5년)" % g, "ok": F["gold"] >= g},
		{"id": "no", "text": "거절한다 (관계 -15)", "ok": true}]}


static func ask_price(game, ask: Dictionary) -> int:
	return clampi(roundi(game.facs[ask["f"]]["gold"] * 0.2 / 50.0) * 50, 100, 500)


static func haggle_chance(game, ask: Dictionary) -> int:
	var r: String = game.facs[game.player]["ruler"]
	var cha: int = game.people[r]["s"][4] if r != "" else 50
	return clampi(roundi(20 + cha * 0.3 + game.get_rel(game.player, ask["f"]) * 0.2 + Difficulty.v(game, "dip", "chance")), 5, 85)


## 답을 이루고 결과를 적은 글을 돌려준다.
static func answer(game, ask: Dictionary, id: String) -> String:
	game.dip["ask"] = {}
	var me: String = game.player
	var f: String = ask["f"]
	var n: String = game.fname(f)
	if not game.facs[f]["alive"]:
		return "그 나라는 이미 없다."
	if ask["who"] != "":
		game.meet(ask["who"], "%s에서 온 사신" % n)
	if id == "no":
		move(game, me, f, -15 if ask["k"] == "demand" else -4, "돌려보낸 사신")
		return "%s의 사신을 돌려보냈다." % n
	match ask["k"]:
		"grain":
			game.facs[me]["food"] -= GRAIN
			game.facs[f]["food"] += GRAIN
			move(game, me, f, 15, "보낸 곡식")
			faith(game, me, 3)
			return "%s에 군량 %d을(를) 보냈다. 관계 +15" % [n, GRAIN]
		"protect":
			game.make_vassal(f, me)
			return "%s이(가) 우리를 종주국으로 섬기기로 했다. 해마다 봄에 조공을 바친다." % n
		"demand":
			var g := demand_gold(game)
			game.facs[me]["gold"] -= g
			game.facs[f]["gold"] += g
			sign_pact(game, me, f, "truce")
			return "%s에 금 %d을(를) 주고 불가침을 맺었다." % [n, g]
	var got := 0
	if id == "more":
		if randi_range(1, 100) > haggle_chance(game, ask):
			move(game, me, f, -5, "지나친 요구")
			return "%s의 사신이 언짢아하며 돌아갔다." % n
		got = mini(ask_price(game, ask), maxi(0, game.facs[f]["gold"]))
		game.facs[f]["gold"] -= got
		game.facs[me]["gold"] += got
	sign_pact(game, me, f, ask["k"])
	if got > 0:
		return "%s과(와) %s을(를) 맺고 예물로 금 %d을(를) 받았다." % [n, KINDS[ask["k"]]["name"], got]
	return "%s과(와) %s을(를) 맺었다." % [n, KINDS[ask["k"]]["name"]]


# ───────────── 정해진 역사의 원정 ─────────────
## 0~1. 관계 6할, 신의 4할, 살아 있는 약속이 있으면 더
static func goodwill(game, a: String, d: String) -> float:
	var pact := 0.2 if KINDS.keys().any(func(k): return has(game, a, d, k)) else 0.0
	return clampf(game.get_rel(a, d) / 100.0 * 0.6 + (trust(game, d) - 50) / 100.0 * 0.4 + pact + Difficulty.v(game, "dip", "chance") / 200.0, 0.0, 1.0)


## 뒤의 사건이나 갈림길이 이 원정을 보고 움직이는가. 그러면 때를 늦추지 않는다.
static func _chained(id: String) -> bool:
	for src in [GameData.forced_events, GameData.forks, GameData.life_events, GameData.scripts]:
		if JSON.stringify(src).replace("\"id\":\"%s\"" % id, "").contains(id):
			return true
	return false


## 역사 속 원정이 우리나라로 올 때 외교가 바꾸는 것. 실록은 줄이기만, 연의는 두 해 늦추거나 줄이고, 천하는 막을 수도 있다.
## 그대로 시작할 원정(군사가 줄었을 수 있다)을 돌려준다. 지금 일어나지 않으면 {}.
static func temper(game, ev: Dictionary, late: bool = false) -> Dictionary:
	if ev["target"] != game.player or game.skipping or not game.facs.has(ev["attacker"]) or not game.facs[ev["attacker"]]["alive"]:
		return ev
	var g := goodwill(game, ev["attacker"], ev["target"])
	if g <= 0.0:
		return ev
	var cut := 0.2 * g
	var foe: String = game.fname(ev["attacker"])
	if game.fixity == "cheonha" and g >= 0.4 and randf() < minf(g, 0.85):
		game.outcomes[ev["id"]] = "none"
		game.add_chron("사라진 역사: 외교로 %s의 군사를 돌려세워 %s이(가) 일어나지 않았다." % [foe, ev["name"]], "lost")
		game.add_log("외교로 %s의 군사를 돌려세웠다. %s은(는) 일어나지 않았다." % [foe, ev["name"]], "good")
		return {}
	if game.fixity != "silrok":
		if g >= 0.5 and not late and not _chained(ev["id"]):
			game.dip["late"].append({"id": ev["id"], "t": game.t + 8})
			game.add_chron("외교로 %s의 군사를 달래 %s을(를) 두 해 늦추다." % [foe, ev["name"]], "fork")
			game.add_log("%s이(가) 군사를 일으키려다 우리 사신의 말을 듣고 두 해를 미루었다." % foe, "good")
			return {}
		cut = 0.35 * g
	var out: Dictionary = ev.duplicate()
	out["army"] = roundi(int(ev["army"]) * (1.0 - cut) / 1000.0) * 1000
	if out["army"] < int(ev["army"]):
		game.add_log("그동안의 외교로 %s의 원정군이 %d명 줄었다." % [foe, int(ev["army"]) - out["army"]], "good")
	return out


## 미루어진 원정 가운데 때가 된 것
static func due(game) -> Array:
	var ids: Array = game.dip["late"].filter(func(l): return int(l["t"]) <= game.t).map(func(l): return l["id"])
	game.dip["late"] = game.dip["late"].filter(func(l): return int(l["t"]) > game.t)
	return GameData.forced_events.filter(func(ev): return ev["id"] in ids)


## 우리에게 올 원정을 한 해 앞서 소문으로 듣는다
static func _rumor(game) -> void:
	if game.skipping:
		return
	for ev in GameData.forced_events:
		if ev.get("phase", "") != "invasion" or ev.get("target", "") != game.player or game.fired.has(ev["id"]):
			continue
		if int(ev["year"]) * 4 + int(ev["season"]) != game.year() * 4 + game.season() + 4:
			continue
		var a: String = ev["attacker"]
		if not game.fits(ev) or not game._facts_allow(ev) or not game.facs.has(a) or not game.facs[a]["alive"] or game._invasion_targets(a, game.player).is_empty():
			continue
		game.add_log("%s이(가) 군사를 모은다는 소문이 들린다." % game.fname(a), "bad")
		if game.commands_nation():
			game.dip["rumor"] = {"f": a}


static func rumor_text(game) -> String:
	var f: String = game.dip["rumor"]["f"]
	var how: String = {"silrok": "실록에서는 전쟁이 반드시 일어나지만, 사이가 좋을수록 원정군이 20%까지 줄어듭니다.",
		"yeonui": "연의에서는 관계와 신의가 높으면 원정을 두 해 늦추거나 줄일 수 있습니다."}.get(game.fixity, "천하에서는 관계와 신의가 높으면 원정을 막을 수도 있습니다.")
	return "%s이(가) 군사를 모은다는 소문이 들립니다. 한 해 안에 쳐들어올 수 있습니다.\n지금 관계 %d, 우리의 신의 %d.\n%s 이웃한 동맹은 원군을 보냅니다." % [game.fname(f), game.get_rel(game.player, f), trust(game, game.player), how]


# ───────────── 벼슬아치의 사행 ─────────────
## 사신으로 가겠다고 청할 처지인가: 왕도 성주도 아닌 벼슬아치
static func can_go(game) -> bool:
	return Petition.eligible(game) and not held(game, game.people[game.hero])


static func go_wait(game) -> int:
	return maxi(0, int(game.people[game.hero].get("envoy_t", 0)) - game.t)


## 청할 수 있는 사행 [{f, id, text, p}]
static func missions(game) -> Array:
	var out: Array = []
	for f in GameData.faction_ids():
		if f == game.player or not game.facs[f]["alive"]:
			continue
		for a in acts(game, f, game.hero):
			if a["ok"] and a["id"] in ["gift", "truce", "trade", "ally", "marriage"]:
				out.append({"f": f, "id": a["id"], "text": "%s · %s" % [game.fname(f), a["text"]]})
	return out


## 왕이 보내 줄 가망(%)
static func leave_chance(game) -> int:
	var g: Dictionary = game.people[game.hero]
	return clampi(roundi(25 + g["off"] * 10 + (skill(g) - 50) * 0.6 + mini(50, g["merit"]) * 0.2 + Bonds.bond(game, game.facs[g["f"]]["ruler"], g["id"]) * 0.3), 5, 95)


## 사행을 청하고, 허락받으면 곧바로 다녀온다. 화면에 보일 글을 돌려준다.
static func go(game, m: Dictionary) -> String:
	if not can_go(game) or go_wait(game) > 0:
		return ""
	var g: Dictionary = game.people[game.hero]
	if randi_range(1, 100) > leave_chance(game):
		g["envoy_t"] = game.t + 2
		return "왕이 다른 사람을 보내겠다고 했다. 두 계절 뒤에 다시 청할 수 있다."
	g["envoy_t"] = game.t + MISSION_REST
	var res := act(game, m["f"], m["id"], game.hero)
	if not res.has("used"):
		return res["text"]
	var name: String = game.fname(m["f"])
	game.meet(game.facs[m["f"]]["ruler"], "사신으로 가서 만난 군주")
	var msg: String = res["text"]
	if res["ok"]:
		var merit := 4 if m["id"] == "gift" else 12
		game._gain(g, merit, merit / 2)
		g["infl"] = mini(100, g["infl"] + (1 if m["id"] == "gift" else 4))
		msg += "\n공적 +%d, 영향력 +%d" % [merit, 1 if m["id"] == "gift" else 4]
		if m["id"] != "gift":
			Affairs.deed(game, game.hero)
			game.add_chron("%s, %s에 사신으로 가서 %s을(를) 이루다." % [g["name"], name, KINDS[m["id"]]["name"]])
	elif game.get_rel(game.player, m["f"]) < 0 and randf() < 0.25:
		g["held_t"] = game.t + HELD
		game.hero_ap = 0
		msg += "\n%s에서 사신을 붙잡아 두었다. 두 계절 뒤에야 돌아온다." % name
		game.add_chron("%s, %s에 사신으로 갔다가 붙잡히다." % [g["name"], name])
	game.add_log(msg.replace("\n", " "), "good" if res["ok"] else "info")
	game.changed.emit()
	return msg


# ───────────── 시대 넘기기 ─────────────
## 이어진 나라끼리의 약속과 신의를 새 시대로 옮긴다. at: 앞 시대의 마지막 계절
static func carry(game, old: Dictionary, at: int, now_id: Callable) -> void:
	for f in old["trust"]:
		var nf: String = now_id.call(f)
		if nf != "":
			game.dip["trust"][nf] = int(old["trust"][f])
	for id in old["pacts"]:
		var ab: PackedStringArray = id.split("|")
		var a: String = now_id.call(ab[0])
		var b: String = now_id.call(ab[1])
		if a == "" or b == "" or a == b or not game.facs[a]["alive"] or not game.facs[b]["alive"]:
			continue
		var left := {}
		for k in old["pacts"][id]:
			if int(old["pacts"][id][k]) > at:
				left[k] = int(old["pacts"][id][k]) - at + game.t
		if not left.is_empty():
			game.dip["pacts"][game.key(a, b)] = left
