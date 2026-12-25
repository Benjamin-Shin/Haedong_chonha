class_name Posting
extends RefCounted
## 주인공의 자리(벼슬, 맡은 성, 머무는 성, 섬기는 나라)가 바뀐 것을 사건 화면으로 알린다. 설명은 docs/offices.md.
## 바뀌는 길이 여럿이라(승진, 왕의 부름, 패전, 역사 사건 …) 지난번 모습(game.posting)과 지금을 견주어 찾고,
## 바꾸는 쪽은 까닭만 note()로 남긴다. 한꺼번에 여러 가지가 바뀌면 한 장면에 모은다.


## 지금 모습. 시대가 바뀌면 성이 사라질 수 있으므로 이름도 함께 적는다.
static func _now(game) -> Dictionary:
	if game.mode == "nation" or not game.people.has(game.hero):
		return {}
	var g: Dictionary = game.pv(game.people[game.hero])
	if g["st"] in ["dead", "wait"]:
		return {}
	# 길을 가는 동안에는 떠난 성에 있는 것으로 친다. 지나는 성마다 알리지 않고 닿았을 때 한 번 알린다
	var at: String = g["trip"]["from"] if Travel.on(g) else g["c"]
	var c: Dictionary = game.cities.get(at, {})
	var act: bool = g["st"] == "act"
	var king: bool = game.hero_is_ruler()
	var gov: bool = act and not king and not c.is_empty() and c["f"] == g["f"] and game.governor(c["id"]) == g["id"]
	return {"id": g["id"], "name": g["name"], "act": act, "king": king, "off": int(g["off"]),
		"post": "군주" if king else (Offices.own_post(game, g) if act else ("귀양살이" if Peril.exiled(game, g) else "벼슬 없음")),
		"step": int(g["off"]) * 20 + maxi(0, Ladder.at(game, g)),
		"f": g["f"], "fname": game.fname(g["f"]) if game.facs.has(g["f"]) else "",
		"c": at, "cname": c.get("name", ""), "gov": c["id"] if gov else "", "gname": c["name"] if gov else ""}


## 지금 모습을 이미 알린 것으로 친다 (새 판, 불러오기, 스스로 고른 이동)
static func seen(game) -> void:
	game.posting = _now(game)
	game.posting_why.clear()


## 주인공에게 일어난 일의 까닭을 적어 둔다. 자리가 바뀌지 않았으면 쓰이지 않고 버려진다.
static func note(game, id: String, text: String) -> void:
	if id != "" and id == game.hero and game.mode != "nation" and not game.skipping and text != "":
		var s := Offices.josa(text)
		if not s in game.posting_why:
			game.posting_why.append(s)


## 지난번 뒤로 자리가 바뀌었으면 사건 장면(Game.stories와 같은 꼴)을 돌려주고, 아니면 {}.
static func take(game) -> Dictionary:
	var a: Dictionary = game.posting
	var b := _now(game)
	var why: Array = game.posting_why.duplicate()
	seen(game)
	if a.is_empty() or b.is_empty():
		return {}
	var heir: bool = a["id"] != b["id"]
	var moved: bool = a["c"] != b["c"]
	var rose: bool = b["act"] and (b["step"] > a.get("step", b["step"]) or b["king"] and not a["king"])
	var fell: bool = a["act"] and (not b["act"] or b["step"] < a.get("step", b["step"]) or a["king"] and not b["king"])
	var served: bool = a["act"] and b["act"] and a["f"] != b["f"]
	var gov: bool = a["gov"] != b["gov"]
	if not (heir or moved or rose or fell or served or gov):
		return {}

	if heir:
		why.append("%s의 뒤를 %s이(가) 이어 새 주인공이 되었다." % [a["name"], b["name"]])
	elif why.is_empty():
		why.append(_guess(game, a, b, moved, rose, fell, served))
	var rows: Array = []
	if heir:
		rows.append(["주인공", a["name"], b["name"]])
	if heir or rose or fell:
		rows.append(["벼슬", a["post"], b["post"]])
	if served:
		rows.append(["섬기는 나라", a["fname"], b["fname"]])
	if moved:
		rows.append(["머무는 성", a["cname"], b["cname"]])
	if gov and not b["king"]:
		rows.append(["맡은 성", a["gname"] if a["gov"] != "" else "없음", b["gname"] if b["gov"] != "" else "없음"])
	var text := Offices.josa("\n".join(why)) + "\n"
	for r in rows:
		text += "\n%s: %s" % [r[0], r[2] if r[1] == r[2] else "%s → [b]%s[/b]" % [r[1], r[2]]]
	var hint := _hint(game, a, b, gov)
	if hint != "":
		text += "\n\n" + Offices.josa(hint)
	return {"id": "posting", "art": [], "title": Offices.josa(_title(b, heir, moved, rose, fell, served, gov)), "date": game.date_str(),
		"lines": [{"who": b["id"], "name": b["name"], "portrait": game.portrait(b["id"]), "text": text, "plain": true}]}


