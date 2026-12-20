class_name Battle
extends RefCounted
## 공성전 자동 판정. 프로토타입(HTML)과 같은 공식이다.
## side = { "g": 장수 id 또는 "", "tr": 병력, "train": 훈련, "def": 성벽(수비만) }

const BASE_STATS := [40, 40, 40, 40, 40]
const WALL_DIV := 1000.0   # 성벽 999면 수비력 2배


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
		var pd = power(dt, sd, d["train"], def)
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
			return {"rounds": rounds, "win": true, "at": at, "dt": 0.0, "def": def, "duel": duel, "rout": false}
		if at < a["tr"] * 0.3:
			return {"rounds": rounds, "win": false, "at": at, "dt": dt, "def": def, "duel": duel, "rout": true}
	return {"rounds": rounds, "win": false, "at": at, "dt": dt, "def": def, "duel": duel, "rout": false}


static func odds(game, a: Dictionary, d: Dictionary, n: int = 40) -> float:
	var w = 0
	for i in n:
		if fight(game, a.duplicate(), d.duplicate())["win"]:
			w += 1
	return float(w) / n
