class_name Petition
extends RefCounted
## 왕에게 올리는 건의와, 재상만의 나랏일(정책). 설명은 docs/offices.md.
## 건의는 명령이 아니라 청이다. 왕이 받아들여야 나라 창고의 돈으로 한 성에서 이루어진다.

const COST := 100              # 건의 하나에 나라 창고에서 나가는 금
const POLICY_COST := 50        # 정책: 성 하나마다 나라 창고에서 나가는 금
const PER_SEASON := [0, 1, 1, 2, 2]   # 관직 단계마다 계절에 올릴 수 있는 건의 수
## 갈래: [이름, 하는 일, 오르는 값, 이룰 때 쓰는 능력, 정책 이름]
const KINDS := {
	"agri": ["농업", "논밭을 일구고 물길을 내자", "agri", 3, "농사 장려"],
	"comm": ["상업", "장터를 열고 길을 손보자", "comm", 3, "장터 장려"],
	"def": ["성벽", "성벽을 고쳐 쌓자", "def", 0, "성벽 점검"],
	"train": ["훈련", "군사를 조련하자", "train", 0, "군사 조련"],
	"patrol": ["순찰", "군사를 돌려 도적을 막고 백성을 안심시키자", "loy", 1, "국경 순찰"],
}
const BY_TRACK := {"civ": ["agri", "comm"], "mil": ["def", "train", "patrol"]}
const VALUE_NAME := {"agri": "농업", "comm": "상업", "def": "성벽", "train": "훈련", "loy": "민심"}
## 왕의 대답 (말투는 왕의 부름과 같다)
const YES := ["옳은 말이다. 그대의 뜻대로 하라.", "과인도 마음에 두고 있었다. 창고를 열겠다.", "그대가 맡아 살피라."]
const NO := {
	"poor": ["뜻은 좋으나 나라 창고가 넉넉하지 않다.", "지금은 한 푼도 아껴야 한다."],
	"need": ["그곳은 아직 급하지 않다. 더 급한 곳을 살피라.", "그 일은 다음에 다시 말하라."],
	"far": ["그대를 아직 잘 모른다. 공으로 먼저 보이라.", "생각해 보겠다. 물러가라."],
	"any": ["들었다. 그러나 이번에는 하지 않겠다.", "다른 신하들의 뜻도 들어 보겠다."],
}


static func _is_small(key: String) -> bool:
	return key in ["train", "loy"]

## 이 성에서 올릴 수 있는 끝 (군락은 성보다 낮다)
static func _top(game, cid: String, key: String) -> int:
	return 100 if _is_small(key) else game.dev_cap(cid, key)

static func kinds(g: Dictionary) -> Array:
	return BY_TRACK[Offices.track(g)]


# ───────────── 건의 ─────────────
## 건의할 처지인가: 나라를 섬기고, 왕도 성주도 아닌 벼슬아치. 성주는 자기 성을 직접 다스린다.
static func eligible(game) -> bool:
	if game.mode != "clan" or game.over or not game.people.has(game.hero):
		return false
	var g: Dictionary = game.pv(game.people[game.hero])
	return g["st"] == "act" and not Travel.on(g) and g["off"] >= 1 and game.facs.has(g["f"]) and game.facs[g["f"]]["alive"] and game.facs[g["f"]]["ruler"] != "" \
		and not game.hero_is_ruler() and not Court.is_lord(game, g)

static func limit(game, g: Dictionary) -> int:
	return maxi(PER_SEASON[clampi(g["off"], 0, 4)], 2 if Ladder.reached(game, Ladder.TWICE_AT) else 0)

static func left(game) -> int:
	if not eligible(game):
		return 0
	var g: Dictionary = game.people[game.hero]
	return limit(game, g) - (int(g.get("pet_n", 0)) if int(g.get("pet_t", -1)) == game.t else 0)

## 건의할 수 있는 성. 도읍의 중급 관리부터는 나라의 모든 성, 그 밖에는 머무는 성만. 값이 낮은 성부터.
static func targets(game, kind: String) -> Array:
	var g: Dictionary = game.people[game.hero]
	var key: String = KINDS[kind][2]
	var wide: bool = (g["off"] >= 2 or Ladder.reached(game, Ladder.WIDE_AT)) and g["c"] == game.capital(g["f"])
	var out: Array = game.cities_of(g["f"]).filter(func(c): return c[key] < _top(game, c["id"], key) and (wide or c["id"] == g["c"]))
	out.sort_custom(func(a, b): return a[key] < b[key])
	return out

## 왕이 받아들일 가망을 이루는 것들: {need, poor, far, sum(%)}
static func weigh(game, kind: String, cid: String) -> Dictionary:
	var g: Dictionary = game.people[game.hero]
	var F: Dictionary = game.facs[g["f"]]
	var key: String = KINDS[kind][2]
	var mine: Array = game.cities_of(g["f"])
	var avg := 0.0
	for c in mine:
		avg += c[key]
	avg /= maxi(1, mine.size())
	# 나라 평균보다 뒤처진 곳일수록, 군사 일은 국경일수록 급하다고 여긴다
	var need: float = clampf((avg - game.cities[cid][key]) / maxf(1.0, avg) * 40, -15, 15)
	if kind in BY_TRACK["mil"] and game.neighbors(cid).any(func(o): return o["f"] != g["f"]):
		need += 8
	var poor: float = -30.0 if F["gold"] < COST * 5 else (-12.0 if F["gold"] < COST * 12 else 0.0)
	var far: float = Bonds.bond(game, F["ruler"], g["id"]) * 0.3
	var sum: float = 30 + g["off"] * 7 + g["infl"] * 0.1 + Party.my_share(game, g["id"]) * 20 + mini(50, g["merit"]) * 0.15 + need + poor + far
	return {"need": need, "poor": poor, "far": far, "sum": 0 if F["gold"] < COST else clampi(roundi(sum), 5, 95)}

