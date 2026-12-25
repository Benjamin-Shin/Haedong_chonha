extends SceneTree
## 현대 기업 가문 시험: 자료, 자동 플레이로 1953~2029년, 저장과 불러오기.
## 실행: godot --headless --path . --script res://tests/corp_test.gd -- 6     (판 수)

var bad := 0
var most := 0   # 한 기업에 함께 사는 같은 성별 사람 수의 최대

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

## 얼굴: 그림이 다 있고, 저장해도 그대로이고, 얼굴이 없는 예전 저장도 읽고, 한 기업의 산 사람끼리는 되도록 겹치지 않는다.
func _faces(a, b) -> void:
	var fs: Dictionary = root.get_node("GameData").portraits["faces"]
	for sex in ["m", "f"]:
		for id in fs[sex]:
			for band in ["child", "young", "mid", "senior", "old"]:
				_check(ResourceLoader.exists("res://assets/portraits/corp/%s_%s.webp" % [id, band]), "얼굴 그림이 없다 %s %s" % [id, band])
	for p in b.people.values():
		p.erase("face")
	var rng_state: int = b.rng.state
	for p in b.people.values():
		_check(b.face(p) in fs[p["sex"]], "얼굴이 정해지지 않았다 " + p["name"])
	_check(b.rng.state == rng_state, "얼굴을 고르며 놀이의 난수를 썼다")
	for p in a.people.values():
		a.face(p)
	a.save_game()
	_check(b.load_game() and b.people == a.people, "얼굴이 저장에 남지 않는다")

## 스물일곱에 혼인해 마흔여덟까지 낳는 아이의 평균이 시대에 맞는지 센다.
func _births() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var c = Corp.new()
	for w in [[1953, 3.2, 4.2], [1975, 2.0, 3.0], [1992, 1.2, 1.8], [2005, 0.5, 1.1], [2040, 0.5, 1.1]]:
		var sum := 0
		for k in 2000:
			var n := 0
			var last := -9
			for i in 22:
				c.t = (w[0] + i - c.start_year) * 4
				if i - last >= 2 and randf() < c.birth_p(n):
					n += 1
					last = i
			sum += n
		var mean: float = sum / 2000.0
		print("%d년에 혼인하면 자녀 평균 %.2f명" % [w[0], mean])
		_check(mean > w[1] and mean < w[2], "%d년 혼인 자녀 평균 %.2f" % [w[0], mean])

## 오래 놀아 사람이 늘어난 판에서 겹치는 얼굴
func _overlap(a) -> void:
	var fs: Dictionary = root.get_node("GameData").portraits["faces"]
	for p in a.people.values():
		a.face(p)
	for f in a.alive_firms():
		for sex in ["m", "f"]:
			var of: Array = a.people.values().filter(func(p): return p["firm"] == f["id"] and p["alive"] and p["sex"] == sex).map(func(p): return p["face"])
			var kinds := {}
			for x in of:
				kinds[x] = true
			most = maxi(most, of.size())
			if of.size() * 2 <= fs[sex].size():
				_check(kinds.size() == of.size(), "%s에서 얼굴이 겹친다 (%d명 가운데 %d가지)" % [f["name"], of.size(), kinds.size()])

