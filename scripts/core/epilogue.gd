class_name Epilogue
extends RefCounted
## 엔딩 창에 보여 줄 것: 결말의 그림과 글, 그리고 이 판에서 플레이어가 만든 역사 돌아보기. 설명은 docs/endings.md.
## 연표(chron)와 계절마다 남기는 자취(trail)만 읽는다. 자취가 없는 옛 저장은 연표만으로 끝맺는다.

const MANY := 16      # 돌아보기에 한 시대에서 고르는 일의 수
const LINES := 4      # 판도 그림에 함께 그리는 다른 나라의 수
const OURS := "#f6e7c4"   # 그림표에서 플레이어의 색. 나라 색과 겹치지 않는 밝은 색
const DIFF := "실제 역사와 다른 길"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
	return _data


# ───────────── 자취 남기기 ─────────────
## 나라마다 성의 수와 이끄는 사람을 적는다. 지난번과 같으면 적지 않는다.
static func mark(game) -> void:
	if game.skipping:
		return
	var n := {}
	for c in game.cities.values():
		n[c["f"]] = n.get(c["f"], 0) + 1
	var head: String = game.hero if game.mode != "nation" else game.facs[game.player]["ruler"]
	var e := {"y": game.year(), "p": game.player, "h": game.people[head]["name"] if game.people.has(head) else "", "n": n}
	if not game.trail.is_empty():
		var last: Dictionary = game.trail[-1]
		if last["p"] == e["p"] and last["h"] == e["h"] and _same(last["n"], n):
			return
	game.trail.append(e)
	for f in n:
		var def: Dictionary = GameData.faction_def(f)
		game.trail_who[f] = [game.fname(f), def.get("color", "#888888")]


## 불러온 저장은 숫자가 실수라서 값으로 견준다
static func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and b.keys().all(func(k): return int(a.get(k, -1)) == b[k])


## 이 글이 플레이어의 나라, 주인공, 가문의 일인지
static func ours(game, text: String) -> bool:
	var names: Array = [game.fname(game.player)] if game.facs.has(game.player) else []
	if game.mode != "nation":
		names = [game.people[game.hero]["name"]] if game.people.has(game.hero) else []
		names.append(GameData.clans.get(game.lead, {}).get("name", ""))
	return names.any(func(s): return s != "" and text.contains(s))


