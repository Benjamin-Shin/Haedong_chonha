class_name Defence
extends RefCounted
## 플레이어가 지키는 싸움. 자동 판정(Battle.fight)과 같은 공식을 쓰되, 싸움 전에 대비를 고르고
## 세 국면으로 끊어 국면마다 명령을 내린다. 화면은 scripts/ui/battle_scene.gd, 설명은 docs/defence.md.
##
## 쓰는 순서: scout() · stances()를 보여 주고 begin() → 끝날 때까지 orders()를 보여 주고 act() → result()

## 국면마다 싸우는 합 수 (모두 더하면 자동 판정과 같은 10합)
const PHASES := [3, 3, 4]

## 대비: 싸움이 시작되기 전에 하나 고른다. counter = 미리 막는 적 전술
const STANCES := {
	"hold": {"name": "농성", "counter": ["lure"],
		"desc": "성문을 닫고 성벽을 손본다. 성벽이 5% 단단해지고, 적의 유인책에 잘 넘어가지 않는다."},
	"river": {"name": "강가에서 막기", "need": "river", "counter": ["night_cross", "flood"],
		"desc": "건너오는 적을 물가에서 친다. 적의 야간 도하와 수공도 먹히기 어려워진다."},
	"pass": {"name": "고갯길 매복", "need": "pass", "min_int": 50, "counter": ["ambush"],
		"desc": "고개에 군사를 숨겨 지나는 적을 친다. 적의 산길 기습도 먹히기 어려워진다."},
	"scorch": {"name": "청야", "counter": [],
		"desc": "들을 비우고 곡식을 태운다. 적은 굶주려 합마다 2%씩 줄지만, 농업 8%와 민심 5를 잃는다."},
	"raid": {"name": "먼저 야습", "min_war": 65, "counter": [],
		"desc": "적이 진을 치기 전에 밤을 틈타 친다."},
}
const COUNTER := 0.35       # 대비가 맞아떨어졌을 때 적 전술의 성공 확률에서 빼는 값
const STANCE_HIT := 0.12    # 매복·물가 싸움·야습이 먹혔을 때 적이 잃는 비율
const STANCE_MISS := 0.06   # 빗나갔을 때 우리가 잃는 비율
const HUNGER := 0.02        # 청야: 합마다 굶주려 줄어드는 비율

const RUSE_HIT := 0.10
const RUSE_MISS := 0.05
const RELIEF_SHARE := 0.25   # 이웃 성 병력 가운데 구원군으로 오는 몫
const RETREAT_SAVE := 0.85  # 물러날 때 데리고 나오는 병력

var game
var A: Dictionary
var D: Dictionary
var src: Dictionary
var tgt: Dictionary
var role := "command"       # command(나라를 명령) | governor(성주) | officer(성안의 한 장수)
var stance := ""
var phase := 0              # 지금까지 끝난 국면 수
var done := false
var retreated := ""         # 물러난 성 id
var relief: Dictionary = {} # 오고 있는 구원군 {from, tr}
var relief_total := 0       # 싸움에 더해진 구원군
var st: Dictionary = {}
var _used: Dictionary = {}
var _ter: Dictionary
var _scout: Dictionary = {}


func _init(g, a: Dictionary, d: Dictionary, s: Dictionary, t: Dictionary, r: String) -> void:
	game = g
	A = a
	D = d
	src = s
	tgt = t
	role = r
	_ter = d.get("terrain", {})


# ───────────── 싸움 전 ─────────────
## 싸움을 이끌 수 있는 장수들 (잘 싸우는 순서)
func generals() -> Array:
	var gs: Array = game.gens_in(tgt["id"], tgt["f"])
	gs.sort_custom(func(x, y): return x["s"][0] * 1.2 + x["s"][1] > y["s"][0] * 1.2 + y["s"][1])
	return gs


## 척후 보고. 성안에서 가장 지혜로운 장수가 적장보다 많이 모자라지 않으면 적의 전술을 알아낸다. 한 번 정해지면 바뀌지 않는다.
func scout() -> Dictionary:
	if _scout.is_empty():
		var ours: int = game.best(tgt["id"], tgt["f"], 2)
		var known: bool = ours + randi_range(-10, 25) >= Battle.stats_of(game, A["g"])[2]
		var text := "척후가 적의 속내를 알아내지 못했다. 적장이 무엇을 꾸미는지 알 수 없다."
		if known:
			text = {"front": "적은 별다른 꾀 없이 정면으로 밀고 올 기세다.",
				"ambush": "적의 별동대가 %s 샛길을 살피고 있다. 산길 기습을 노린다." % _ter.get("pass", "산"),
				"night_cross": "적이 %s 나루에 뗏목을 숨겨 두었다. 밤에 건너올 셈이다." % _ter.get("river", "강"),
				"flood": "적이 %s 상류에 둑을 쌓고 있다. 수공을 노린다." % _ter.get("river", "강"),
				"lure": "적의 앞줄이 일부러 허술하다. 우리를 성 밖으로 꾀어낼 셈이다."}[A.get("tactic", "front")]
		_scout = {"known": known, "text": text}
	return _scout