## 난이도, 수출 시장, 태풍과 둑
func _systems() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var D = load("res://scripts/core/difficulty.gd")
	var c = Corp.new()
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	var f: Dictionary = c.firm()
	# 수출: 시장을 나누어도 합은 그대로이고, 사건은 그 시장만 흔든다
	for y in [1953, 1970, 1993, 2025, 2060]:
		c.t = (y - c.start_year) * 4
		c.mods.clear()
		for d in c.open_inds():
			_check(absf(c.size_of(d["id"]) - c.demand(d["id"])) < 0.01, "%d년 %s 시장의 합" % [y, d["id"]])
	c.t = (2025 - c.start_year) * 4
	var was: Dictionary = c.outside("auto")
	c._apply([{"mod": "export", "to": "us", "ind": "auto", "v": 0.8, "turns": 4}])
	var now: Dictionary = c.outside("auto")
	_check(absf(now["us"] / was["us"] - 0.8) < 0.001 and is_equal_approx(now["cn"], was["cn"]), "관세는 미국만 흔든다")
	_check(c.export_mod("us", "ship") == 1.0, "관세는 자동차만 흔든다")
	c.mods.clear()
	# 지사
	c.t = (1970 - c.start_year) * 4
	f["cash"] = 1000.0
	c._market()
	var sold: float = f["out"]["us"]
	_check(not c.act_office("cn")["ok"] or c.variant != "", "수교 전에는 중국 지사를 내지 못한다")
	_check(c.act_office("us")["ok"] and c.office(f, "us") == 1, "지사를 낸다")
	c._market()
	_check(f["out"]["us"] > sold, "지사가 그 나라 수출을 늘린다 %.2f %.2f" % [sold, f["out"]["us"]])
	# 재해: 둑이 절반을 막고, 고치면 돌아온다
	var cp: float = c.cap(f, "textile", false)
	c.prompts.clear()
	_check(c.storm(["daegu"], 0.2, "태풍") and is_equal_approx(c.cap(f, "textile", false), cp * 0.8), "태풍이 공장을 부순다")
	c.resolve(0)
	_check(absf(c.cap(f, "textile", false) - cp) < 0.01 and c.cap(f, "textile") < cp, "고친 공장은 다음 계절에 돈다")
	c.ap = 4
	_check(c.act_guard("daegu")["ok"] and not c.act_guard("daegu")["ok"], "둑은 한 번만 쌓는다")
	c.storm(["daegu"], 0.2, "태풍")
	_check(absf(c.cap(f, "textile", false) - cp * 0.9) < 0.01, "둑이 피해를 절반으로")
	c.prompts.clear()
	_check(not c.storm(["jeju"], 0.2, "태풍") and c.prompts.is_empty(), "공장이 없는 곳은 묻지 않는다")
	# 난이도: 보통은 사건의 값 그대로, 나쁜 것만 깊어진다
	for x in [["story", 0.86], ["normal", 0.8], ["hard", 0.76]]:
		D.put(c, "crisis", x[0])
		_check(is_equal_approx(c._deep("demand", 0.8), x[1]) and c._deep("demand", 1.2) == 1.2 and c._deep("rate", -0.05) == -0.05, "난이도 " + x[0])
	_check(D.level(c, "market") == "normal" and D.lowest(c).contains("이야기"), "가장 낮았던 난이도")
	_check(load("res://scripts/core/feats.gd").level(c) == 0, "업적에 적을 난이도")
	_check(c.save_game(), "저장")
	var b = Corp.new()
	_check(b.load_game() and b.diff == c.diff and b.diff_low == c.diff_low and c.office(b.firm(), "us") == 1 and b.guarded(b.firm(), "daegu"), "난이도, 지사, 둑이 저장된다")
	# 역사 속 태풍은 그해에 온다
	var e: Array = c.event_defs.filter(func(x): return x.get("effects", []) != null and x.get("effects", []).any(func(k): return k.has("storm")))
	_check(e.size() == (2 if c.variant == "" else 0), "역사 속 태풍 %d" % e.size())
	for x in e:
		for k in x["effects"]:
			if k.has("storm"):
				_check(k["storm"]["at"].all(func(i): return i in c.open_cities()), "태풍의 도시 " + x["id"])

func _initialize() -> void:
	_run.call_deferred()

## 자동 플레이: 결재마다 할 만한 일을 하나 고른다. careful이면 빚을 한도의 절반까지만 쓴다.
func _play_turn(c, careful: bool) -> void:
	var f = c.firm()
	for id in c.businesses(f).slice(2):
		if not f["head"].has(id):
			var free = c.staff(c.me).filter(func(p): return p["id"] != f["chair"] and c.job(p) == "")
			if free.is_empty() and c.act_hire()["ok"]:
				free = c.staff(c.me).filter(func(p): return p["id"] != f["chair"] and c.job(p) == "")
			if not free.is_empty():
				c.act_head(id, free[0]["id"])
	for p in c.singles(c.me).slice(0, 1):
		c.act_marry(p["id"], c._pick(c.matches(p["id"])))
	if f["heir"] == "" and not c.heirs(f).is_empty():
		c.act_heir(c.heirs(f)[0]["id"])
	f["rd"] = 2
	# 놀리는 설비가 있으면 가장 작은 공장을 판다
	for id in c.businesses(f):
		var mine: Array = f["plants"].filter(func(p): return p["ind"] == id and p["at"] <= c.t - 2)
		if mine.size() > 1 and f["sales"].get(id, 0.0) < c.cap(f, id) * 0.6:
			mine.sort_custom(func(x, y): return x["cap"] < y["cap"])
			c.act_sell(mine[0]["city"], id)
	while c.ap > 0:
		var room: float = f["cash"] + maxf(0, c.limit(f) * (0.35 if careful else 0.8) - c.debt(f))
		var best := ""
		var bv := 0.0
		for d in c.open_inds():
			var id: String = d["id"]
			if d.get("license", false) and not f["lic"].get(id, false):
				if f["infl"] > 25 and c.ap > 1 and f["cash"] > c.scale() * 2:
					c.act_license(id, not careful)
				continue
			if f["plants"].any(func(p): return p["ind"] == id and p["at"] > c.t):
				continue
			var full: float = f["sales"].get(id, 0.0) / c.cap(f, id) if c.cap(f, id) > 0 else 0.8
			var v: float = (c.margin(f, id) * full - 0.05) / d["k"]
			if c.cap(f, id) <= 0 and c.businesses(f).size() >= (5 if careful else 8):
				continue
			if full > (0.9 if c.cap(f, id) > 0 else 0.75) and v > maxf(bv, c.rate() / 8.0) and c.unit_cost(id) < room:
				best = id
				bv = v
		if c.ap > 0 and best != "":
			_check(c.act_build(c._ai_city(f, best), best, clampi(int(room / c.unit_cost(best) / 2), 1, 3))["ok"], "설비 짓기 %s" % best)
		elif c.ap > 0:
			if f["cash"] < c.scale() * 4 and c.year_profit(f) < c.scale() * 6:
				break   # 살림이 빠듯하면 남은 결재는 쓰지 않는다
			var r: Dictionary = c._pick([c.act_network, c.act_network_gov, c.act_ad, c.act_clean, c.act_policy_loan]).call()
			if not r["ok"] and c.ap > 0:
				c.ap -= 1
	if f["cash"] > c.scale() * 3:
		c.act_repay(f["cash"] * 0.5)

