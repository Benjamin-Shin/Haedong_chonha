extends Node
## 진행 중인 게임 상태와 규칙. 화면과 분리되어 있어서 테스트 스크립트에서도 그대로 돌릴 수 있다.

signal changed
signal log_added(text: String, kind: String)

const SEASONS := ["봄", "여름", "가을", "겨울"]
const UPKEEP_DIV := 60.0   # 병사 60명이 한 계절에 군량 1을 먹는다
const DEV := {
	"agri": {"label": "농업", "cost": 80, "stat": 3},
	"comm": {"label": "상업", "cost": 80, "stat": 3},
	"def": {"label": "성벽", "cost": 100, "stat": 0},
}

var t = 0
var start_year = 551
var player = ""
var facs: Dictionary = {}
var cities: Dictionary = {}
var people: Dictionary = {}
var rel: Dictionary = {}
var ally: Dictionary = {}
var log_lines: Array = []
var chron: Array = []
var over = false
var unified = ""
var dip_used = false
var pending_choices: Array = []   # 플레이어가 골라야 하는 분기점
var reports: Array = []           # AI 턴에 일어난, 플레이어가 볼 전투 결과
var fired: Dictionary = {}        # 이미 처리한 분기점·사건 id
var stories: Array = []           # 화면에 보여 줄 사건 설명 장면 (story()가 채운다)
var outcomes: Dictionary = {}     # 특수 국면 결과: 사건 id -> "repelled" | "pushed" | "conquered" | "none"
var phases: Array = []            # 진행 중인 특수 국면 (원정 등)


# ───────────── 시작 ─────────────
func new_game(faction_id: String) -> void:
	GameData.load_era()
	start_year = int(GameData.era["start_year"])
	t = 0
	player = faction_id
	over = false
	unified = ""
	dip_used = false
	log_lines.clear(); chron.clear(); pending_choices.clear(); reports.clear(); fired.clear()
	stories.clear(); outcomes.clear(); phases.clear()
	facs.clear(); cities.clear(); people.clear(); rel.clear(); ally.clear()
	for f in GameData.factions:
		facs[f["id"]] = {"id": f["id"], "name": f["name"], "gold": int(f["gold"]), "food": int(f["food"]),
			"alive": true, "ruler": "", "cap": f["capital"]}
	for c in GameData.map["cities"]:
		cities[c["id"]] = {"id": c["id"], "name": c["name"], "f": c["owner"], "pop": int(c["pop"]),
			"agri": int(c["agri"]), "comm": int(c["comm"]), "def": int(c["def"]), "tr": int(c["troops"]),
			"train": 55, "loy": 70, "used": 0}
	for p in GameData.people:
		var s: Dictionary = p["stats"]
		var g = {"id": p["id"], "name": p["name"], "f": p["faction"], "home": p["home"], "c": p["home"],
			"s": [int(s["lead"]), int(s["war"]), int(s["int"]), int(s["pol"]), int(s["cha"])],
			"a": int(p["appear"]), "d": int(p["death"]), "royal": p["royal"], "unnamed": p["unnamed"],
			"gender": p["gender"], "clan": p["clan"], "father": p["father"],
			"bd": p["historical_violent_death"], "bio": p["bio"], "loy": 100 if p["royal"] else 85,
			"st": "act" if int(p["appear"]) <= start_year else "wait"}
		people[g["id"]] = g
		if p["ruler"]:
			facs[g["f"]]["ruler"] = g["id"]
	for f in facs:
		if cities_of(f).is_empty():
			facs[f]["alive"] = false
	for r in GameData.relations:
		set_rel(r["a"], r["b"], r["value"])
		if r["allied"]:
			ally[key(r["a"], r["b"])] = true
	add_log("%d년 봄, %s의 역사가 시작되었다." % [start_year, fname(player)], "good")
	add_chron("%s의 이야기가 시작되다. 군주 %s." % [fname(player), ruler_name(player)], "turn")
	story("intro")
	changed.emit()


# ───────────── 조회 ─────────────
func key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a

func get_rel(a: String, b: String) -> int:
	return rel.get(key(a, b), 0)

func set_rel(a: String, b: String, v: float) -> void:
	rel[key(a, b)] = clampi(roundi(v), -100, 100)

func allied(a: String, b: String) -> bool:
	return ally.has(key(a, b))

func year() -> int:
	return start_year + t / 4

func season() -> int:
	return t % 4

func date_str() -> String:
	return "%d년 %s" % [year(), SEASONS[season()]]

func fname(f: String) -> String:
	return facs[f]["name"]

func color_of(f: String) -> Color:
	return Color(GameData.faction_def(f)["color"])

func cities_of(f: String) -> Array:
	return cities.values().filter(func(c): return c["f"] == f)

func gens_in(cid: String, f: String = "") -> Array:
	return people.values().filter(func(g): return g["st"] == "act" and g["c"] == cid and (f == "" or g["f"] == f))

func free_in(cid: String) -> Array:
	return people.values().filter(func(g): return g["st"] == "free" and g["c"] == cid)

func gens_of(f: String) -> Array:
	return people.values().filter(func(g): return g["st"] == "act" and g["f"] == f)

func ruler_name(f: String) -> String:
	var r: String = facs[f]["ruler"]
	return people[r]["name"] if r != "" else fname(f) + " 수장"

func max_act(c: Dictionary) -> int:
	return clampi(gens_in(c["id"], c["f"]).size(), 1, 3)

func best(cid: String, f: String, k: int) -> int:
	var gs = gens_in(cid, f)
	if gs.is_empty():
		return 40
	var m = 0
	for g in gs:
		m = maxi(m, g["s"][k])
	return m

