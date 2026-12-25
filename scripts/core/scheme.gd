class_name Scheme
extends RefCounted
## 계파 사이의 계략. 설명은 docs/clan_mode.md.
##
## 플레이어: 자기 계파(둘 이상)를 이끌면 계절마다 한 번, 다른 계파에 계략을 쓴다 (act).
## 상대: 다른 계파의 우두머리가 플레이어를 노리면 game.plot에 담고 화면이 묻는다 (season → letter·options → answer).
## 성주를 도읍으로 부르는 모함은 court.gd의 왕의 부름이 맡는다.

const KINDS := {
	"probe": ["뒷조사", 60, 75, "그 계파의 속사정을 알아낸다. 한 해 동안 다른 계략의 확률 +15%p"],
	"rift": ["이간질", 100, 50, "한 사람을 골라 우두머리와 멀어지게 한다. 마음이 떠나면 계파를 나온다"],
	"rumor": ["소문 퍼뜨리기", 120, 50, "우두머리의 영향력과 명성을 깎고 계파 사람들의 마음을 흔든다"],
	"slander": ["왕에게 모함", 250, 30, "우두머리의 벼슬을 낮춘다. 성주라면 성을 잃고 우리 사람이 그 자리를 맡는다. 들키면 크게 다친다"],
}
const PROBE_FOR := 4          # 뒷조사의 효력 (계절)
const GRUDGE_FOR := 12        # 들킨 계략을 상대가 마음에 담아 두는 동안 (계절)
const QUIET := 6              # 상대의 계략이 한 번 지나간 뒤 다시 생기기까지 (계절)
const CALM_COST := 100        # 흔들리는 사람을 달래는 값
const HUSH_COST := 120        # 소문을 덮는 값


# ───────────── 조회 ─────────────
## 계략을 쓸 수 있는 처지인가: 가문 모드의 신하이고, 둘 이상인 계파의 우두머리.
static func eligible(game) -> bool:
	var my := Bonds.me(game)
	return my != "" and game.mode != "nation" and not game.commands_nation() and Party.leader_of(game, my) == my and Party.members(game, my).size() >= 2


static func ready(game) -> bool:
	return eligible(game) and not game.over and game.scheme_t != game.t


## 노릴 수 있는 계파인가: 같은 나라의 남의 계파이고, 우두머리가 부모나 자녀가 아니다.
static func rival(game, lead: String) -> bool:
	var my := Bonds.me(game)
	if my == "" or lead == my or Party.leader_of(game, lead) != lead or Party.members(game, lead).size() < 2:
		return false
	var a: Dictionary = game.people[my]
	var b: Dictionary = game.people[lead]
	return a["f"] == b["f"] and a["father"] != lead and b["father"] != my


static func _recent(game, id: String, key: String, span: int) -> bool:
	return game.people[id].has(key) and game.t - int(game.people[id][key]) < span

static func probed(game, lead: String) -> bool:
	return _recent(game, lead, "probed_t", PROBE_FOR)

static func grudge(game, id: String) -> bool:
	return _recent(game, id, "grudge_t", GRUDGE_FOR)


## 계파에서 가장 꾀가 많은 사람. 계략은 이 사람이 꾸미고 막는다.
static func brain(game, lead: String) -> Dictionary:
	var best: Dictionary = game.people[lead]
	for g in Party.members(game, lead):
		if g["s"][2] > best["s"][2]:
			best = g
	return best


## 이간질할 수 있는 사람들. 우두머리와 덜 가까운 순.
static func rift_targets(game, lead: String) -> Array:
	var my := Bonds.me(game)
	var men: Array = Party.members(game, lead).filter(func(g): return g["id"] != lead and g["id"] != my)
	men.sort_custom(func(a, b): return Bonds.bond(game, a["id"], lead) < Bonds.bond(game, b["id"], lead))
	return men