func _run() -> void:
	var data = root.get_node("GameData")
	if OS.get_cmdline_user_args().size() > 1:   # 둘째 값: 가상 역사 (goguryeo)
		data.variant = OS.get_cmdline_user_args()[1]
	data.load_era("contemporary")
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_corp_test.save"
	_check(Corp.josa("벽파이(가) 청람을(를) 서울(으)로 우람과(와)") == "벽파가 청람을 서울로 우람과", "조사 " + Corp.josa("벽파이(가) 청람을(를) 서울(으)로 우람과(와)"))
	var games := 6
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		games = int(args[0])
	# 자료
	var c0 = Corp.new()
	var cities: Array = c0.open_cities()
	var ids: Array = c0.inds.map(func(i): return i["id"])
	for e in c0.estates:
		_check(e["city"] in cities, "단지 도시 " + e["city"])
		for i in e["inds"]:
			_check(i in ids, "단지 업종 " + i)
	for r in Corp._read("corp.json")["rivals"] + data.variant_data.get("corp", {}).get("rivals", []):
		_check(r.get("home", "seoul") in cities and r.get("start", "food") in ids, "경쟁 기업 " + r["id"])
		for i in r.get("likes", []):
			_check(i in ids, "좋아하는 업종 " + i)
	for e in c0.event_defs:
		_check(int(e["year"]) >= 1953 and int(e["year"]) <= 2100, "사건 해 " + e["id"])
	# 끝까지
	for n in games:
		var c = Corp.new()
		var org: Dictionary = Corp.origins()[n % 4]
		c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": org["id"], "city": org["city"]}, 100 + n)
		var marks: Array = []
		var asked := {}
		while c.over == "":
			while not c.prompts.is_empty():
				var p: Dictionary = c.prompts[0]
				asked[p["kind"]] = asked.get(p["kind"], 0) + 1
				_check(p["options"].size() >= 1, "고를 것 없음 " + p["kind"])
				c.resolve(c.rng.randi() % p["options"].size())
			if c.over != "":
				break
			_play_turn(c, n % 2 == 0)
			while not c.prompts.is_empty():
				c.resolve(0)
			if c.season() == 0 and c.year() in [1960, 1970, 1980, 1990, 1997, 1999]:
				marks.append("%d: %s %d위" % [c.year(), Corp.money(c.value(c.firm())), c.rank("me")])
			c.end_turn()
			for id in c.market:
				var sum := 0.0
				for k in c.market[id]["share"]:
					sum += c.market[id]["share"][k]
				_check(sum <= 1.0001, "%s 몫의 합 %.2f" % [id, sum])
			for f in c.alive_firms():
				_check(is_finite(f["cash"]) and f["cash"] >= -0.01, "%s 자금 %f" % [f["id"], f["cash"]])
				_check(c.people.has(f["chair"]) and c.person(f["chair"])["alive"] or not c.prompts.is_empty() or c.over != "", "%s 회장 없음 %d" % [f["id"], c.year()])
		_overlap(c)
		var r: Dictionary = c.result()
		print("%s %s %s 끝 %s: %s | %s" % [org["name"], "조심" if n % 2 == 0 else "공격", c.date_str(), c.over, r, marks])
		print("   ", c.ranking().map(func(f): return "%s %s(%s)" % [f["name"], Corp.money(c.value(f)), ",".join(c.businesses(f))]))
		print("   물음 ", asked)
	# 추진: 높은 회장이 같은 공장을 싸게 짓는다
	var d = Corp.new()
	d.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	var paid: Array = []
	for v in [50, 80, 95]:
		d.person(d.firm()["chair"])["s"][1] = v
		d.firm()["cash"] = 100.0
		d.act_build("daegu", "textile", 1)
		paid.append(100.0 - d.firm()["cash"])
	_check(is_equal_approx(paid[1] / paid[0], 0.9) and is_equal_approx(paid[2] / paid[0], 0.85), "추진이 깎는 공장 값 %s" % [paid])
	# 저장
	var a = Corp.new()
	a.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	_check(a.save_game(), "저장")
	var b = Corp.new()
	_check(b.load_game() and b.firms == a.firms and b.people == a.people and b.t == a.t, "불러오기")
	_faces(a, b)
	_systems()
	print("한 기업의 같은 성별 가족과 직원 최대 %d명" % most)
	_births()
	print("CORP_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