func best_gen(cid: String, f: String) -> String:
	var gs = gens_in(cid, f)
	if gs.is_empty():
		return ""
	gs.sort_custom(func(a, b): return a["s"][0] * 1.2 + a["s"][1] > b["s"][0] * 1.2 + b["s"][1])
	return gs[0]["id"]

func total_troops(f: String) -> int:
	var s = 0
	for c in cities_of(f):
		s += c["tr"]
	return s

func capital(f: String) -> String:
	var F: Dictionary = facs[f]
	if cities.has(F["cap"]) and cities[F["cap"]]["f"] == f:
		return F["cap"]
	var cs = cities_of(f)
	cs.sort_custom(func(a, b): return a["pop"] > b["pop"])
	F["cap"] = cs[0]["id"] if not cs.is_empty() else ""
	return F["cap"]

func neighbors(cid: String) -> Array:
	return GameData.adj[cid].map(func(id): return cities[id])

func add_log(text: String, kind: String = "") -> void:
	log_lines.append({"d": date_str(), "t": text, "k": kind})
	if log_lines.size() > 200:
		log_lines.pop_front()
	log_added.emit(text, kind)

func add_chron(text: String, kind: String = "") -> void:
	chron.append({"d": date_str(), "t": text, "k": kind})


# ───────────── 내정 명령 ─────────────
func cmd_dev(c: Dictionary, k: String) -> String:
	var F: Dictionary = facs[c["f"]]
	var d: Dictionary = DEV[k]
	if F["gold"] < d["cost"] or c[k] >= 999:
		return ""
	F["gold"] -= d["cost"]
	var inc = roundi(8 + best(c["id"], c["f"], d["stat"]) * 0.22 + randf() * 8)
	c[k] = mini(999, c[k] + inc)
	c["loy"] = mini(100, c["loy"] + 1)
	c["used"] += 1
	return "%s %s +%d" % [c["name"], d["label"], inc]

func cmd_relief(c: Dictionary) -> String:
	var F: Dictionary = facs[c["f"]]
	if F["food"] < 500 or c["loy"] >= 100:
		return ""
	F["food"] -= 500
	var inc = roundi(5 + best(c["id"], c["f"], 4) / 12.0 + randf() * 3)
	c["loy"] = mini(100, c["loy"] + inc)
	c["used"] += 1
	return "%s 민심 +%d" % [c["name"], inc]

func cmd_train(c: Dictionary) -> String:
	if c["train"] >= 100:
		return ""
	var inc = roundi(8 + best(c["id"], c["f"], 0) * 0.12 + randf() * 4)
	c["train"] = mini(100, c["train"] + inc)
	c["used"] += 1
	return "%s 훈련 +%d" % [c["name"], inc]

func recruit_max(c: Dictionary) -> int:
	return maxi(0, mini(mini(int(c["pop"] * 0.15 / 1000) * 1000, int(facs[c["f"]]["gold"] / 100) * 1000), 10000))

func cmd_recruit(c: Dictionary, n: int) -> String:
	n = mini(n, recruit_max(c))
	if n < 1000:
		return ""
	facs[c["f"]]["gold"] -= n / 10
	c["pop"] -= n
	c["train"] = roundi((c["train"] * c["tr"] + 25 * n) / float(c["tr"] + n))
	c["tr"] += n
	c["loy"] = maxi(0, c["loy"] - roundi(n / 1000.0 * 1.5))
	c["used"] += 1
	return "%s 징병 %d명" % [c["name"], n]

func cmd_move(src: Dictionary, dst: Dictionary, n: int, gids: Array) -> String:
	n = mini(n, src["tr"])
	src["tr"] -= n
	if dst["tr"] + n > 0:
		dst["train"] = roundi((dst["train"] * dst["tr"] + src["train"] * n) / float(dst["tr"] + n))
	dst["tr"] += n
	for id in gids:
		people[id]["c"] = dst["id"]
	src["used"] += 1
	return "%s → %s 이동 (병력 %d)" % [src["name"], dst["name"], n]

func recruit_chance(f: String, g: Dictionary) -> int:
	var r: String = facs[f]["ruler"]
	var cha: int = people[r]["s"][4] if r != "" else 50
	return clampi(roundi(35 + (cha - 50) * 0.8 + (100 - g["loy"]) * 0.3), 5, 95)

func cmd_hire(c: Dictionary, gid: String) -> String:
	var g: Dictionary = people[gid]
	c["used"] += 1
	if randf() * 100 < recruit_chance(c["f"], g):
		g["st"] = "act"; g["f"] = c["f"]; g["loy"] = 75
		return "%s이(가) 출사했다!" % g["name"]
	return "%s이(가) 거절했다." % g["name"]


