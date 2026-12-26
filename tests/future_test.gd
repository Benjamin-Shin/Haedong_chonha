extends SceneTree
## 미래 규칙 시험: 자료, 2030년에서 새로 시작하기, 현대에서 이어 가기, 자동 플레이로 2130년까지, 저장, 통일로 열리는 도시, 입양.
## 실행: godot --headless --path . --script res://tests/future_test.gd -- 4 [real|goguryeo] [all|new|old|rules] [0]     (판 수, 세상, 나누어 돌릴 부분, 첫 판의 번호)

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _initialize() -> void:
	_run.call_deferred()

func _ok(r: Dictionary) -> bool:
	return r["ok"]

## 앞날의 결재. how: "mars" 화성을 노린다, "union" 통일을 노린다, "idle" 아무것도 하지 않는다
func plan(c, how: String) -> void:
	var F = load("res://scripts/core/future.gd")
	var f = c.firm()
	if how == "idle":
		return
	# 작은 회사는 먼저 돈부터 번다
	if c.year() < 2050 and c.value(f) < 160 * c.scale():
		return
	if f["rep"] < 62:
		c.act_ad()
	if c.family(c.me).filter(func(p): return c.age(p) < 45).size() < 3 and c.adopt_block() == "":
		c.act_adopt()
	var spare := func(): return f["cash"] + maxf(0, c.limit(f) * 0.3 - c.debt(f))
	for k in c.fut["crisis"]:
		if c.fut["crisis"][k] > 50 and spare.call() > F.CRISIS_COST * c.scale() * 2:
			F.act_crisis(c, k)
	if how == "union":
		if f["infl"] < 60:
			c.act_network_gov()
		if f["dirt"] > 20:
			c.act_clean()
		if F.union_block(c) == "" and spare.call() > F.union_cost(c):
			F.act_union(c)
		return
	if F.mars_block(c) == "":
		var m: Dictionary = c.fut["mars"]
		if F.window(c):
			var want: Array = ["water", "food", "power", "factory"]
			want.sort_custom(func(a, b): return m[a] < m[b])
			if m["people"] < F.weakest(c) * 100 + 1000:
				want.push_front("people")
			for k in want:
				var n: int = mini(mini(2, F.slots_left(c)), int(spare.call() / (F.SHIP_COST * c.scale())))
				if n > 0:
					F.act_launch(c, k, n)
		elif m["people"] > 0:
			var low: Array = ["water", "food", "power", "factory"]
			low.sort_custom(func(a, b): return m[a] < m[b])
			for k in low.slice(0, 2):
				if spare.call() > F.WORK_COST * c.scale():
					F.act_work(c, k)
	for s in F.data()["sites"]:
		if F.moon_block(c) == "" and spare.call() > F.moon_cost(c, s["id"]) * 1.5:
			F.act_moon(c, s["id"])
	for d in F.data()["techs"]:
		if F.tech_block(c, d["id"]) == "" and spare.call() > F.tech_cost(c, d["id"]) * 1.2:
			F.act_tech(c, d["id"])

func _play(c, bot, how: String) -> Array:
	var F = load("res://scripts/core/future.gd")
	var marks: Array = []
	var guard := 0
	while c.over == "" and guard < 900:
		guard += 1
		while not c.prompts.is_empty():
			c.resolve(1 if c.prompts[0]["kind"] == "union" and how == "both" else 0)
		if c.over != "":
			break
		if c.stage == "future":
			plan(c, how)
		bot._play_turn(c, true)
		while not c.prompts.is_empty():
			c.resolve(0)
		c.stories.clear()
		if c.season() == 0 and c.year() % 10 == 0 and c.stage == "future":
			marks.append("%d %d위 %s(%d) 기술%d 달%d 위기%s 화성%d/%d 길%d 명성%d" % [c.year(), c.rank("me"), c.money(c.value(c.firm())), c.value(c.firm()) / c.scale(), c.fut["done"].size(), F.moon_levels(c, "me"),
				c.fut["crisis"].values().map(func(v): return roundi(v)), c.fut["mars"]["people"], roundi(F.weakest(c)), c.fut["union"]["stage"], roundi(c.fut["fame"])])
		c.end_turn()
		for f in c.alive_firms():
			_check(is_finite(f["cash"]) and f["cash"] >= -0.01, "%s 자금 %f" % [f["id"], f["cash"]])
	_check(guard < 900, "끝나지 않는다")
	return marks

