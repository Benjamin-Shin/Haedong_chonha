extends Node
## 시대 팩(data/<era>/*.json)을 읽어 정적 데이터를 제공한다.
## 게임 진행 중 바뀌는 값은 Game(game_state.gd)이 가진다.
##
## 시대 목록은 data/eras.json, 모든 시대가 함께 쓰는 지형은 data/world/geo.json에 있다.
## 시대 팩의 map.json은 도시·길·통일 대상만 두고, 지형 키(land, rivers 등)가 있으면 그 시대만 덮어쓴다.

const ERAS_PATH := "res://data/eras.json"
const GEO_PATH := "res://data/world/geo.json"
const SURNAMES_PATH := "res://data/world/surnames.json"
## 인명 목록 파일 (data/world/names/<id>.json)
const NAME_BOOKS := ["goguryeo", "baekje", "silla", "gaya", "balhae", "later_three", "tamna", "goryeo", "joseon", "modern", "contemporary", "encyclopedia"]
const KIN_PATH := "res://data/world/kin.json"
## 인물 규모: 핵심 = people.json만, 표준·전체 = people_more.json에서 tier가 2 이하·3 이하인 인물까지 더한다.
const ROSTER := {1: ["핵심", "이름난 인물 위주. 신하 한 사람 한 사람이 귀하다."],
	2: ["표준", "장수와 재상까지. 나라마다 인재가 넉넉하다."],
	3: ["전체", "역사서와 백과사전에서 모은 인물 모두. 성마다 신하가 매우 많다."]}
const DEFAULT_ERA := "four_kingdoms"

var eras: Array = []             # 시대 목록 (eras.json): 순서대로
var era_id = ""
var era: Dictionary = {}
var factions: Array = []
var relations: Array = []
var map: Dictionary = {}
var people: Array = []
var roster := 1                  # 인물 규모 (ROSTER의 열쇠). load_era가 읽을 인물 수를 정한다
var variant := ""                # 시작 판도 (era.json variants의 id). ""이면 사료를 따른 기본 판도
var _base := ""                    # 이 시대가 빌려 쓰는 시대 팩의 자리 (era.json의 base). 없으면 ""
var variant_data: Dictionary = {}  # 고른 시작 판도의 자료 파일. 현대(corp.gd)가 단지·경쟁 기업·사건을 여기서 읽는다
var mods: Array = []             # 이 판에 넣은 이야기 꾸러미 (ModCheck.snapshot). 저장에 함께 남는다 (docs/mods.md)
var mod_people: Dictionary = {}  # 꾸러미가 새로 만든 인물 id -> 꾸러미 이름
var mod_events: Dictionary = {}  # 꾸러미의 사건 id -> 꾸러미 이름
var mod_start := ""              # 이 시대에 쓰는 꾸러미 시작 판도의 이름
var start_vassals: Array = []    # 시작할 때의 속국 [{vassal, to}] (시작 판도에서 온다)
var worlds: Array = []           # 이 시대의 가상 세계 자료 (era.json의 worlds)
var forks: Dictionary = {}
var forced_events: Array = []
var life_events: Array = []      # 생애 사건 (life_events.json의 events)
var life_scenarios: Array = []   # 인물의 일생 시작점 (life_events.json의 scenarios)
var scripts: Dictionary = {}     # 사건 설명 스크립트: id -> 조건별 판본 목록 (event_scripts.json)
var backgrounds: Dictionary = {} # 사건의 역사 배경: 글 id -> 글 (backgrounds.json, docs/backgrounds.md)
var _background_of: Dictionary = {}  # 사건·스크립트 id -> 배경 글 id
var clans: Dictionary = {}       # clan id -> {name, desc, sources}
var portraits: Dictionary = {}   # 초상화 출처 목록 (data/portraits.json)
var extra_factions: Array = []   # 이전 시대에서 이어져 온 세력 정의 (이 시대 팩에는 없는 세력)
var surnames: Array = []         # 나라별 성씨·본관 (data/world/surnames.json). 모든 시대가 함께 쓴다