## 성공 확률(%). who는 이간질할 사람.
static func chance(game, kind: String, lead: String, who: String = "") -> int:
	var my := Bonds.me(game)
	var p: float = KINDS[kind][2]
	p += (int(brain(game, my)["s"][2]) - int(brain(game, lead)["s"][2])) * 0.4
	p += (Party.share(game, my) - Party.share(game, lead)) * 30
	if kind != "probe" and probed(game, lead):
		p += 15
	if kind == "rift" and who != "":
		p -= (Bonds.bond(game, who, lead) - 45) * 0.6
		p += Bonds.bond(game, who, my) * 0.2
	if kind == "slander":
		var king: String = game.facs[game.people[lead]["f"]]["ruler"]
		p -= (int(game.people[lead]["loy"]) - 70) * 0.4
		if king != "":
			p += (Bonds.bond(game, king, my) - Bonds.bond(game, king, lead)) * 0.2
	return clampi(roundi(p), 5, 90)


static func can_act(game, kind: String, lead: String, who: String = "") -> bool:
	if not ready(game) or not KINDS.has(kind) or not rival(game, lead):
		return false
	if kind == "slander" and Houses.on(game) and Houses.kin(game, Houses.of(game, game.people[lead])):
		return false   # 사돈은 모함하지 않는다
	if kind == "rift" and not rift_targets(game, lead).any(func(g): return g["id"] == who):
		return false
	return int(game.pv(game.people[Bonds.me(game)])["gold"]) >= KINDS[kind][1]


# ───────────── 플레이어의 계략 ─────────────
static func act(game, kind: String, lead: String, who: String = "") -> String:
	if not can_act(game, kind, lead, who):
		return ""
	var my := Bonds.me(game)
	var p := chance(game, kind, lead, who)
	game.people[my]["gold"] -= KINDS[kind][1]
	game.scheme_t = game.t
	if randi_range(1, 100) > p:
		return _failed(game, kind, lead)
	var h: Dictionary = game.pv(game.people[lead])
	match kind:
		"probe":
			h["probed_t"] = game.t
			return Bonds._done(game, "%s의 속사정을 알아냈다. 한 해 동안 이 계파에 쓰는 계략이 쉬워진다.%s" % [Party.title(game, lead),
				" %s은(는) 우리에게 원한을 품고 있다." % h["name"] if grudge(game, lead) else ""])
		"rift":
			var said := Bonds._quote(game, who, "swayed")
			var left := _sway(game, who, lead, randi_range(28, 40))
			return Bonds._done(game, "%s과(와) %s의 사이가 벌어졌다.%s" % [game.people[who]["name"], h["name"],
				" %s은(는) 계파를 떠났다." % game.people[who]["name"] if left else ""], "good", said)
		"rumor":
			_smear(game, h, 12, 10)
			var n := 0
			for g in rift_targets(game, lead):
				if randf() < 0.5 and _sway(game, g["id"], lead, 8):
					n += 1
			return Bonds._done(game, "%s을(를) 두고 좋지 않은 소문이 돈다. (영향력 -12, 명성 -10)%s" % [h["name"], " 계파에서 %d명이 떠났다." % n if n > 0 else ""])
	return _slandered(game, my, lead)


## who가 우두머리 lead에게서 v만큼 멀어진다. 계파를 떠났으면 true.
static func _sway(game, who: String, lead: String, v: int) -> bool:
	if Bonds.add(game, who, lead, -v) >= Party.STAY_BOND:
		return false
	var g: Dictionary = game.people[who]
	g["party"] = ""
	g["left"] = lead
	g["left_t"] = game.t   # 한동안은 그 계파로 돌아가지 않는다 (Party._npc)
	return true


static func _smear(game, g: Dictionary, infl: int, fame: int) -> void:
	game.pv(g)
	g["infl"] = maxi(0, int(g["infl"]) - infl)
	g["fame"] = maxi(0, int(g["fame"]) - fame)


