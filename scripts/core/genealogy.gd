extends RefCounted
## 족보: 가족 관계(kin.json)와 인명 목록을 성씨·본관으로 묶는다. GameData.genealogy()로 처음 부를 때 한 번 만든다.
## 사람은 모두 id로 찾는다. 가족 관계가 있으면 그 마디 id, 없으면 인명 목록 항목의 id다.
## 한 줄기(아버지를 따라 이어진 사람들)는 성씨와 본관이 같다고 보고, 기록된 것 가운데 가장 많은 쪽을 따른다.

const NO_SURNAME := ""            # 성씨가 기록되지 않은 사람의 성씨 키. 본관 자리에는 나라를 쓴다
const NO_BON := ""                # 본관을 모르는 사람
## 한자가 모두 갖춰진 이름의 첫 글자를 성으로 읽어도 되는 나라. 그 앞 시대는 良品처럼 성이 아닌 글자가 많다
const SURNAMED := ["goryeo", "joseon", "modern", "contemporary", "korea", "south_korea", "north_korea"]
## 같은 가문을 달리 적은 본관
const SAME_BON := {"鄭영일": "연일", "洪당성": "남양", "姜진양": "진주"}
const COUNTRY := {"goguryeo": "고구려", "baekje": "백제", "silla": "신라", "gaya": "가야", "balhae": "발해", "taebong": "태봉",
	"hubaekje": "후백제", "hojok": "호족", "tamna": "탐라", "goryeo": "고려", "joseon": "조선", "modern": "근대", "contemporary": "현대",
	"korea": "대한제국·근대", "south_korea": "대한민국", "north_korea": "북한", "wa": "왜", "buyeo": "부여", "malgal": "말갈"}

var people: Dictionary = {}       # id -> {n 이름, h 한자, y [생년, 몰년], f 아버지 id, t 줄 세울 해, s 성씨 키, b 본관, e 인명 목록 항목}
var sons: Dictionary = {}         # id -> 자녀 id 목록
var clans: Dictionary = {}        # 성씨 키 -> {본관 -> {roots: 자손이 있는 뿌리, alone: 가족 기록이 없는 사람, count}}
var labels: Dictionary = {}       # 성씨 키 -> "김 (金)"

var _place: Dictionary = {}       # "시대:인물 id" -> id
var _links_of: Dictionary = {}    # id -> "시대:인물 id" 목록


func build(kin: Dictionary, entries: Array, surname_defs: Array) -> void:
	var defs := {}
	var known := {}               # 이름 첫머리로 알아볼 수 있는 성: "김金" -> true
	for s in surname_defs:
		defs[s["id"]] = s
		if s.get("hanja", "") != "":
			known[s["surname"] + s["hanja"]] = true
	var by_link := {}
	var by_id := {}
	for e in entries:
		by_id[e["id"]] = e
		for link in e.get("people", []):
			by_link[link] = e
		if e.get("bon") != null and str(e.get("hanja", "")) != "":
			known[str(e["name"]).left(1) + str(e["hanja"]).left(1)] = true
	var used := {}
	for id in kin:
		var n: Dictionary = kin[id]
		var e: Dictionary = {}
		for link in n.get("p", []):
			_place[link] = id
			if e.is_empty():
				e = by_link.get(link, {})
		if e.is_empty() and id.begins_with("e"):
			e = by_id.get("ek_" + id.substr(1), {})
		if not e.is_empty():
			used[e["id"]] = true
		people[id] = {"n": n["n"], "h": n.get("h", ""), "y": n.get("y", [null, null]), "f": n.get("f"), "sib": n.get("b", []), "e": e}
		if n.get("f") != null:
			if not sons.has(n["f"]):
				sons[n["f"]] = []
			sons[n["f"]].append(id)
	for e in entries:
		if not used.has(e["id"]):
			var hj = e.get("hanja")
			people[e["id"]] = {"n": e["name"], "h": "" if hj == null else hj, "y": [e.get("born"), e.get("died")], "f": null, "sib": [], "e": e}
			for link in e.get("people", []):
				if not _place.has(link):
					_place[link] = e["id"]
	for link in _place:
		if not _links_of.has(_place[link]):
			_links_of[_place[link]] = []
		_links_of[_place[link]].append(link)
	for id in people:
		if people[id]["f"] == null:
			_settle(id, defs, known)
	for c in clans.values():
		for b in c.values():
			b["roots"].sort_custom(_older)
			b["alone"].sort_custom(_older)


## 뿌리 하나와 그 자손 모두의 성씨·본관을 정하고 묶음에 넣는다.
func _settle(root: String, defs: Dictionary, known: Dictionary) -> void:
	var line := [root]
	var i := 0
	while i < line.size():
		line.append_array(sons.get(line[i], []))
		i += 1
	var written := {}             # 인명 목록에 적힌 성씨
	var read := {}                # 이름 첫머리에서 읽은 성씨
	var bons := {}
	var countries := {}
	var late := false
	for id in line:
		var p: Dictionary = people[id]
		var e: Dictionary = p["e"]
		var d: Dictionary = defs.get(e.get("surname"), {})
		var head := _head(p["n"], p["h"], known)
		if d.get("hanja", "") != "":
			# 같은 소리의 다른 성(나주 정씨 丁과 鄭)은 그 사람 이름의 한자를 따른다
			var k: String = d["surname"] + d["hanja"]
			_vote(written, head if head != "" and head.left(1) == k.left(1) else k)
		if head != "":
			_vote(read, head)
		var bon = e.get("bon") if e.get("bon") != null else d.get("bon")
		if bon != null:
			_vote(bons, str(bon).get_slice("(", 0).strip_edges())
		if e.has("country"):
			_vote(countries, e["country"])
			late = late or e["country"] in SURNAMED
	var s: String = _most(written)
	if s == "" and (late or countries.is_empty()):
		s = _most(read)
	var b: String = _most(bons)
	if s == "":
		b = COUNTRY.get(_most(countries), NO_BON)
	else:
		if s.right(1) == "柳":
			s = "류柳"               # 같은 성을 류로도 유로도 적는다
		b = SAME_BON.get(s.right(1) + b, b)
		labels[s] = "%s (%s)" % ["류·유" if s == "류柳" else s.left(s.length() / 2), s.right(s.length() / 2)]
	for j in range(line.size() - 1, -1, -1):
		var p: Dictionary = people[line[j]]
		p["s"] = s
		p["b"] = b
		p["t"] = _year(p, line[j])
	for id in line:
		if sons.has(id):
			sons[id].sort_custom(_older)
	if not clans.has(s):
		clans[s] = {}
	if not clans[s].has(b):
		clans[s][b] = {"roots": [], "alone": [], "count": 0}
	clans[s][b]["roots" if line.size() > 1 or not people[root]["sib"].is_empty() else "alone"].append(root)
	clans[s][b]["count"] += line.size()