# ───────────── 전쟁 ─────────────
## 공격을 처리하고 결과를 돌려준다. 플레이어가 공격한 경우 포로는 result["captives"]에 담겨
## 화면에서 처분(resolve_captive)을 고른다.
func attack(src: Dictionary, tgt: Dictionary, gid: String, n: int) -> Dictionary:
	var af: String = src["f"]
	var df: String = tgt["f"]
	src["used"] += 1
	src["tr"] -= n
	facs[af]["food"] = maxi(0, facs[af]["food"] - roundi(n / 20.0))
	if allied(af, df):
		ally.erase(key(af, df))
		add_log("%s가 %s와의 동맹을 깨뜨렸다!" % [fname(af), fname(df)], "bad")
		add_chron("%s, %s와의 동맹을 깨다." % [fname(af), fname(df)], "fork")
	set_rel(af, df, get_rel(af, df) - 20)
	var A = {"g": gid, "tr": n, "train": src["train"]}
	var D = {"g": best_gen(tgt["id"], df), "tr": tgt["tr"], "train": tgt["train"], "def": tgt["def"]}
	var res = Battle.fight(self, A, D)
	res["src"] = src["id"]; res["tgt"] = tgt["id"]; res["af"] = af; res["df"] = df
	res["A"] = A; res["D"] = D; res["captives"] = []
	if res["duel"] != null and res["duel"]["kill"]:
		kill_gen(res["duel"]["lose"], "일기토에서 전사했다")
	var g2 = gid if gid != "" and people[gid]["st"] == "act" else ""
	if res["win"]:
		var was_cap: bool = facs[df]["cap"] == tgt["id"]
		tgt["tr"] = roundi(res["at"]); tgt["def"] = roundi(res["def"]); tgt["f"] = af
		tgt["train"] = src["train"]; tgt["loy"] = maxi(25, tgt["loy"] - 20); tgt["used"] = 9
		if g2 != "":
			people[g2]["c"] = tgt["id"]
		add_log("%s가 %s의 %s을(를) 점령했다." % [fname(af), fname(df), tgt["name"]], "good" if af == player else ("bad" if df == player else ""))
		if af == player or df == player or was_cap:
			add_chron("%s, %s의 %s%s을 함락하다." % [fname(af), fname(df), tgt["name"], "(도읍)" if was_cap else ""], "")
		res["captives"] = _take_captives(tgt, af, df)
		capital(df)
		check_dead(df, af)
		check_unify()
	else:
		tgt["tr"] = roundi(res["dt"]); tgt["def"] = roundi(res["def"])
		src["tr"] += roundi(res["at"])
		add_log("%s의 %s 공격이 실패했다." % [fname(af), tgt["name"]], "good" if df == player else ("bad" if af == player else ""))
	if (af == player or df == player) and af != player:
		reports.append(res)
	changed.emit()
	return res

func _take_captives(city: Dictionary, af: String, df: String) -> Array:
	var caught: Array = []
	for g in gens_in(city["id"], df):
		var escape_to = neighbors(city["id"]).filter(func(c): return c["f"] == df)
		var is_ruler: bool = facs[df]["ruler"] == g["id"]
		if not escape_to.is_empty() and randf() * 100 < 45 + g["s"][2] / 3.0 + (20 if is_ruler else 0):
			var to: Dictionary = escape_to.pick_random()
			g["c"] = to["id"]
			add_log("%s은(는) %s(으)로 달아났다." % [g["name"], to["name"]])
			continue
		if af == player:
			g["st"] = "captive"
			caught.append(g["id"])
		elif not is_ruler and randf() < 0.3:
			g["f"] = af; g["loy"] = 60
			add_log("%s이(가) %s에 등용되었다." % [g["name"], fname(af)], "bad" if df == player else "")
		else:
			release(g, df)
	return caught

## 플레이어가 잡은 포로 처분: "hire" | "free" | "kill". 결과 문구를 돌려준다.
func resolve_captive(gid: String, df: String, action: String) -> String:
	var g: Dictionary = people[gid]
	g["st"] = "act"
	match action:
		"hire":
			if randf() * 100 < recruit_chance(player, g):
				g["f"] = player; g["loy"] = 65
				return "%s이(가) 우리 편이 되었다." % g["name"]
			release(g, df)
			return "%s이(가) 등용을 거절해 돌려보냈다." % g["name"]
		"kill":
			kill_gen(gid, "처형되었다")
			set_rel(player, df, get_rel(player, df) - 15)
			return "%s을(를) 처형했다." % g["name"]
		_:
			release(g, df)
			set_rel(player, df, get_rel(player, df) + 8)
			return "%s을(를) 풀어 주었다." % g["name"]

func release(g: Dictionary, df: String) -> void:
	var cap = capital(df) if facs[df]["alive"] else ""
	if cap != "":
		g["c"] = cap
		g["st"] = "act"
	else:
		g["st"] = "free"

func kill_gen(gid: String, why: String) -> void:
	var g: Dictionary = people[gid]
	if g["st"] == "dead":
		return
	var f: String = g["f"]
	var was_ruler: bool = g["st"] == "act" and facs[f]["ruler"] == gid
	g["st"] = "dead"
	add_log("%s, %s." % [g["name"], why], "bad" if f == player else "")
	if was_ruler:
		add_chron("%s의 군주 %s, %s." % [fname(f), g["name"], why], "fork")
		succeed(f)

func succeed(f: String) -> void:
	var gs = gens_of(f)
	var royals = gs.filter(func(g): return g["royal"])
	var n = null
	if not royals.is_empty():
		royals.sort_custom(func(a, b): return a["a"] < b["a"])
		n = royals[0]
	elif not gs.is_empty():
		gs.sort_custom(func(a, b): return a["s"][4] + a["s"][3] > b["s"][4] + b["s"][3])
		n = gs[0]
	facs[f]["ruler"] = n["id"] if n != null else ""
	if n != null:
		n["loy"] = 100
		add_log("%s이(가) %s의 새 군주가 되었다." % [n["name"], fname(f)], "good" if f == player else "")
		add_chron("%s, %s의 군주가 되다." % [n["name"], fname(f)])

func check_dead(f: String, by: String = "") -> void:
	if not facs[f]["alive"] or not cities_of(f).is_empty():
		return
	story("fall", {"f": f, "name": fname(f), "by": fname(by) if by != "" else "적"})
	facs[f]["alive"] = false
	facs[f]["ruler"] = ""
	for g in gens_of(f):
		g["st"] = "free"
	for k in ally.keys():
		if f in k.split("|"):
			ally.erase(k)
	add_log("%s가 멸망했다." % fname(f), "bad")
	add_chron("%s 멸망." % fname(f), "fork")
	if f == player:
		over = true

