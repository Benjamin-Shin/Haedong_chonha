class_name Steward
extends RefCounted
## 성 맡기기: 나라를 명령하는 플레이어가 성을 성주에게 맡기면, 계절이 끝날 때 남은 명령을 성주가 쓴다. 설명은 docs/steward.md.
## 맡긴 성에는 cities[성]["steward"] = {f: 맡긴 나라, id: 맡은 성주(없으면 ""), plan: 방침, did: 지난 계절에 한 일, idle: 쉰 까닭}이 붙는다.
## 출진, 부대 이동과 관리 이동, 등용, 외교는 맡기지 않는다. 플레이어의 일로 남는다.

const KEEP := 500                                  # 나라 창고에 남겨 둘 금 (처음 값)
const KEEPS := [0, 500, 1000, 2000, 5000, 10000]
const FOOD_KEEP := 1500                            # 구휼은 군량이 이보다 많을 때만 한다
const MIN_POP := 20000                             # 인구가 이보다 적은 성에서는 병사를 뽑지 않는다
## 방침: 이름, 설명, 일마다의 무게 (0이면 하지 않는다)
const PLANS := {
	"auto": {"name": "알아서", "desc": "성의 형편과 성주의 재주에 따라 고루 돌본다",
		"w": {"agri": 1.0, "comm": 1.0, "relief": 1.0, "def": 1.0, "train": 1.0, "recruit": 1.0, "works": 1.0}},
	"growth": {"name": "성장", "desc": "농업과 상업, 민심을 먼저 돌본다. 병사는 뽑지 않는다",
		"w": {"agri": 1.8, "comm": 1.8, "relief": 1.2, "def": 0.4, "train": 0.4, "recruit": 0.0, "works": 1.0}},
	"defence": {"name": "방어", "desc": "성벽과 훈련, 징병을 먼저 돌본다",
		"w": {"agri": 0.5, "comm": 0.5, "relief": 1.0, "def": 1.8, "train": 1.5, "recruit": 1.8, "works": 0.5}},
}
## 일마다 쓰이는 성주의 능력 (통솔 0, 무력 1, 지력 2, 정치 3, 매력 4)
const SKILL := {"agri": 3, "comm": 3, "relief": 4, "def": 0, "train": 0, "recruit": 0, "works": 3}


# ───────────── 맡기기와 되찾기 ─────────────
## 왕이 머무는 성인가. 왕이 직접 다스리므로 맡기지 않는다.
static func royal(game, c: Dictionary) -> bool:
	var id: String = game.governor(c["id"])
	return id != "" and id == game.facs[c["f"]]["ruler"]


## 이 성을 맡을 성주. 이름난 장수가 없는 성이면 ""이고, 고을 관리들이 맡는다 (어느 시대나 성의 대부분이 이렇다).
static func lord(game, c: Dictionary) -> String:
	return "" if royal(game, c) else game.governor(c["id"])


static func who(game, c: Dictionary) -> String:
	var id := lord(game, c)
	return "성주 " + game.people[id]["name"] if id != "" else "고을 관리들"


## 맡은 사람의 능력치. 고을 관리들은 장수 없는 성의 명령과 같은 값(Game.best)이다.
static func stats(game, c: Dictionary) -> Array:
	var id := lord(game, c)
	return game.people[id]["s"] if id != "" else [40, 40, 40, 40, 40]


## 맡길 수 없는 까닭. 맡길 수 있으면 "".
static func block(game, c: Dictionary) -> String:
	if not game.commands_nation() or c["f"] != game.player:
		return "나라를 다스릴 때만 맡길 수 있습니다."
	return "왕이 머무는 성은 왕이 직접 다스립니다." if royal(game, c) else ""


static func on(game, c: Dictionary) -> bool:
	return c.has("steward") and c["steward"]["f"] == c["f"] and block(game, c) == ""


