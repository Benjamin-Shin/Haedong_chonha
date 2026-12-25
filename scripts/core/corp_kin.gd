class_name CorpKin
extends RefCounted
## 현대와 미래의 후계 다툼과 기업 사이의 은혜와 원한. 설명은 docs/corp.md.
##
## 후계: 후보의 네 점수, 세우고 바꾸기, 달래기, 회장이 죽은 뒤의 지분 다툼과 계열 분리.
## 사이: Corp.ties = {상대 기업: {v, why [[해, 까닭, 값]]}}. 우리와의 사이만 적는다. -100~100.

const MAX := 4
const NAMED := 40
const KIN_RIGHT := 15          # 회장의 자녀가 아닌 가족
const HEIR_WAIT := 8           # 후계자를 다시 바꾸려면 기다릴 계절
const CHANGE_REP := 4
const SOOTHE_STAKE := 3
const SOOTHE_BOND := 25
const BUY := 0.05              # 주식을 사 모으는 데 드는 돈 (기업 가치의 몫)
const DEEP := -50              # 이보다 깊은 원한은 저절로 옅어지지 않는다
const FOE := -30               # 이보다 나쁘면 먼저 출혈 경쟁을 건다
const FRIEND := 40             # 이보다 가까우면 자금난 때 돕는다
const AID_WAIT := 20           # 도움이 다시 오기까지의 계절
const PLEA_WAIT := 12
const WHY_MAX := 6


# ───────────── 후보 ─────────────
## 뒤를 이을 어른들. 합이 큰 순으로 많아야 넷, 세워 둔 후계자는 늘 든다. 하나마다 {id, right, able, back, trust, sum}
static func rivals(c) -> Array:
	var f: Dictionary = c.firm()
	var ls: Array = c.family(c.me).filter(func(p): return p["id"] != f["chair"] and c.age(p) >= c.ADULT and not p.get("wed_out", false))
	var sons: Array = ls.filter(func(p): return p["parent"] == f["chair"])
	sons.sort_custom(func(a, b): return [int(a["born"]), int(a["id"].substr(1))] < [int(b["born"]), int(b["id"].substr(1))])
	var ids: Array = sons.map(func(p): return p["id"])
	var out: Array = ls.map(func(p): return _score(c, f, p, ids.find(p["id"])))
	out.sort_custom(func(a, b): return a["sum"] > b["sum"] or a["sum"] == b["sum"] and a["id"] < b["id"])
	var top := out.slice(0, MAX)
	for r in out.slice(MAX):
		if r["id"] == f["heir"]:
			top[MAX - 1] = r
	return top


static func _score(c, f: Dictionary, p: Dictionary, order: int) -> Dictionary:
	var right: int = Heirs.RIGHT[mini(order, Heirs.RIGHT.size() - 1)] if order >= 0 else KIN_RIGHT
	if p.get("adopted", false):
		right -= 8
	if f["heir"] == p["id"]:
		right += NAMED
	var able := 0
	for v in p["s"]:
		able += int(v)
	var back := 0
	var job: String = c.job(p)
	if job != "":
		back += 20 + roundi(50.0 * c.book_of(f, job) / maxf(0.01, c.book(f)))   # 맡은 사업의 사람들
	if p["kin_firm"] != "":
		back += 20
	elif p["kin"] in ["official", "banker"]:
		back += 12
	var r := {"id": p["id"], "order": order, "right": clampi(right, 0, 100), "able": clampi(roundi(able / 5.0), 0, 100), "back": clampi(back, 0, 100), "trust": clampi(int(p["bond"]), 0, 100)}
	r["sum"] = r["right"] + r["able"] + r["back"] + r["trust"]
	return r


static func line(r: Dictionary) -> String:
	return "후계 점수 %d · 명분 %d 능력 %d 지지 %d 신임 %d" % [r["sum"], r["right"], r["able"], r["back"], r["trust"]]