## 건의를 올린다. 화면에 보일 글을 돌려준다 (왕의 말 + 결과).
static func submit(game, kind: String, cid: String) -> String:
	if left(game) <= 0:
		return ""
	var g: Dictionary = game.people[game.hero]
	if not kind in kinds(g) or not targets(game, kind).any(func(c): return c["id"] == cid):
		return ""
	g["pet_n"] = int(g.get("pet_n", 0)) + 1 if int(g.get("pet_t", -1)) == game.t else 1
	g["pet_t"] = game.t
	var F: Dictionary = game.facs[g["f"]]
	var c: Dictionary = game.cities[cid]
	var w := weigh(game, kind, cid)
	if randi_range(1, 100) > w["sum"]:
		var why := "any"
		if w["poor"] < 0:
			why = "poor"
		elif w["need"] < 0:
			why = "need"
		elif w["far"] < 6:
			why = "far"
		return _done(game, NO[why].pick_random(), "%s의 %s 건의가 받아들여지지 않았다." % [c["name"], KINDS[kind][0]], "info")
	F["gold"] -= COST
	var key: String = KINDS[kind][2]
	var stat: int = g["s"][KINDS[kind][3]]
	var well: bool = randf() < 0.5 + stat / 250.0
	var inc: float = 3 + stat * 0.06 if _is_small(key) else 10 + stat * 0.2 + randf() * 6
	var up := _raise(game, c, key, inc if well else inc * 0.5)
	var m := randi_range(2, 4) if well else 1
	game._gain(g, m, 1 if well else 0)
	if well:
		Bonds.add(game, F["ruler"], g["id"], 2)
	return _done(game, YES.pick_random(), "%s의 %s 일이 %s %s +%d, 공적 +%d. (나라 창고 금 %d)" % [c["name"], KINDS[kind][0],
		"잘되었다." if well else "더디게 이루어졌다.", VALUE_NAME[key], up, m, COST], "good" if well else "info")

static func _raise(game, c: Dictionary, key: String, inc: float) -> int:
	var before: int = c[key]
	c[key] = maxi(before, mini(_top(game, c["id"], key), before + maxi(1, roundi(inc))))
	return c[key] - before

static func _done(game, king: String, msg: String, kind: String) -> String:
	var r: String = game.facs[game.people[game.hero]["f"]]["ruler"]
	game.add_log(msg, kind)
	game.changed.emit()
	return "%s: \"%s\"\n\n%s" % [game.people[r]["name"], king, msg]


# ───────────── 정책: 재상의 나랏일 ─────────────
## 재상(신라의 상대등·병부령)은 왕에게 묻지 않고 해마다 한 번 나라의 모든 성에 자기 갈래의 일을 시킨다.
static func is_chief(game) -> bool:
	if not eligible(game):
		return false
	var g: Dictionary = game.people[game.hero]
	return g["off"] == 4 and g["c"] == game.capital(g["f"])

static func policy_cost(game) -> int:
	return POLICY_COST * game.cities_of(game.people[game.hero]["f"]).size()

## 창고의 절반 넘게 쓰는 정책은 펴지 못한다
static func can_policy(game) -> bool:
	if not is_chief(game):
		return false
	var g: Dictionary = game.people[game.hero]
	return int(g.get("policy_y", -9999)) != game.year() and game.facs[g["f"]]["gold"] >= policy_cost(game) * 2

static func policy(game, kind: String) -> String:
	if not can_policy(game):
		return ""
	var g: Dictionary = game.people[game.hero]
	if not kind in kinds(g):
		return ""
	var cost := policy_cost(game)
	var key: String = KINDS[kind][2]
	var stat: int = g["s"][KINDS[kind][3]]
	game.facs[g["f"]]["gold"] -= cost
	g["policy_y"] = game.year()
	for c in game.cities_of(g["f"]):
		_raise(game, c, key, 1 + stat * 0.03 if _is_small(key) else 4 + stat * 0.08)
	game._gain(g, 5, 2)
	g["infl"] = mini(100, g["infl"] + 2)
	var post := Offices.post(game, g)
	var msg := Offices.josa("%s의 이름으로 %s을(를) 온 나라에 폈다. 모든 성의 %s이(가) 올랐다. 공적 +5 (나라 창고 금 %d)" % [post, KINDS[kind][4], VALUE_NAME[key], cost])
	game.add_log(msg, "good")
	game.add_chron(Offices.josa("%s %s, %s을(를) 온 나라에 펴다." % [post, g["name"], KINDS[kind][4]]), "turn")
	game.changed.emit()
	return msg
