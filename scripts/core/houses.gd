class_name Houses
extends RefCounted
## 가문 사이의 일: 세도 순위, 맞수 가문, 은혜와 원한, 혼담, 후원 가문, 가풍. 설명은 docs/houses.md.
##
## 상태는 Game.houses 하나에 담겨 저장되고 시대를 넘어 이어진다.
##   ties   {"집안|집안": {"v": -100~100, "why": [[해, 까닭, 값], …]}}   은혜와 원한. 읽기는 tie, 바꾸기는 add만 쓴다
##   names  {집안: 이름}   성씨가 밝혀지지 않은 집안은 사람이 사라져도 이름을 알아야 한다
##   foes   [집안]         맞수 가문. 해마다 다시 고른다
##   rank   {"y": 해, "ids": [집안, …]}   다섯 해마다 매긴 순위
##   weds   [{"who", "house", "y"}]       우리 가문이 맺은 혼인
##   way    {"kind": 가풍, "pts": 쌓은 값, "done": {이룬 일: 해}}
##   patron 뒤를 봐주는 집안 (신분이 낮은 가문만)
##
## 집안의 id는 셋이다. 가문 id, 행적에 본관이 적힌 사람은 "@본관 성" (예: "@청주 한"), 둘 다 모르면 "~" + 가장 윗대의 인물 id.
## 본관이나 족보를 지어내지 않는다.

const RANK_EVERY := 5         # 순위를 다시 매기는 해
const TOP := 5                # 세도는 가장 높은 다섯 사람만 센다. 사람 수가 많은 가문이 늘 이기지 않게
const FOES := 3
const FEW := 6                # 집안이 이보다 적은 나라는 가문이 밝혀지지 않은 하급 관리의 집안으로도 채운다
const DEEP := -50             # 이보다 깊은 원한은 저절로 옅어지지 않는다
const WHY_MAX := 6
const WED_COST := 120
const WED_TIE := 30
const FOE_WED_TIE := 60       # 원수와 혼인하면 크게 풀린다
const KIN_YEARS := 40         # 사돈으로 여기는 동안 (해)
const ROYAL_KIN := 30         # 왕실의 사돈이 얻는 세도
const PEACE_TIE := 25
const PEACE_ASK := 0          # 사이가 이보다 나쁠 때만 화해를 청한다
const WED_AGAIN := 10         # 이미 사돈인 집안과 또 혼인하면 덜 가까워진다
const WED_MARKS := 5          # 가풍에 치는 혼인의 수
const WAY_NEED := [5, 15, 35]  # 가풍의 단계마다 쌓아야 하는 값
const WAYS := {
	"learn": ["학문", "우리 가문에서 태어나는 아이의 지력과 정치가 단계마다 2씩 높다"],
	"arms": ["무예", "우리 가문에서 태어나는 아이의 통솔과 무력이 단계마다 2씩 높다"],
	"trade": ["장사", "가게, 제작, 농사, 글 가르치기로 버는 돈이 단계마다 8% 많다"],
	"loyal": ["충절", "다른 계파의 계략과 모함이 단계마다 15%씩 줄어든다"],
	"match": ["혼맥", "혼담이 이루어질 가망이 단계마다 10%p 오르고, 혼인으로 더 가까워진다"],
}
const TWO := ["남궁", "황보", "선우", "제갈", "독고", "사공", "서문", "동방"]   # 두 글자 성
const LOW := ["merchant", "artisan", "commoner", "servant", "slave"]


# ───────────── 집안 ─────────────
static func on(game) -> bool:
	return game.mode != "nation" and game.lead != ""


static var _seen := {}
static var _bon := {}   # 행적과 이름 → "@본관 성". 같은 글을 되풀이해 읽지 않는다
static var _named := {}   # 이 시대 가문의 이름 → id