var adj: Dictionary = {}        # city id -> Array[String]
var sea: Dictionary = {}        # "a|b" -> true (바닷길)
var city_pos: Dictionary = {}   # city id -> Vector2 (지도 좌표)
var troops: Dictionary = {}         # 싸움에 나오는 부대 (data/troops.json)
var ships: Dictionary = {}          # 배와 수군, 역사 속 해전 (data/ships.json)
var battle: Dictionary = {}         # 전장과 날씨 (data/battle.json)
var edge_terrain: Dictionary = {}   # "a|b" -> {river: 강 이름 또는 "", pass: 산맥 이름 또는 "", at: 지도 좌표(건너는 곳)}

var _geo: Dictionary = {}
var _villages: Dictionary = {}  # 군락인 도시 id -> true


func _init() -> void:
	eras = _read(ERAS_PATH)["eras"]
	surnames = _read(SURNAMES_PATH)["surnames"]


## 시대 팩을 읽는다. id를 비우면 첫 시대(사국시대).
func load_era(id: String = DEFAULT_ERA) -> void:
	if id == "":
		id = DEFAULT_ERA
	var def := era_def(id)
	assert(not def.is_empty(), "없는 시대입니다: " + id)
	var dir: String = "res://data/" + def["dir"]
	era_id = id
	era = _read(dir + "/era.json")
	_base = "res://data/" + era["base"] if era.has("base") else ""
	var f: Dictionary = _read(_file(dir, "/factions.json"))
	factions = f["factions"]
	relations = f["relations"]
	extra_factions.clear()
	if _geo.is_empty():
		_geo = _read(GEO_PATH)
	map = _read(_file(dir, "/map.json"))
	for k in _geo:
		if not map.has(k):
			map[k] = _geo[k]
	people = _read(_file(dir, "/people.json"))["people"] + _more_people(dir, roster)
	forks = _read(_file(dir, "/forks.json"))
	forced_events = _read(_file(dir, "/forced_events.json"))["events"]
	life_events = []
	life_scenarios = []
	if FileAccess.file_exists(_file(dir, "/life_events.json")):
		var le: Dictionary = _read(_file(dir, "/life_events.json"))
		life_events = le.get("events", [])
		life_scenarios = le.get("scenarios", [])
	scripts.clear()
	if FileAccess.file_exists(_file(dir, "/event_scripts.json")):
		for sc in _read(_file(dir, "/event_scripts.json"))["scripts"]:
			if not scripts.has(sc["id"]):
				scripts[sc["id"]] = []
			scripts[sc["id"]].append(sc)
	backgrounds.clear()
	_background_of.clear()
	if FileAccess.file_exists(_file(dir, "/backgrounds.json")):
		for b in _read(_file(dir, "/backgrounds.json"))["backgrounds"]:
			backgrounds[b["id"]] = b
			for k in b.get("for", [b["id"]]):
				_background_of[k] = b["id"]
	_add_worlds(dir)
	clans.clear()
	for c in _read(_file(dir, "/clans.json"))["clans"]:
		clans[c["id"]] = c
	_apply_variant(dir)
	_apply_mods()
	portraits = _read("res://data/portraits.json")
	battle = _read("res://data/battle.json")
	troops = _read("res://data/troops.json")
	ships = _read("res://data/ships.json")
	adj.clear()
	sea.clear()
	city_pos.clear()
	_villages.clear()
	for c in map["cities"]:
		if c.get("kind", "") == "village":
			_villages[c["id"]] = true
		adj[c["id"]] = []
		city_pos[c["id"]] = project(c["lon"], c["lat"])
	for e in map["edges"]:
		adj[e["a"]].append(e["b"])
		adj[e["b"]].append(e["a"])
		if e["sea"]:
			sea[e["a"] + "|" + e["b"]] = true
			sea[e["b"] + "|" + e["a"]] = true
	_build_terrain()