func check_unify() -> void:
	if unified != "":
		return
	var pen: Array = GameData.map["peninsula"]
	var o: String = cities[pen[0]]["f"]
	for id in pen:
		if cities[id]["f"] != o:
			return
	unified = o
	add_chron("%s, 한반도를 하나로 통일하다. 새로운 시대가 열리다." % fname(o), "turn")


# ───────────── 외교 ─────────────
func diplomacy(f: String, action: String) -> String:
	if dip_used:
		return "이번 계절에는 이미 외교를 했다."
	for ph in phases:
		if ph["target"] == player and ph["attacker"] == f:
			return "%s 중에는 %s와 외교를 할 수 없다." % [ph["name"], fname(f)]
	var me = player
	var F: Dictionary = facs[me]
	var cha: int = people[F["ruler"]]["s"][4] if F["ruler"] != "" else 50
	var msg = ""
	match action:
		"gift":
			if F["gold"] < 200:
				return "금이 부족하다."
			F["gold"] -= 200
			var inc = roundi(8 + cha / 8.0 + randf() * 6)
			set_rel(me, f, get_rel(me, f) + inc)
			msg = "%s에 예물을 보냈다. 관계 +%d" % [fname(f), inc]
		"ally":
			var p = clampf((get_rel(me, f) - 30) * 1.6 + cha / 5.0, 0, 95)
			if randf() * 100 < p:
				ally[key(me, f)] = true
				msg = "%s와 동맹을 맺었다!" % fname(f)
				add_chron("%s, %s와 동맹을 맺다." % [fname(me), fname(f)])
			else:
				set_rel(me, f, get_rel(me, f) - 3)
				msg = "%s가 동맹 제안을 거절했다. (성공률 %d%%)" % [fname(f), roundi(p)]
		"break":
			ally.erase(key(me, f))
			set_rel(me, f, get_rel(me, f) - 30)
			msg = "%s와의 동맹을 파기했다." % fname(f)
			add_chron(msg, "fork")
		"surrender":
			var ratio = total_troops(me) / maxf(1.0, total_troops(f))
			var p = clampf((ratio - 3) * 12 + get_rel(me, f) / 3.0 + cha / 10.0 - cities_of(f).size() * 6, 0, 90)
			if randf() * 100 < p:
				for c in cities_of(f):
					c["f"] = me
				for g in gens_of(f):
					g["f"] = me; g["loy"] = 60
				facs[f]["alive"] = false
				facs[f]["ruler"] = ""
				msg = "%s가 항복해 우리 땅이 되었다!" % fname(f)
				add_chron("%s, %s에 항복하다." % [fname(f), fname(me)], "turn")
				check_unify()
			else:
				set_rel(me, f, get_rel(me, f) - 10)
				msg = "%s가 항복 권고를 거절했다. (성공률 %d%%)" % [fname(f), roundi(p)]
	dip_used = true
	add_log(msg, "info")
	changed.emit()
	return msg


# ───────────── 턴 진행 ─────────────
## AI 행동 → 계절 진행 → 경제 → 인물 등장·사망 → 분기점·강제 사건.
## 플레이어가 골라야 할 분기점은 pending_choices에 쌓인다.
func end_turn() -> void:
	if over:
		return
	reports.clear()
	var order = GameData.faction_ids().filter(func(f): return f != player)
	order.shuffle()
	for f in order:
		AI.run(self, f)
	_run_phases()
	if over:
		changed.emit()
		return
	t += 1
	_economy()
	_drift_relations()
	dip_used = false
	if season() == 0:
		_yearly()
		_checkpoints()
	_run_forks()
	_run_forced_events()
	if randf() < 0.12:
		_random_event()
	add_log("── %s ──" % date_str(), "good")
	changed.emit()

func _economy() -> void:
	for c in cities.values():
		var F: Dictionary = facs[c["f"]]
		var lf: float = 0.5 + c["loy"] / 200.0
		F["gold"] += roundi(c["comm"] * 0.22 * lf)
		if season() == 2:
			F["food"] += roundi(c["agri"] * 5 * lf)
		F["food"] -= roundi(c["tr"] / UPKEEP_DIV)
		c["pop"] = roundi(c["pop"] * (1.0 + 0.004 * c["loy"] / 100.0))
		c["used"] = 0
		if c["loy"] < 50: c["loy"] += 1
		if c["loy"] > 80: c["loy"] -= 1
	for f in facs:
		var F: Dictionary = facs[f]
		if F["food"] < 0:
			F["food"] = 0
			for c in cities_of(f):
				c["tr"] = roundi(c["tr"] * 0.9)
				c["loy"] = maxi(0, c["loy"] - 5)
			if f == player:
				add_log("군량이 바닥나 병사들이 흩어지고 있다!", "bad")

func _drift_relations() -> void:
	var ids = GameData.faction_ids()
	for a in ids:
		for b in ids:
			if a >= b or not facs[a]["alive"] or not facs[b]["alive"]:
				continue
			var border = cities_of(a).any(func(c): return GameData.adj[c["id"]].any(func(id): return cities[id]["f"] == b))
			var r = get_rel(a, b)
			if allied(a, b):
				r += 1
			elif border:
				r -= 1 if randf() < 0.5 else 0
			else:
				r += 1 if r < 0 else (-1 if r > 0 else 0)
			set_rel(a, b, r)
			var ai_pair = a != player and b != player
			if ai_pair and allied(a, b) and r < 15 and randf() < 0.3:
				ally.erase(key(a, b))
				add_log("%s와 %s의 동맹이 끊어졌다." % [fname(a), fname(b)])
			elif ai_pair and not allied(a, b) and r >= 65 and randf() < 0.2:
				ally[key(a, b)] = true
				add_log("%s와 %s가 동맹을 맺었다." % [fname(a), fname(b)], "info")