## 행적에 적힌 본관으로 집안을 안다. 이미 있는 가문이면 그 id. 적혀 있지 않으면 "".
static func _recorded(game, g: Dictionary) -> String:
	var bio := str(g.get("bio", ""))
	var k := bio + str(g["name"])
	if not _bon.has(k):
		var m := RegEx.create_from_string("본관은 ([가-힣]{1,4})\\.").search(bio)
		var sur := "" if m == null else str(g["name"]).left(2 if str(g["name"]).left(2) in TWO else 1)
		_bon[k] = "" if m == null else "@%s %s" % [m.get_string(1), sur]
	var h: String = _bon[k]
	if h == "":
		return ""
	var clans: Dictionary = game.pack().clans
	if _named.get("n", -1) != clans.size() or _named.get("era", "") != game.era_id:
		_named = {"n": clans.size(), "era": game.era_id, "ids": {}}
		for c in clans:
			_named["ids"][clans[c].get("name", "")] = c
	return _named["ids"].get(h.substr(1) + "씨", h)


## 출가한 사람. 집안을 이루지 않으므로 순위에서 뺀다.
static func monk(g: Dictionary) -> bool:
	var bio := str(g.get("bio", ""))
	return ["승려", "보조국사", "보각국사", "서산대사", "사명대사"].any(func(w): return w in bio)


## 이 사람의 집안. 가문도 본관도 모르면 명단에 있는 가장 윗대를 뿌리로 삼는다.
static func of(game, g: Dictionary) -> String:
	var r: Dictionary = g
	for i in 20:
		if r["clan"] != null and str(r["clan"]) != "":
			return str(r["clan"])
		var b := _recorded(game, r)
		if b != "":
			return b
		if r["father"] == null or not game.people.has(r["father"]):
			break
		r = game.people[r["father"]]
	return "~" + str(r["id"])


static func name_of(game, h: String) -> String:
	if h.begins_with("@"):
		return h.substr(1) + "씨"
	if not h.begins_with("~"):
		return game.pack().clans.get(h, {}).get("name", game.houses.get("names", {}).get(h, h))
	var id := h.substr(1)
	if game.people.has(id):
		return "%s의 집안" % game.people[id]["name"]
	return game.houses.get("names", {}).get(h, "이름 모를 집안")


## 그 나라 왕실의 집안. 군주가 없으면 "".
static func royal(game, f: String) -> String:
	if not game.facs.has(f) or not game.people.has(game.facs[f]["ruler"]):
		return ""
	return of(game, game.people[game.facs[f]["ruler"]])


# ───────────── 세도 ─────────────
## 도읍 밖 성을 맡은 사람들. 한 사람씩 물으면 성마다 온 나라 사람을 훑으므로 한 번에 모은다.
static func lords(game, f: String) -> Dictionary:
	var out := {}
	var cap: String = game.capital(f)
	for c in game.cities_of(f):
		if c["id"] != cap:
			out[game.governor(c["id"])] = true
	return out


static func weight(game, g: Dictionary, lord: bool) -> int:
	game.pv(g)
	var w: int = int(g["off"]) * 10 + int(g.get("hon", 0)) * 4 + mini(300, int(g["fame"])) / 10
	return w + (15 if lord else 0)


## 그 나라의 집안을 세도가 큰 순으로: [{id, power, men}]. 왕실은 겨루지 않으므로 빼고, 우리 가문은 늘 넣는다.
static func list(game, f: String) -> Array:
	var by := {}
	var king := royal(game, f)
	var ls := lords(game, f)
	for g in game.people.values():
		if g["f"] != f or g["st"] != "act" and not (g["clan"] == game.lead and g["st"] in ["free", "civ"]):
			continue
		var h := of(game, g)
		if h == king or monk(g) and h.begins_with("~"):
			continue
		if not by.has(h):
			by[h] = []
		by[h].append(g)
	var out: Array = []
	var more: Array = []
	for h in by:
		var men: Array = by[h]
		var ws: Array = men.map(func(g): return weight(game, g, ls.has(g["id"])))
		ws.sort()
		ws.reverse()
		var p: int = ws.slice(0, TOP).reduce(func(m, x): return m + x, 0)
		if h == game.lead and king != "" and kin(game, king):
			p += ROYAL_KIN
		# 가문이 밝혀지지 않은 사람은 중급 관리부터 한 집안으로 친다
		var minor: bool = h != game.lead and h.begins_with("~") and not men.any(func(g): return int(g["off"]) >= 2)
		(more if minor else out).append({"id": h, "power": p, "men": men})
	var by_power := func(a, b): return a["power"] > b["power"] or a["power"] == b["power"] and a["id"] < b["id"]
	more.sort_custom(by_power)
	out.append_array(more.slice(0, maxi(0, FEW - out.size())))
	out.sort_custom(by_power)
	return out