static func _slandered(game, my: String, lead: String) -> String:
	var h: Dictionary = game.people[lead]
	_smear(game, h, 20, 0)
	h["off"] = maxi(1, int(h["off"]) - 1)
	Houses.with(game, lead, -40, "왕에게 고발함")
	h["loy"] = maxi(0, int(h["loy"]) - 15)
	var msg := "왕이 우리 말을 믿었다. %s의 벼슬이 낮아졌다. (영향력 -20)" % h["name"]
	if Court.is_lord(game, h):
		var cid: String = h["c"]
		var men: Array = Party.members(game, my).filter(func(g): return g["id"] != my and not Court.is_lord(game, g))
		men.sort_custom(func(a, b): return a["s"][0] + a["s"][3] > b["s"][0] + b["s"][3])
		h["c"] = game.capital(h["f"])
		var heir := Court.replace_lord(game, cid, men[0]["id"] if not men.is_empty() else "")
		msg += " %s은(는) %s에게 돌아갔다." % [game.cities[cid]["name"], ("우리 사람 %s" if not men.is_empty() else "%s") % game.people[heir]["name"] if heir != "" else "다른 사람"]
	game.add_chron("%s, 왕에게 %s을(를) 고발해 벼슬을 낮추다." % [game.people[my]["name"], h["name"]], "turn")
	return Bonds._done(game, msg)


## 실패. 들키면 상대가 원한을 품고, 모함이면 왕에게 벌을 받는다.
static func _failed(game, kind: String, lead: String) -> String:
	var my := Bonds.me(game)
	var g: Dictionary = game.people[my]
	var h: Dictionary = game.people[lead]
	var caught: float = {"probe": 0.25, "rift": 0.5, "rumor": 0.5, "slander": 0.8}[kind]
	if randf() >= caught:
		return Bonds._done(game, "%s은(는) 뜻대로 되지 않았다. 다행히 누가 꾸몄는지는 드러나지 않았다." % KINDS[kind][0], "info")
	h["grudge_t"] = game.t
	Houses.with(game, lead, -40 if kind == "slander" else -12, "모함이 들킴" if kind == "slander" else "계략이 들킴")
	var said := Bonds._quote(game, lead, "caught")
	Bonds.add(game, lead, my, -20)
	if kind != "slander":
		_smear(game, g, 4, 4)
		return Bonds._done(game, "%s을(를) 꾸민 것이 들켰다. %s이(가) 원한을 품었다. (친밀도 -20, 영향력 -4, 명성 -4)" % [KINDS[kind][0], h["name"]], "bad", said)
	_smear(game, g, 15, 10)
	g["loy"] = maxi(0, int(g["loy"]) - 10)
	var msg := "거짓으로 고한 것이 드러나 왕이 크게 노했다. (영향력 -15, 명성 -10, 충성 -10)"
	if int(g["off"]) > 1:
		g["off"] -= 1
		msg += " 벼슬도 한 단계 낮아졌다."
		Posting.note(game, my, "%s을(를) 모함한 것이 드러나 왕의 벌을 받았다." % h["name"])
	game.add_chron("%s, %s을(를) 모함하다 들키다." % [g["name"], h["name"]], "turn")
	return Bonds._done(game, msg, "bad", said)


# ───────────── 상대의 계략 ─────────────
## 한 계파가 이번 계절에 플레이어를 노릴 확률: 우리 계파가 클수록, 원한이 있을수록 높다.
static func plot_chance(game, lead: String) -> float:
	var my := Bonds.me(game)
	var p: float = 0.015 + Party.share(game, my) * 0.06 - Bonds.bond(game, lead, my) * 0.0004
	return clampf((p + (0.1 if grudge(game, lead) else 0.0)) * Houses.malice(game, lead), 0.0, 0.25)