func _yearly() -> void:
	var y = year()
	for g in people.values():
		if g["st"] == "wait" and g["a"] <= y:
			if facs[g["f"]]["alive"]:
				g["st"] = "act"
				g["c"] = g["home"] if cities[g["home"]]["f"] == g["f"] else capital(g["f"])
				add_log("%s이(가) %s에 출사했다." % [g["name"], fname(g["f"])], "good" if g["f"] == player else "")
			else:
				g["st"] = "free"
				g["c"] = g["home"]
				add_log("%s이(가) %s에 재야로 나타났다." % [g["name"], cities[g["home"]]["name"]])
		if (g["st"] == "act" or g["st"] == "free") and y >= g["d"]:
			kill_gen(g["id"], "세상을 떠났다")
		if g["st"] == "act" and g["bd"] != null and int(g["bd"]) == y - 1:
			add_chron("실제 역사에서 %s은(는) %d년에 죽었다. 이 세계의 %s은(는) 살아 있다." % [g["name"], int(g["bd"]), g["name"]], "fork")
	for f in facs:
		if facs[f]["alive"] and facs[f]["ruler"] == "":
			succeed(f)
	_hinterland()


## 지도 밖 본국을 둔 세력(중원 왕조, 돌궐)은 해마다 본국에서 병력과 물자가 온다.
## 지도에 보이는 성은 국경 일부일 뿐이라서, 이게 없으면 몇 년 만에 허무하게 사라진다.
func _hinterland() -> void:
	for f in facs:
		if not facs[f]["alive"] or f == player:
			continue
		var steps: Array = GameData.faction_def(f).get("hinterland", [])
		var cur = {}
		for h in steps:
			if year() >= int(h["from"]):
				cur = h
		if cur.is_empty() or int(cur["troops"]) <= 0:
			continue
		# 본국 지원은 국경 방어용이다. 지도 위 영토가 시작 때보다 3성 넘게 늘면 끊긴다.
		var start_n = GameData.map["cities"].filter(func(c): return c["owner"] == f).size()
		if cities_of(f).size() > start_n + 3:
			continue
		facs[f]["gold"] += int(cur["gold"])
		facs[f]["food"] += int(cur["food"])
		var mine: Array = cities_of(f)
		var front: Array = mine.filter(func(c): return neighbors(c["id"]).any(func(o): return o["f"] != f))
		if front.is_empty():
			front = mine
		front.sort_custom(func(a, b): return a["tr"] < b["tr"])
		# 본국 병력은 국경을 지킬 만큼만 채워 준다 (cap까지). 원정군은 따로 특수 국면에서 다룬다.
		var room = int(cur.get("cap", 20000)) - int(front[0]["tr"])
		if room > 0:
			front[0]["tr"] += mini(room, int(cur["troops"]))

func _checkpoints() -> void:
	for cp in GameData.forks.get("checkpoints", []):
		if int(cp["year"]) != year():
			continue
		var cond: PackedStringArray = cp["text_if"].split(":")
		var hit = false
		match cond[0]:
			"alive": hit = facs[cond[1]]["alive"]
			"owner_not": hit = cities[cond[1]]["f"] != cond[2]
		if hit:
			var text: String = cp["text"]
			for id in cities:
				text = text.replace("{owner:%s}" % id, fname(cities[id]["f"]))
			add_chron(text, "fork")

# ───────────── 분기점 ─────────────
func _run_forks() -> void:
	for fk in GameData.forks.get("forks", []):
		if fired.has(fk["id"]) or int(fk["year"]) != year() or int(fk["season"]) != season():
			continue
		fired[fk["id"]] = true
		if not _fork_open(fk):
			add_chron("분기점 '%s'의 조건이 사라져 일어나지 않았다." % fk["history"]["label"], "fork")
			continue
		if fk["chooser"] == player:
			if fk.has("script"):
				story(fk["script"])
			pending_choices.append(fk)
		else:
			var opt = fk["history"] if randf() < float(fk["ai_history_chance"]) else fk["alts"][0]
			_apply_fork(fk, opt, opt == fk["history"])

func _fork_open(fk: Dictionary) -> bool:
	var req: Dictionary = fk.get("requires", {})
	for f in req.get("faction_alive", []):
		if not facs[f]["alive"]:
			return false
	if req.has("allied") and not allied(req["allied"][0], req["allied"][1]):
		return false
	if req.has("person_in"):
		var g: Dictionary = people[req["person_in"]["person"]]
		if g["st"] != "act" or g["f"] != req["person_in"]["faction"]:
			return false
	return true

## 플레이어가 고른 분기점 처리. option_index 0 = 역사대로, 1 이상 = 비틀기.
func resolve_fork(fk: Dictionary, option_index: int) -> void:
	pending_choices.erase(fk)
	var opt = fk["history"] if option_index == 0 else fk["alts"][option_index - 1]
	_apply_fork(fk, opt, option_index == 0)
	changed.emit()