# ───────────── 나라와 가문의 엔딩 ─────────────
## kind: "unified" | "year" | "fall" | "line"
static func build(game, kind: String) -> Dictionary:
	mark(game)
	var era: String = game.era_id
	var clan: bool = game.mode != "nation"
	var me: String = game.fname(game.player)
	var family: String = GameData.clans.get(game.lead, {}).get("name", "")
	var chron: Array = game.chron
	if clan:
		chron = chron.filter(func(c): return year_of(c) >= game.start_t)
	for c in chron:
		if not c.has("me") and ours(game, c["t"]):   # 옛 저장의 연표에는 우리 일이라는 표시가 없다
			c["me"] = true
	var from: int = game.start_t if clan else (year_of(chron[0]) if not chron.is_empty() else game.start_year)
	var span: int = game.year() - from
	var whole: bool = not game.trail.is_empty() and int(game.trail[0]["y"]) <= from + 1   # 처음부터 자취를 남긴 판인가
	var out := {"kind": kind, "art": [], "win": false, "real": "", "facts": [], "note": "◆는 직접 고른 갈림길, 붉은 줄은 큰 고비와 실제 역사에서 갈라진 순간, 금빛 줄은 전환점입니다.", "chapters": chapters(chron), "chart": {}, "feats": Feats.names(game.feats)}
	var label: String = GameData.era.get("unify_label", "통일")
	var text := ""
	match kind:
		"unified":
			var who: String = game.fname(game.unified)
			out["win"] = game.unified == game.player
			if out["win"]:
				out["art"] = ["end_unify_" + era]
				out["title"] = label
				text = "%s, %s이(가) %s을(를) 이루었습니다." % [game.date_str(), who, label]
				text += " %d년에 시작한 이야기가 %d년 만에 여기에 닿았습니다." % [from, span] if span > 0 else ""
			else:
				out["art"] = ["end_unify_other"]
				out["title"] = "%s의 세상" % who
				text = "%s, %s이(가) %s을(를) 이루었습니다. %s의 깃발은 그 바깥에서 아직 펄럭이고 있습니다." % [game.date_str(), who, label, me]
			out["real"] = data()["real"].get(era, "")
		"year":
			out["art"] = ["end_year_" + era]
			out["title"] = "%s의 끝" % GameData.era["name"]
			text = "%d년, %s이(가) 저물었습니다." % [game.year(), GameData.era["name"]]
			if clan:
				text += " %s은(는) %s 땅에서 %d년째 이름을 잇고 있습니다." % [family, me, span]
			else:
				text += " %s은(는) 성 %d곳을 다스리며 새 시대를 맞습니다." % [me, game.cities_of(game.player).size()]
			out["real"] = data()["real"].get(era, "")
		"line":
			out["art"] = ["end_line"]
			out["title"] = "대가 끊겼다"
			text = "%s, %s의 이야기가 여기서 끝납니다. 뒤를 이을 사람이 남지 않았습니다." % [game.date_str(), family]
		_:
			out["art"] = ["end_fall_" + era, "end_fall"]
			out["title"] = "나라가 무너졌다"
			text = "%s, %s의 마지막 성이 함락되었습니다. %d년에 시작한 이야기가 %d년 만에 끝났습니다." % [game.date_str(), me, from, span]
			out["real"] = _fall_text(game.player, me, game.year())
	out["text"] = Offices.josa(text)

	var facts: Array = out["facts"]
	facts.append(["이어 온 해", "%d년" % span])
	facts.append(["난이도 (가장 낮았던 때)", Difficulty.lowest(game)])
	if not game.vows.is_empty():
		facts.append(["스스로 건 제약", Trials.vow_line(game)])
	if clan:
		facts.append(["가장 컸던 가문 위세", str(game.best_prestige)])
	elif whole:
		var top := [0, 0]
		for e in game.trail:
			var n := int(e["n"].get(e["p"], 0))
			if n > top[0]:
				top = [n, int(e["y"])]
		facts.append(["가장 넓었던 때", "%d년 · 성 %d곳" % [top[1], top[0]]])
	var kept: Array = Goals.kept(game)
	if not kept.is_empty():
		facts.append(["이룬 나라의 목표", ", ".join(kept)])
	_count(chron, facts)
	if whole:
		_leaders(facts, "이야기를 이끈 사람" if clan else "나라를 이끈 사람", _heads(game.trail))
	out["chart"] = land_chart(game.trail, game.trail_who, game.year())
	return out


## 무너진 해를 실제 역사와 견준다. 실제로 무너진 해가 없는 나라는 ""
static func _fall_text(f: String, name: String, y: int) -> String:
	if not data()["fall"].has(f):
		return ""
	var real := int(data()["fall"][f])
	var t := "실제 역사에서 %s은(는) %d년에 끝났습니다. " % [name, real]
	if y == real:
		t += "이 세계에서도 같은 해였습니다."
	else:
		t += "이 세계에서는 %d년 %s 무너졌습니다." % [absi(y - real), "먼저" if y < real else "더 버티고"]
	return Offices.josa(t)


static func _heads(trail: Array) -> Array:
	var hs: Array = []
	for e in trail:
		if e["h"] != "" and (hs.is_empty() or hs[-1] != e["h"]):
			hs.append(e["h"])
	return hs


## 사람이 많으면 가운데를 줄인다
static func _leaders(facts: Array, label: String, hs: Array) -> void:
	if hs.is_empty():
		return
	var t: String = " → ".join(hs) if hs.size() <= 7 else "%s → … → %s" % [" → ".join(hs.slice(0, 3)), " → ".join(hs.slice(-3))]
	facts.append(["%s %d명" % [label, hs.size()], t])


static func _count(chron: Array, facts: Array) -> void:
	var picks: int = chron.filter(func(c): return c.get("pick", false)).size()
	if picks > 0:
		facts.append(["직접 고른 갈림길", "%d번" % picks])
	facts.append(["실제 역사와 달라진 일", "%d가지" % chron.filter(differs).size()])


# ───────────── 돌아보기 ─────────────
static func year_of(c: Dictionary) -> int:
	return int(str(c["d"]).get_slice("년", 0))


## 실제 역사와 갈라진 줄인가
static func differs(c: Dictionary) -> bool:
	return c.get("k", "") in ["lost", "fiction"] or c["t"].contains(DIFF) or c["t"].begins_with("실제 역사에서")


