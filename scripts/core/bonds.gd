class_name Bonds
extends RefCounted
## 사람 사이의 친밀도와, 같은 성 사람에게 할 수 있는 일 (대화·금일봉·명령·부탁).
##
## 값은 people[x]["bond"] = {상대 id: -100~100}에 둔다. x가 상대를 얼마나 따르는지를 뜻하고 방향이 있다.
## 겪은 일이 있는 사이만 저장하고, 저장이 없으면 base()가 핏줄·가문·임금 관계로 기본값을 낸다.
## 나라에 대한 마음은 충성(loy)이 따로 맡는다. 계파는 이 값이 높은 사람들의 모임으로 만들 수 있다.

const MEET_AP := 4            # 계절마다 사람을 만날 수 있는 횟수 (대화·명령·부탁을 합쳐서). 금일봉은 재산만큼
const GIFTS := [30, 100, 300]
const GIFT_ALL := 20          # 성 사람 모두에게 돌릴 때 한 사람 몫
const RECOMMEND_BOND := 40    # 추천을 부탁할 수 있는 친밀도
const LEARN_BOND := 20        # 가르침을 청할 수 있는 친밀도
const ORDERS := {
	"agri": ["개간 감독", 3, "농업"], "comm": ["장터 관리", 3, "상업"], "def": ["성벽 보수", 0, "성벽"],
	"train": ["군사 훈련", 0, "훈련"], "loy": ["민심 살피기", 4, "민심"],
}
const STATS := ["통솔", "무력", "지력", "정치", "매력"]


# ───────────── 친밀도 ─────────────
## 겪은 일이 없을 때의 친밀도.
static func base(game, a: String, b: String) -> int:
	var x: Dictionary = game.people[a]
	var y: Dictionary = game.people[b]
	var v: int = clampi((int(y["s"][4]) - 50) / 5, 0, 10)
	if x["father"] == b or y["father"] == a:
		v += 55
	elif x["father"] != null and x["father"] == y["father"]:
		v += 40
	elif x["clan"] != null and str(x["clan"]) != "" and x["clan"] == y["clan"]:
		v += 25
	if x["st"] == "act" and game.facs.has(x["f"]) and game.facs[x["f"]]["ruler"] == b:
		v += (int(x["loy"]) - 50) / 2
	return clampi(v, -100, 100)


## a가 b를 얼마나 따르는가 (-100~100).
static func bond(game, a: String, b: String) -> int:
	if a == b or not game.people.has(a) or not game.people.has(b):
		return 0
	var m: Dictionary = game.people[a].get("bond", {})
	return int(m[b]) if m.has(b) else base(game, a, b)


## a가 b를 따르는 마음을 v만큼 바꾸고 새 값을 돌려준다.
static func add(game, a: String, b: String, v: int) -> int:
	if a == b or not game.people.has(a) or not game.people.has(b):
		return 0
	var n: int = clampi(bond(game, a, b) + v, -100, 100)
	var g: Dictionary = game.people[a]
	if not g.has("bond"):
		g["bond"] = {}
	g["bond"][b] = n
	return n


static func label(v: int) -> String:
	if v >= 80: return "마음을 바침"
	if v >= 50: return "가까움"
	if v >= 20: return "아는 사이"
	if v > -20: return "서먹함"
	return "꺼림"


## 해마다: 자주 보지 않으면 조금씩 기본값으로 돌아간다. 죽은 사람과의 값은 지운다.
static func yearly(game) -> void:
	for g in game.people.values():
		if not g.has("bond"):
			continue
		for o in g["bond"].keys():
			if g["st"] == "dead" or not game.people.has(o) or game.people[o]["st"] == "dead":
				g["bond"].erase(o)
				continue
			var b := base(game, g["id"], o)
			g["bond"][o] = int(move_toward(int(g["bond"][o]), b, 2))
			if g["bond"][o] == b:
				g["bond"].erase(o)


## 주인공이 바뀌면 앞사람이 쌓은 친밀도의 절반을 이어받는다.
static func inherit(game, old: String, heir: String) -> void:
	if old == heir or not game.people.has(old):
		return
	for g in game.people.values():
		if g["id"] == heir or g["st"] == "dead" or not g.has("bond") or not g["bond"].has(old):
			continue
		var half: int = int(g["bond"][old]) / 2
		if absi(half) > absi(bond(game, g["id"], heir)):
			add(game, g["id"], heir, half - bond(game, g["id"], heir))