## 이 장수가 이끌 때 고를 수 있는 대비: [{id, name, desc, chance(없으면 -1)}]
func stances(gid: String) -> Array:
	var s: Array = Battle.stats_of(game, gid)
	var out: Array = []
	for id in STANCES:
		var x: Dictionary = STANCES[id]
		if x.has("need") and str(_ter.get(x["need"], "")) == "":
			continue
		if s[2] < int(x.get("min_int", 0)) or s[1] < int(x.get("min_war", 0)):
			continue
		out.append({"id": id, "name": x["name"], "desc": x["desc"], "chance": stance_chance(gid, id)})
	return out


func stance_chance(gid: String, id: String) -> float:
	var sd: Array = Battle.stats_of(game, gid)
	var sa: Array = Battle.stats_of(game, A["g"])
	match id:
		"river": return clampf(0.55 + (sd[2] - sa[2]) / 100.0, 0.1, 0.9)
		"pass": return clampf(0.5 + (sd[2] - sa[2]) / 100.0, 0.1, 0.9)
		"raid": return clampf(0.4 + (sd[1] - sa[2]) / 100.0, 0.1, 0.85)
	return -1.0


## 이끌 장수와 대비를 정하고 싸움을 연다. 싸움 전에 벌어진 일이 st["rounds"]에 쌓인다.
## 한 장수(officer)일 때 stance는 건의다. 받아들여지지 않으면 성을 지키는 장수가 농성을 고른다.
func begin(gid: String, want: String) -> void:
	if role != "officer":
		D["g"] = gid
	stance = want
	var lines: Array = []
	if role == "officer" and want != "hold":
		if randf() < advice_chance():
			lines.append("%s의 건의가 받아들여졌다. 대비는 %s." % [_hero()["name"], STANCES[want]["name"]])
		else:
			stance = "hold"
			lines.append("%s의 건의는 받아들여지지 않았다. 성문을 닫고 지키기로 했다." % _hero()["name"])
	D["counter"] = COUNTER if A.get("tactic", "front") in STANCES[stance]["counter"] else 0.0
	if stance == "hold":
		D["def"] = D["def"] * 1.05
	st = Battle.open(game, A, D)
	var fought: Array = st["rounds"]
	st["rounds"] = []
	for l in lines:
		_say(l)
	_open_stance()
	st["rounds"].append_array(fought.map(func(r): return {"at": st["at"], "dt": st["dt"], "def": st["def"], "key": true, "text": r["text"]}))


func _open_stance() -> void:
	var hit: bool = randf() < stance_chance(D["g"], stance)
	match stance:
		"hold":
			_say("성문을 닫아걸고 성벽을 손보았다.")
		"scorch":
			tgt["agri"] = roundi(tgt["agri"] * 0.92)
			tgt["loy"] = maxi(0, tgt["loy"] - 5)
			_say("들을 비우고 곡식을 태웠다. 적은 먹을 것을 찾지 못한다.")
		_:
			if hit:
				st["at"] *= 1.0 - STANCE_HIT
			else:
				st["dt"] *= 1.0 - STANCE_MISS
			_say({"river": ["물가에서 건너오는 적을 쳤다. 적이 크게 흩어졌다.", "물가를 지키던 군사가 밀려나 성으로 물러났다."],
				"pass": ["고갯길 매복 성공! 바위와 화살이 적의 허리를 끊었다.", "매복이 들켜 적에게 쫓겨 돌아왔다."],
				"raid": ["야습 성공! 적진이 불길에 휩싸였다.", "야습 실패. 적은 깨어 있었다."]}[stance][0 if hit else 1])


