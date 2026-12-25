class_name Battle
extends RefCounted
## 공성전 자동 판정. 프로토타입(HTML)과 같은 공식이다.
## side = { "g": 장수 id 또는 "", "tr": 병력, "train": 훈련, "def": 성벽(수비만), "f": 나라(무기의 세대를 견준다) }

const BASE_STATS := [40, 40, 40, 40, 40]
const WALL_DIV := 1000.0   # 성벽 999면 수비력 2배

## 지형: 수비 측이 강 건너, 고개 너머에서 막으면 더 강하다 (d["terrain"] = Game.battlefield(공격 성, 수비 성))
const RIVER_DEF := 1.25
const PASS_DEF := 1.2
## 배에서 내려야 하는 싸움, 비탈 위의 산성
const SEA_DEF := 1.1
const FORT_DEF := 1.1

## 전술: 공격하는 장수가 고른다. need = 그 지형이 있어야 쓸 수 있다. min_int = 장수 지력이 이만큼은 되어야 한다
const TACTICS := {
	"front": {"name": "정면 공격", "desc": "지형의 불리함을 그대로 안고 정면으로 친다."},
	"ambush": {"name": "산길 기습", "need": "pass", "min_int": 50,
		"desc": "샛길로 고개를 넘어 뒤를 친다. 성공하면 고갯길의 이점이 사라지고 수비군이 흔들린다. 실패하면 매복에 걸린다."},
	"night_cross": {"name": "야간 도하", "need": "river", "min_int": 50,
		"desc": "밤에 몰래 강을 건넌다. 성공하면 강의 이점이 사라진다. 실패하면 강 한가운데서 화살 세례를 받는다."},
	"flood": {"name": "수공", "need": "river", "min_int": 75,
		"desc": "상류를 막았다가 한꺼번에 터뜨린다. 성공하면 물이 수비군과 성벽을 쓸어 간다. 강의 이점은 남는다."},
	"lure": {"name": "유인책", "min_int": 60,
		"desc": "거짓으로 물러나 수비군을 성 밖으로 끌어낸다. 성공하면 성벽 없이 들판에서 싸운다. 실패하면 역습을 받는다."},
}


## 이 장수가 이 길에서 쓸 수 있는 전술들
static func tactics_for(game, gid: String, ter: Dictionary) -> Array:
	var s = stats_of(game, gid)
	var out: Array = []
	for id in TACTICS:
		var t: Dictionary = TACTICS[id]
		if t.has("need") and str(ter.get(t["need"], "")) == "":
			continue
		if id != "front" and (gid == "" or s[2] < int(t.get("min_int", 0))):
			continue
		out.append(id)
	return out


## 전술이 먹힐 확률: 공격 장수의 지력이 수비 장수보다 높을수록
static func tactic_chance(game, a_gid: String, d_gid: String, tac: String) -> float:
	var ia: float = stats_of(game, a_gid)[2]
	var idf: float = stats_of(game, d_gid)[2]
	var p := 1.0
	match tac:
		"ambush": p = 0.4 + (ia - idf) / 100.0
		"night_cross": p = 0.45 + (ia - idf) / 100.0
		"flood": p = 0.25 + (ia - 70.0) / 80.0
		"lure": p = 0.3 + (ia - idf) / 120.0
	return clampf(p, 0.05, 0.9) if tac != "front" else 1.0


## 수비 측 지형 배율과 그 설명
static func terrain_mult(ter: Dictionary) -> float:
	var m := 1.0
	if str(ter.get("river", "")) != "":
		m *= RIVER_DEF
	if str(ter.get("pass", "")) != "":
		m *= PASS_DEF
	if ter.get("sea", false) and not ter.get("sea_won", false):
		m *= SEA_DEF
	if ter.get("site", "") == "fort":
		m *= FORT_DEF
	return m

static func fort_name(ter: Dictionary) -> String:
	return "요새" if str(ter.get("look", "")).ends_with("_modern") else "산성"


static func terrain_text(ter: Dictionary) -> String:
	var parts: Array = []
	if str(ter.get("river", "")) != "":
		parts.append("%s 건너기 (수비 +%d%%)" % [ter["river"], roundi((RIVER_DEF - 1.0) * 100)])
	if str(ter.get("pass", "")) != "":
		parts.append("%s 고갯길 (수비 +%d%%)" % [ter["pass"], roundi((PASS_DEF - 1.0) * 100)])
	if ter.get("sea_won", false):
		parts.append("바다에서 이겨 거침없이 상륙")
	elif ter.get("sea", false):
		parts.append("바다를 건너 상륙 (수비 +%d%%)" % roundi((SEA_DEF - 1.0) * 100))
	if ter.get("site", "") == "fort":
		parts.append("비탈 위의 %s (수비 +%d%%)" % [fort_name(ter), roundi((FORT_DEF - 1.0) * 100)])
	elif ter.get("site", "") == "town":
		parts.append("성벽 없는 시가")
	if str(ter.get("frozen", "")) != "":
		parts.append("%s이(가) 얼어 어디로든 건넌다" % ter["frozen"])
	return Josa.fix(" · ".join(parts)) if not parts.is_empty() else "평지"


