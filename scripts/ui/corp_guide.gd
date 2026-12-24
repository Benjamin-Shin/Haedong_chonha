class_name CorpGuide
extends Guide
## 현대 기업 가문의 길잡이와 도움말: 언제 다음 걸음으로 가는지, 어디를 가리키는지. 글은 data/era_contemporary/guide.json.

var screen: CorpScreen
var c: Corp


func _init(s: CorpScreen) -> void:
	screen = s
	c = s.c
	super(s.host, Corp.DIR + "guide.json", c.guide)


func step_read(id: String) -> bool:
	return id in ["goal", "business", "judge", "free"]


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
		"second":
			return c.businesses(f).size() > 1
	return false


func tip_urgent(id: String) -> bool:
	return id == "debt"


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
		"retire":
			return c.age(c.person(f["chair"])) >= 60
	return false


func marks(id: String) -> Array:
	var keys: Array = {"business": ["business"], "build": ["build"], "end": ["end"], "wait": ["end", "profit", "debt"], "judge": ["business"], "family": ["family"],
		"free": ["help"], "debt": ["money", "debt"], "labor": ["money"], "dirt": ["gov"], "heir": ["family"], "marry": ["family"], "license": ["gov"], "bid": ["rivals"],
		"ipo": ["money"], "retire": ["family"]}.get(id, [])
	var out: Array = []
	for k in keys:
		var w: Control = screen.spots.get(k)
		if is_instance_valid(w) and w.is_visible_in_tree():
			out.append(w.get_global_rect())
	# 도시를 고르는 걸음은 지도 위의 도시를, 도시를 벗어났으면 다시 그 도시를 가리킨다
	if id == "city" or id == "build" and screen.selected == "":
		var p: Vector2 = screen.map.get_global_transform_with_canvas() * GameData.city_pos[c.firm()["home"]]
		out.append(Rect2(p - Vector2(34, 30), Vector2(68, 76)))
	return out


func values() -> Dictionary:
	var f := c.firm()
	return {"home": c.city_def(f["home"])["name"], "ind": c.iname(c.businesses(f)[0]) if not c.businesses(f).is_empty() else "", "fail": Corp.FAIL_AT, "ap": Corp.AP, "war": Corp.WAR_TURNS,
		"sprawl": Corp.SPRAWL_FROM, "sprawl_pct": "%.1f" % (Corp.SPRAWL * 100), "unit": roundi(Corp.UNIT * 100), "turns": (c.end_year - c.start_year + 1) * 4, "industries": _industries()}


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