func _data(c) -> void:
	var F = load("res://scripts/core/future.gd")
	var d: Dictionary = F.data()
	var ids: Array = c.inds.map(func(i): return i["id"])
	for x in d["techs"]:
		for i in x["inds"]:
			_check(i in ids, "기술의 업종 " + i)
		for r in x["req"]:
			_check(not F.tech_def(r).is_empty() and int(F.tech_def(r)["from"]) <= int(x["from"]), "먼저 끝낼 기술 " + r)
	for o in d["origins"]:
		_check(o["city"] in c.open_cities() and o["inds"].all(func(i): return i in ids and int(c.ind(i)["from"]) <= 2030 and not c.ind(i).get("license", false)), "출신 " + o["id"])
	for u in d["unions"].values():
		_check(u["stages"].size() == F.UNION_NEED.size(), "걸음 수")
	var keys := ["cash", "debt", "rep", "infl", "dirt", "labor", "tech", "tech_ind", "self_margin", "self_ind_margin", "strike_gamble", "crisis", "fame", "mars", "flood", "mood", "mod", "v", "turns", "ind"]
	var seen := {}
	for e in JSON.parse_string(FileAccess.get_file_as_string("res://data/era_future/corp_events.json"))["events"]:
		_check(not seen.has(e["id"]) and int(e["year"]) >= 2030 and int(e["year"]) <= 2130, "사건 " + e["id"])
		seen[e["id"]] = true
		for ef in e.get("effects", []) + e.get("choices", []).reduce(func(a, x): return a + x["effects"], []):
			for k in ef:
				_check(k in keys, "모르는 효과 %s %s" % [e["id"], k])
			if ef.has("ind"):
				_check(ef["ind"] == "all" or ef["ind"] in ids, "효과의 업종 " + e["id"])
		for w in ["real", "goguryeo"]:
			_check(F.events("" if w == "real" else w).any(func(x): return x["id"] == e["id"]) == (e.get("world", w) == w), "세상 " + e["id"])