# ───────────── 국면마다의 명령 ─────────────
## 이번 국면에 내릴 수 있는 명령: [{id, name, desc, chance(없으면 -1)}]
func orders() -> Array:
	var out: Array = []
	if role == "officer":
		out.append({"id": "post", "name": "맡은 자리를 지킨다", "desc": "성을 지키는 장수의 명령을 따른다.", "chance": -1.0})
		out.append({"id": "van", "name": "앞장서 싸운다", "desc": "무력으로 적의 앞줄을 꺾는다. 먹히면 피해를 25% 더 주고 공을 세운다. 실패하면 5% 더 받는다.", "chance": van_chance()})
		if not _used.has("advise"):
			out.append({"id": "advise", "name": "계책을 건의한다", "desc": "받아들여지면 성을 지키는 장수가 계책을 쓴다. 한 번만 할 수 있다.", "chance": advice_chance()})
		return out
	out.append({"id": "hold", "name": "성벽을 지킨다", "desc": "성벽에 기대어 버틴다. 받는 피해 -12%, 주는 피해 -10%.", "chance": -1.0})
	out.append({"id": "sortie", "name": "성문을 열고 친다", "desc": "승부를 건다. 주는 피해 +35%, 받는 피해 +20%.", "chance": -1.0})
	if not _used.has("ruse") and Battle.stats_of(game, D["g"])[2] >= 55:
		out.append({"id": "ruse", "name": "계책을 쓴다", "desc": "불화살과 복병으로 적진을 흔든다. 먹히면 적 10% 손실, 실패하면 우리 5% 손실. 한 번만 쓸 수 있다.", "chance": ruse_chance()})
	if not _used.has("duel") and Battle.can_duel(game, A, D) and not _dead(A["g"]) and not _dead(D["g"]):
		out.append({"id": "duel", "name": "일기토를 청한다", "desc": "%s(무력 %d)와 겨룬다. 진 쪽 군사가 12%% 흩어지고, 크게 지면 장수가 죽을 수도 있다." % [
			game.people[A["g"]]["name"], st["sa"][1]], "chance": -1.0})
	var h := helper()
	if not h.is_empty() and phase < PHASES.size() - 1:
		out.append({"id": "relief", "name": "구원을 청한다", "desc": "%s에서 %d명이 다음 국면에 온다. 그동안은 성벽을 지킨다." % [h["name"], relief_size(h)],
			"chance": relief_chance() if role == "governor" else -1.0})
	var r := refuge()
	if not r.is_empty():
		out.append({"id": "retreat", "name": "성을 버리고 물러난다", "desc": "성은 내주지만 장수들과 군사 85%%가 %s(으)로 빠져나간다." % r["name"], "chance": -1.0})
	return out


## 명령 하나로 한 국면을 싸운다. 이 국면에 쌓인 기록을 돌려준다.
func act(id: String) -> Array:
	var from: int = st["rounds"].size()
	st["deal"] = 1.0
	st["take"] = 1.0
	# 앞 국면에 청한 구원군이 닿는다
	if not relief.is_empty():
		st["dt"] += relief["tr"]
		relief_total += relief["tr"]
		_say("%s의 구원군 %d명이 닿았다!" % [game.cities[relief["from"]]["name"], relief["tr"]])
		relief = {}
	match id:
		"hold":
			_hold()
		"sortie":
			st["deal"] = 1.35
			st["take"] = 1.2
			_say("성문을 열고 적진으로 쏟아져 나갔다.")
		"ruse":
			_ruse()
		"advise":
			_used["advise"] = true
			if randf() < advice_chance():
				_say("%s의 계책이 받아들여졌다." % _hero()["name"])
				_ruse()
				_merit(3)
			else:
				_say("%s의 계책은 받아들여지지 않았다." % _hero()["name"])
		"van":
			if randf() < van_chance():
				st["deal"] = 1.25
				_say("%s이(가) 앞장서 적의 앞줄을 꺾었다!" % _hero()["name"])
				_merit(5)
			else:
				st["take"] = 1.05
				_say("%s이(가) 앞장섰으나 적의 창끝에 막혔다." % _hero()["name"])
		"duel":
			_duel()
		"relief":
			_hold()
			_used["relief"] = true
			if role != "governor" or randf() < relief_chance():
				var h := helper_city()
				var n := relief_size(h)
				h["tr"] -= n
				relief = {"from": h["id"], "tr": n}
				_say("%s에 구원을 청하는 말이 떠났다." % h["name"])
			else:
				_say("구원을 청했으나 이웃 성은 군사를 내지 않았다.")
		"retreat":
			_retreat()
			return st["rounds"].slice(from)
	for i in PHASES[phase]:
		var over := Battle.step(st)
		if stance == "scorch" and not over:
			st["at"] *= 1.0 - HUNGER
			st["rounds"][-1]["at"] = st["at"]
			if st["at"] < A["tr"] * 0.3:
				st["rout"] = true
				over = true
		if over:
			_finish()
			break
	phase += 1
	return st["rounds"].slice(from)