## 가상 역사의 사건 (era.json의 worlds, docs/worlds.md): 그 세계의 조건(needs)이 맞을 때만 일어나는 지어낸 사건·갈림길·글을 더한다.
## 모두 fiction 표시를 달아 화면과 연표에서 가상 역사로 보이게 한다.
func _add_worlds(dir: String) -> void:
	worlds = []
	for file in era.get("worlds", []):
		var w: Dictionary = _read(dir + "/" + file)
		worlds.append(w)
		era["rules"]["peace"] = era["rules"].get("peace", []) + w["peace"]
		for ev in w["events"] + w["forks"]:
			var needs: Dictionary = w["needs"].duplicate(true)
			needs.merge(ev.get("needs", {}), true)
			ev["needs"] = needs
			ev["fiction"] = true
		forced_events = forced_events + w["events"]
		forks["forks"] = forks["forks"] + w["forks"]
		for sc in w["scripts"]:
			sc["fiction"] = true
			if scripts.has(sc["id"]) and not str(sc["id"]).begins_with("gg_"):
				# 본디 있는 글(예: intro_carry)은 이 세계일 때만 앞서 쓴다
				sc["when"] = w["needs"].merged(sc.get("when", {}), true)
				scripts[sc["id"]].push_front(sc)
			else:
				scripts[sc["id"]] = scripts.get(sc["id"], []) + [sc]


## 그 시대의 가상 세계 자료 목록 (era.json의 worlds). 지금 읽어 둔 시대가 아니어도 된다
func worlds_of(id: String) -> Array:
	var def := era_def(id)
	if def.is_empty():
		return []
	var dir: String = "res://data/" + def["dir"]
	return _read(dir + "/era.json").get("worlds", []).map(func(f): return _read(dir + "/" + f))


## 시대 팩의 파일 자리. 이 팩에 없으면 era.json의 base에 적힌 시대의 것을 함께 쓴다 (미래는 현대의 지도를 쓴다).
func _file(dir: String, name: String) -> String:
	return _base + name if _base != "" and not FileAccess.file_exists(dir + name) else dir + name


## 사건이나 스크립트의 역사 배경 글 id. 없으면 "". 스크립트 id는 뒤의 _intro·_result 등을 떼고도 찾는다.
func background_of(id: String) -> String:
	if _background_of.has(id):
		return _background_of[id]
	for suffix in ["_intro", "_result", "_start", "_end", "_none"]:
		if id.ends_with(suffix):
			return _background_of.get(id.trim_suffix(suffix), "")
	return ""


## 시작 판도(variant)를 시대 팩 위에 덮어쓴다. 이 시대에 없는 판도면 기본 판도로 되돌린다.
## 도시·세력·인물·가문은 같은 id면 적힌 항목만 바꾸고 없으면 더한다. 규칙은 같은 이름을 통째로 바꾼다.
func _apply_variant(dir: String) -> void:
	start_vassals = []
	variant_data = {}
	var def := {}
	for v in era.get("variants", []):
		if v["id"] == variant:
			def = v
	if def.is_empty():
		variant = ""
		return
	var d: Dictionary = _read(_file(dir, "/" + def["file"]))
	variant_data = d
	_merge_by_id(map["cities"], d.get("cities", []))
	map["edges"].append_array(d.get("edges", []))
	for c in map["cities"]:
		c["owner"] = d.get("owners", {}).get(c["id"], c["owner"])
	_merge_by_id(factions, d.get("factions", []))
	_merge_by_id(people, d.get("people", []))
	relations.append_array(d.get("relations", []))
	for c in d.get("clans", []):
		clans[c["id"]] = c
	for sc in d.get("scripts", []):
		scripts[sc["id"]] = [sc]
	var rules: Dictionary = era.get("rules", {})
	rules.merge(d.get("rules", {}), true)
	for k in d.get("rules_add", {}):
		rules[k] = rules.get(k, []) + d["rules_add"][k]
	era["rules"] = rules
	start_vassals = d.get("vassals", [])