static func is_break(c: Dictionary) -> bool:
	return c["t"].begins_with("── ")


## 연표를 시대마다 나눈다: [{name, all: [연표 줄], best: [그 가운데 고른 줄]}]
static func chapters(chron: Array) -> Array:
	# 첫 시대에는 갈피가 없으므로, 지금 시대에서 갈피 수만큼 거슬러 올라가 이름을 찾는다
	var at: int = GameData.eras.find(GameData.era_def(GameData.era_id)) - chron.filter(is_break).size()
	var out: Array = [{"name": GameData.eras[maxi(at, 0)]["name"], "all": []}]
	for c in chron:
		if is_break(c):
			out.append({"name": c["t"].replace("─", "").strip_edges().get_slice(",", 0), "all": []})
		else:
			out[-1]["all"].append(c)
	out = out.filter(func(ch): return not ch["all"].is_empty())
	for ch in out:
		ch["best"] = best(ch["all"], MANY)
		ch["years"] = "%d–%d" % [year_of(ch["all"][0]), year_of(ch["all"][-1])]
	return out


## 큰일부터 many개를 골라 일어난 순서로 돌려준다. 첫 줄과 마지막 줄은 늘 들어간다.
static func best(rows: Array, many: int) -> Array:
	var seen := {}
	var ids: Array = []
	for i in rows.size():
		if not seen.has(rows[i]["t"]):
			seen[rows[i]["t"]] = true
			ids.append(i)
	if ids.size() > many:
		var last: int = rows.size() - 1
		var score := func(i: int) -> float: return 1000.0 if i == 0 or i == last else weight(rows[i])
		ids.sort_custom(func(a, b):
			var x: float = score.call(a)
			var y: float = score.call(b)
			return x > y if x != y else a < b)
		ids = ids.slice(0, many)
		ids.sort()
	return ids.map(func(i): return rows[i])


static func weight(c: Dictionary) -> float:
	var w := 0.0
	if c.get("pick", false):
		w += 60
	if c["t"].contains(DIFF):
		w += 20
	if c.get("me", false):
		w += 12
	elif c["t"].contains("의 군주 "):
		w -= 15   # 남의 나라 왕이 죽은 일은 뒤로 미룬다
	w += {"fiction": 25, "fork": 20, "turn": 15, "lost": 10}.get(c.get("k", ""), 0)
	if c["t"].contains("(도읍)") or c["t"].ends_with("멸망."):
		w += 15
	return w


# ───────────── 그림표 ─────────────
## 판도: 해마다 지도의 성 가운데 몇 %를 가졌는지. 플레이어의 나라와, 가장 컸던 다른 나라 몇.
## 시대마다 지도의 성 수가 달라서 수가 아니라 몫으로 그린다.
static func land_chart(trail: Array, who: Dictionary, now: int) -> Dictionary:
	if trail.is_empty() or now - int(trail[0]["y"]) < 4:
		return {}
	var peak := {}
	var mine: Array = []
	var share: Array = []
	for e in trail:
		var sum := 0.0
		for f in e["n"]:
			sum += e["n"][f]
		var s := {}
		for f in e["n"]:
			s[f] = e["n"][f] * 100.0 / sum
			if f != e["p"]:
				peak[f] = maxf(peak.get(f, 0.0), s[f])
		share.append(s)
		mine.append([int(e["y"]), s.get(e["p"], 0.0)])
	var others: Array = peak.keys()
	others.sort_custom(func(a, b): return peak[a] > peak[b])
	var p: String = trail[-1]["p"]
	var lines: Array = [{"name": who[p][0] if who.has(p) else "우리 나라", "color": OURS, "pts": mine, "me": true}]
	for f in others.slice(0, LINES):
		var pts: Array = []
		for i in trail.size():
			pts.append([int(trail[i]["y"]), 0.0 if trail[i]["p"] == f else share[i].get(f, 0.0)])
		lines.append({"name": who[f][0], "color": who[f][1], "pts": pts})
	return {"title": "판도의 흐름", "note": "지도의 성 가운데 차지한 몫", "unit": "%", "from": int(trail[0]["y"]), "to": now, "lines": lines, "step": true}