static func _title(b: Dictionary, heir: bool, moved: bool, rose: bool, fell: bool, served: bool, gov: bool) -> String:
	if heir:
		return "%s이(가) 뒤를 잇다" % b["name"]
	var out: Array = []
	if rose:
		out.append("왕이 되다" if b["king"] else "%s에 오르다" % b["post"])
	elif fell:
		out.append("벼슬이 낮아지다" if b["act"] else "벼슬을 잃다")
	elif served:
		out.append("%s을(를) 섬기다" % b["fname"])
	if gov and b["gov"] != "":
		out.append("%s의 성주가 되다" % b["gname"])
	elif moved:
		out.append("%s(으)로 옮기다" % b["cname"])
	elif gov and not b["king"]:
		out.append("성주에서 물러나다")
	return " · ".join(out)


## 적어 둔 까닭이 없을 때, 바뀐 모습에서 까닭을 짐작한다
static func _guess(game, a: Dictionary, b: Dictionary, moved: bool, rose: bool, fell: bool, served: bool) -> String:
	if served:
		return "나라의 주인이 바뀌어 이제 %s을(를) 섬긴다." % b["fname"]
	if not b["act"]:
		return "섬기던 나라가 무너져 벼슬을 잃었다." if not game.facs.get(a["f"], {}).get("alive", false) else "벼슬에서 물러났다."
	if moved:
		if game.cities.has(a["c"]) and game.cities[a["c"]]["f"] != b["f"]:
			return "%s이(가) %s의 땅이 되어 %s(으)로 물러났다." % [a["cname"], game.fname(game.cities[a["c"]]["f"]), b["cname"]]
		return "나라의 명을 받아 %s(으)로 자리를 옮겼다." % b["cname"]
	if rose:
		return "공을 인정받아 벼슬이 올랐다."
	if fell:
		return "벼슬이 낮아졌다."
	if b["gov"] != "":
		return "%s에 있는 벼슬아치 가운데 으뜸이 되어 성을 맡았다." % b["gname"]
	var who: String = game.governor(b["c"]) if game.cities.has(b["c"]) else ""
	return "이제 %s은(는) %s이(가) 맡는다." % [a["gname"], game.people[who]["name"]] if who != "" else "%s의 성주에서 물러났다." % a["gname"]


## 바뀐 자리에서 할 수 있는 일
static func _hint(game, a: Dictionary, b: Dictionary, gov: bool) -> String:
	if b["king"]:
		return "이제 나라 전체를 명령할 수 있습니다." if not a["king"] else ""
	if not gov:
		return ""
	if b["gov"] != "":
		return "이제 %s의 내정과 군사를 직접 명령할 수 있습니다." % b["gname"]
	return "이제 %s에는 직접 명령할 수 없습니다.%s" % [a["gname"], " 대신 주인공 화면에서 왕에게 건의할 수 있습니다." if Petition.eligible(game) else ""]
