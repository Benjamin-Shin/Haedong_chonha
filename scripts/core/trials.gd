class_name Trials
extends RefCounted
## 도전 모드: 시작과 목표와 기한이 정해진 짧은 판. 그리고 보통 판에 스스로 거는 제약(vows). 설명은 docs/trials.md, 목록은 data/world/trials.json.
## 이 판의 도전은 Game.trial, Corp.trial {id, on, from, medal, y, marks, base, heads, head}에 담겨 함께 저장된다. 도전이 아니면 비어 있다.
## 메달과 가장 좋은 기록은 저장과 따로 user://trials.json에 쌓인다.

const FILE := "res://data/world/trials.json"
const SAVE := "user://save_trial.json"             # 도전의 저장 칸. 보통 판의 저장을 건드리지 않는다
const CORP_SAVE := "user://save_trial_corp.save"
const MEDALS := ["", "동메달", "은메달", "금메달"]
const HINT_AT := 2      # 이만큼 실패하면 도움말이 열린다

static var path := "" if DisplayServer.get_name() == "headless" else "user://trials.json"   # 빈 값이면 파일을 쓰지 않는다 (시험)
static var _data: Dictionary = {}
static var _got = null            # id -> {medal, y: 이룬 해, who, fails}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data

static func list() -> Array:
	return data()["trials"]

static func def(id: String) -> Dictionary:
	if id == Taster.ID and Taster.on():
		return Taster.trial()
	for d in list():
		if d["id"] == id:
			return d
	return {}


# ───────────── 기록 ─────────────
static func got() -> Dictionary:
	if _got == null:
		_got = {}
		if path != "" and FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				_got = d
	return _got

static func rec(id: String) -> Dictionary:
	return {"medal": 0, "y": 0, "who": "", "fails": 0}.merged(got().get(id, {}), true)

static func _note(id: String, r: Dictionary) -> void:
	got()[id] = r
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_got))

static func hint_open(id: String) -> bool:
	return int(rec(id)["fails"]) >= HINT_AT and int(rec(id)["medal"]) == 0


# ───────────── 이 판의 도전 ─────────────
## 도전이 아직 끝나지 않았는가. game은 Game이나 Corp
static func live(game) -> bool:
	return game.trial.get("on", false)


## 시작한 판을 도전으로 만든다. 주인공까지 정해진 뒤에 부른다.
static func begin(game, id: String) -> void:
	var corp: bool = game is Corp
	game.trial = {"id": id, "on": true, "from": game.year(), "medal": 0, "y": 0, "told": true, "marks": {}, "heads": 1,
		"head": "" if corp else game.hero, "base": [] if corp else game.cities_of(game.player).map(func(c): return c["id"])}
	var lv := {}
	for k in Difficulty.knobs(game):
		lv[k["id"]] = def(id)["level"]
	Difficulty.begin(game, lv)


## 옛 시대의 도전을 시작한다 (현대와 미래는 CorpScreen.found). 인물의 일생은 그해까지 역사를 흘려보낸다.
static func start(game, id: String) -> void:
	var d := def(id)
	var s: Dictionary = d["start"]
	GameData.variant = ""
	GameData.mods = []
	GameData.load_era(d["era"])
	if s["mode"] == "life":
		var sc: Dictionary = GameData.life_scenarios.filter(func(x): return x["person"] == s["person"])[0]
		game.new_game(GameData.factions.filter(func(f): return f["playable"])[0]["id"], d["era"])
		game.fixity = d["fixity"]
		Difficulty.begin(game, {})
		await game.skip_to(int(sc["year"]))
		game.start_clan(sc["clan"], sc["person"])
	else:
		game.new_game(s["f"], d["era"])
		game.fixity = d["fixity"]
		if s["mode"] == "clan":
			var hero: String = game.found_clan(s["surname"], s["cls"], s["city"])
			game.start_clan(game.people[hero]["clan"], hero)
	begin(game, id)
	if id == Taster.ID:
		Taster.setup(game)


## 현대나 미래의 도전을 시작한다. 시대를 읽은 뒤에 부른다 (Corp.use_world)
static func start_corp(id: String) -> Corp:
	var d := def(id)
	var future: bool = d["era"] == "future"
	var o: Dictionary = (Future.data()["origins"] if future else Corp.origins()).filter(func(x): return x["id"] == d["start"]["origin"])[0]
	var who := {"name": I18n.t("새벽상회"), "surname": "한", "given": I18n.given("길수"), "sex": "m", "origin": o["id"], "city": o["city"]}
	var c := Corp.new()
	for k in Difficulty.knobs(c):
		Difficulty.put(c, k["id"], d["level"])
	if future:
		c.new_future(who)
	else:
		c.new_game(who)
	begin(c, id)
	return c


## 우리가 지키던 성(cid)이 적에게 넘어갔다. 같은 계절에 되찾아도 잃은 것이다.
static func taken(game, cid: String, from: String) -> void:
	if live(game) and from == game.player and cid in game.trial["base"]:
		mark(game, "lost")


## 이 판에서 한 번이라도 일어난 일을 적는다 (예: sea_lost)
static func mark(game, what: String) -> void:
	if live(game):
		game.trial["marks"][what] = true