static func give(game, c: Dictionary, plan: String = "auto") -> bool:
	if block(game, c) != "" or not PLANS.has(plan):
		return false
	if on(game, c):
		c["steward"]["plan"] = plan
		return true
	var id := lord(game, c)
	if id != "":
		c["lord"] = id   # 벼슬이 더 높은 사람이 와도 맡긴 성주가 그대로 다스린다
	c["steward"] = {"f": c["f"], "id": id, "plan": plan, "did": [], "idle": ""}
	return true


static func take(c: Dictionary) -> void:
	c.erase("steward")


## 적의 성과 맞닿은 성인가 (한편인 나라는 빼고)
static func border(game, c: Dictionary) -> bool:
	return game.neighbors(c["id"]).any(func(o): return o["f"] != c["f"] and not game.no_strike(c["f"], o["f"]))


## 맡길 수 있는 성을 모두 맡긴다. plan이 "split"이면 국경 성은 방어, 안쪽 성은 성장. 맡긴 수를 돌려준다.
static func give_all(game, plan: String) -> int:
	var n := 0
	for c in game.controlled_cities():
		if give(game, c, ("defence" if border(game, c) else "growth") if plan == "split" else plan):
			n += 1
	return n


static func take_all(game) -> void:
	for c in game.controlled_cities():
		take(c)


## 성주가 바뀐 것을 살핀다. 다른 장수가 있으면 그 사람이, 없으면 고을 관리들이 이어 맡는다. 왕이 머물게 된 성만 플레이어에게 돌아온다.
static func sync(game) -> void:
	for c in game.cities.values():
		if not c.has("steward"):
			continue
		var st: Dictionary = c["steward"]
		if c["f"] != st["f"] or c["f"] != game.player:
			take(c)   # 성을 빼앗겼거나 다른 나라로 넘어갔다
			continue
		if not game.commands_nation():
			continue   # 주인공이 왕이 아닌 동안은 쉰다
		if royal(game, c):
			take(c)
			var msg := "왕이 머무는 성이 되어 이제 %s을(를) 직접 다스립니다." % c["name"]
			game.add_log(Offices.josa(msg), "bad")
			game.steward_news.append(Offices.josa(msg))
			continue
		var now := lord(game, c)
		if now == st["id"]:
			continue
		var gone := "" if st["id"] == "" else _gone(game, c, st["id"]) + " "
		st["id"] = now
		if now != "":
			c["lord"] = now
		game.add_log(Offices.josa("%s%s이(가) %s을(를) 이어 맡았다." % [gone, who(game, c), c["name"]]), "info")


static func _gone(game, c: Dictionary, id: String) -> String:
	if not game.people.has(id):
		return "%s의 성주가 자리를 비웠다." % c["name"]
	var g: Dictionary = game.people[id]
	var what := "자리에서 물러났다"
	if g["st"] == "dead":
		what = "세상을 떠났다"
	elif g["st"] == "act" and g["f"] != c["f"]:
		what = "%s(으)로 돌아섰다" % game.fname(g["f"])
	elif Travel.on(g):
		what = "%s(으)로 길을 떠났다" % game.cities[g["trip"]["to"]]["name"]
	elif g["st"] == "act" and g["c"] != c["id"]:
		what = "%s(으)로 옮겨 갔다" % game.cities[g["c"]]["name"]
	return "%s 성주 %s이(가) %s." % [c["name"], g["name"], what]


# ───────────── 계절마다 하는 일 ─────────────
## 턴 끝에, 플레이어가 쓰고 남긴 명령을 쓴다. 한 성이 창고를 독차지하지 않게 성마다 하나씩 돌아가며 한다.
static func season(game) -> void:
	sync(game)
	var mine: Array = game.controlled_cities().filter(func(c): return on(game, c))
	if mine.is_empty():
		return
	mine.shuffle()
	for c in mine:
		c["steward"]["did"] = []
		c["steward"]["idle"] = ""
	var F: Dictionary = game.facs[game.player]
	var gold: int = F["gold"]
	var food: int = F["food"]
	var n := 0
	var busy := mine
	while not busy.is_empty():
		var next := []
		for c in busy:
			if c["used"] < game.max_act(c) and _work(game, c):
				n += 1
				next.append(c)
		busy = next
	game.add_log("성주에게 맡긴 성 %d곳에서 명령 %d건을 했다. (금 %d, 군량 %d 씀)" % [mine.size(), n, gold - F["gold"], food - F["food"]], "good")