## 목록에서 우리 가문이 몇째인가 (1부터). 왕실이거나 이 나라에 없으면 0.
static func place(game, ls: Array) -> int:
	return place_of(ls, game.lead)

## 화면을 다시 그릴 때마다 묻는 우리 순위. 한 계절에 한 번만 센다.
static func place_now(game) -> int:
	var k := [game.t, game.player, game.lead, game.hero]
	if _seen.get("k", []) != k:
		_seen = {"k": k, "at": place(game, list(game, game.player))}
	return _seen["at"]

static func place_of(ls: Array, h: String) -> int:
	for i in ls.size():
		if ls[i]["id"] == h:
			return i + 1
	return 0


# ───────────── 은혜와 원한 ─────────────
static func _key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func tie(game, a: String, b: String) -> int:
	return int(game.houses.get("ties", {}).get(_key(a, b), {}).get("v", 0))


## 두 집안의 사이를 v만큼 바꾸고 까닭을 적는다. 새 값을 돌려준다.
static func add(game, a: String, b: String, v: int, why: String) -> int:
	if a == b or a == "" or b == "" or not on(game):
		return 0
	var H: Dictionary = game.houses
	if not H.has("ties"):
		H["ties"] = {}
	if not H.has("names"):
		H["names"] = {}
	for h in [a, b]:
		H["names"][h] = name_of(game, h)
	var k := _key(a, b)
	var d: Dictionary = H["ties"].get(k, {"v": 0, "why": []})
	d["v"] = clampi(int(d["v"]) + v, -100, 100)
	d["why"].append([game.year(), why, v])
	if d["why"].size() > WHY_MAX:
		d["why"].pop_front()
	H["ties"][k] = d
	return d["v"]


## 우리 가문과 이 사람의 집안 사이를 바꾼다.
static func with(game, id: String, v: int, why: String) -> int:
	return add(game, game.lead, of(game, game.people[id]), v, why) if on(game) and game.people.has(id) else 0


static func ours(game, h: String) -> int:
	return tie(game, game.lead, h)


static func why(game, h: String) -> Array:
	return game.houses.get("ties", {}).get(_key(game.lead, h), {}).get("why", [])


static func label(v: int) -> String:
	if v <= DEEP: return "원수"
	if v <= -25: return "불화"
	if v <= -10: return "서먹함"
	if v < 20: return "보통"
	if v < 60: return "가까움"
	return "단짝"


## 두 사람의 집안 사이가 사람 사이의 친밀도에 더하는 값 (Bonds.base). 우리 가문이 낀 사이만 본다.
static func lean(game, x: Dictionary, y: Dictionary) -> int:
	if not game.houses.has("ties") or (x["clan"] != game.lead and y["clan"] != game.lead):
		return 0
	return int(tie(game, of(game, x), of(game, y)) * 0.3)


## 사돈인가
static func kin(game, h: String) -> bool:
	return game.houses.get("weds", []).any(func(w): return w["house"] == h and game.year() - int(w["y"]) < KIN_YEARS) and ours(game, h) > DEEP


static func foe(game, h: String) -> bool:
	return h in game.houses.get("foes", [])


## 이 집안 사람이 우리를 해치려 들 확률에 곱하는 값: 원한이 깊을수록 크고, 사돈은 0이다.
static func malice(game, id: String) -> float:
	if not on(game) or not game.people.has(id):
		return 1.0
	var h := of(game, game.people[id])
	if h != game.lead and kin(game, h):
		return 0.0
	var m := 1.0 + maxi(0, -ours(game, h)) / 100.0 + (0.3 if foe(game, h) else 0.0)
	return m * Difficulty.v(game, "court", "rival") * (1.0 - 0.15 * way(game, "loyal"))


