class_name Feats
extends RefCounted
## 업적: 판이 끝나도 남는 기록장. 놀이를 유리하게 하지 않는다. 설명은 docs/achievements.md, 목록과 조건은 data/world/feats.json.
## 얻은 것은 저장과 따로 user://feats.json에 쌓이고, 이 판에서 이룬 것은 Game.feats와 Corp.feats {업적 id: 해}에 담겨 함께 저장된다.
## 조건 판정(met, met_corp)은 업적에 기대지 않으므로 다른 곳에서도 쓸 수 있다.

const FILE := "res://data/world/feats.json"
const COMMON := "common"
const CORP_ERAS := ["contemporary", "future"]

static var path := "" if DisplayServer.get_name() == "headless" else "user://feats.json"   # 빈 값이면 파일을 쓰지 않는다 (시험)
static var news: Array = []       # 화면에 아직 알리지 않은 것 {id, up: 더 어려운 난이도로 다시 얻었는가}
static var _list: Array = []
static var _got = null            # id -> {y: 해, who: 그때의 주인공, lv: 난이도 번호(0~2), 난이도가 없는 시대는 -1}


static func list() -> Array:
	if _list.is_empty():
		_list = JSON.parse_string(FileAccess.get_file_as_string(FILE))["feats"]
	return _list

static func def(id: String) -> Dictionary:
	for d in list():
		if d["id"] == id:
			return d
	return {}

static func of_era(era: String) -> Array:
	return list().filter(func(d): return d["era"] == era)


# ───────────── 얻은 것 ─────────────
static func got() -> Dictionary:
	if _got == null:
		_got = {}
		if path != "" and FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				_got = d
	return _got

static func _save() -> void:
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_got))


## 기록장에 적는다. 처음 얻었거나 더 어려운 난이도로 다시 얻었을 때만 true.
static func _earn(id: String, y: int, who: String, lv: int) -> bool:
	var old: Dictionary = got().get(id, {})
	if not old.is_empty() and lv <= int(old["lv"]):
		return false
	_got[id] = {"y": y, "who": who, "lv": lv}
	news.append({"id": id, "up": not old.is_empty()})
	return true


# ───────────── 사국부터 근대까지 ─────────────
## 창작마당의 이야기를 켠 판에서는 얻지 못한다.
static func closed() -> bool:
	return not GameData.mods.is_empty()


## 아직 이 판에서 이루지 못한 것을 살펴, 새로 이룬 것을 적는다.
static func check(game) -> void:
	if closed() or game.skipping or game.over or game.player == "":
		return
	var fresh := false
	for d in list():
		if game.feats.has(d["id"]) or d["era"] in CORP_ERAS or not d["era"] in [COMMON, game.era_id] or not met(game, d["when"]):
			continue
		game.feats[d["id"]] = game.year()
		if _earn(d["id"], game.year(), who(game), level(game)):
			fresh = true
			game.add_log("업적 「%s」" % d["name"], "good")
	if fresh:
		_save()


static func who(game) -> String:
	return game.people[game.hero]["name"] if game.mode != "nation" and game.people.has(game.hero) else game.fname(game.player)


## 이 판에서 가장 낮았던 난이도의 번호 (다섯 칸 가운데 가장 낮은 것)
static func level(game) -> int:
	var lv := 2
	for k in Difficulty.knobs(game):
		# 난이도를 적은 저장에 없는 칸은 나중에 생긴 것이니 세지 않는다
		lv = mini(lv, int(game.diff_low.get(k["id"], 1 if game.diff_low.is_empty() else 2)))
	return lv


## 이 판을 시작한 해. 나라로 시작한 판에는 start_t가 없어 연표의 첫 줄을 본다.
static func since(game) -> int:
	if game.mode != "nation":
		return game.start_t
	return Epilogue.year_of(game.chron[0]) if not game.chron.is_empty() else game.start_year


## 조건을 모두 채웠는가
static func met(game, when: Dictionary) -> bool:
	for k in when:
		if not _one(game, k, when[k]):
			return false
	return true