func _apply_fork(fk: Dictionary, opt: Dictionary, historical: bool) -> void:
	for e in opt["effects"]:
		match e["type"]:
			"move_people":
				for id in e["people"]:
					var g: Dictionary = people[id]
					if g["st"] == "act":
						g["f"] = e["to"]
						g["c"] = capital(e["to"])
			"break_alliance":
				ally.erase(key(e["a"], e["b"]))
			"relation":
				if e.has("set"):
					set_rel(e["a"], e["b"], e["set"])
				else:
					set_rel(e["a"], e["b"], get_rel(e["a"], e["b"]) + e["add"])
	add_chron(opt["chron"] + ("" if historical else " 실제 역사와 다른 길."), "" if historical else "fork")
	add_log(opt["chron"], "info")
	story(fk["id"] + "_result", {"outcome": "history" if historical else "alt"})

func _run_forced_events() -> void:
	for ev in GameData.forced_events:
		if fired.has(ev["id"]):
			continue
		if ev.get("check", "") == "every_spring":
			if season() == 0 and _spawn_ready(ev):
				fired[ev["id"]] = true
				spawn_faction(ev)
			continue
		if int(ev["year"]) != year() or int(ev["season"]) != season():
			continue
		fired[ev["id"]] = true
		match ev["type"]:
			"rename_faction":
				var f: String = ev["faction"]
				if not facs[f]["alive"]:
					continue
				var old: String = fname(f)
				facs[f]["name"] = ev["name"]
				var r: Dictionary = people[ev["ruler"]]
				if r["st"] == "act" and r["f"] == f:
					facs[f]["ruler"] = ev["ruler"]
				add_log("%s가 무너지고 %s" % [old, ev["chron"]], "info")
				add_chron("중원의 %s가 무너지고 %s" % [old, ev["chron"]])
				if ev.has("script"):
					story(ev["script"])
			"story":
				story(ev["script"])
			"special_phase":
				if ev["phase"] == "invasion":
					start_invasion(ev)

func _spawn_ready(ev: Dictionary) -> bool:
	var w: Dictionary = ev["when"]
	if w.has("year_min") and year() < int(w["year_min"]):
		return false
	if w.has("faction_dead") and facs[w["faction_dead"]]["alive"]:
		return false
	return true

## 역사를 강제하는 세력 생성 (예: 고구려가 무너지면 발해). 플레이어 도읍은 빼앗지 않는다.
func spawn_faction(ev: Dictionary) -> void:
	var f: String = ev["faction"]
	var base = null
	for id in ev["cities_pref"]:
		var c: Dictionary = cities[id]
		if not (c["f"] == player and facs[player]["cap"] == id):
			base = c
			break
	if base == null:
		add_chron("%s를 세울 땅이 없어 일어나지 못했다." % fname(f), "fork")
		return
	var old: String = base["f"]
	base["f"] = f
	base["tr"] = maxi(base["tr"], int(ev["troops"]))
	base["loy"] = 80
	facs[f]["alive"] = true
	facs[f]["cap"] = base["id"]
	facs[f]["gold"] = int(GameData.faction_def(f)["gold"])
	facs[f]["food"] = int(GameData.faction_def(f)["food"])
	for g in people.values():
		if g["f"] == ev["absorb_free_people_of"] and (g["st"] == "free" or g["st"] == "wait"):
			g["f"] = f
			if g["st"] == "free":
				g["st"] = "act"
				g["c"] = base["id"]
	var founder: Dictionary = people.get(ev["founder"], {})
	if not founder.is_empty() and founder["st"] != "dead":
		founder["f"] = f
		founder["st"] = "act"
		founder["c"] = base["id"]
		facs[f]["ruler"] = founder["id"]
	else:
		succeed(f)
	capital(old)
	check_dead(old)
	add_log("%s 이(가) %s에서 일어났다." % [fname(f), base["name"]], "info")
	add_chron(ev["chron"] + " (%s)" % base["name"], "turn")
	if ev.has("script"):
		story(ev["script"])


# ───────────── 특수 국면: 원정 ─────────────
## 지도 밖에서 온 원정군이 여러 계절에 걸쳐 대상 세력의 국경 성을 친다 (수·당의 고구려 원정 등).
## 원정군은 공격 세력의 성 병력과 따로 움직이고, 계절마다 보급난·역병으로 줄어든다.
func start_invasion(ev: Dictionary) -> void:
	var a: String = ev["attacker"]
	var d: String = ev["target"]
	var sc: String = ev["script"]
	if not facs[a]["alive"] or not facs[d]["alive"] or _invasion_targets(a, d).is_empty():
		outcomes[ev["id"]] = "none"
		story(sc + "_none")
		return
	var gen = ""
	for id in ev["generals"]:
		if people.has(id) and people[id]["st"] == "act" and people[id]["f"] == a:
			gen = id
			break
	if gen == "":
		var best_lead = -1
		for g in gens_of(a):
			if g["s"][0] > best_lead:
				best_lead = g["s"][0]
				gen = g["id"]
	phases.append({"id": ev["id"], "name": ev["name"], "attacker": a, "target": d, "army": int(ev["army"]),
		"max": int(ev["army"]), "gen": gen, "waves": int(ev["waves"]), "attr": float(ev["attrition"]),
		"train": int(ev["train"]), "took": [], "script": sc})
	story(sc + "_start")
	add_chron("%s이 시작되다. 원정군 %d명." % [ev["name"], int(ev["army"])], "turn")
	add_log("%s! 원정군 %d명이 국경에 나타났다." % [ev["name"], int(ev["army"])], "bad" if d == player else "info")

## 원정군이 칠 수 있는 성: 공격 세력의 성과 맞닿은 대상 세력의 성.
func _invasion_targets(a: String, d: String) -> Array:
	return cities_of(d).filter(func(c): return neighbors(c["id"]).any(func(o): return o["f"] == a))