# ───────────── 혼담 ─────────────
## 혼담을 넣을 수 있는 우리 가문 사람
static func singles(game) -> Array:
	return game.people.values().filter(func(g):
		return g["clan"] == game.lead and g["st"] in ["act", "free", "civ"] and not g.has("spouse") and game.age(g) >= 16)


## 이 사람이 혼담을 넣을 수 있는 집안: [{id, chance, gain, royal, power}]. 세도가 큰 순.
static func matches(game, pid: String) -> Array:
	var g: Dictionary = game.pv(game.people[pid])
	var ls := list(game, game.player)
	var mine := 0
	for r in ls:
		if r["id"] == game.lead:
			mine = r["power"]
	var king := royal(game, game.player)
	var out: Array = []
	for r in ls.filter(func(x): return x["id"] != game.lead):
		out.append({"id": r["id"], "power": r["power"], "royal": false, "gain": wed_gain(game, r["id"]), "chance": _wed_chance(game, g, r["id"], mine - int(r["power"]))})
	if king != "" and king != game.lead:
		out.push_front({"id": king, "power": 0, "royal": true, "gain": wed_gain(game, king), "chance": _wed_chance(game, g, king, mine - 90)})
	return out


static func _wed_chance(game, g: Dictionary, h: String, gap: int) -> int:
	var p: float = 50 + ours(game, h) * 0.4 + clampf(gap * 0.3, -35, 20) + (int(g["s"][4]) - 50) * 0.2 + way(game, "match") * 10
	if g.get("cls", "noble") in LOW:
		p -= 40
	return clampi(roundi(p), 3, 95)


static func wed_gain(game, h: String) -> int:
	if kin(game, h):
		return WED_AGAIN
	return (FOE_WED_TIE if ours(game, h) <= DEEP else WED_TIE) + way(game, "match") * 5


static func can_wed(game, pid: String) -> bool:
	return not game.over and game.hero_ap > 0 and game.people.has(game.hero) and int(game.pv(game.people[game.hero])["gold"]) >= WED_COST \
		and singles(game).any(func(g): return g["id"] == pid)


## 혼담을 넣는다. 주인공의 할 일을 한 번 쓴다. h가 ""이면 집안을 가리지 않고 구한다 (늘 이루어진다).
static func propose(game, pid: String, h: String) -> String:
	if not can_wed(game, pid):
		return ""
	var g: Dictionary = game.people[pid]
	var hero: Dictionary = game.people[game.hero]
	var m: Array = matches(game, pid).filter(func(x): return x["id"] == h)
	if h != "" and m.is_empty():
		return ""
	game.hero_ap -= 1
	var nm := name_of(game, h) if h != "" else ""
	if h != "" and randi_range(1, 100) > m[0]["chance"]:
		hero["gold"] -= WED_COST / 2
		return _said(game, "%s이(가) 혼담을 정중히 물리쳤다. 예물로 금 %d이(가) 들었다." % [nm, WED_COST / 2], "bad")
	hero["gold"] -= WED_COST
	if h == "":
		game._wed(g, h)
		return _said(game, "%s이(가) %s을(를) 배우자로 맞았다. 이제 봄마다 자녀가 태어날 수 있다." % [g["name"], g["spouse"]])
	return join(game, pid, h, m[0]["royal"])


