class_name Crown
extends RefCounted
## 어느 나라든 군주가 바뀐 것을 창으로 알린다. 설명은 docs/offices.md.
## 왕위가 넘어가는 길이 여럿이라(수명, 처형, 찬탈, 역사 사건, 왕조 교체 …) 자리 알림(posting.gd)처럼
## 지난번에 본 군주(game.crowns)와 지금을 견주어 찾는다. 죽은 까닭은 kill_gen이 note()로 남긴다.


## 지금의 군주들을 이미 알린 것으로 친다 (새 판, 불러오기, 시대 넘기기)
static func seen(game) -> void:
	game.crowns.clear()
	game.crown_why.clear()
	for f in game.facs:
		var r: String = game.facs[f]["ruler"]
		if game.facs[f]["alive"] and r != "":
			game.crowns[f] = {"id": r, "fname": game.fname(f)}


## 죽은 사람과 까닭. ruled는 죽을 때 앉아 있던 왕위의 나라 (없으면 "")
static func note(game, id: String, why: String, ruled: String) -> void:
	if not game.skipping:
		game.crown_why[id] = {"why": why, "ruled": ruled}


## 지난번 뒤로 군주가 바뀐 나라들. 우리 나라가 맨 앞이다.
## 하나마다 {f, fname, old, new, text}. 새로 선 나라와 망한 나라는 넣지 않는다.
static func take(game) -> Array:
	var was: Dictionary = game.crowns.duplicate()
	var whys: Dictionary = game.crown_why.duplicate()
	seen(game)
	var out: Array = []
	for f in was:
		if not game.facs.has(f) or not game.facs[f]["alive"]:
			continue
		var old: String = was[f]["id"]
		var now: String = game.facs[f]["ruler"]
		if now == "":
			# 아직 이을 사람이 없다: 새 군주가 설 때 함께 알린다
			game.crowns[f] = was[f]
			if whys.has(old):
				game.crown_why[old] = whys[old]
			continue
		if now == old or not game.people.has(old) or not game.people.has(now):
			continue
		var row := {"f": f, "fname": game.fname(f), "old": old, "new": now,
			"text": _text(game, f, was[f], now, whys)}
		if f == game.player:
			out.push_front(row)
		else:
			out.append(row)
	return out


static func _text(game, f: String, was: Dictionary, now: String, whys: Dictionary) -> String:
	var old: Dictionary = game.people[was["id"]]
	var g: Dictionary = game.people[now]
	var s := ""
	if was["fname"] != game.fname(f):
		s += "%s의 이름이 %s(으)로 바뀌었다. " % [was["fname"], game.fname(f)]
	if old["st"] == "dead":
		s += "%s, %s. " % [old["name"], whys.get(old["id"], {}).get("why", "세상을 떠났다")]
	else:
		s += "%s이(가) 왕위에서 물러났다. " % old["name"]
	# 한 계절에 왕위가 두 번 넘어갔으면 그 사이에 왕이었던 사람도 적는다
	for id in whys:
		if whys[id]["ruled"] == f and id != old["id"] and id != now:
			s += "뒤를 이은 %s도 곧 %s. " % [game.people[id]["name"], whys[id]["why"]]
	var kin := ""
	if g.get("father") == old["id"]:
		kin = "딸 " if g.get("gender", "m") == "f" else "아들 "
	s += "%s%s이(가) 새 군주가 되었다." % [kin, g["name"]]
	return Offices.josa(s) + (Princes.told(game, now) if f == game.player else "")