## 계절마다: 답하지 않은 계략은 그대로 당하고, 새 계략이 생기는지 본다.
static func season(game) -> void:
	if not game.plot.is_empty():
		answer(game, "ignore")
	if game.skipping or not eligible(game):
		return
	if game.season() == 0:
		_others(game)
	if not game.recall.is_empty() or game.t - game.plot_t < QUIET:
		return
	var ps: Array = Party.parties(game, game.player)
	ps.shuffle()
	for p in ps:
		if rival(game, p["lead"]) and randf() < plot_chance(game, p["lead"]):
			start(game, "rift" if randf() < 0.55 else "rumor", p["lead"])
			return


## 상대의 계략을 만든다. rift는 우리 계파에서 가장 마음이 먼 사람을 노린다.
static func start(game, kind: String, by: String) -> void:
	var my := Bonds.me(game)
	var men := rift_targets(game, my)
	if kind == "rift" and men.is_empty():
		kind = "rumor"
	var known: bool = probed(game, by) or randf() < 0.2 + int(brain(game, my)["s"][2]) / 200.0
	game.plot = {"kind": kind, "by": by, "who": men[0]["id"] if kind == "rift" else "", "known": known}
	game.plot_t = game.t


## 꾸민 사람과 노려진 사람이 아직 그 자리에 있는가
static func _alive(game) -> bool:
	var r: Dictionary = game.plot
	return eligible(game) and rival(game, r["by"]) and (r["kind"] != "rift" or Party.leader_of(game, r["who"]) == Bonds.me(game))


## 계략의 조짐을 알리는 글: [제목, 본문]. 이미 의미가 없어졌으면 [].
static func letter(game) -> Array:
	if not _alive(game):
		game.plot = {}
		return []
	var r: Dictionary = game.plot
	var t := ""
	if r["kind"] == "rift":
		var w: Dictionary = game.people[r["who"]]
		t = "우리 계파의 %s이(가) 요즘 발길이 뜸하다. 누군가 \"그대의 공을 우두머리가 가로채고 있다\"고 속삭인 모양이다. 지금 친밀도는 %d이다." % [w["name"], Bonds.bond(game, w["id"], Bonds.me(game))]
	else:
		t = "도읍에 그대를 두고 좋지 않은 소문이 돈다. 나랏돈에 손을 댔다는 말도, 딴마음을 품었다는 말도 있다. 내버려 두면 왕의 귀에도 들어갈 것이다."
	t += "\n\n[color=#e8b64a]%s[/color]" % ("알아보니 %s의 짓이다." % game.people[r["by"]]["name"] if r["known"] else "누가 꾸몄는지는 알 수 없다.")
	return ["%s · %s" % ["흔들리는 사람" if r["kind"] == "rift" else "떠도는 소문", game.date_str()], Offices.josa(t)]


## 고를 수 있는 답: [id, 글]
static func options(game) -> Array:
	var r: Dictionary = game.plot
	var gold: int = game.pv(game.people[Bonds.me(game)])["gold"]
	var out: Array = []
	if r["kind"] == "rift":
		out.append(["face", "직접 만나 마음을 돌린다 · %d%%" % face_chance(game)])
		if gold >= CALM_COST:
			out.append(["pay", "후하게 대접한다 · 금 %d" % CALM_COST])
	else:
		out.append(["face", "왕 앞에서 해명한다 · %d%%" % face_chance(game)])
		if gold >= HUSH_COST:
			out.append(["pay", "사람을 풀어 소문을 덮는다 · 금 %d" % HUSH_COST])
	if r["known"]:
		out.append(["counter", "%s의 짓임을 밝힌다 · %d%%" % [game.people[r["by"]]["name"], counter_chance(game)]])
	out.append(["ignore", "내버려 둔다"])
	return out


static func face_chance(game) -> int:
	var my := Bonds.me(game)
	var g: Dictionary = game.pv(game.people[my])
	if game.plot["kind"] == "rift":
		return clampi(roundi(25 + int(g["s"][4]) * 0.4 + Bonds.bond(game, game.plot["who"], my) * 0.3), 10, 95)
	return clampi(roundi(15 + int(g["s"][4]) * 0.3 + int(g["loy"]) * 0.3 + int(g["fame"]) * 0.1), 10, 90)