## 우리 가문의 pid를 이 집안 사람과 맺는다. 금과 할 일은 부르는 쪽이 치른다 (propose, 찾아온 혼담).
static func join(game, pid: String, h: String, to_royal := false) -> String:
	var g: Dictionary = game.people[pid]
	var nm := name_of(game, h)
	var gain := wed_gain(game, h)
	game._wed(g, h)
	var foe_wed: bool = ours(game, h) <= DEEP
	var v := add(game, game.lead, h, gain, "혼인")
	if not game.houses.has("weds"):
		game.houses["weds"] = []
	game.houses["weds"].append({"who": pid, "house": h, "y": game.year()})
	if foe_wed:
		game.houses["foe_wed"] = game.year()
	_mark(game, "wed:%d" % mini(WED_MARKS, game.houses["weds"].size()), 1)
	game.add_chron("%s, %s의 %s과(와) 혼인하다." % [g["name"], nm, g["spouse"]], "turn")
	var msg := "%s이(가) %s의 %s과(와) 혼인했다. 두 집안은 사돈이 되었다. (사이 %+d, %s)" % [g["name"], nm, g["spouse"], gain, label(v)]
	if to_royal:
		# 왕실의 사돈이 되면 세도가 오르고 다른 집안의 시샘을 산다
		var envy: Array = list(game, game.player).filter(func(r): return r["id"] != game.lead and not kin(game, r["id"])).slice(0, FOES)
		for r in envy:
			add(game, game.lead, r["id"], -10, "왕실 혼인을 시샘함")
		if not envy.is_empty():
			msg += " 다른 집안들이 시샘한다."
	return _said(game, msg)


## 배우자의 성씨. 성씨를 알 수 없는 집안이면 "".
static func surname(game, h: String) -> String:
	if h.begins_with("@"):
		return h.get_slice(" ", 1)
	if not h.begins_with("~"):
		return game.pack().clans.get(h, {}).get("surname", "")
	return _sur_of(game, game.people[h.substr(1)]["name"]) if game.people.has(h.substr(1)) else ""


static func _sur_of(game, full: String) -> String:
	var best := ""
	for s in game.pack().surnames:
		var x := str(s.get("surname", ""))
		if x.length() > best.length() and full.begins_with(x) and full.length() >= x.length() + 1 and full.length() <= x.length() + 2:
			best = x
	return best


# ───────────── 먼저 찾아오는 집안 ─────────────
const CALL_GRUDGE := -25   # 이보다 나쁘면 원한 있는 집안으로 찾아온다
const CALL_FRIEND := 40    # 이보다 가까우면 은혜를 갚으러 온다

## 「찾아온 일」을 가져올 사람: {자리: 인물 id}. 맞는 집안이 없는 자리는 빠진다.
## foe 맞수, grudge 원한 있는 집안, kin 사돈이나 가까운 집안, friend 신세를 많이 진 집안, suitor 혼담을 넣을 만한 집안
static func callers(game) -> Dictionary:
	var out := {}
	if not on(game):
		return out
	var ls := list(game, game.player)
	var mine := 0
	var by := {"foe": [], "grudge": [], "kin": [], "friend": [], "suitor": []}
	for r in ls:
		if r["id"] == game.lead:
			mine = r["power"]
	for r in ls:
		var h: String = r["id"]
		var men: Array = r["men"].filter(func(g): return g["st"] == "act" and g["id"] != game.hero)
		if h == game.lead or men.is_empty():
			continue
		men.sort_custom(func(a, b): return a["off"] > b["off"] or a["off"] == b["off"] and a["fame"] > b["fame"])
		var x := [men[0]["id"], absi(int(r["power"]) - mine)]
		var v := ours(game, h)
		if foe(game, h):
			by["foe"].append(x)
		if v <= CALL_GRUDGE:
			by["grudge"].append(x)
		if v >= 20 or kin(game, h):
			by["kin"].append(x)
		if v >= CALL_FRIEND:
			by["friend"].append(x)
		if v > CALL_GRUDGE and not foe(game, h) and not kin(game, h):
			by["suitor"].append(x)
	by["suitor"].sort_custom(func(a, b): return a[1] < b[1])
	by["suitor"] = by["suitor"].slice(0, 8)   # 세도가 우리와 비슷한 집안
	for role in by:
		if not by[role].is_empty():
			out[role] = by[role].pick_random()[0]
	return out


## 혼담이 들어올 만한 우리 사람. 없으면 "".
static func mate(game) -> String:
	var xs: Array = singles(game).filter(func(g): return not g.get("cls", "noble") in LOW)
	return xs.pick_random()["id"] if not xs.is_empty() else ""