## 재계 순위: 1위가 맨 위
static func rank_chart(trail: Array, now: int) -> Dictionary:
	if trail.is_empty() or now - int(trail[0]["y"]) < 4:
		return {}
	return {"title": "재계 순위", "note": "1위가 맨 위", "unit": "위", "from": int(trail[0]["y"]), "to": now, "flip": true, "step": true,
		"lines": [{"name": "우리 회사", "color": OURS, "me": true, "pts": trail.map(func(e): return [int(e["y"]), float(e["rank"])])}]}


# ───────────── 기업 가문의 엔딩 ─────────────
static func mark_corp(c: Corp) -> void:
	if c.year() > c.end_year:
		return
	if not c.trail.is_empty() and int(c.trail[-1]["y"]) == c.year():
		c.trail.pop_back()
	c.trail.append({"y": c.year(), "rank": c.rank(c.me) if c.t > 0 else c.alive_firms().size(), "h": c.person(c.firm()["chair"]).get("name", "")})


static func build_corp(c: Corp) -> Dictionary:
	var f := c.firm()
	var r := c.result()
	var kind := c.over
	var lost := kind in ["bankrupt", "line"]
	var end: int = mini(c.year(), c.end_year)
	var won: Array = c.fut.get("won", [])
	var out := {"kind": kind, "win": not won.is_empty() and not lost, "real": "", "facts": [], "note": "금빛 줄은 회사의 전환점, 붉은 줄은 큰 고비입니다.", "chapters": chapters(c.chron), "chart": rank_chart(c.trail, end), "feats": Feats.names(c.feats)}
	var facts: Array = out["facts"]
	facts.append(["이어 온 해", "%d년 · %d대" % [c.year() - c.start_year, c.gen]])
	if not lost:
		facts.append(["재계 순위", "%d위 (%d곳 가운데)" % [r["rank"], r["of"]]])
		facts.append(["기업 가치", "%s · 가문의 몫 %s" % [Corp.money(r["value"]), Corp.money(r["legacy"])]])
	if r.has("scores") and not lost:
		facts.append(["점수", "기술 %d · 영향력 %d · 가문 명성 %d · 모두 %d점 (300점 만점)" % [r["scores"][0], r["scores"][1], r["scores"][2], r["sum"]]])
	facts.append(["난이도 (가장 낮았던 때)", Difficulty.lowest(c)])
	if not c.trail.is_empty() and int(c.trail[0]["y"]) <= c.start_year + 1:
		_leaders(facts, "회사를 이끈 회장", _heads(c.trail))
	var text := ""
	match kind:
		"bankrupt":
			out["art"] = ["end_corp_bankrupt"]
			out["title"] = "부도"
			text = "%s, 돌아온 어음을 막지 못했습니다. %s의 간판이 내려갔습니다." % [c.date_str(), f["name"]]
		"line":
			out["art"] = ["end_corp_line"]
			out["title"] = "대가 끊겼다"
			text = "%s, %s에는 뒤를 이을 사람이 남지 않았습니다." % [c.date_str(), f["name"]]
		"mars":
			out["art"] = ["future_mars_city"]
			out["title"] = "승리 · " + r["title"]
			text = "%s, 화성의 도시가 지구의 도움 없이 살아가기 시작했습니다." % c.date_str()
			if c.start_year < 2000:
				text += " 폐허에서 시작한 이름이 두 별에 남았습니다."
		"union":
			out["art"] = ["future_union_5" if c.variant == "" else "end_union_asia"]
			out["title"] = "승리 · " + r["title"]
			text = "%s, %s의 꿈이 이루어졌습니다." % [c.date_str(), Future.union_def(c)["name"]]
		_ when c.stage == "contemporary":
			out["art"] = ["end_corp_2029"]
			out["title"] = "현대 결산 · " + r["title"]
			text = "2029년이 저뭅니다. 폐허의 작은 가게에서 %d년이 흘렀습니다." % (c.end_year + 1 - c.start_year)
		_:
			out["art"] = ["end_future_2130"]
			out["title"] = ("승리 · " if out["win"] else "2130년 결산 · ") + r["title"]
			text = "2130년이 저뭅니다. "
			text += "%s의 꿈을 이룬 가문으로 남았습니다." % Future.union_def(c)["name"] if "union" in won else "화성의 도시는 아직 지구의 손을 놓지 못했습니다."
	out["text"] = Corp.josa(text)
	return out