## 고른 꾸러미의 인물·가문·사건·시작 판도를 더한다. 자료는 ModCheck가 검사하고 빠진 칸을 채운 것이다.
## 시작 판도는 그 시대에서 시작할 때만 들어 있고, 다음 시대로 넘어가면 시대가 달라 쓰지 않는다.
func _apply_mods() -> void:
	mod_people = {}
	mod_events = {}
	mod_start = ""
	for src in mods:
		var m: Dictionary = src.duplicate(true)
		var s: Dictionary = m["start"]
		if s.get("era", "") == era_id:
			mod_start = s["name"]
			for c in map["cities"]:
				c["owner"] = s["owners"].get(c["id"], c["owner"])
			_merge_by_id(factions, s["factions"])
			for r in s["relations"]:
				relations = relations.filter(func(o): return not (o["a"] in [r["a"], r["b"]] and o["b"] in [r["a"], r["b"]]))
				relations.append(r)
			start_vassals = start_vassals.filter(func(o): return not s["vassals"].any(func(v): return v["vassal"] == o["vassal"])) + s["vassals"]
		var d: Dictionary = m["eras"].get(era_id, {})
		_merge_by_id(people, d.get("people", []))
		for p in d.get("people", []):
			if p.get("new", false):
				mod_people[p["id"]] = m["name"]
		for c in d.get("clans", []):
			clans[c["id"]] = c
		for ev in d.get("events", []):
			ev["fiction"] = true
			mod_events[ev["id"]] = m["name"]
			forced_events.append(ev)
		for sc in d.get("scripts", []):
			sc["fiction"] = true
			sc["mod"] = m["name"]
			sc["by"] = m["author"]
			scripts[sc["id"]] = [sc]
		if s.get("era", "") == era_id:
			for p in people:
				if s["rulers"].has(p["faction"]):
					p["ruler"] = s["rulers"][p["faction"]] == p["id"]
					p["royal"] = p["royal"] or p["ruler"]


static func _merge_by_id(base: Array, extra: Array) -> void:
	for x in extra:
		var hit := false
		for b in base:
			if b["id"] == x["id"]:
				b.merge(x, true)
				hit = true
				break
		if not hit:
			base.append(x)


## 시대 팩의 더 많은 인물 (people_more.json). 규모가 핵심이거나 파일이 없으면 빈 배열.
func _more_people(dir: String, tier: int) -> Array:
	if tier < 2 or not FileAccess.file_exists(dir + "/people_more.json"):
		return []
	return _read(dir + "/people_more.json")["people"].filter(func(p): return int(p["tier"]) <= tier)


## 이 시대에서 규모마다 나오는 인물 수: {1: n, 2: n, 3: n}
func roster_counts() -> Dictionary:
	var dir: String = "res://data/" + era_def(era_id)["dir"]
	var base: int = _read(_file(dir, "/people.json"))["people"].size()
	var more: Array = _more_people(dir, 3)
	return {1: base, 2: base + more.filter(func(p): return int(p["tier"]) <= 2).size(), 3: base + more.size()}


## 길마다 지형을 정한다: 지도의 강 줄기를 가로지르면 강 건너기, 산맥 능선을 넘으면 산길.
## 모든 시대가 같은 지형(geo.json)을 쓰므로 시대 팩마다 따로 적지 않아도 된다. map.json의 길에 terrain을 적으면 그것을 따른다.
func _build_terrain() -> void:
	edge_terrain.clear()
	var rnames: Array = map.get("river_names", [])
	for e in map["edges"]:
		if e["sea"]:
			continue
		var ca: Dictionary = city_def(e["a"])
		var cb: Dictionary = city_def(e["b"])
		var a := Vector2(ca["lon"], ca["lat"])
		var b := Vector2(cb["lon"], cb["lat"])
		var t := {"river": "", "pass": "", "at": (city_pos[e["a"]] + city_pos[e["b"]]) / 2.0}
		var rivers: Array = map.get("rivers", [])
		for i in rivers.size():
			var hit = _crosses(a, b, rivers[i])
			if hit != null:
				t["river"] = rnames[i] if i < rnames.size() else "강"
				hit = _on_drawn_river(a, b, hit, t["river"])
				t["at"] = project(hit.x, hit.y)
				break
		for rg in map.get("ranges", []):
			var hit2 = _crosses(a, b, rg["pts"])
			if hit2 != null:
				t["pass"] = rg["name"]
				if t["river"] == "":
					t["at"] = project(hit2.x, hit2.y)
				break
		if e.has("terrain"):
			t["river"] = e["terrain"].get("river", t["river"])
			t["pass"] = e["terrain"].get("pass", t["pass"])
		if t["river"] != "" or t["pass"] != "":
			edge_terrain[e["a"] + "|" + e["b"]] = t
			edge_terrain[e["b"] + "|" + e["a"]] = t