# ───────────── 화해 ─────────────
static func peace_cost(game, h: String) -> int:
	return 100 + maxi(0, -ours(game, h)) * 3

static func peace_chance(game, h: String) -> int:
	return clampi(80 + (int(game.people[game.hero]["s"][4]) - 50) / 2 + mini(0, ours(game, h)) / 2, 15, 95)

## 화해를 청할 수 있는가: 사이가 나쁘고, 이 집안에 올해 아직 청하지 않았다.
static func can_peace(game, h: String) -> bool:
	return on(game) and not game.over and game.people.has(game.hero) and ours(game, h) < PEACE_ASK \
		and int(game.houses.get("asked", {}).get(h, -99)) != game.year() and int(game.pv(game.people[game.hero])["gold"]) >= peace_cost(game, h)


static func peace(game, h: String) -> String:
	if not can_peace(game, h):
		return ""
	var cost := peace_cost(game, h)
	var won: bool = randi_range(1, 100) <= peace_chance(game, h)
	if not game.houses.has("asked"):
		game.houses["asked"] = {}
	game.houses["asked"][h] = game.year()
	if not won:
		game.people[game.hero]["gold"] -= cost / 2
		return _said(game, "%s은(는) 아직 마음을 풀지 않았다. 금 %d이(가) 들었다." % [name_of(game, h), cost / 2], "bad")
	game.people[game.hero]["gold"] -= cost
	var v := add(game, game.lead, h, mini(PEACE_TIE, -ours(game, h) + 5), "화해")
	return _said(game, "%s과(와) 화해했다. (%s)" % [name_of(game, h), label(v)])


# ───────────── 후원 가문 ─────────────
## 신분이 낮은 가문인가: 주인공이 벼슬길에 오르지 못했거나 아직 하급 관리다.
static func low(game) -> bool:
	if not on(game) or not game.people.has(game.hero):
		return false
	var g: Dictionary = game.pv(game.people[game.hero])
	return g.get("cls", "noble") in LOW or g.get("bone", "") == "평민 출신" and int(g["off"]) <= 1


static func patron(game) -> String:
	return game.houses.get("patron", "")


## 이 집안의 후원을 받으면 등을 돌릴 집안: 세도가 가장 가까운 다른 집안.
static func patron_foe(game, h: String) -> String:
	var ls: Array = list(game, game.player).filter(func(r): return r["id"] != game.lead)
	var me: Array = ls.filter(func(r): return r["id"] == h)
	if me.is_empty():
		return ""
	var rest: Array = ls.filter(func(r): return r["id"] != h)
	rest.sort_custom(func(a, b): return absi(a["power"] - me[0]["power"]) < absi(b["power"] - me[0]["power"]))
	return rest[0]["id"] if not rest.is_empty() else ""


static func take_patron(game, h: String) -> String:
	if not low(game) or patron(game) != "" or h == game.lead:
		return ""
	var other := patron_foe(game, h)
	game.houses["patron"] = h
	add(game, game.lead, h, 20, "후원")
	var msg := "%s이(가) 우리 뒤를 봐주기로 했다." % name_of(game, h)
	if other != "":
		add(game, game.lead, other, -20, "맞수의 후원을 받음")
		msg += " %s은(는) 우리를 곱게 보지 않는다." % name_of(game, other)
	game.add_chron("%s의 후원을 받다." % name_of(game, h), "turn")
	return _said(game, msg)


# ───────────── 가풍 ─────────────
## 지금 단계 (0~3). 고른 가풍이 kind가 아니면 0.
static func way(game, kind: String) -> int:
	var w: Dictionary = game.houses.get("way", {})
	return way_level(game) if w.get("kind", "") == kind else 0

static func way_level(game) -> int:
	var p := way_pts(game)
	return WAY_NEED.filter(func(n): return p >= n).size()

static func way_pts(game) -> int:
	return int(game.houses.get("way", {}).get("pts", 0))

static func can_pick_way(game) -> bool:
	return on(game) and way_level(game) >= 1 and game.houses["way"].get("kind", "") == ""