static func stats_of(game, gid: String) -> Array:
	if gid == "" or not game.people.has(gid):
		return BASE_STATS
	return game.people[gid]["s"]


static func power(tr: float, s: Array, train: float, def: float = 0.0) -> float:
	return tr * (0.7 + s[0] / 200.0 + s[1] / 400.0) * (0.6 + train / 250.0) * (1.0 + def / WALL_DIV)


## 한 번에 끝까지 가는 자동 판정. 컴퓨터끼리의 싸움과 플레이어의 공격이 쓴다.
## 플레이어가 지키는 싸움은 같은 단계(open → step → result)를 Defence가 국면마다 끊어서 부른다.
static func fight(game, a: Dictionary, d: Dictionary) -> Dictionary:
	var st := open(game, a, d)
	if can_duel(game, a, d) and randf() < 0.35:
		duel(game, st)
	while not step(st):
		pass
	return result(st)


## 싸움을 연다: 공격 측 전술과 지형의 이점을 정한 상태를 돌려준다.
## d["counter"] = 수비 측 대비가 적 전술의 성공 확률을 깎는 만큼 (없으면 0)
static func open(game, a: Dictionary, d: Dictionary) -> Dictionary:
	var at: float = a["tr"]
	var dt: float = d["tr"]
	var def: float = d["def"]
	var rounds: Array = []
	# 지형과 전술
	var ter: Dictionary = d.get("terrain", {})
	var river: bool = str(ter.get("river", "")) != ""
	var pass_: bool = str(ter.get("pass", "")) != ""
	var walls := true
	var tac: String = a.get("tactic", "front")
	var tac_ok := true
	if tac != "front" and TACTICS.has(tac):
		tac_ok = randf() < tactic_chance(game, a["g"], d["g"], tac) - float(d.get("counter", 0.0))
		var tn: String = TACTICS[tac]["name"]
		var tt := ""
		match tac:
			"ambush":
				if tac_ok:
					pass_ = false; dt *= 0.92
					tt = "산길 기습 성공! 샛길로 고개를 넘어 수비군의 뒤를 쳤다."
				else:
					at *= 0.88
					tt = "산길 기습 실패. 고갯길에서 매복에 걸렸다."
			"night_cross":
				if tac_ok:
					river = false
					tt = "야간 도하 성공! 어둠을 틈타 %s을(를) 건넜다." % ter.get("river", "강")
				else:
					at *= 0.85
					tt = "야간 도하 실패. 강 한가운데서 화살 세례를 받았다."
			"flood":
				if tac_ok:
					dt *= 0.75; def *= 0.8
					tt = "수공 성공! 막았던 %s 물이 성을 덮쳤다." % ter.get("river", "강")
				else:
					at *= 0.95
					tt = "수공 실패. 둑이 일찍 터져 물이 흩어졌다."
			"lure":
				if tac_ok:
					walls = false
					tt = "유인책 성공! 수비군이 성 밖으로 나와 들판에서 맞붙었다."
				else:
					at *= 0.9
					tt = "유인책 실패. 거짓 퇴각을 간파한 수비군이 역습했다."
		rounds.append({"at": at, "dt": dt, "def": def, "key": true, "text": "[%s] %s" % [tn, tt]})
	var edge := Troops.edge(game, a.get("f", ""), d.get("f", ""))
	if edge != [1.0, 1.0]:
		rounds.append({"at": at, "dt": dt, "def": def, "key": true, "text": "무기: %s." % Troops.edge_text(game, a["f"], d["f"])})
	var tmul := 1.0
	if river:
		tmul *= RIVER_DEF
	if pass_:
		tmul *= PASS_DEF
	var sea: bool = ter.get("sea", false) and not ter.get("sea_won", false)
	var fort: bool = ter.get("site", "") == "fort" and walls      # 유인에 넘어가 들판으로 내려오면 비탈의 이점도 없다
	if sea:
		tmul *= SEA_DEF
	if fort:
		tmul *= FORT_DEF
	if tmul > 1.0:
		rounds.append({"at": at, "dt": dt, "def": def, "key": true, "text": "지형: 수비군이 %s의 이점을 안고 싸운다." % " · ".join(
			([str(ter["river"]) + " 강변"] if river else []) + ([str(ter["pass"]) + " 고갯길"] if pass_ else []) + (["물가"] if sea else []) + ([fort_name(ter) + " 비탈"] if fort else []))})
	return {"a": a, "d": d, "sa": stats_of(game, a["g"]), "sd": stats_of(game, d["g"]), "at": at, "dt": dt, "def": def,
		"walls": walls, "tmul": tmul, "edge": edge, "rounds": rounds, "duel": null, "tactic": tac, "tactic_ok": tac_ok,
		"r": 0, "deal": 1.0, "take": 1.0, "win": false, "rout": false}


