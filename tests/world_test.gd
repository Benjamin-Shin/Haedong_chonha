extends SceneTree
## 세계에 맞는 사건만 일어나는지: 고구려가 통일한 세계를 남북국부터 근대까지 이어 돌리고, 실제 역사의 판도 함께 견준다 (docs/worlds.md).
## 실행: godot --headless --path . --script res://tests/world_test.gd            (전부)
##       godot --headless --path . --script res://tests/world_test.gd -- data|real|joseon   (나누어 돌리기. joseon은 고구려 세계를 시작할 시대)

## 고구려가 한반도를 쥔 세계에서 나오면 안 되는 낱말 (가상 역사가 아닌 사건 글과 연표)
const ALIEN := ["3·1운동", "을미사변", "창씨개명", "대한제국", "임시정부", "조선총독", "일제", "을사늑약", "광복", "훈민정음", "후백제를", "고려가", "고려의", "조선이", "조선의", "신라 "]
const ERAS := ["north_south", "goryeo", "joseon", "modern"]

var bad := 0
var Game: Node
var GameData: Node

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	Game.met_path = ""
	var args := OS.get_cmdline_user_args()
	var part: String = args[0] if args.size() > 0 else ""
	if part in ["", "data"]:
		_data()
		_rules()
	if part in ["", "real"]:
		_real()
	for e in ERAS:
		if part in ["", e]:
			_goguryeo(e)
	print("WORLD_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

func _worlds(id: String) -> Array:
	return GameData.era.get("worlds", []).map(func(f): return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s/%s" % [GameData.era_def(id)["dir"], f])))

## 자료: 실제 사건마다 needs가 있고, 가상 사건은 글이 갖추어져 있으며 역사 배경이 없다
func _data() -> void:
	for id in ERAS:
		GameData.load_era(id)
		var fids: Array = GameData.faction_ids() + ["goguryeo", "hubaekje"]   # 앞 시대에서 올 수 있는 나라
		var wrong: Array = []
		for ev in GameData.forced_events:
			if not ev.has("needs"):
				wrong.append("%s: needs가 없음" % ev["id"])
		for ev in GameData.forced_events + GameData.life_events + GameData.forks["forks"]:
			for k in ["alive", "alive_any", "dead", "border"]:
				for f in ev.get("needs", {}).get(k, []):
					if not f in fids:
						wrong.append("%s: 없는 세력 %s" % [ev["id"], f])
			for k in ["holds", "holds_any"]:
				for f in ev.get("needs", {}).get(k, {}):
					for cid in ev["needs"][k][f]:
						if not GameData.adj.has(cid):
							wrong.append("%s: 없는 성 %s" % [ev["id"], cid])
		var seen := {}
		for w in _worlds(id):
			for ev in w["events"] + w["forks"]:
				if seen.has(ev["id"]) or not str(ev["id"]).begins_with("gg_"):
					wrong.append("%s: 겹치거나 gg_로 시작하지 않는 id" % ev["id"])
				seen[ev["id"]] = true
				if GameData.background_of(ev["id"]) != "":
					wrong.append("%s: 지어낸 일에 역사 배경이 있음" % ev["id"])
				var effects: Array = ev.get("effects", [])
				for o in [ev.get("history", {})] + ev.get("alts", []):
					effects = effects + o.get("effects", [])
				for x in effects:
					for cid in x.get("cities", []):
						if not GameData.adj.has(cid):
							wrong.append("%s: 없는 성 %s" % [ev["id"], cid])
				for g in ev.get("generals", []):
					if not GameData.people.any(func(p): return p["id"] == g):
						wrong.append("%s: 없는 인물 %s" % [ev["id"], g])
			for fk in w["forks"]:
				if not GameData.scripts.has(fk["id"] + "_result"):
					wrong.append("%s: 결과 글이 없음" % fk["id"])
		_check(wrong.is_empty() and not seen.is_empty(), "%s 자료: 사건 %d, 가상 사건과 갈림길 %d %s" % [GameData.era["name"], GameData.forced_events.size(), seen.size(), wrong])

## 규칙: needs의 새 낱말, 이미 목표를 이룬 채 시작한 시대
func _rules() -> void:
	Game.new_game("joseon", "modern")
	var c := func(w): return Game._cond(w, {})
	_check(c.call({"holds": {"joseon": ["hanseong", "pyeongyang"]}}) and not c.call({"holds": {"joseon": ["hanseong", "tokyo"]}}), "holds")
	_check(c.call({"holds_any": {"joseon": ["tokyo", "hanseong"]}}) and not c.call({"holds_any": {"wa": ["hanseong"]}}), "holds_any")
	_check(c.call({"leads": "joseon"}) and not c.call({"leads": "wa"}) and not c.call({"leads": "goguryeo"}), "leads")
	_check(c.call({"no_facts": ["annexed"]}) and not c.call({"facts": ["annexed"]}), "facts, no_facts")
	_check(c.call({"border": ["wa", "joseon"]}) and not c.call({"border": ["russia", "wa"]}), "border")
	# 병합되지 않은 대한제국에는 3·1운동도 창씨개명도 없다
	for y in [1919, 1940]:
		Game.stories.clear()
		Game.t = (y - Game.start_year) * 4
		Game._run_forced_events()
		_check(Game.stories.is_empty(), "병합되지 않았으면 %d년 식민지 사건이 없다" % y)

## 실제 역사 그대로인 판에서는 하던 대로 일어난다
func _real() -> void:
	Game.new_game("joseon", "modern")
	var seen := _play(1946)
	for id in ["march_first_1919", "provisional_1919", "soshi_1940", "gwangbokgun_1940", "liberation_1945"]:
		_check(seen.any(func(s): return s["id"] == id), "실제 역사의 근대에 %s이 나온다" % id)
	_check(not seen.any(func(s): return s["fiction"] and not s["id"].begins_with("woe_")), "실제 역사의 근대에 가상 사건이 없다")
	Game.new_game("joseon", "joseon")
	seen = _play(1897)
	for id in ["hunmin_1446", "imjin_1592_start", "ganghwa_1876", "eulmi_1895"]:
		_check(seen.any(func(s): return s["id"] == id), "실제 역사의 조선에 %s이 나온다" % id)
	_check(not seen.any(func(s): return s["fiction"] and not s["id"].begins_with("woe_")), "실제 역사의 조선에 가상 사건이 없다")

func _play(until: int) -> Array:
	var seen: Array = []
	while not Game.over and Game.year() < until:
		Game.auto_develop()
		Game.end_turn()
		for fk in Game.pending_choices.duplicate():
			Game.resolve_fork(fk, 0)
		seen.append_array(Game.stories)
		Game.stories.clear()
	return seen

## 고구려가 한반도와 만주를 쥔 채 앞 시대를 마친 판
func _goguryeo(era: String) -> void:
	var before: String = {"north_south": "four_kingdoms", "goryeo": "north_south", "joseon": "goryeo", "modern": "joseon"}[era]
	Game.new_game("goguryeo", "four_kingdoms")
	for e in ["four_kingdoms"] + ERAS:
		for c in Game.cities.values():
			if GameData.city_def(c["id"]).get("region", "") in ["peninsula", "manchuria"] or c["id"] in GameData.map["peninsula"]:
				c["f"] = "goguryeo"
				c["tr"] = maxi(c["tr"], 9000)
		for f in Game.facs:
			Game.facs[f]["alive"] = not Game.cities_of(f).is_empty()
		if e == before:
			break
		Game.t = (int(GameData.era["end_year"]) - Game.start_year) * 4
		Game.era_end = "year"
		Game.advance_era()
	Game.t = (int(GameData.era["end_year"]) - Game.start_year) * 4
	Game.era_end = "year"
	Game.facts["gg_navy"] = 828
	Game.stories.clear()
	_check(Game.advance_era() and Game.era_id == era, "%s로 넘어간다" % era)
	_check(Game.facts.has("gg_navy") and Game.era_end == "" and GameData.era["name"].contains("고구려"), "앞 시대의 선택이 남고, 시대 이름이 %s" % GameData.era["name"])
	_check(Game.stories.size() == 1 and Game.stories[0]["id"] == "intro_carry" and Game.stories[0]["fiction"], "고구려의 첫 장면이 나온다")
	if era == "goryeo":
		_check(Game.save_game() and Game.load_game() and GameData.era["name"] == "통일 고구려 중기" and Game.facs["goguryeo"].get("house", "") == "goguryeo_go"
			and GameData.clans.has("goguryeo_go") and Game.facts.has("gg_navy"), "저장했다 불러도 세계가 그대로다")
	Game.stories.clear()
	var from: int = Game.chron.size()
	var end: int = int(GameData.era["end_year"])
	var seen := _play(end)
	var fic: Array = seen.filter(func(s): return s["fiction"])
	var alien: Array = []
	for s in seen:
		if s["fiction"]:
			continue
		for l in s["lines"]:
			for w in ALIEN:
				if str(l["text"]).contains(w):
					alien.append("%s(%s)" % [s["id"], w])
	for c in Game.chron.slice(from):
		if c["k"] in ["fiction", "lost"]:
			continue
		for w in ALIEN:
			if str(c["t"]).contains(w):
				alien.append(c["t"])
	_check(alien.is_empty(), "%s: 이 세계에 없는 나라의 사건이 없다 %s" % [era, alien])
	_check(Game.over or fic.size() >= 4, "%s: 가상 사건 창 %d개 (%s)" % [era, fic.size(), ", ".join(fic.map(func(s): return s["id"]))])
	var r: Dictionary = Game.people.get(Game.facs["goguryeo"]["ruler"], {})
	print("  %s 끝: 고구려 %d성, 병력 %d, 한반도 몫 %.2f, 군주 %s, 다른 창 %s" % [Game.date_str(), Game.cities_of("goguryeo").size(), Game.total_troops("goguryeo"), Game.share_of("goguryeo"), r.get("name", "-"),
		", ".join(seen.filter(func(s): return not s["fiction"]).map(func(s): return s["id"]))])
	print("  나라들: ", ", ".join(Game.facs.values().filter(func(f): return f["alive"]).map(func(f): return "%s %d" % [f["name"], Game.cities_of(f["id"]).size()])))
	_check(Game.over or (r.get("royal", false) and str(r["name"]).length() >= 2), "%s: 왕실이 이어진다" % era)