# ───────────── 플레이어와 성 안 사람 ─────────────
## 플레이어가 맡은 사람: 주인공, 나라로 시작했으면 군주. 움직일 수 없는 처지면 "".
static func me(game) -> String:
	var id: String = game.hero
	if game.mode == "nation":
		id = game.facs[game.player]["ruler"] if game.facs.has(game.player) else ""
	if id == "" or not game.people.has(id) or not game.people[id]["st"] in ["act", "free", "civ"]:
		return ""
	return id


## 금일봉이 나가는 주머니: 군주는 나라 창고, 그 밖에는 개인 재산.
static func purse(game) -> Dictionary:
	if game.commands_nation():
		return game.facs[game.player]
	var id := me(game)
	return game.pv(game.people[id]) if id != "" else {"gold": 0}


## 그 성에 있는 다른 사람들 (벼슬아치, 재야, 벼슬 없는 백성).
static func people_in(game, cid: String) -> Array:
	var my := me(game)
	return game.people.values().filter(func(g): return g["c"] == cid and g["id"] != my and g["st"] in ["act", "free", "civ"])


## 나와 같은 성에 있는가. 얼굴을 봐야 하는 일(대화·부탁)과 개인 재산으로 주는 금일봉에 필요하다.
static func near(game, id: String) -> bool:
	var my := me(game)
	return my != "" and game.people.has(id) and id != my and game.people[id]["st"] in ["act", "free", "civ"] and game.people[id]["c"] == game.people[my]["c"]


## 내가 명령할 수 있는 사람인가: 내가 다스리는 성의 벼슬아치.
static func commands(game, id: String) -> bool:
	var my := me(game)
	if my == "" or id == my or not game.people.has(id):
		return false
	var g: Dictionary = game.people[id]
	if g["st"] != "act" or not game.cities.has(g["c"]) or game.cities[g["c"]]["f"] != g["f"] or g["f"] != game.player:
		return false
	if game.facs[g["f"]]["ruler"] == id:
		return false
	return game.controlled_cities().any(func(c): return c["id"] == g["c"])


## 이번 계절에 이미 만났는가 / 이미 금일봉을 주었는가.
static func met_now(game, id: String) -> bool:
	return int(game.people[id].get("met_t", -1)) == game.t

static func gifted_now(game, id: String) -> bool:
	return int(game.people[id].get("gift_t", -1)) == game.t

static func can_meet(game, id: String) -> bool:
	return not game.over and game.meet_ap > 0 and not met_now(game, id) and (near(game, id) or commands(game, id))

static func can_talk(game, id: String) -> bool:
	return can_meet(game, id) and near(game, id)

static func can_gift(game, id: String, amount: int) -> bool:
	return not game.over and not gifted_now(game, id) and (near(game, id) or commands(game, id)) and int(purse(game)["gold"]) >= amount


static func _spend(game, id: String) -> void:
	game.meet_ap -= 1
	game.people[id]["met_t"] = game.t


static func _done(game, msg: String, kind: String = "good") -> String:
	game.add_log(msg, kind)
	game.changed.emit()
	return msg


## 대화: 매력이 높을수록 빨리 가까워진다. 상대의 속마음을 한마디 듣는다.
static func talk(game, id: String) -> String:
	if not can_talk(game, id):
		return ""
	_spend(game, id)
	var my := me(game)
	var g: Dictionary = game.people[id]
	var up: int = 2 + int(game.people[my]["s"][4]) / 25 + randi_range(0, 2)
	var v := add(game, id, my, up)
	game.meet(id, "이야기를 나눔")
	return _done(game, "%s: \"%s\" (친밀도 +%d, %d)" % [g["name"], _line(game, g, v), up, v])