static func pick_way(game, kind: String) -> String:
	if not can_pick_way(game) or not WAYS.has(kind):
		return ""
	game.houses["way"]["kind"] = kind
	game.add_chron("%s, %s을(를) 가풍으로 삼다." % [name_of(game, game.lead), WAYS[kind][0]], "turn")
	return _said(game, "이제 %s이(가) 우리 가문의 가풍이다." % WAYS[kind][0])


## 큰일을 이루면 가풍이 자란다. 같은 일은 한 번만 센다.
static func _mark(game, id: String, n: int, before: bool = false) -> void:
	if not game.houses.has("way"):
		game.houses["way"] = {"kind": "", "pts": 0, "done": {}}
	var w: Dictionary = game.houses["way"]
	if w["done"].has(id):
		return
	w["done"][id] = game.year()
	if before:
		return
	var was := way_level(game)
	w["pts"] = int(w["pts"]) + n
	if way_level(game) > was:
		game.add_log("가풍을 정할 수 있게 되었다. 「가문」에서 고른다." if w["kind"] == "" else "가풍 「%s」이(가) %d단계가 되었다." % [WAYS[w["kind"]][0], way_level(game)], "good")


static func _deeds(game, before: bool = false) -> void:
	for g in game.people.values():
		if g["clan"] != game.lead or g["st"] != "act":
			continue
		var off := int(game.pv(g)["off"])
		if off >= 3:
			_mark(game, "min:" + g["id"], 1, before)
		if off >= 4:
			_mark(game, "high:" + g["id"], 1, before)
		if game.facs.has(g["f"]) and game.facs[g["f"]]["ruler"] == g["id"]:
			_mark(game, "king:" + g["id"], 1, before)
	for y in [50, 100, 200, 300, 500, 700, 1000]:
		if game.survived_years() >= y:
			_mark(game, "year:%d" % y, 1, before)
	for p in [100, 300, 1000, 3000]:
		if game.prestige(game.lead) >= p:
			_mark(game, "prestige:%d" % p, 1, before)


## 가풍이 새로 태어난 아이의 능력치에 더하는 값
static func raise(game, clan, s: Array) -> void:
	if not on(game) or clan != game.lead:
		return
	for i in [0, 1]:
		s[i] = mini(99, int(s[i]) + way(game, "arms") * 2)
	for i in [2, 3]:
		s[i] = mini(99, int(s[i]) + way(game, "learn") * 2)


static func earn(game, n: int) -> int:
	return roundi(n * (1.0 + 0.08 * way(game, "trade")))


# ───────────── 해마다 ─────────────
static func setup(game) -> void:
	game.houses = {}
	_settle(game)
	_pick_foes(game)


## 시작할 때(또는 이 규칙이 없던 옛 저장을 처음 열었을 때) 이미 이루어져 있던 일은 가풍에 치지 않는다.
static func _settle(game) -> void:
	_deeds(game, true)


static func yearly(game) -> void:
	if not on(game) or game.skipping or game.over:
		return
	for d in game.houses.get("ties", {}).values():
		if int(d["v"]) > DEEP:
			d["v"] = int(move_toward(int(d["v"]), 0, 1))
	if not game.houses.has("way"):
		_settle(game)
	_deeds(game)
	_patronage(game)
	_pick_foes(game)
	var r: Dictionary = game.houses.get("rank", {})
	if r.is_empty() or game.year() - int(r["y"]) >= RANK_EVERY:
		_rank(game)


static func _rank(game) -> void:
	var ls := list(game, game.player)
	var old: Array = game.houses.get("rank", {}).get("ids", [])
	var ids: Array = ls.map(func(r): return r["id"])
	game.houses["rank"] = {"y": game.year(), "ids": ids.slice(0, 10)}
	if ls.is_empty() or ls[0]["power"] <= 0:
		return
	if old.is_empty() or old[0] != ids[0]:
		var text := "%s이(가) %s에서 세도가 가장 큰 집안이 되다." % [name_of(game, ids[0]), game.fname(game.player)]
		game.add_chron(text, "turn")
		game.add_log(text, "good" if ids[0] == game.lead else "info")
	var at := place(game, ls)
	if at == 1 and ls.size() > 1:
		_mark(game, "top:%d" % game.year(), 1)
		var g: Dictionary = game.pv(game.people[game.hero])
		g["fame"] = mini(999, int(g["fame"]) + 10)