func _run() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var data = root.get_node("GameData")
	var args = OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 4
	data.variant = args[1] if args.size() > 1 and args[1] != "real" else ""
	var part: String = args[2] if args.size() > 2 else "all"      # new, old, rules
	var from := int(args[3]) if args.size() > 3 else 0
	data.load_era("future")
	_check(data.map["cities"].size() > 30 and data.era["end_year"] == 2130, "미래 시대 팩")
	Corp.save_path = "user://save_future_test.save"
	var F = load("res://scripts/core/future.gd")
	_data(Corp.new())
	var bot = load("res://tests/corp_test.gd").new()
	var ends := {}
	# 미래에서 새로 시작
	for n in (range(from, from + games) if part in ["all", "new"] else []):
		data.load_era("future")
		var c = Corp.new()
		var o: Dictionary = F.data()["origins"][n % 4]
		c.new_future({"name": "새벽상회", "surname": "한", "given": "길수", "origin": o["id"], "city": o["city"]}, 300 + n)
		_check(c.year() == 2030 and c.stage == "future" and c.rank("me") >= 5, "2030년의 시작")
		var how: String = ["mars", "union", "idle", "mars"][n % 4]
		var marks := _play(c, bot, how)
		var r: Dictionary = c.result()
		ends[c.over] = ends.get(c.over, 0) + 1
		print("새 가문 %s %s %s 끝 %s %d대 %s %s" % [o["name"], how, c.date_str(), c.over, c.gen, r["title"], r["scores"]])
		print("   ", "\n    ".join(marks))
	# 현대에서 이어 가기
	for n in (range(from, from + games) if part in ["all", "old"] else []):
		data.load_era("contemporary")
		var c = Corp.new()
		var o: Dictionary = Corp.origins()[n % 4]
		c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": o["id"], "city": o["city"]}, 500 + n)
		_play(c, bot, "mars")
		if c.over != "end":
			print("현대에서 끝 ", c.over, " ", c.date_str())
			continue
		_check(c.year() == 2030, "현대는 2029년에 끝난다")
		var kin: int = c.family("me").size()
		c.enter_future()
		_check(c.stage == "future" and c.family("me").size() == kin and c.fut["fame"] > 0 and c.over == "", "회사와 가문이 넘어간다")
		data.load_era("future")
		_check(c.save_game(), "저장")
		var b = Corp.new()
		_check(b.load_game() and b.fut == c.fut and b.stage == "future" and b.end_year == Corp.FUTURE_END and b.people == c.people, "불러오기")
		var how: String = ["mars", "union", "mars", "idle"][n % 4]
		var marks := _play(b, bot, how)
		var r: Dictionary = b.result()
		ends[b.over] = ends.get(b.over, 0) + 1
		print("이은 가문 %s %s %s 끝 %s %d대 %s %s" % [o["name"], how, b.date_str(), b.over, b.gen, r["title"], r["scores"]])
		print("   ", "\n    ".join(marks))
	print("끝 ", ends)
	if part in ["all", "rules"]:
		_rules()
	bot.free()
	print("FUTURE_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

## 정해진 자리에서 규칙 하나씩
func _rules() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var data = root.get_node("GameData")
	var F = load("res://scripts/core/future.gd")
	data.load_era("future")
	var c = Corp.new()
	c.new_future({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "orbit", "city": "yeosu"}, 9)
	var f = c.firm()
	f["cash"] = 1.0e7
	# 화성 문: 2075년 봄, 그 뒤 스물여섯 달마다
	var opens: Array = []
	for s in 104:
		c.t = (2075 - 2030) * 4 + s
		if F.window(c):
			opens.append(s)
	_check(opens.slice(0, 4) == [0, 8, 17, 26] and opens.size() == 12, "화성 문 %s" % [opens])
	c.t = 0
	_check(not _ok(F.act_moon(c, "tranq")) and not _ok(F.act_launch(c, "water", 1)), "때가 되기 전에는 갈 수 없다")
	_check(_ok(F.act_tech(c, "care")) and not _ok(F.act_tech(c, "care")), "기술은 한 계절에 한 번")
	_check(not _ok(F.act_tech(c, "lander")), "앞 기술이 있어야 한다")
	# 달과 화성
	c.fut["done"] = ["rocket", "lander", "mars"]
	c.t = (2075 - 2030) * 4
	c.ap = 4
	_check(_ok(F.act_moon(c, "tranq")) and F.moon_levels(c, "me") == 1 and c.fut["first_moon"] == "me" and F.moon_income(c, "me") > 0, "달 기지")
	_check(_ok(F.act_launch(c, "people", 1)) and _ok(F.act_launch(c, "water", 2)) and F.slots_left(c) == 0 and not _ok(F.act_launch(c, "food", 1)), "배의 수")
	c.t += F.SHIP_TIME
	F._mars(c)
	_check(c.fut["mars"]["people"] == F.CREW and is_equal_approx(c.fut["mars"]["water"], F.SHIP_GAIN * 2), "배가 닿는다")
	_check(F.has(c, "mars") and F.has(c, "moon"), "사건의 조건")
	for k in ["water", "food", "power", "factory"]:
		c.fut["mars"][k] = 120.0
	c.fut["mars"]["people"] = F.CITY_PEOPLE
	F.season(c)
	_check(c.over == "mars" and c.result()["title"] == "두 별에 뿌리내린 가문", "화성 승리")
	# 통일: 도시가 열리고, 불러와도 열려 있다
	c.over = ""
	c.fut["mars"]["people"] = 0
	f["rep"] = 100.0
	f["infl"] = 100.0
	f["dirt"] = 0.0
	var before: int = c.open_cities().size()
	c.t = (2066 - 2030) * 4
	for i in 400:
		c.t += 0 if c.ap > 0 and not F.used(c, "union") else 1
		c.ap = 4
		f["cash"] = 1.0e7
		c.fut["mood"] = 90.0
		c.fut["used"].clear()
		if F.act_union(c)["ok"] and not c.prompts.is_empty():
			break
	_check(c.fut["union"]["stage"] == 5 and c.open_cities().size() > before + 4 and c.prompts[-1]["kind"] == "union", "다섯 걸음")
	c._market()
	_check(c.city_share.has("pyeongyang" if c.variant == "" else "fukuoka"), "새 도시의 시장")
	c.resolve(1)
	_check(c.over == "" and "union" in c.fut["won"], "이어 가도 승리는 남는다")
	c.save_game()
	var n: int = c.open_cities().size()
	Corp.use_world(Corp.saved_info()["variant"], Corp.saved_info()["stage"])
	var b = Corp.new()
	_check(b.load_game() and b.open_cities().size() == n, "불러와도 도시가 열려 있다")
	# 큰물은 공장을 부순다. 경쟁 기업이 고치는 것은 다음 계절에 돈다
	var sum := func(): return b.alive_firms().reduce(func(a, x): return a + x["plants"].reduce(func(q, p): return q + (p["cap"] if p["at"] <= b.t else 0.0), 0.0), 0.0)
	var was: float = sum.call()
	F.effect(b, "flood", 0.2)
	_check(sum.call() < was, "큰물")
	# 입양
	b.ap = 4
	for p in b.family("me"):
		if p["id"] != b.firm()["chair"]:
			p["alive"] = false
	_check(b.act_adopt()["ok"] and b.heirs(b.firm()).size() == 1 and not b.act_adopt()["ok"], "입양")
	_longer()
	# 2000년에 끝나던 예전 저장
	data.variant = ""
	data.load_era("contemporary")
	var a = Corp.new()
	a.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	a.end_year = 2000
	a.save_game()
	var e = Corp.new()
	_check(e.load_game() and e.end_year == 2029, "예전 저장의 끝나는 해")

## 2100년에 끝나던 예전 저장: 결산을 마친 판은 2101년 봄부터 다시 열리고, 이긴 판과 끝난 도전은 그대로다.
func _longer() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var F = load("res://scripts/core/future.gd")
	root.get_node("GameData").load_era("future")
	var old := func(over: String, year: int, trial: Dictionary = {}):
		var c = Corp.new()
		c.new_future({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "orbit", "city": "yeosu"}, 11)
		c.stories.clear()
		c.fut["done"] = ["care", "mind"]
		c.t = (year - 2030) * 4
		c.end_year = 2100
		c.over = over
		c.save_game()
		if not trial.is_empty():      # 도전은 저장 칸이 따로라 여기서는 값만 넣어 본다
			var d := {"stage": "future", "end_year": 2100, "over": over, "trial": trial}
			return [Corp._lengthen(d), d]
		return c
	var c = old.call("end", 2101)
	var was: Array = F.scores(c)
	_check(Corp.saved_info()["when"] == "2101년 봄", "이어 할 때")
	var b = Corp.new()
	_check(b.load_game() and b.over == "" and b.end_year == 2130 and b.date_str() == "2101년 봄" and b.firms.size() == c.firms.size(), "끝난 판이 다시 열린다")
	_check(b.stories.size() >= 1 and b.stories[0]["id"] == "future_2100" and b.ap == Corp.AP, "중간 결산을 보여 준다")
	_check(F.scores(b) == was, "2100년의 점수가 그대로다")
	_check(int(b.trail[-1]["y"]) == 2101, "자취가 이어진다")
	b.save_game()
	var again = Corp.new()
	_check(again.load_game() and again.stories.size() == b.stories.size() and again.end_year == 2130, "두 번 열리지 않는다")
	old.call("", 2080)
	_check(b.load_game() and b.over == "" and b.end_year == 2130 and b.year() == 2080 and b.stories.is_empty(), "하던 판은 끝나는 해만 늘어난다")
	old.call("mars", 2090)
	_check(b.load_game() and b.over == "mars", "이긴 판은 그대로다")
	var tr: Array = old.call("end", 2101, {"id": "mars", "on": false})
	_check(not tr[0] and tr[1]["over"] == "end", "끝난 도전은 그대로다")
	# 달의 마을과 새 기술
	c = old.call("", 2104)
	c.firm()["cash"] = 1.0e7
	c.fut["done"] = ["rocket", "lander", "mars", "torch"]
	c.fut["sites"]["tranq"] = {"firm": "me", "lv": 3}
	c.ap = 4
	_check(not _ok(F.act_moon(c, "tranq")), "마을은 아직이다")
	c.t = (2105 - 2030) * 4
	_check(_ok(F.act_moon(c, "tranq")) and c.fut["sites"]["tranq"]["lv"] == 4 and not _ok(F.act_moon(c, "tranq")), "달의 마을")
	var n: int = F.slots(c)
	c.fut["done"].append("yard")
	_check(F.slots(c) == n + 3, "달의 조선소")
	c.t = (2110 - 2030) * 4
	c.fut["mars"].merge({"people": 1000, "water": 50.0, "food": 50.0, "power": 50.0, "factory": 50.0}, true)
	c.fut["done"].append("grove")
	F._mars(c)
	_check(c.fut["mars"]["water"] == 50.0, "붉은 별의 숲")