# ───────────── 정하기와 달래기 ─────────────
static func heir_block(c, pid: String) -> String:
	var f: Dictionary = c.firm()
	if f["heir"] == pid:
		return "이미 후계자다."
	if f["heir"] != "" and c.t < int(f.get("heir_t", -99)) + HEIR_WAIT:
		return "후계자를 정한 지 두 해가 지나야 바꿀 수 있다."
	return ""


## 후계자를 세운다. 밀려난 형제의 우애가 내리고, 바꾸면 평판을 잃는다.
static func name_heir(c, pid: String) -> String:
	var f: Dictionary = c.firm()
	var ls := rivals(c)
	var old: String = f["heir"]
	f["heir"] = pid
	f["heir_t"] = c.t
	var mine: Array = ls.filter(func(r): return r["id"] == pid)
	for r in ls:
		if r["id"] == pid:
			continue
		var p: Dictionary = c.person(r["id"])
		var v := 5
		if mine.is_empty() or r["order"] >= 0 and r["order"] < mine[0]["order"]:
			v = 10   # 손위를 두고 아우를 세우면 더 서운해한다
		if r["id"] == old:
			v += 15
		p["bond"] = maxi(0, int(p["bond"]) - v)
	c.person(pid)["bond"] = mini(100, int(c.person(pid)["bond"]) + 5)
	var msg := "%s을(를) 후계자로 정했다." % c.person(pid)["name"]
	if old != "":
		f["rep"] = maxf(0, f["rep"] - CHANGE_REP)
		msg += " 후계자를 바꾸어 평판이 %d 내렸다." % CHANGE_REP
	return msg


static func can_soothe(c, pid: String) -> bool:
	var f: Dictionary = c.firm()
	return f["heir"] != "" and f["heir"] != pid and not c.person(pid).get("calm", false) and f["stake"] > 10 and rivals(c).any(func(r): return r["id"] == pid)


## 밀려난 가족에게 주식을 나누어 준다. 결재 한 번.
static func soothe(c, pid: String) -> Dictionary:
	if not can_soothe(c, pid):
		return c._r(false, "지금은 나누어 줄 수 없다.")
	if c.ap <= 0:
		return c._r(false, "이번 계절의 결재를 다 썼다.")
	c._spend_ap()
	var p: Dictionary = c.person(pid)
	c.firm()["stake"] -= SOOTHE_STAKE
	p["bond"] = mini(100, int(p["bond"]) + SOOTHE_BOND)
	p["calm"] = true
	return c._r(true, "%s에게 주식을 나누어 주었다. 우애 +%d, 가문 지분 -%d%%p." % [p["name"], SOOTHE_BOND, SOOTHE_STAKE])


# ───────────── 지분 다툼 ─────────────
## 밀려난 후보 r이 새 회장 w에게 맞설 가망 (0~0.65)
static func feud_chance(c, r: Dictionary, w: Dictionary, was_named: bool) -> float:
	var p: float = 0.05 + clampf((40 - (int(w["sum"]) - int(r["sum"]))) * 0.006, 0.0, 0.3)
	p += clampf((55 - int(r["trust"])) * 0.006, -0.15, 0.25)
	p += 0.0 if was_named else 0.1
	if c.person(r["id"]).get("calm", false):
		p -= 0.25
	return clampf(p, 0.0, 0.65)