## 맞수: 원한이 깊거나 순위가 가까운 집안. 한 번 맞수가 되면 쉽게 바뀌지 않는다.
static func _pick_foes(game) -> void:
	var ls := list(game, game.player)
	var at := place(game, ls)
	var mine: int = ls[at - 1]["power"] if at > 0 else 60
	var sc := {}
	for r in ls:
		if r["id"] == game.lead or kin(game, r["id"]) and ours(game, r["id"]) >= 0:
			continue
		var v := ours(game, r["id"])
		# 바로 위와 바로 아래 집안은 세도의 차이가 커도 맞수가 된다
		var s: int = maxi(25 if absi(place_of(ls, r["id"]) - at) == 1 else 0, 50 - absi(int(r["power"]) - mine)) - v + (20 if foe(game, r["id"]) else 0)
		if s >= 25 and (v <= -10 or not low(game)):   # 신분이 낮은 가문은 원한을 산 집안만 맞수가 된다
			sc[r["id"]] = s
	var ids: Array = sc.keys()
	ids.sort_custom(func(a, b): return sc[a] > sc[b] or sc[a] == sc[b] and a < b)
	game.houses["foes"] = ids.slice(0, FOES)
	if not game.houses.has("names"):
		game.houses["names"] = {}
	for h in game.houses["foes"]:
		game.houses["names"][h] = name_of(game, h)


## 후원 가문은 해마다 살림이나 공적을 거든다. 우리가 중급 관리가 되거나 그 집안이 사라지면 끝난다.
static func _patronage(game) -> void:
	var h := patron(game)
	if h == "" or not game.people.has(game.hero):
		return
	var g: Dictionary = game.pv(game.people[game.hero])
	if not low(game) or not list(game, game.player).any(func(r): return r["id"] == h):
		game.houses["patron"] = ""
		game.add_log("%s의 후원이 끝났다." % name_of(game, h), "info")
		return
	if g["st"] == "act":
		g["merit"] += 4
	else:
		g["gold"] += 40
		g["fame"] = mini(999, int(g["fame"]) + 2)


## 가문이 밝혀지지 않은 사람이 죽었을 때, 우리와 얽힌 집안이면 뒤를 잇게 한다 (Game._inherit).
static func keeps(game, g: Dictionary) -> bool:
	if not on(game):
		return false
	var h := of(game, g)
	return foe(game, h) or patron(game) == h or absi(ours(game, h)) >= 20


## 시대가 바뀌면 같은 성씨의 새 가문 id로도 사이를 이어 준다 (surnames.json의 clans).
static func carry(game, old_era: String, new_era: String) -> void:
	var ties: Dictionary = game.houses.get("ties", {})
	for s in game.pack().surnames:
		var m: Dictionary = s.get("clans", {}) if s.get("clans") is Dictionary else {}
		var a := str(m.get(old_era, ""))
		var b := str(m.get(new_era, ""))
		if a == "" or b == "" or a == b or a == game.lead or b == game.lead:
			continue
		var k := _key(game.lead, a)
		if ties.has(k) and not ties.has(_key(game.lead, b)):
			ties[_key(game.lead, b)] = ties[k].duplicate(true)
			for w in game.houses.get("weds", []).duplicate():
				if w["house"] == a:
					game.houses["weds"].append({"who": w["who"], "house": b, "y": w["y"]})
	game.houses.erase("rank")
	game.houses.erase("asked")
	game.houses.erase("crown")
	_pick_foes(game)


static func _said(game, msg: String, kind: String = "good") -> String:
	msg = Offices.josa(msg)
	game.add_log(msg, kind)
	game.changed.emit()
	return msg