## 명령 하나: 할 만한 일부터 해 보고, 한 일을 적는다. 할 일이 없으면 false.
static func _work(game, c: Dictionary) -> bool:
	var st: Dictionary = c["steward"]
	var F: Dictionary = game.purse(c)
	var spare: int = F["gold"] - game.steward_keep
	var want := wishes(game, c)
	var order: Array = want.keys()
	order.sort_custom(func(a, b): return want[a] > want[b])
	var short := false
	for k in order:
		var r := ""
		match k:
			"train":
				r = game.cmd_train(c)
			"relief":
				r = game.cmd_relief(c)
			"works":
				var kind := Woes.next_work(c)
				if spare < Woes.work_cost(c, kind):
					short = true
				else:
					r = game.cmd_works(c, kind)
			"recruit":
				var most := mini(5000, spare / 100 * 1000)
				if most < 1000:
					short = true
				else:
					r = game.cmd_recruit(c, most)
			_:
				if spare < game.DEV[k]["cost"]:
					short = true
				else:
					r = game.cmd_dev(c, k)
		if r != "":
			st["did"].append(r.trim_prefix(c["name"] + " "))
			return true
	st["idle"] = "나라 창고에 남길 금(%d)을 지키느라 쉬었다" % game.steward_keep if short else "더 할 일이 없어 쉬었다"
	return false


## 일마다 얼마나 하고 싶은가: 성의 형편 × 방침 × 성주의 재주. 할 수 없는 일은 빠진다.
## 지력이 낮은 성주일수록 급한 일을 잘못 짚는다.
static func wishes(game, c: Dictionary) -> Dictionary:
	var F: Dictionary = game.purse(c)
	var foes: Array = game.neighbors(c["id"]).filter(func(o): return o["f"] != c["f"])
	var fed := AI.well_fed(game, F, c["f"])
	var need := {}
	for k in ["agri", "comm"]:
		if c[k] < game.dev_cap(c["id"], k):
			need[k] = 0.25 + 0.6 * (1.0 - c[k] / float(game.dev_cap(c["id"], k)))
	if not fed and need.has("agri"):
		need["agri"] += 0.5
	if c["def"] < game.dev_cap(c["id"], "def"):
		need["def"] = maxf(0.05, 0.9 * (1.0 - c["def"] / 700.0)) if border(game, c) else 0.05
	if game.train_block(c).is_empty():
		need["train"] = 0.1 + maxf(0.0, 80 - c["train"]) / 60.0
	if c["loy"] < 75 and F["food"] > FOOD_KEEP:
		need["relief"] = (80 - c["loy"]) / 40.0
	if Woes.at_city(game, c["id"]).get("st", "") == "after" and c["loy"] < 95 and F["food"] > FOOD_KEEP:
		need["relief"] = maxf(need.get("relief", 0.0), 1.0)   # 재해의 뒤끝은 구휼로 가신다
	if Woes.next_work(c) != "" and F["gold"] - game.steward_keep >= Woes.work_cost(c, Woes.next_work(c)) * 2:
		need["works"] = 0.35
	var enough := maxi(6000, int(AI.threat_to(game, c, foes) * 0.8))
	if c["tr"] < enough and fed and c["pop"] > MIN_POP and c["loy"] >= 40 and AI.army_room(game, c["f"]):
		need["recruit"] = 0.3 + 0.8 * (1.0 - c["tr"] / float(enough))
	var s := stats(game, c)
	var w: Dictionary = PLANS[c["steward"]["plan"]]["w"]
	var out := {}
	for k in need:
		if w[k] > 0.0:
			out[k] = need[k] * w[k] * (0.6 + s[SKILL[k]] / 125.0) + randf() * (100 - s[2]) / 250.0
	return out