## 회장이 죽어 pid가 이었다. 맞서는 형제가 있으면 물음을 놓고 참. ls는 자리가 넘어가기 전의 후보들.
static func feud(c, ls: Array, pid: String, was_named: bool) -> bool:
	var w: Array = ls.filter(func(r): return r["id"] == pid)
	if w.is_empty() or c.businesses(c.firm()).size() < 2:
		return false
	var best := {}
	var top := 0.0
	for r in ls:
		if r["id"] == pid or c.age(c.person(r["id"])) < 25:
			continue
		var p := feud_chance(c, r, w[0], was_named)
		if p > top:
			top = p
			best = r
	if best.is_empty() or c.rng.randf() >= top:
		return false
	var f: Dictionary = c.firm()
	var s: Dictionary = c.person(best["id"])
	var win: float = clampf(0.5 + (int(w[0]["sum"]) - int(best["sum"])) / 200.0 + (f["stake"] - 40) / 200.0, 0.15, 0.9)
	var cost: float = c.value(f) * BUY
	c.prompts.append({"kind": "feud", "title": "지분 다툼", "text": "%s이(가) 새 회장을 인정하지 않고 주주들을 모으고 있습니다. (네 점수의 합 %d 대 %d, 가문 지분 %d%%)" % [s["name"], w[0]["sum"], best["sum"], roundi(f["stake"])],
		"options": ["주식을 사 모아 막는다 · %s, 가문 지분 +3%%p, 우애가 내린다" % c.money(cost), "자리와 배당을 약속한다 · 가문 지분 -8%p, 우애가 크게 오른다",
			"주주들 앞에서 겨룬다 · 이길 가망 %d%%, 지면 사업 하나를 들고 갈라선다" % roundi(win * 100)], "who": s["id"], "cost": cost, "win": win})
	c._chron("%s의 형제들, 지분을 두고 다투다." % f["name"], "fork")
	return true


static func answer(c, p: Dictionary, i: int) -> String:
	var f: Dictionary = c.firm()
	var s: Dictionary = c.person(p["who"])
	match i:
		0:
			c._pay(f, p["cost"])
			f["stake"] = minf(100, f["stake"] + 3)
			s["bond"] = maxi(0, int(s["bond"]) - 15)
			return "주식을 사 모아 회사를 지켰다. %s은(는) 말없이 돌아섰다." % s["name"]
		1:
			f["stake"] = maxf(5, f["stake"] - 8)
			s["bond"] = mini(100, int(s["bond"]) + 30)
			return "%s이(가) 새 회장과 손을 잡았다." % s["name"]
	if c.rng.randf() < p["win"]:
		s["bond"] = 0
		if c.job(s) != "":
			f["head"].erase(c.job(s))
		c._chron("%s, 주주들의 표를 얻어 회사를 지키다." % c.person(f["chair"])["name"], "turn")
		return "주주들이 새 회장의 손을 들어 주었다. %s은(는) 회사를 떠났다." % s["name"]
	var bs: Array = c.businesses(f)
	if bs.size() < 2:
		f["stake"] = maxf(5, f["stake"] - 15)
		return "표를 잃어 가문 지분이 15%p 줄었다."
	var ind: String = c.job(s) if c.job(s) != "" else str(bs[1])
	var nid: String = c.split_off(s, ind)
	c.firms[nid]["kin"].erase(c.me)
	f["kin"].erase(nid)
	add(c, nid, -60, "지분을 다투고 갈라섬")
	return "표를 잃었다. %s이(가) %s 사업을 들고 나가 %s을(를) 세웠다. 두 집안은 원수가 되었다." % [s["name"], c.iname(ind), c.firms[nid]["name"]]


# ───────────── 은혜와 원한 ─────────────
static func tie(c, rid: String) -> int:
	return int(c.ties.get(rid, {}).get("v", 0))


static func add(c, rid: String, v: int, why: String) -> void:
	if rid == c.me or not c.firms.has(rid):
		return
	var d: Dictionary = c.ties.get(rid, {"v": 0, "why": []})
	d["v"] = clampi(int(d["v"]) + v, -100, 100)
	d["why"].append([c.year(), why, v])
	if d["why"].size() > WHY_MAX:
		d["why"].pop_front()
	c.ties[rid] = d


## "사이 -40 (불화)" 와 까닭들. 아무 일이 없었으면 "".
static func about(c, rid: String) -> String:
	if not c.ties.has(rid):
		return ""
	var d: Dictionary = c.ties[rid]
	return "사이 %+d (%s): %s" % [d["v"], Houses.label(d["v"]), ", ".join(d["why"].map(func(w): return "%d년 %s %+d" % w))]