func _run_phases() -> void:
	for ph in phases.duplicate():
		var a: String = ph["attacker"]
		var d: String = ph["target"]
		if not facs[d]["alive"]:
			_end_phase(ph)
			continue
		var targets = _invasion_targets(a, d)
		if targets.is_empty() or not facs[a]["alive"]:
			_end_phase(ph)
			continue
		targets.sort_custom(func(x, y): return x["tr"] * (1000 + x["def"]) < y["tr"] * (1000 + y["def"]))
		var tgt: Dictionary = targets[0]
		var src: Dictionary = neighbors(tgt["id"]).filter(func(o): return o["f"] == a)[0]
		var gen: String = ph["gen"] if ph["gen"] != "" and people[ph["gen"]]["st"] == "act" else ""
		var A = {"g": gen, "tr": ph["army"], "train": ph["train"]}
		var D = {"g": best_gen(tgt["id"], d), "tr": tgt["tr"], "train": tgt["train"], "def": tgt["def"]}
		var res = Battle.fight(self, A, D)
		res["src"] = src["id"]; res["tgt"] = tgt["id"]; res["af"] = a; res["df"] = d
		res["A"] = A; res["D"] = D; res["captives"] = []
		if res["duel"] != null and res["duel"]["kill"]:
			kill_gen(res["duel"]["lose"], "일기토에서 전사했다")
		if res["win"]:
			var was_cap: bool = facs[d]["cap"] == tgt["id"]
			tgt["f"] = a; tgt["tr"] = roundi(res["at"] * 0.3); tgt["def"] = roundi(res["def"])
			tgt["train"] = ph["train"]; tgt["loy"] = maxi(25, tgt["loy"] - 20); tgt["used"] = 9
			ph["army"] = roundi(res["at"] * 0.7)
			ph["took"].append(tgt["name"])
			add_log("%s이 %s을(를) 함락했다." % [ph["name"], tgt["name"]], "bad" if d == player else "")
			add_chron("%s, %s의 %s%s을 함락하다." % [fname(a), fname(d), tgt["name"], "(도읍)" if was_cap else ""])
			_take_captives(tgt, a, d)
			capital(d)
			check_dead(d, a)
		else:
			tgt["tr"] = roundi(res["dt"]); tgt["def"] = roundi(res["def"])
			ph["army"] = roundi(res["at"])
			add_log("%s의 원정군이 %s에서 막혔다." % [fname(a), tgt["name"]], "good" if d == player else "")
		if d == player:
			reports.append(res)
		ph["army"] = roundi(ph["army"] * ph["attr"])
		ph["waves"] -= 1
		if ph["waves"] <= 0 or ph["army"] < ph["max"] * 0.12 or not facs[d]["alive"]:
			_end_phase(ph)

func _end_phase(ph: Dictionary) -> void:
	phases.erase(ph)
	var a: String = ph["attacker"]
	var d: String = ph["target"]
	var took: Array = ph["took"]
	var outcome = "conquered" if not facs[d]["alive"] else ("pushed" if took.size() >= 2 else "repelled")
	outcomes[ph["id"]] = outcome
	if outcome == "repelled" and facs[d]["alive"]:
		# 원정을 막아 낸 쪽은 버려진 군수품을 거두고 민심이 오른다. 실패한 쪽은 민심이 떨어진다.
		facs[d]["gold"] += 1000
		facs[d]["food"] += 8000
		for c in cities_of(d):
			c["loy"] = mini(100, c["loy"] + 10)
		for c in cities_of(a):
			c["loy"] = maxi(0, c["loy"] - 10)
		add_chron("%s이 실패로 끝나다." % ph["name"], "turn")
	else:
		add_chron("%s이 끝나다. %s을(를) 빼앗기다." % [ph["name"], ", ".join(took)], "turn")
	story(ph["script"] + "_end", {"outcome": outcome, "took": ", ".join(took) if not took.is_empty() else "성"})

func phase_of(f: String) -> Dictionary:
	for ph in phases:
		if ph["target"] == f:
			return ph
	return {}


# ───────────── 사건 설명 스크립트 ─────────────
## id에 맞는 스크립트 판본 중 조건이 맞는 첫 판본을 장면 목록으로 만들어 stories에 넣는다.
## ctx는 스크립트 조건과 본문 자리표시({took} 등)에 쓰는 값이다.
func story(id: String, ctx: Dictionary = {}) -> void:
	for v in GameData.scripts.get(id, []):
		if not _cond(v.get("when", {}), ctx):
			continue
		var lines: Array = []
		for l in v["lines"]:
			if not _cond(l.get("when", {}), ctx):
				continue
			var who: String = l.get("who", "narr")
			if who.begins_with("ruler:"):
				who = facs[who.substr(6)]["ruler"]
			var nm = ""
			var por = ""
			if who != "narr" and people.has(who):
				nm = people[who]["name"]
				por = portrait(who)
			lines.append({"name": nm, "portrait": por, "text": fill_text(l["text"], ctx)})
		if not lines.is_empty():
			# 삽화: 결말마다 다른 그림(events/<id>_<결말>.png)을 먼저 찾고, 없으면 events/<id>.png
			var art: Array = []
			if v.has("art"):
				art.append(v["art"])
			for key in ["outcome", "f"]:
				if ctx.has(key):
					art.append("%s_%s" % [id, ctx[key]])
			# 여러 결말이 한 장면을 같이 쓰면(예: pushed·conquered) 첫 결말 이름의 그림도 쓴다
			var vo = v.get("when", {}).get("ctx", {}).get("outcome", null)
			if vo is Array and not vo.is_empty():
				art.append("%s_%s" % [id, vo[0]])
			if id.ends_with("_none"):
				art.append("campaign_none")
			art.append(id)
			stories.append({"id": id, "art": art, "title": fill_text(v.get("title", ""), ctx), "date": date_str(), "lines": lines})
		return

