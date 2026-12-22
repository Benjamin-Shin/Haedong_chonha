class_name Speech
extends RefCounted
## 사람들의 말투. 글은 data/world/speech.json, 규칙은 docs/speech.md.
## 말은 말하는 사람의 갈래(kind)와 듣는 사람과의 높낮이(register), 두 가지로 고른다.
## 개인마다 다른 말투를 더할 때는 speech.json에 갈래를 더하고 kinds()의 맨 앞에 넣으면 된다.

const PATH := "res://data/world/speech.json"
static var _lines: Dictionary = {}


static func lines() -> Dictionary:
	if _lines.is_empty():
		_lines = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _lines


static func is_king(game, g: Dictionary) -> bool:
	return g["st"] == "act" and game.facs.has(g["f"]) and game.facs[g["f"]]["ruler"] == g["id"]


## 왕비·태후·공주 같은 왕실 여인.
static func is_queen(g: Dictionary) -> bool:
	if g["gender"] != "f":
		return false
	if g["royal"]:
		return true
	for w in ["왕후", "황후", "태후", "공주", "귀비"]:
		if g["name"].contains(w):
			return true
	var bio: String = str(g.get("bio", "")).get_slice(".", 0)
	return bio.contains("의 왕비") or bio.contains("의 황후")


## 말하는 사람 a의 갈래를 앞에서부터 찾을 순서로.
static func kinds(game, a: Dictionary, b: Dictionary) -> Array:
	if is_king(game, a):
		return ["king"]
	var out: Array = []
	if b["father"] == a["id"] and not is_king(game, b):
		out.append("parent")
	if is_queen(a):
		out.append("queen")
	if a["gender"] == "f":
		out.append("woman")
	elif a["st"] == "free":
		out.append("free")
	elif a["st"] == "civ":
		out.append("folk")
	else:
		if is_king(game, b):
			out.append("subject")
		out.append(Offices.track(a))
	out.append("any")
	return out


## 말높이를 정하는 지위. 5 이상 벌어지면 높임과 낮춤이 갈린다.
static func rank(game, g: Dictionary) -> int:
	game.pv(g)
	if is_king(game, g):
		return 100
	if is_queen(g):
		return 60
	if g["st"] == "civ":
		return 0 if g["cls"] in ["servant", "slave"] else 5
	if g["st"] != "act":
		return 20
	# 성주가 대신·재상 자리 대신 받은 명예 관등도 그만큼 높다 (Court._to_honor)
	var hon: int = g.get("hon", 0)
	var off: int = maxi(int(g["off"]), 4 if hon >= 4 else (3 if hon >= 2 else 0))
	return off * 10 + (5 if game.cities.has(g["c"]) and game.governor(g["c"]) == g["id"] else 0)


## a가 b에게 쓰는 말높이: "up"(높임) | "even"(하오) | "down"(낮춤)
static func register(game, a: Dictionary, b: Dictionary) -> String:
	if is_king(game, a):
		return "down"
	if is_king(game, b):
		return "up"
	if b["father"] == a["id"]:
		return "down"
	if a["father"] == b["id"]:
		return "up"
	var d := rank(game, b) - rank(game, a)
	# 재야 선비는 하급 관리에게도 말을 낮추지 않고, 벼슬아치도 재야를 하대하지 않는다
	if "free" in [a["st"], b["st"]] and absi(d) < 15:
		return "even"
	return "up" if d >= 5 else ("down" if d <= -5 else "even")


## a가 b를 부르는 말.
static func address(game, a: Dictionary, b: Dictionary) -> String:
	if is_king(game, a):
		return "그대"
	match register(game, a, b):
		"up":
			if is_king(game, b): return "전하"
			if a["father"] == b["id"]: return "어머님" if b["gender"] == "f" else "아버님"
			if is_queen(b): return "마마"
			if b["st"] == "act" and game.cities.has(b["c"]) and game.governor(b["c"]) == b["id"]: return "성주님"
			return "나리" if b["st"] == "act" and b["gender"] != "f" else "어르신"
		"even":
			return "공" if b["st"] == "act" and b["gender"] != "f" else "그대"
	return "그대" if is_queen(a) or b["gender"] == "f" else "자네"


## a가 b에게 이때(what) 할 말. 맞는 글이 없으면 "".
static func say(game, a_id: String, b_id: String, what: String) -> String:
	if not game.people.has(a_id) or not game.people.has(b_id):
		return ""
	var a: Dictionary = game.pv(game.people[a_id])
	var b: Dictionary = game.pv(game.people[b_id])
	var reg := register(game, a, b)
	if what == "sour" and is_king(game, b):
		what = "sour_king"   # 임금 앞에서 조정을 헐뜯지는 않는다
	for k in kinds(game, a, b):
		var opts: Array = lines().get(k, {}).get(reg, {}).get(what, [])
		if not opts.is_empty():
			return fill(game, a, b, opts.pick_random())
	return ""


static func fill(game, a: Dictionary, b: Dictionary, text: String) -> String:
	var c: String = a["c"]
	var cap: bool = game.cities.has(c) and game.capital(game.cities[c]["f"]) == c
	return Offices.josa(text.replace("{you}", address(game, a, b)).replace("{place}", "도읍" if cap else "이 성") \
		.replace("{city}", game.cities[c]["name"] if game.cities.has(c) else ""))


## 친밀도 v일 때 대화에서 할 말의 때.
static func mood(game, g: Dictionary, v: int) -> String:
	if v < -20: return "cold"
	if v < 20: return "new"
	if g["st"] != "civ" and not is_king(game, g) and int(g["loy"]) < 60: return "sour"
	if v < 50: return "known"
	return "close" if v < 80 else "devoted"