static func can_duel(game, a: Dictionary, d: Dictionary) -> bool:
	return a["g"] != "" and d["g"] != "" and stats_of(game, a["g"])[1] >= 70 and stats_of(game, d["g"])[1] >= 70


## 두 장수의 일기토. 진 쪽 군사가 12% 흩어지고, 크게 지면 장수가 죽기도 한다.
static func duel(game, st: Dictionary) -> void:
	var a: Dictionary = st["a"]
	var d: Dictionary = st["d"]
	var ra: float = st["sa"][1] + randf() * 30.0
	var rd: float = st["sd"][1] + randf() * 30.0
	var aw = ra >= rd
	var win: String = a["g"] if aw else d["g"]
	var lose: String = d["g"] if aw else a["g"]
	var kill = absf(ra - rd) > 22.0 and randf() < 0.35
	st["duel"] = {"win": win, "lose": lose, "kill": kill, "attacker_won": aw}
	if aw:
		st["dt"] *= 0.88
	else:
		st["at"] *= 0.88
	var wn: String = game.people[win]["name"]
	var ln: String = game.people[lose]["name"]
	add_round(st, "일기토! %s과(와) %s이(가) 맞붙었다. %s의 승리%s." % [game.people[a["g"]]["name"], game.people[d["g"]]["name"], wn, (", " + ln + " 전사") if kill else ""], true)


static func add_round(st: Dictionary, text: String, key: bool) -> void:
	st["rounds"].append({"at": st["at"], "dt": st["dt"], "def": st["def"], "key": key, "text": Josa.fix(text)})


## 한 합을 싸운다. 승패가 갈렸거나 10합이 끝났으면 true.
## st["deal"] = 수비군이 주는 피해 배율, st["take"] = 수비군이 받는 피해 배율 (자동 판정은 둘 다 1)
static func step(st: Dictionary) -> bool:
	var a: Dictionary = st["a"]
	var d: Dictionary = st["d"]
	var sa: Array = st["sa"]
	var sd: Array = st["sd"]
	var at: float = st["at"]
	var dt: float = st["dt"]
	st["r"] += 1
	var pa = power(at, sa, a["train"])
	var pd = power(dt, sd, d["train"], st["def"] if st["walls"] else 0.0) * st["tmul"]
	var da = pd * 0.06 * randf_range(0.8, 1.2) * st["deal"] * st["edge"][1] / st["edge"][0]
	var dd = pa * 0.06 * randf_range(0.8, 1.2) * st["take"] * st["edge"][0] / st["edge"][1]
	var text = ""
	if sa[2] > sd[2] + 10 and d.get("weather", "") != "rain" and randf() < 0.2:
		dd += dt * 0.08
		text = "계략: 화공이 성안을 덮쳤다."
	elif sd[2] > sa[2] + 10 and randf() < 0.2:
		da += at * 0.08
		text = "계략: 복병이 공격군을 기습했다."
	st["at"] = maxf(0.0, at - da)
	st["dt"] = maxf(0.0, dt - dd)
	st["def"] = maxf(0.0, st["def"] - dd * 0.015)
	add_round(st, text if text != "" else "%d합: 공격군 %d 손실, 수비군 %d 손실" % [st["r"], int(da), int(dd)], text != "")
	if st["dt"] < 1.0:
		st["win"] = true
		return true
	if st["at"] < a["tr"] * 0.3:
		st["rout"] = true
		return true
	return st["r"] >= 10


static func result(st: Dictionary) -> Dictionary:
	return {"rounds": st["rounds"], "win": st["win"], "at": st["at"], "dt": 0.0 if st["win"] else st["dt"], "def": st["def"],
		"duel": st["duel"], "rout": st["rout"], "tactic": st["tactic"], "tactic_ok": st["tactic_ok"]}


static func odds(game, a: Dictionary, d: Dictionary, n: int = 40) -> float:
	var w = 0
	for i in n:
		if fight(game, a.duplicate(), d.duplicate())["win"]:
			w += 1
	return float(w) / n