static func counter_chance(game) -> int:
	var by: String = game.plot["by"]
	var p: float = 45 + (int(brain(game, Bonds.me(game))["s"][2]) - int(brain(game, by)["s"][2])) * 0.5
	return clampi(roundi(p + (15 if probed(game, by) else 0)), 10, 90)


## 답을 처리하고 결과 글을 돌려준다.
static func answer(game, id: String) -> String:
	if game.plot.is_empty():
		return ""
	if not _alive(game):
		game.plot = {}
		return ""
	var r: Dictionary = game.plot
	var my := Bonds.me(game)
	var g: Dictionary = game.pv(game.people[my])
	var by: Dictionary = game.pv(game.people[r["by"]])
	var rift: bool = r["kind"] == "rift"
	var cost: int = CALM_COST if rift else HUSH_COST
	if id == "pay" and int(g["gold"]) < cost or id == "counter" and not r["known"]:
		id = "ignore"
	var roll := randi_range(1, 100)
	var won := false
	match id:
		"face": won = roll <= face_chance(game)
		"counter": won = roll <= counter_chance(game)
		"pay": won = true
	game.plot = {}
	if r["known"] and id != "counter":
		Houses.with(game, by["id"], -10, "계략을 당함")
	if won:
		if id == "pay":
			g["gold"] -= cost
			if rift:
				game.pv(game.people[r["who"]])["gold"] += cost
		var msg := "소문이 가라앉았다."
		if rift:
			var v := Bonds.add(game, r["who"], my, 10)
			msg = "%s이(가) 마음을 돌렸다. (친밀도 +10, %d)" % [game.people[r["who"]]["name"], v]
		if id == "counter":
			_smear(game, by, 12, 8)
			by["grudge_t"] = game.t
			Houses.with(game, by["id"], -12, "계략을 밝혀냄")
			msg = "%s이(가) 꾸민 일임을 조정에 밝혔다. %s의 영향력이 12, 명성이 8 떨어졌다. " % [by["name"], by["name"]] + msg
		return Bonds._done(game, msg)
	var why := "" if id == "ignore" else ("증거를 대지 못했다. " if id == "counter" else "말이 통하지 않았다. ")
	if rift:
		var name: String = game.people[r["who"]]["name"]
		var left := _sway(game, r["who"], my, randi_range(18, 28))
		return Bonds._done(game, why + ("%s이(가) 우리 계파를 떠났다." % name if left else "%s의 마음이 멀어졌다. (친밀도 %d)" % [name, Bonds.bond(game, r["who"], my)]), "bad")
	_smear(game, g, 8, 6)
	g["loy"] = maxi(0, int(g["loy"]) - 4)
	return Bonds._done(game, why + "소문이 왕의 귀에까지 들어갔다. (영향력 -8, 명성 -6, 충성 -4)", "bad")


## 해마다: 다른 계파끼리도 가끔 다툰다.
static func _others(game) -> void:
	var ps: Array = Party.parties(game, game.player).filter(func(p): return p["lead"] != Bonds.me(game))
	if ps.size() < 2 or randf() > 0.2:
		return
	ps.shuffle()
	var a: Dictionary = game.people[ps[0]["lead"]]
	var b: Dictionary = game.people[ps[1]["lead"]]
	_smear(game, b, 8, 5)
	var note := ""
	var men := rift_targets(game, b["id"])
	if not men.is_empty() and _sway(game, men[0]["id"], b["id"], 20):
		note = " %s이(가) 계파를 떠났다." % men[0]["name"]
	game.add_log(Offices.josa("%s과(와) %s의 계파가 조정에서 크게 다투었다. %s이(가) 밀렸다.%s" % [a["name"], b["name"], b["name"], note]), "info")