## 계절이 끝난 뒤와 턴 사이의 일 뒤에 부른다. 이루었거나 놓쳤으면 끝맺는다.
static func check(game) -> void:
	if not live(game):
		return
	var tr: Dictionary = game.trial
	var d := def(tr["id"])
	var corp: bool = game is Corp
	if not corp:
		if tr["base"].any(func(id): return game.cities.has(id) and game.cities[id]["f"] != game.player):
			tr["marks"]["lost"] = true
		if game.hero != tr["head"]:
			tr["head"] = game.hero
			tr["heads"] = int(tr["heads"]) + 1
	var y: int = game.year()
	var dead: bool = game.over in ["bankrupt", "line"] if corp else game.over
	if dead or d.has("fail") and ok(game, d["fail"]):
		_end(game, 0)
	elif d["type"] == "hold":
		if y >= int(d["by"]):
			_end(game, medal_now(game) if ok(game, d["goal"]) else 0)
	elif y <= int(d["by"]) and ok(game, d["goal"]):
		_end(game, medal_now(game))
	elif y > int(d["by"]) or corp and game.over != "":
		# 화성 도시는 완성한 순간 판이 끝나고, 그해가 기한의 마지막 해일 수 있다
		_end(game, medal_now(game) if ok(game, d["goal"]) else 0)


## 지금 목표를 이룬다면 받을 메달 (1 동, 2 은, 3 금)
static func medal_now(game) -> int:
	var d := def(game.trial["id"])
	return 3 if ok(game, d["gold"]) else (2 if ok(game, d["silver"]) else 1)


static func _end(game, medal: int) -> void:
	var tr: Dictionary = game.trial
	var d := def(tr["id"])
	tr["on"] = false
	tr["medal"] = medal
	tr["y"] = game.year()
	tr["told"] = false
	var r := rec(d["id"])
	if medal == 0:
		r["fails"] = int(r["fails"]) + 1
	elif medal > int(r["medal"]) or medal == int(r["medal"]) and d["type"] == "reach" and tr["y"] < int(r["y"]):
		r["medal"] = medal
		r["y"] = tr["y"]
		r["who"] = game.person(game.firm()["chair"]).get("name", "") if game is Corp else Feats.who(game)
	_note(d["id"], r)
	var line := "도전 「%s」을(를) 이루었다. %s." % [d["name"], MEDALS[medal]] if medal > 0 else "도전 「%s」을(를) 이루지 못했다." % d["name"]
	if game is Corp:
		game._log(line, "good" if medal > 0 else "bad")
	else:
		game.add_log(line, "good" if medal > 0 else "bad")


## 남은 해. 기한이 지났으면 0
static func years_left(game) -> int:
	var d := def(game.trial["id"])
	return maxi(0, int(d["by"]) - game.year() + (1 if d["type"] == "reach" else 0))


# ───────────── 조건 ─────────────
static func ok(game, when: Dictionary) -> bool:
	return when.keys().all(func(k): return _one(game, k, when[k]))

static func _one(game, k: String, v) -> bool:
	var tr: Dictionary = game.trial
	match k:
		"before":      # 이 해가 되기 전
			return game.year() < int(v)
		"kept":        # 처음 가진 성을 한 번도 잃지 않았다
			return not tr["marks"].has("lost")
		"size":        # 성이 처음보다 줄지 않았다
			return game.cities_of(game.player).size() >= tr["base"].size()
		"unmarked":
			return not tr["marks"].has(v)
		"heads":       # 이만한 세대 안에
			return int(tr["heads"]) <= int(v)
		"facts":
			return v.all(func(n): return game.facts.has(n))
		"no_fact":
			return not v.any(func(n): return game.facts.has(n))
		"living":
			return v.all(func(id): return game._lives(id))
		"dead":
			return game.people.has(v) and game.people[v]["st"] == "dead"
		"line_on":     # 가문이 이어진다
			return not game.over
	return Feats._one_corp(game, k, v) if game is Corp else Feats._one(game, k, v)


## 이제는 무엇을 해도 채울 수 없는 조건인가 (화면에 "놓침"으로 보인다)
static func missed(game, when: Dictionary) -> bool:
	for k in when:
		if k in ["before", "kept", "unmarked", "heads", "no_fact", "living"] and not _one(game, k, when[k]):
			return true
		# 1997년의 어느 계절이 빚을 진 채 지나갔다
		if k == "clear97":
			for s in 4:
				if game.t > (1997 - game.start_year) * 4 + s and not game.feats.has("_clear_1997_%d" % s):
					return true
	return false


# ───────────── 스스로 거는 제약 ─────────────
## Game.vows {제약 id: 지키고 있는가}
static func vow_def(id: String) -> Dictionary:
	for v in data()["vows"]:
		if v["id"] == id:
			return v
	return {}

## 이 시작 방식에서 걸 수 있는 제약
static func vows_for(clan: bool) -> Array:
	return data()["vows"].filter(func(v): return clan or not v["clan"])

static func break_vow(game, id: String) -> void:
	if game.skipping or not game.vows.get(id, false):
		return
	game.vows[id] = false
	game.add_log("스스로 건 제약 「%s」을(를) 어겼다." % vow_def(id)["name"], "bad")

## 결산 창에 적는 한 줄. 걸지 않았으면 ""
static func vow_line(game) -> String:
	return ", ".join(game.vows.keys().map(func(id): return ("%s (지킴)" if game.vows[id] else "%s (어김)") % vow_def(id)["name"]))

## 이 사람이 그의 자손인가
static func descends(game, id: String, from: String) -> bool:
	for i in 12:
		var g: Dictionary = game.people.get(id, {})
		if g.is_empty() or g.get("father") == null:
			return false
		id = g["father"]
		if id == from:
			return true
	return false
