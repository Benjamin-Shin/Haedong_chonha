class_name CorpGuide
extends Guide
## 현대와 미래 기업 가문의 길잡이와 도움말: 언제 다음 걸음으로 가는지, 어디를 가리키는지.
## 글은 data/era_contemporary/guide.json. 미래에서는 걸음을 data/era_future/guide.json의 것으로 바꾸고, 귀띔과 도움말은 그 뒤에 붙인다.

var screen: CorpScreen
var c: Corp


func _init(s: CorpScreen) -> void:
	screen = s
	c = s.c
	super(s.host, Corp.DIR + "guide.json", c.guide)
	if c.stage != "future":
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Future.DIR + "guide.json"))
	steps = d["steps"]
	GameData._merge_by_id(tips, d["tips"])
	GameData._merge_by_id(topics, d["topics"])


func step_read(id: String) -> bool:
	return id in ["goal", "business", "judge", "basics", "free"]


func step_done(id: String) -> bool:
	var f := c.firm()
	var grown: bool = c.businesses(f).size() > 1 or f["plants"].any(func(p): return p["at"] > 0) or c.t > 8
	match id:
		"city":
			return screen.selected == f["home"] or grown
		"build":
			return grown
		"end":
			return c.t > 0
		"wait":
			return c.t > 8 or c.t >= 2 and not f["plants"].any(func(p): return p["at"] > c.t)
		"family":
			return state.get("family", false) or f["heir"] != ""
		"open":
			return state.get("future", false)
		"tech":
			return not c.fut["tech"].is_empty() and c.t > 0
		"second":
			return c.businesses(f).size() > 1
	return false


func tip_urgent(id: String) -> bool:
	return id in ["debt", "f_window"]


func tip_ready(id: String) -> bool:
	var f := c.firm()
	var bs := c.businesses(f)
	match id:
		"debt":
			return f["distress"] > 0
		"idle":
			return bs.any(func(i): return CorpScreen.load_of(c, i) >= 0.0 and CorpScreen.load_of(c, i) < CorpScreen.LOAD_LOW)
		"labor":
			return f["labor"] < 42
		"dirt":
			return f["dirt"] >= 25
		"head":
			return bs.filter(func(i): return not f["head"].has(i)).size() > 2
		"sprawl":
			return bs.size() > Corp.SPRAWL_FROM
		"heir":
			return f["heir"] == "" and c.heirs(f).any(func(p): return c.age(p) >= 12)
		"marry":
			return not c.singles(c.me).is_empty()
		"license":
			return c.year() >= 1962 and c.open_inds().any(func(d): return d.get("license", false) and not f["lic"].get(d["id"], false))
		"bid":
			return c.year() >= 1962
		"ipo":
			return c.year() >= 1968 and not f["listed"]
		"export":
			return bs.any(func(i): return float(c.ind(i)["dom"]) < 0.7 and CorpScreen.load_of(c, i) >= 0.0 and CorpScreen.load_of(c, i) < CorpScreen.LOAD_HIGH) and f.get("office", {}).is_empty() and c.year() >= 1960
		"storm":
			return f.get("hit", false) and f.get("guard", {}).is_empty()
		"retire":
			return c.age(c.person(f["chair"])) >= 60
		"f_crisis":
			return c.fut["crisis"].values().max() >= 70
		"f_moon":
			return Future.moon_block(c) == "" and Future.moon_levels(c, c.me) == 0
		"f_window":
			return Future.mars_block(c) == "" and Future.window(c)
		"f_adopt":
			return c.adopt_block() != "아직 자라는 아이가 둘 있다." and not c.family(c.me).any(func(p): return c.age(p) < 40 and p["id"] != f["chair"])
	return false


func marks(id: String) -> Array:
	var keys: Array = {"business": ["business"], "build": ["build"], "end": ["end"], "wait": ["end", "profit", "debt"], "judge": ["business"], "family": ["family"],
		"free": ["help"], "debt": ["money", "debt"], "labor": ["money"], "dirt": ["gov"], "heir": ["family"], "marry": ["family"], "license": ["gov"], "bid": ["rivals"],
		"open": ["future"], "tech": ["future"], "f_crisis": ["future"], "f_moon": ["future"], "f_window": ["future"], "f_adopt": ["family"], "ipo": ["money"], "export": ["export"], "retire": ["family"]}.get(id, [])
	var out: Array = []
	for k in keys:
		var w := alive(screen.spots, k)
		if w != null and w.is_visible_in_tree():
			out.append(w.get_global_rect())
	# 도시를 고르는 걸음은 지도 위의 도시를, 도시를 벗어났으면 다시 그 도시를 가리킨다
	if id == "city" or id == "build" and screen.selected == "":
		var p: Vector2 = screen.map.get_global_transform_with_canvas() * GameData.city_pos[c.firm()["home"]]
		out.append(Rect2(p - Vector2(34, 30), Vector2(68, 76)))
	return out


func values() -> Dictionary:
	var f := c.firm()
	var out := {"home": c.city_def(f["home"])["name"], "ind": c.iname(c.businesses(f)[0]) if not c.businesses(f).is_empty() else "", "fail": Corp.FAIL_AT, "ap": Corp.AP, "war": Corp.WAR_TURNS,
		"sprawl": Corp.SPRAWL_FROM, "sprawl_pct": "%.1f" % (Corp.SPRAWL * 100), "repair": roundi(Corp.REPAIR * 100), "unit": roundi(Corp.UNIT * 100), "turns": (c.end_year - c.start_year + 1) * 4, "industries": _industries()}
	if c.stage == "future":
		out.merge({"union": Future.union_def(c)["name"], "people": Future.CITY_PEOPLE, "relief": roundi(Future.relief(c)), "share": Future.SHARE_INFL, "crew": Future.CREW, "town": Future.TOWN_YEAR})
	return out


func _industries() -> String:
	var t := ""
	for d in c.inds:
		var need: Array = []
		if d.get("port", false):
			need.append("항구 도시")
		if d.get("license", false):
			need.append("인가")
		t += "[color=#e8b64a]%s[/color]  %d년부터%s\n%s\n\n" % [d["name"], int(d["from"]), " · 필요한 것: " + ", ".join(need) if not need.is_empty() else "", d["desc"]]
	return t