static func _line(game, g: Dictionary, v: int) -> String:
	if v < -20:
		return "할 말이 없소. 이만 물러가시오."
	if v < 20:
		return ["처음 뵙는 것이나 다름없으니, 앞으로 자주 뵙시다.", "이 성의 일은 차차 알게 되실 겁니다.", "바쁘신 분이 어찌 저를 찾으셨습니까."].pick_random()
	if g["st"] == "free":
		return "벼슬에 뜻을 접었으나, 그대 같은 사람이라면 생각해 보겠소." if v >= 50 else "초야에 묻혀 사는 것도 나쁘지 않소."
	if g["st"] == "civ":
		return "나리 덕에 고을 살기가 나아졌습니다." if v >= 50 else "올해 농사와 장사가 걱정입니다."
	if game.facs[g["f"]]["ruler"] == g["id"]:
		return "그대가 있어 마음이 놓이오." if v >= 50 else "나랏일에 힘써 주시오."
	if int(g["loy"]) < 60:
		return "그대에게만 말하지만, 요즘 조정이 하는 일은 마음에 들지 않소."
	if v >= 80:
		return "어떤 일이든 말씀만 하십시오. 끝까지 함께하겠습니다."
	if v >= 50:
		return "우리 사이에 숨길 것이 무엇이 있겠습니까. 도울 일이 있으면 부르십시오."
	var military: bool = g["s"][0] + g["s"][1] > g["s"][2] + g["s"][3]
	return "성벽과 병사는 제게 맡겨 두십시오." if military else "고을 살림을 돌볼 사람이 늘 모자랍니다."


## 이 금액을 주면 오를 친밀도. 이미 가깝거나 관직이 높으면 덜 오른다.
static func gift_gain(game, id: String, amount: int) -> int:
	var g: Dictionary = game.pv(game.people[id])
	var k: float = clampf(1.15 - int(g["off"]) * 0.1, 0.6, 1.15) * (1.0 - maxi(0, bond(game, id, me(game))) / 160.0)
	return maxi(1, roundi(sqrt(float(amount)) * 0.9 * k))


## 금일봉(윗사람에게는 선물). 받은 사람의 재산이 된다.
static func gift(game, id: String, amount: int) -> String:
	if amount <= 0 or not can_gift(game, id, amount):
		return ""
	var up := _give(game, id, amount)
	return _done(game, "%s에게 금 %d을(를) 주었다. (친밀도 +%d, %d)" % [game.people[id]["name"], amount, up, bond(game, id, me(game))])


static func _give(game, id: String, amount: int) -> int:
	var up := gift_gain(game, id, amount)
	var g: Dictionary = game.pv(game.people[id])
	purse(game)["gold"] -= amount
	g["gold"] += amount
	g["gift_t"] = game.t
	add(game, id, me(game), up)
	return up


## 모두에게 돌릴 때 받을 사람: 내가 명령하는 사람들 가운데 이번 계절에 아직 받지 않은 사람.
static func gift_all_targets(game, cid: String) -> Array:
	return people_in(game, cid).filter(func(g): return commands(game, g["id"]) and not gifted_now(game, g["id"]))


static func gift_all(game, cid: String) -> String:
	var who := gift_all_targets(game, cid)
	if game.over or who.is_empty() or int(purse(game)["gold"]) < who.size() * GIFT_ALL:
		return ""
	for g in who:
		_give(game, g["id"], GIFT_ALL)
	return _done(game, "%s의 벼슬아치 %d명에게 금 %d씩 돌렸다." % [game.cities[cid]["name"], who.size(), GIFT_ALL])


## 명령을 제대로 따를 확률(%). 친밀도, 나라에 대한 충성, 관직 차이로 정한다.
static func obey_chance(game, id: String) -> int:
	var my := me(game)
	var g: Dictionary = game.pv(game.people[id])
	var h: Dictionary = game.pv(game.people[my])
	var rank: int = 5 if game.commands_nation() else int(h["off"])
	return clampi(roundi(60 + bond(game, id, my) * 0.5 + (int(g["loy"]) - 70) * 0.3 + (rank - int(g["off"])) * 5), 15, 98)


static func order_ok(game, id: String, kind: String) -> bool:
	return ORDERS.has(kind) and commands(game, id) and can_meet(game, id) and int(game.cities[game.people[id]["c"]][kind]) < (100 if kind in ["train", "loy"] else game.dev_cap(game.people[id]["c"], kind))