## 계절마다: 원한이 깊은 기업은 출혈 경쟁을 걸고, 은혜를 입은 기업은 자금난 때 돕는다. 어려운 기업은 도움을 청한다.
static func season(c) -> void:
	if c.season() == 0:
		for d in c.ties.values():
			if int(d["v"]) > DEEP:
				d["v"] = int(move_toward(int(d["v"]), 0, 1))
	var f: Dictionary = c.firm()
	for r in c.rivals():
		var v := tie(c, r["id"])
		if v <= FOE and not c.in_laws(c.me, r["id"]) and not c.wars.any(func(w): return w["a"] == r["id"] and w["b"] == c.me) and c.rng.randf() < -v / 2000.0:
			var both: Array = c.businesses(r).filter(func(x): return f["sales"].get(x, 0.0) > 0)
			if not both.is_empty():
				c._start_war(r, f, both[0])
				c._log("%s은(는) 묵은 원한을 잊지 않았다." % r["name"], "bad")
	if not c.prompts.is_empty():
		return
	if f["distress"] > 0 and c.t >= int(f.get("aid_t", -99)) + AID_WAIT:
		var kind: Array = c.rivals().filter(func(r): return tie(c, r["id"]) >= FRIEND and r["distress"] == 0)
		kind.sort_custom(func(a, b): return tie(c, a["id"]) > tie(c, b["id"]))
		if not kind.is_empty():
			var r: Dictionary = kind[0]
			var v: float = clampf(c.debt(f) - c.limit(f), c.scale() * 0.3, maxf(c.scale() * 0.3, c.means(r) * 0.3))
			f["aid_t"] = c.t
			c.prompts.append({"kind": "aid", "title": "은혜를 갚으러 온 기업", "text": "%s이(가) 우리의 어려움을 듣고 %s을(를) 내놓겠다고 합니다. 받으면 그만큼 신세를 갚은 셈이 됩니다." % [r["name"], c.money(v)],
				"options": ["받는다 · 빚 %s을(를) 갚는다" % c.money(v), "마음만 받는다"], "firm": r["id"], "v": v})
			return
	if f["distress"] == 0 and c.t >= int(f.get("plea_t", -99)) + PLEA_WAIT and c.rng.randf() < 0.15:
		var poor: Array = c.rivals().filter(func(r): return r["distress"] > 0 and tie(c, r["id"]) > DEEP)
		if not poor.is_empty():
			var r: Dictionary = c._pick(poor)
			var v: float = minf(c.scale() * 0.6, c.debt(r) * 0.3)
			f["plea_t"] = c.t
			c.prompts.append({"kind": "plea", "title": "도움을 청하는 기업", "text": "자금난에 몰린 %s이(가) 손을 내밀었습니다. 도우면 은혜를 오래 기억할 것입니다." % r["name"],
				"options": ["돕는다 · %s, 사이 +35, 평판 +3" % c.money(v), "거절한다 · 사이 -8"], "firm": r["id"], "v": v})


static func help(c, p: Dictionary, i: int) -> String:
	var f: Dictionary = c.firm()
	var r: Dictionary = c.firm(p["firm"])
	if p["kind"] == "aid":
		if i != 0:
			add(c, r["id"], 5, "도움을 사양함")
			return ""
		c._pay(r, p["v"])
		_ease(f, p["v"])
		add(c, r["id"], -20, "은혜를 갚음")
		return "%s의 도움으로 급한 빚을 갚았다." % r["name"]
	if i != 0:
		add(c, r["id"], -8, "도움을 거절함")
		return ""
	c._pay(f, p["v"])
	_ease(r, p["v"])
	f["rep"] = minf(100, f["rep"] + 3)
	add(c, r["id"], 35, "어려울 때 도움")
	return "%s이(가) 숨을 돌렸다. 이 은혜를 잊지 않겠다고 한다." % r["name"]


static func _ease(f: Dictionary, v: float) -> void:
	var pay: float = minf(v, f["debt"])
	f["debt"] -= pay
	f["cash"] += v - pay