## 규칙이 쓰는 강 줄기(rivers)는 대강 그은 선이라, 나루는 화면에 그리는 강(river_art) 위로 옮긴다.
## 길이 그 강을 건너면 그 자리, 아니면 가장 가까운 물가.
func _on_drawn_river(a: Vector2, b: Vector2, hit: Vector2, river: String) -> Vector2:
	var best := hit
	var best_d := 0.7
	var other = null
	for r in map.get("river_art", []):
		var over = _crosses(a, b, r["pts"])
		if r["name"] != river:
			other = over if other == null else other
			continue
		if over != null:
			return over
		for p in r["pts"]:
			var q := Vector2(p[0], p[1])
			if q.distance_to(hit) < best_d:
				best_d = q.distance_to(hit)
				best = q
	# 그 강이 가까이 없으면 길이 실제로 건너는 다른 강에 놓는다
	return other if best == hit and other != null else best


## 선분 a-b가 꺾은선 pts([[경도, 위도], ...])와 만나는 첫 점. 없으면 null
static func _crosses(a: Vector2, b: Vector2, pts: Array) -> Variant:
	for i in pts.size() - 1:
		var p := Vector2(pts[i][0], pts[i][1])
		var q := Vector2(pts[i + 1][0], pts[i + 1][1])
		var hit = Geometry2D.segment_intersects_segment(a, b, p, q)
		if hit != null:
			return hit
	return null


## 두 성 사이 길의 지형. 지형이 없으면 빈 사전
func terrain(a: String, b: String) -> Dictionary:
	return edge_terrain.get(a + "|" + b, {})


func era_def(id: String) -> Dictionary:
	for e in eras:
		if e["id"] == id:
			return e
	return {}


## 판도를 안고 넘어갈 수 있는 시대인지 (시대 팩이 들어 있는지). 기업이 주인공인 현대(kind: corp)는 판도를 잇지 않는다.
func era_ready(id: String) -> bool:
	var e := era_def(id)
	return not e.is_empty() and e.get("status", "") == "ready" and e.get("kind", "") != "corp"


## 이 시대의 특수 규칙 하나. 없으면 빈 사전 (era.json의 rules).
func rule(name: String) -> Dictionary:
	return era.get("rules", {}).get(name, {})


## 이전 시대에서 이어져 온 세력을 이 시대의 세력 목록에 더한다.
func add_faction(def: Dictionary) -> void:
	if not faction_def(def["id"]).is_empty():
		return
	factions.append(def)
	extra_factions.append(def)


## 새 가문이 고를 수 있는 성씨: 이 세력·이 시대에 기록된 성씨 (pick이 true인 것). [{surname, label}] 목록.
## 같은 성(한자까지 같은)이 여러 갈래로 있으면 하나로 묶는다.
func surnames_for(fid: String) -> Array:
	var out: Array = []
	var seen := {}
	for s in surnames:
		if not s.get("pick", true) or not fid in s["factions"] or not era_id in s["eras"]:
			continue
		var hj: String = s.get("hanja", "")
		if seen.has(s["surname"] + hj):
			continue
		seen[s["surname"] + hj] = true
		out.append({"surname": s["surname"], "label": "%s%s · %s" % [s["surname"], "(%s)" % hj if hj != "" else "", s["rank"]]})
	return out


var _entries: Array = []          # 인명 목록 항목 모두
var _book_links: Dictionary = {}  # "시대:인물 id" -> 인명 목록 항목
var _packs: Dictionary = {}       # 시대 id -> {people, clans, factions} (백과가 지난 시대 인물을 찾을 때)