## 명령: 성의 명령 횟수와 금을 쓰지 않는 작은 일. 맡은 사람의 능력으로 효과가 정해지고, 그 사람의 공적이 된다.
static func order(game, id: String, kind: String) -> String:
	if not order_ok(game, id, kind):
		return ""
	var p := obey_chance(game, id)
	_spend(game, id)
	var my := me(game)
	var g: Dictionary = game.people[id]
	var c: Dictionary = game.cities[g["c"]]
	var o: Array = ORDERS[kind]
	if randi_range(1, 100) > p:
		var low := add(game, id, my, -2)
		return _done(game, "%s이(가) %s을(를) 건성으로 넘겼다. (친밀도 -2, %d)" % [g["name"], o[0], low], "bad")
	var stat: int = g["s"][o[1]]
	var small: bool = kind in ["train", "loy"]
	var inc: int = roundi(1 + stat * 0.05) if small else roundi(3 + stat * 0.11 + randf() * 3)
	if small:
		c[kind] = mini(100, c[kind] + inc)
	else:
		game.raise_dev(c, kind, inc)
	game._gain(g, 3, 0)
	# 잘하는 일을 맡기면 알아준다고 여긴다
	var up: int = 3 if stat >= 70 else 1
	var v := add(game, id, my, up)
	return _done(game, "%s이(가) %s을(를) 맡아 %s %s +%d. (친밀도 +%d, %d)" % [g["name"], o[0], c["name"], o[2], inc, up, v])


## 가르침을 청할 능력치: 상대가 나보다 8 이상 나은 것 가운데 차이가 가장 큰 것. 없으면 -1.
static func learn_stat(game, id: String) -> int:
	var h: Array = game.people[me(game)]["s"]
	var s: Array = game.people[id]["s"]
	var k := -1
	for i in 5:
		if s[i] - h[i] >= 8 and (k < 0 or s[i] - h[i] > s[k] - h[k]):
			k = i
	return k


static func can_learn(game, id: String) -> bool:
	return can_talk(game, id) and bond(game, id, me(game)) >= LEARN_BOND and learn_stat(game, id) >= 0


static func learn(game, id: String) -> String:
	if not can_learn(game, id):
		return ""
	var k := learn_stat(game, id)
	_spend(game, id)
	var h: Dictionary = game.people[me(game)]
	h["s"][k] += 1
	add(game, id, me(game), -2)
	return _done(game, "%s에게 가르침을 받았다. %s %d (친밀도 -2)" % [game.people[id]["name"], STATS[k], h["s"][k]])


## 추천을 부탁할 수 있는 상대인가: 나보다 관직이 높은 중급 관리 이상. 재야면 벼슬길, 벼슬아치면 공적을 얻는다.
static func recommender(game, id: String) -> bool:
	var my := me(game)
	if my == "" or game.commands_nation():
		return false
	var h: Dictionary = game.pv(game.people[my])
	var g: Dictionary = game.pv(game.people[id])
	if g["st"] != "act" or int(g["off"]) < 2 or not game.facs.has(g["f"]):
		return false
	return h["st"] == "free" or (h["st"] == "act" and h["f"] == g["f"] and int(h["off"]) < 4 and (int(g["off"]) > int(h["off"]) or game.facs[g["f"]]["ruler"] == id))


static func can_recommend(game, id: String) -> bool:
	return can_talk(game, id) and recommender(game, id) and bond(game, id, me(game)) >= RECOMMEND_BOND


static func recommend(game, id: String) -> String:
	if not can_recommend(game, id):
		return ""
	_spend(game, id)
	var my := me(game)
	var h: Dictionary = game.people[my]
	var g: Dictionary = game.people[id]
	add(game, id, my, -5)
	if h["st"] == "free":
		h["st"] = "act"; h["f"] = g["f"]; h["loy"] = 75; h["off"] = maxi(1, int(h["off"]))
		game.follow_line()
		return _done(game, "%s의 추천으로 %s에 출사했다. (친밀도 -5)" % [g["name"], game.fname(g["f"])])
	var m := randi_range(5, 9)
	game._gain(h, m, 1)
	return _done(game, "%s이(가) 조정에 좋은 말을 해 주었다. 공적 +%d (친밀도 -5)" % [g["name"], m])


## 재야를 등용할 때 친밀도가 더해 주는 확률.
static func hire_bonus(game, f: String, id: String) -> int:
	var my := me(game)
	if my == "" or f != game.player or id == my or game.controlled_cities().is_empty():
		return 0
	return bond(game, id, my) / 2