## 스크립트 조건. 키를 여러 개 쓰면 모두 맞아야 한다.
func _cond(w: Dictionary, ctx: Dictionary) -> bool:
	for k in w:
		var v = w[k]
		match k:
			"player_is":
				if not player in v: return false
			"player_not":
				if player in v: return false
			"alive":
				for f in v:
					if not facs[f]["alive"]: return false
			"dead":
				for f in v:
					if facs[f]["alive"]: return false
			"person_in":
				for pid in v:
					var g: Dictionary = people.get(pid, {})
					if g.is_empty() or g["st"] != "act" or g["f"] != v[pid]: return false
			"person_gone":
				for pid in v:
					if people.has(pid) and (people[pid]["st"] == "act" or people[pid]["st"] == "wait"): return false
			"outcome":
				for eid in v:
					var want = v[eid]
					var got: String = outcomes.get(eid, "none")
					if (want is Array and not got in want) or (want is String and got != want): return false
			"ctx":
				for ck in v:
					var want = v[ck]
					var got = ctx.get(ck, "")
					if (want is Array and not got in want) or (not (want is Array) and got != want): return false
	return true

## 자리표시 바꾸기: {year} {player} {f:고구려id} {ruler:세력} {city:성} {owner:성} 그리고 ctx의 키.
func fill_text(text: String, ctx: Dictionary) -> String:
	var re = RegEx.new()
	re.compile("\\{(\\w+)(?::(\\w+))?\\}")
	var out = text
	for m in re.search_all(text):
		var k: String = m.get_string(1)
		var arg: String = m.get_string(2)
		var val = ""
		match k:
			"year": val = str(year())
			"player": val = fname(player)
			"f": val = fname(arg)
			"ruler": val = ruler_name(arg)
			"city": val = cities[arg]["name"]
			"owner": val = fname(cities[arg]["f"])
			_: val = str(ctx.get(k, m.get_string()))
		out = out.replace(m.get_string(), val)
	return out

func portrait(gid: String) -> String:
	var g: Dictionary = people[gid]
	return GameData.portrait_path(gid, g.get("gender", "m"))

func _random_event() -> void:
	var c: Dictionary = cities.values().pick_random()
	var r = randf()
	var mine: bool = c["f"] == player
	if r < 0.35:
		c["agri"] = mini(999, c["agri"] + 20); c["loy"] = mini(100, c["loy"] + 5)
		add_log("%s에 풍년이 들었다." % c["name"], "good" if mine else "")
	elif r < 0.65:
		c["pop"] = roundi(c["pop"] * 0.93); c["loy"] = maxi(0, c["loy"] - 6)
		add_log("%s에 역병이 돌았다." % c["name"], "bad" if mine else "")
	elif r < 0.85:
		c["agri"] = maxi(0, c["agri"] - 25)
		add_log("%s에 메뚜기 떼가 덮쳤다." % c["name"], "bad" if mine else "")
	else:
		c["comm"] = mini(999, c["comm"] + 25)
		add_log("%s에 먼 곳의 상인들이 모여들었다." % c["name"], "good" if mine else "")

## 플레이어 도시의 남은 명령을 자동 내정으로 채운다. 컴퓨터 세력과 같은 규칙(징병·훈련·개발)을 쓰고, 출진은 하지 않는다.
func auto_develop() -> int:
	var n = 0
	var F: Dictionary = facs[player]
	for c in cities_of(player):
		var guard = 0
		while c["used"] < max_act(c) and guard < 4:
			guard += 1
			var before: int = c["used"]
			var foes: Array = neighbors(c["id"]).filter(func(o): return o["f"] != player)
			AI.develop(self, F, c, foes)
			if c["used"] >= 9:
				c["used"] = before
				break
			n += 1
	add_log("자동 내정: %d건의 명령을 실행했다." % n, "good")
	changed.emit()
	return n


# ───────────── 저장 ─────────────
const SAVE_PATH := "user://save_slot1.json"

func save_game() -> bool:
	var data = {"v": 1, "t": t, "player": player, "facs": facs, "cities": cities, "people": people,
		"rel": rel, "ally": ally, "log": log_lines, "chron": chron, "over": over, "unified": unified, "fired": fired,
		"outcomes": outcomes, "phases": phases}
	var f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	return true

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data == null or int(data.get("v", 0)) != 1:
		return false
	GameData.load_era()
	start_year = int(GameData.era["start_year"])
	t = int(data["t"]); player = data["player"]; facs = data["facs"]; cities = data["cities"]
	people = data["people"]; rel = data["rel"]; ally = data["ally"]; log_lines = data["log"]
	chron = data["chron"]; over = data["over"]; unified = data["unified"]; fired = data["fired"]
	outcomes = data.get("outcomes", {}); phases = data.get("phases", [])
	for ph in phases:
		for k in ["army", "max", "waves", "train"]:
			ph[k] = int(ph[k])
	stories.clear()
	_fix_ints()
	pending_choices.clear(); reports.clear(); dip_used = false
	changed.emit()
	return true

## JSON은 숫자를 실수로 읽으므로 정수 필드를 되돌린다.
func _fix_ints() -> void:
	for c in cities.values():
		for k in ["pop", "agri", "comm", "def", "tr", "train", "loy", "used"]:
			c[k] = int(c[k])
	for F in facs.values():
		F["gold"] = int(F["gold"]); F["food"] = int(F["food"])
	for g in people.values():
		g["s"] = g["s"].map(func(v): return int(v))
		for k in ["a", "d", "loy"]:
			g[k] = int(g[k])
	for k in rel:
		rel[k] = int(rel[k])