## 인명 목록의 모든 항목. 처음 부를 때 한 번 읽는다.
func _name_entries() -> Array:
	if _entries.is_empty():
		for b in NAME_BOOKS:
			_entries.append_array(_read("res://data/world/names/%s.json" % b)["names"])
	return _entries


## 게임 인물과 이어진 인명 목록 항목 (없으면 빈 사전). 인명 목록은 처음 부를 때 한 번 읽는다.
func name_entry_for(era: String, pid: String) -> Dictionary:
	if _book_links.is_empty():
		for e in _name_entries():
			for link in e.get("people", []):
				_book_links[link] = e
	return _book_links.get(era + ":" + pid, {})


## 어느 시대든 그 시대 팩의 인물·가문·세력 정의를 id로 찾는다. 지금 시대를 바꾸지 않는다.
func pack_def(era: String, kind: String, id) -> Dictionary:
	if not _packs.has(era):
		var def := era_def(era)
		if def.is_empty() or not era_ready(era):
			return {}
		var pack := {}
		for k in ["people", "clans", "factions"]:
			pack[k] = {}
			for x in _read("res://data/%s/%s.json" % [def["dir"], k])[k]:
				pack[k][x["id"]] = x
		for x in _more_people("res://data/" + def["dir"], 3):
			pack["people"][x["id"]] = x
		_packs[era] = pack
	return _packs[era][kind].get(id, {})


var _genealogy: RefCounted = null

## 성씨·본관별 족보 (data/world/kin.json과 인명 목록). 처음 부를 때 한 번 만든다.
func genealogy() -> RefCounted:
	if _genealogy == null:
		_genealogy = preload("res://scripts/core/genealogy.gd").new()
		var kin: Dictionary = _read(KIN_PATH)["nodes"] if FileAccess.file_exists(KIN_PATH) else {}
		_genealogy.build(kin, _name_entries(), surnames)
	return _genealogy


func surname_def(id) -> Dictionary:
	if id == null or str(id) == "":
		return {}
	for s in surnames:
		if s["id"] == id:
			return s
	return {}


func project(lon: float, lat: float) -> Vector2:
	var p: Dictionary = map["projection"]
	return Vector2((lon - p["lon0"]) * p["sx"], (p["lat0"] - lat) * p["sy"])


## 성이 아니라 군락(마을)인 곳인가 (map.json 도시의 kind가 "village")
func is_village(id: String) -> bool:
	return _villages.has(id)


func faction_def(id: String) -> Dictionary:
	for f in factions:
		if f["id"] == id:
			return f
	return {}


func faction_ids() -> Array:
	return factions.map(func(f): return f["id"])


func city_def(id: String) -> Dictionary:
	for c in map["cities"]:
		if c["id"] == id:
			return c
	return {}


func _read(path: String) -> Variant:
	var text = FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	assert(data != null, "JSON을 읽지 못했습니다: " + path)
	return data


## 인물 초상화 경로. 출처 목록에 등록된 그림이 없으면 성별 기본 초상화.
## 시대마다 다른 사람이 같은 번호를 쓰는 경우(t01: 사국 부민가한, 남북국 궁예)는 eras에 적은 시대에서만 쓴다.
func portrait_path(person_id: String, gender: String) -> String:
	for e in portraits["entries"]:
		if e["person"] == person_id and (not e.has("eras") or era_id in e["eras"]):
			return e["file"]
	return portraits["defaults"]["f" if gender == "f" else "m"]


## 성터가 어디로 알려져 있는지와 얼마나 확실한지 (map.json의 site, site_certainty). 적지 않은 성은 "".
const SITE_CERTAINTY := {
	"likely": "학계에서 유력하게 보는 자리",
	"area": "일대로만 짐작하는 자리",
	"site_only": "성터는 확인되지만 옛 이름은 몰라 오늘날 이름으로 적음",
}

func site_text(id: String) -> String:
	for c in map["cities"]:
		if c["id"] == id and c.has("site"):
			return "성터: %s (%s)" % [c["site"], SITE_CERTAINTY[c["site_certainty"]]]
	return ""