## 남은 싸움을 장수에게 맡긴다: 더 명령하지 않고 끝까지 싸운다.
func delegate() -> Array:
	var from: int = st["rounds"].size()
	while not done:
		act("none")
	return st["rounds"].slice(from)


## Battle.fight와 같은 모양의 결과
func result() -> Dictionary:
	var res := Battle.result(st)
	res["seen"] = true
	res["stance"] = stance
	res["relief"] = relief_total
	res["retreat"] = retreated
	return res


# ───────────── 속 ─────────────
func _say(text: String) -> void:
	Battle.add_round(st, text, true)


func _hold() -> void:
	st["deal"] = 0.9
	st["take"] = 0.88


func ruse_chance() -> float:
	return clampf(0.5 + (Battle.stats_of(game, D["g"])[2] - st["sa"][2]) / 100.0, 0.1, 0.9)


func _ruse() -> void:
	_used["ruse"] = true
	if randf() < ruse_chance():
		st["at"] *= 1.0 - RUSE_HIT
		_say("계책 성공! 불화살이 적진을 태웠다.")
	else:
		st["dt"] *= 1.0 - RUSE_MISS
		_say("계책 실패. 적이 미리 알고 불길을 피했다.")


## 우리가 일기토를 청한다. 무력이 많이 모자란 적장은 피하고, 피하면 적의 사기가 꺾인다.
func _duel() -> void:
	_used["duel"] = true
	if st["sd"][1] - st["sa"][1] > 10 and randf() < 0.6:
		st["at"] *= 0.96
		_say("%s이(가) 일기토를 피했다. 적의 사기가 꺾였다." % game.people[A["g"]]["name"])
		return
	Battle.duel(game, st)
	# 장수가 죽은 쪽은 이끌 사람 없이 남은 싸움을 치른다
	if st["duel"]["kill"]:
		st["sa" if st["duel"]["lose"] == A["g"] else "sd"] = Battle.BASE_STATS


func _dead(gid: String) -> bool:
	return st["duel"] != null and st["duel"]["kill"] and st["duel"]["lose"] == gid


## 구원군을 보낼 수 있는 이웃 우리 성 (병력이 가장 많은 곳). 이미 청했으면 빈 사전
func helper() -> Dictionary:
	return {} if _used.has("relief") else helper_city()


func helper_city() -> Dictionary:
	var hs: Array = _friends().filter(func(c): return c["tr"] >= 3000)
	hs.sort_custom(func(x, y): return x["tr"] > y["tr"])
	return hs[0] if not hs.is_empty() else {}


func relief_size(h: Dictionary) -> int:
	return int(h["tr"] * RELIEF_SHARE)


## 물러날 수 있는 이웃 우리 성
func refuge() -> Dictionary:
	var fs := _friends()
	fs.sort_custom(func(x, y): return x["tr"] > y["tr"])
	return fs[0] if not fs.is_empty() else {}


func _friends() -> Array:
	return game.neighbors(tgt["id"]).filter(func(c): return c["f"] == tgt["f"])


func _retreat() -> void:
	var to := refuge()
	retreated = to["id"]
	var n := roundi(st["dt"] * RETREAT_SAVE)
	to["tr"] += n
	for g in game.gens_in(tgt["id"], tgt["f"]):
		if not _dead(g["id"]):
			g["c"] = to["id"]
	_say("성을 버리고 %d명이 %s(으)로 빠져나갔다." % [n, to["name"]])
	st["win"] = true
	_finish()


func _finish() -> void:
	done = true
	# 아직 길 위에 있던 구원군은 돌아간다
	if not relief.is_empty():
		game.cities[relief["from"]]["tr"] += relief["tr"]
		relief = {}
	if role != "command" and not _hero().is_empty():
		_merit(3 if st["win"] else (12 if role == "governor" else 6))


## 싸움에 나선 주인공 (나라를 명령할 때는 쓰지 않는다)
func _hero() -> Dictionary:
	return game.people.get(game.hero, {})


func _merit(n: int) -> void:
	game._gain(_hero(), n, n / 2)


func van_chance() -> float:
	return clampf(0.3 + (_hero()["s"][1] - 50) / 100.0, 0.1, 0.85)


## 건의가 받아들여질 확률: 지력, 관직, 명성
func advice_chance() -> float:
	var h: Dictionary = game.pv(_hero())
	return clampf(0.2 + h["s"][2] / 250.0 + h["off"] * 0.08 + h["fame"] / 500.0, 0.1, 0.9)


## 성주의 구원 요청이 받아들여질 확률
func relief_chance() -> float:
	var h: Dictionary = game.pv(_hero())
	return clampf(0.4 + h["off"] * 0.1 + h["fame"] / 500.0, 0.2, 0.95)
