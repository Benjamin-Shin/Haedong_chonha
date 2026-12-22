class_name Battle
extends RefCounted
## 공성전 자동 판정. 프로토타입(HTML)과 같은 공식이다.
## side = { "g": 장수 id 또는 "", "tr": 병력, "train": 훈련, "def": 성벽(수비만) }

const BASE_STATS := [40, 40, 40, 40, 40]
const WALL_DIV := 1000.0   # 성벽 999면 수비력 2배

## 지형: 수비 측이 강 건너, 고개 너머에서 막으면 더 강하다 (d["terrain"] = GameData.terrain(공격 성, 수비 성))
const RIVER_DEF := 1.25
const PASS_DEF := 1.2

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
	return m

static func terrain_text(ter: Dictionary) -> String:
	var parts: Array = []
	if str(ter.get("river", "")) != "":
		parts.append("%s 건너기 (수비 +%d%%)" % [ter["river"], roundi((RIVER_DEF - 1.0) * 100)])
	if str(ter.get("pass", "")) != "":
		parts.append("%s 고갯길 (수비 +%d%%)" % [ter["pass"], roundi((PASS_DEF - 1.0) * 100)])
	return " · ".join(parts) if not parts.is_empty() else "평지"


static func stats_of(game, gid: String) -> Array:
	if gid == "" or not game.people.has(gid):
		return BASE_STATS
	return game.people[gid]["s"]


static func power(tr: float, s: Array, train: float, def: float = 0.0) -> float:
	return tr * (0.7 + s[0] / 200.0 + s[1] / 400.0) * (0.6 + train / 250.0) * (1.0 + def / WALL_DIV)


static func fight(game, a: Dictionary, d: Dictionary) -> Dictionary:
	var sa = stats_of(game, a["g"])
	var sd = stats_of(game, d["g"])
	var at: float = a["tr"]
	var dt: float = d["tr"]
	var def: float = d["def"]
	var rounds: Array = []
	var duel = null
	# 지형과 전술
	var ter: Dictionary = d.get("terrain", {})
	var river: bool = str(ter.get("river", "")) != ""
	var pass_: bool = str(ter.get("pass", "")) != ""
	var walls := true
	var tac: String = a.get("tactic", "front")
	var tac_ok := true
	if tac != "front" and TACTICS.has(tac):
		tac_ok = randf() < tactic_chance(game, a["g"], d["g"], tac)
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
	var tmul := 1.0
	if river:
		tmul *= RIVER_DEF
	if pass_:
		tmul *= PASS_DEF
	if tmul > 1.0:
		rounds.append({"at": at, "dt": dt, "def": def, "key": true, "text": "지형: 수비군이 %s의 이점을 안고 싸운다." % " · ".join(
			([str(ter["river"]) + " 강변"] if river else []) + ([str(ter["pass"]) + " 고갯길"] if pass_ else []))})
	if a["g"] != "" and d["g"] != "" and sa[1] >= 70 and sd[1] >= 70 and randf() < 0.35:
		var ra: float = sa[1] + randf() * 30.0
		var rd: float = sd[1] + randf() * 30.0
		var aw = ra >= rd
		var win: String = a["g"] if aw else d["g"]
		var lose: String = d["g"] if aw else a["g"]
		var kill = absf(ra - rd) > 22.0 and randf() < 0.35
		duel = {"win": win, "lose": lose, "kill": kill, "attacker_won": aw}
		if aw:
			dt *= 0.88
		else:
			at *= 0.88
		var wn: String = game.people[win]["name"]
		var ln: String = game.people[lose]["name"]
		rounds.append({"at": at, "dt": dt, "def": def, "key": true,
			"text": "일기토! %s와 %s가 맞붙었다. %s의 승리%s." % [game.people[a["g"]]["name"], game.people[d["g"]]["name"], wn, (", " + ln + " 전사") if kill else ""]})
	for r in range(1, 11):
		var pa = power(at, sa, a["train"])
		var pd = power(dt, sd, d["train"], def if walls else 0.0) * tmul
		var da = pd * 0.06 * randf_range(0.8, 1.2)
		var dd = pa * 0.06 * randf_range(0.8, 1.2)
		var text = ""
		if sa[2] > sd[2] + 10 and randf() < 0.2:
			dd += dt * 0.08
			text = "계략: 화공이 성안을 덮쳤다."
		elif sd[2] > sa[2] + 10 and randf() < 0.2:
			da += at * 0.08
			text = "계략: 복병이 공격군을 기습했다."
		at = maxf(0.0, at - da)
		dt = maxf(0.0, dt - dd)
		def = maxf(0.0, def - dd * 0.015)
		rounds.append({"at": at, "dt": dt, "def": def, "key": text != "",
			"text": text if text != "" else "%d합: 공격군 %d 손실, 수비군 %d 손실" % [r, int(da), int(dd)]})
		if dt < 1.0:
			return {"rounds": rounds, "win": true, "at": at, "dt": 0.0, "def": def, "duel": duel, "rout": false, "tactic": tac, "tactic_ok": tac_ok}
		if at < a["tr"] * 0.3:
			return {"rounds": rounds, "win": false, "at": at, "dt": dt, "def": def, "duel": duel, "rout": true, "tactic": tac, "tactic_ok": tac_ok}
	return {"rounds": rounds, "win": false, "at": at, "dt": dt, "def": def, "duel": duel, "rout": false, "tactic": tac, "tactic_ok": tac_ok}


static func odds(game, a: Dictionary, d: Dictionary, n: int = 40) -> float:
	var w = 0
	for i in n:
		if fight(game, a.duplicate(), d.duplicate())["win"]:
			w += 1
	return float(w) / n