## 이름과 한자의 첫머리가 알려진 성이면 "김金", 아니면 "".
func _head(name: String, hanja: String, known: Dictionary) -> String:
	for l in [2, 1]:
		if name.length() > l and hanja.length() > l and known.has(name.left(l) + hanja.left(l)):
			return name.left(l) + hanja.left(l)
	return ""


func _vote(box: Dictionary, k: String) -> void:
	box[k] = box.get(k, 0) + 1


func _most(box: Dictionary) -> String:
	var best := ""
	for k in box:
		if best == "" or box[k] > box[best]:
			best = k
	return best


## 줄 세울 해: 생년, 없으면 활동한 해에서 30년 앞, 그것도 없으면 맏이보다 30년 앞.
func _year(p: Dictionary, id: String) -> int:
	if p["y"][0] != null:
		return int(p["y"][0])
	if p["e"].get("year") != null:
		return int(p["e"]["year"]) - 30
	var t := 9999
	for c in sons.get(id, []):
		if people[c]["t"] != 9999:
			t = mini(t, people[c]["t"] - 30)
	return t


func _older(a: String, b: String) -> bool:
	return people[a]["t"] < people[b]["t"] if people[a]["t"] != people[b]["t"] else a < b


## 게임 인물의 족보 자리 (없으면 "").
func place(era: String, pid: String) -> String:
	return _place.get(era + ":" + pid, "")


## 이 사람과 이어진 게임 인물 "시대:인물 id" 목록.
func links(id: String) -> Array:
	return _links_of.get(id, [])


## 성씨 목록. 사람이 많은 순서이고, 성씨가 기록되지 않은 사람은 맨 뒤.
func surnames() -> Array:
	var out: Array = clans.keys().filter(func(s): return s != NO_SURNAME)
	var n := {}
	for s in clans:
		n[s] = size_of(s)
	out.sort_custom(func(a, b): return n[a] > n[b] if n[a] != n[b] else a < b)
	if clans.has(NO_SURNAME):
		out.append(NO_SURNAME)
	return out


func size_of(s: String) -> int:
	var n := 0
	for b in clans[s].values():
		n += b["count"]
	return n


## 이 성씨의 본관 목록. 사람이 많은 순서이고, 본관을 모르는 사람은 맨 뒤.
func bons(s: String) -> Array:
	var c: Dictionary = clans[s]
	var out: Array = c.keys()
	out.sort_custom(func(a, b):
		if (a == NO_BON) != (b == NO_BON):
			return b == NO_BON
		return c[a]["count"] > c[b]["count"] if c[a]["count"] != c[b]["count"] else a < b)
	return out


func surname_label(s: String) -> String:
	return "성씨 기록 없음" if s == NO_SURNAME else labels[s]


func bon_label(s: String, b: String) -> String:
	if b != NO_BON:
		return b
	return "나라 모름" if s == NO_SURNAME else "본관 모름"


## "안동 김씨"처럼 한 줄로 쓴 가문 이름. 성씨를 모르면 "".
func clan_name(id: String) -> String:
	var p: Dictionary = people.get(id, {})
	if p.is_empty() or p["s"] == NO_SURNAME:
		return ""
	var label: String = labels[p["s"]]
	if I18n.lang != "ko":                    # "정씨"만으로는 鄭인지 丁인지 몰라 한자까지 보고 옮긴다
		return ((I18n.tagged("본관", p["b"]) + " ") if p["b"] != NO_BON else "") + I18n.tagged("성씨", label.replace(" ", ""))
	return ((p["b"] + " ") if p["b"] != NO_BON else "") + label.get_slice(" ", 0) + "씨"


func years(id: String) -> String:
	var y: Array = people[id]["y"]
	if y[0] == null and y[1] == null:
		return ""
	return "%s–%s" % ["?" if y[0] == null else str(int(y[0])), "?" if y[1] == null else str(int(y[1]))]


## 이름·한자·다른 이름에 q가 들어 있는 사람. 이름이 똑같은 사람을 먼저, 그다음 나이 순서.
func find(q: String, limit: int) -> Array:
	var same: Array = []
	var part: Array = []
	for id in people:
		var p: Dictionary = people[id]
		if p["n"] == q or p["h"] == q:
			same.append(id)
		elif I18n.known(p["n"], q) or p["n"].contains(q) or p["h"].contains(q) or str(p["e"].get("alias", "")).contains(q) or str(p["e"].get("name", "")).contains(q):
			part.append(id)
	same.sort_custom(_older)
	part.sort_custom(_older)
	return (same + part).slice(0, limit)