static func _one(game, k: String, v) -> bool:
	var clan: bool = game.mode != "nation" and game.people.has(game.hero)
	match k:
		"year":        # 이 해가 되었다
			return game.year() >= int(v)
		"nation":      # 우리 나라가 이 가운데 하나이고 살아 있다
			return game.player in v and game.facs[game.player]["alive"]
		"hold":        # 우리 나라가 이 성들을 모두 쥐었다
			return v.all(func(c): return game.cities.has(c) and game.cities[c]["f"] == game.player)
		"unify":       # 우리 나라가 이 시대 안에 시대의 목표를 이루었다 (이룬 채로 시작한 것은 뺀다)
			return game.unified == game.player and game.era_end == "unified"
		"alive":       # 이 사람이 살아 있다
			return game.people.has(v) and game.people[v]["st"] in ["act", "free", "civ"]
		"fork":        # 이 판에서 갈림길이 이렇게 흘렀다 ("id:history" 또는 "id:alt")
			return int(game.facts.get("fork:" + v, -1)) >= since(game)
		"pick":        # 플레이어가 직접 골랐다
			return game.facts.has("pick:" + v)
		"repelled":    # 원정을 모두 물리쳤다
			return v.all(func(id): return game.outcomes.get(id, "") == "repelled")
		"hero":        # 주인공이 이 사람이다
			return clan and game.hero == v
		"king":
			return clan and game.hero_is_ruler()
		"office":      # 주인공의 벼슬 (4 = 재상)
			return clan and game.people[game.hero]["st"] == "act" and int(game.people[game.hero].get("off", 0)) >= int(v)
		"line":        # 이렇게 시작한 새 가문이다 (found_clan이 만든 id의 앞부분)
			return clan and str(game.lead).begins_with(v)
		"lasted":      # 가문을 이은 해
			return clan and game.survived_years() >= int(v)
		"prestige":
			return clan and game.prestige(game.lead) >= int(v)
		"gold":        # 주인공의 재산
			return clan and int(game.people[game.hero].get("gold", 0)) >= int(v)
		"family":      # 장성한 가문 사람
			return clan and game.people.values().filter(func(g): return g["clan"] == game.lead and g["st"] in ["act", "free", "civ"]).size() >= int(v)
		"picks":       # 직접 고른 갈림길
			return game.chron.filter(func(c): return c.get("pick", false)).size() >= int(v)
		"changed":     # 실제 역사와 달라진 일
			var from := since(game)
			return game.chron.filter(func(c): return Epilogue.differs(c) and Epilogue.year_of(c) >= from).size() >= int(v)
		"people":      # 백과에 실린 사람
			return game.met.size() >= int(v)
		"eras":        # 한 판에서 넘은 시대
			return game.chron.filter(Epilogue.is_break).size() >= int(v)
		"foe_wed":     # 원수였던 집안과 혼인했다
			return clan and int(game.houses.get("foe_wed", -9999)) >= since(game)
		"trade":       # 한꺼번에 열린 교역로
			return game.trade["routes"].size() >= int(v)
		"hard":        # 다섯 칸을 한 번도 어려움에서 내리지 않고 버틴 해
			return level(game) == 2 and game.year() - since(game) >= int(v)
	push_error("업적의 조건을 모른다: " + k)
	return false


# ───────────── 현대와 미래 ─────────────
## 계절이 끝날 때마다 부른다.
static func check_corp(c: Corp) -> void:
	if c.over in ["bankrupt", "line"]:
		return
	# 1997년의 네 계절을 빚 없이 보냈는지 센다
	var mark := "%d_%d" % [c.year(), c.season()]
	if c.year() == 1997 and c.debt(c.firm()) <= 0.0:
		c.feats["_clear_" + mark] = 1997
	var fresh := false
	for d in list():
		if c.feats.has(d["id"]) or d["era"] != c.stage or not met_corp(c, d["when"]):
			continue
		c.feats[d["id"]] = mini(c.year(), c.end_year)
		if _earn(d["id"], mini(c.year(), c.end_year), "%s %s" % [c.firm()["name"], c.person(c.firm()["chair"]).get("name", "")], level(c)):
			fresh = true
			c._log("업적 「%s」" % d["name"], "good")
	if fresh:
		_save()


static func met_corp(c: Corp, when: Dictionary) -> bool:
	for k in when:
		if not _one_corp(c, k, when[k]):
			return false
	return true


static func _one_corp(c: Corp, k: String, v) -> bool:
	var f := c.firm()
	match k:
		"year":
			return c.year() >= int(v)
		"rank":        # 재계 순위 안에 든다
			return c.t > 0 and c.rank(c.me) <= int(v)
		"gen":         # 몇 대 회장
			return c.gen >= int(v)
		"clear97":     # 1997년 내내 빚이 없었고 지금도 없다
			return range(4).all(func(s): return c.feats.has("_clear_1997_%d" % s)) and c.debt(f) <= 0.0
		"rep":
			return f["rep"] >= float(v)
		"dirt":        # 유착이 이보다 적다
			return f["dirt"] < float(v)
		"quality":     # 하는 사업의 평균 품질 (100이 1.0)
			return c.rel_avg(f) >= float(v)
		"kinds":       # 하는 사업의 수
			return c.businesses(f).size() >= int(v)
		"done":        # 시대의 끝까지 왔다
			return c.over == "end" or c.year() > c.end_year
		"lasted":
			return c.year() - c.start_year >= int(v)
		"won":
			return v in c.fut.get("won", [])
		"first_moon":
			return c.fut.get("first_moon", "") == c.me
		"calm":        # 세 위기의 평균이 이보다 낮다
			var cr: Array = c.fut["crisis"].values()
			return cr.reduce(func(m, x): return m + x, 0.0) / cr.size() < float(v)
		"techs":
			return c.fut["done"].size() >= int(v)
		"before":      # 이 해가 되기 전
			return c.year() < int(v)
	push_error("업적의 조건을 모른다: " + k)
	return false


## 이 판에서 이룬 업적의 이름 (엔딩 창에 쓴다)
static func names(feats: Dictionary) -> Array:
	return list().filter(func(d): return feats.has(d["id"])).map(func(d): return d["name"])
