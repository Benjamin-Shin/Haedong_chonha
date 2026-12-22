extends Node
## 시대 팩(data/<era>/*.json)을 읽어 정적 데이터를 제공한다.
## 게임 진행 중 바뀌는 값은 Game(game_state.gd)이 가진다.
##
## 시대 목록은 data/eras.json, 모든 시대가 함께 쓰는 지형은 data/world/geo.json에 있다.
## 시대 팩의 map.json은 도시·길·통일 대상만 두고, 지형 키(land, rivers 등)가 있으면 그 시대만 덮어쓴다.

const ERAS_PATH := "res://data/eras.json"
const GEO_PATH := "res://data/world/geo.json"
const DEFAULT_ERA := "four_kingdoms"

var eras: Array = []             # 시대 목록 (eras.json): 순서대로
var era_id = ""
var era: Dictionary = {}
var factions: Array = []
var relations: Array = []
var map: Dictionary = {}
var people: Array = []
var forks: Dictionary = {}
var forced_events: Array = []
var life_events: Array = []      # 생애 사건 (life_events.json의 events)
var life_scenarios: Array = []   # 인물의 일생 시작점 (life_events.json의 scenarios)
var scripts: Dictionary = {}     # 사건 설명 스크립트: id -> 조건별 판본 목록 (event_scripts.json)
var clans: Dictionary = {}       # clan id -> {name, desc, sources}
var portraits: Dictionary = {}   # 초상화 출처 목록 (data/portraits.json)
var extra_factions: Array = []   # 이전 시대에서 이어져 온 세력 정의 (이 시대 팩에는 없는 세력)

var adj: Dictionary = {}        # city id -> Array[String]
var sea: Dictionary = {}        # "a|b" -> true (바닷길)
var city_pos: Dictionary = {}   # city id -> Vector2 (지도 좌표)
var edge_terrain: Dictionary = {}   # "a|b" -> {river: 강 이름 또는 "", pass: 산맥 이름 또는 "", at: 지도 좌표(건너는 곳)}

var _geo: Dictionary = {}


func _init() -> void:
	eras = _read(ERAS_PATH)["eras"]


## 시대 팩을 읽는다. id를 비우면 첫 시대(사국시대).
func load_era(id: String = DEFAULT_ERA) -> void:
	if id == "":
		id = DEFAULT_ERA
	var def := era_def(id)
	assert(not def.is_empty(), "없는 시대입니다: " + id)
	var dir: String = "res://data/" + def["dir"]
	era_id = id
	era = _read(dir + "/era.json")
	var f: Dictionary = _read(dir + "/factions.json")
	factions = f["factions"]
	relations = f["relations"]
	extra_factions.clear()
	if _geo.is_empty():
		_geo = _read(GEO_PATH)
	map = _read(dir + "/map.json")
	for k in _geo:
		if not map.has(k):
			map[k] = _geo[k]
	people = _read(dir + "/people.json")["people"]
	forks = _read(dir + "/forks.json")
	forced_events = _read(dir + "/forced_events.json")["events"]
	life_events = []
	life_scenarios = []
	if FileAccess.file_exists(dir + "/life_events.json"):
		var le: Dictionary = _read(dir + "/life_events.json")
		life_events = le.get("events", [])
		life_scenarios = le.get("scenarios", [])
	scripts.clear()
	if FileAccess.file_exists(dir + "/event_scripts.json"):
		for sc in _read(dir + "/event_scripts.json")["scripts"]:
			if not scripts.has(sc["id"]):
				scripts[sc["id"]] = []
			scripts[sc["id"]].append(sc)
	clans.clear()
	for c in _read(dir + "/clans.json")["clans"]:
		clans[c["id"]] = c
	portraits = _read("res://data/portraits.json")
	adj.clear()
	sea.clear()
	city_pos.clear()
	for c in map["cities"]:
		adj[c["id"]] = []
		city_pos[c["id"]] = project(c["lon"], c["lat"])
	for e in map["edges"]:
		adj[e["a"]].append(e["b"])
		adj[e["b"]].append(e["a"])
		if e["sea"]:
			sea[e["a"] + "|" + e["b"]] = true
			sea[e["b"] + "|" + e["a"]] = true
	_build_terrain()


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


## 플레이할 수 있는 시대인지 (시대 팩이 들어 있는지).
func era_ready(id: String) -> bool:
	var e := era_def(id)
	return not e.is_empty() and e.get("status", "") == "ready"


## 이 시대의 특수 규칙 하나. 없으면 빈 사전 (era.json의 rules).
func rule(name: String) -> Dictionary:
	return era.get("rules", {}).get(name, {})


## 이전 시대에서 이어져 온 세력을 이 시대의 세력 목록에 더한다.
func add_faction(def: Dictionary) -> void:
	if not faction_def(def["id"]).is_empty():
		return
	factions.append(def)
	extra_factions.append(def)


func project(lon: float, lat: float) -> Vector2:
	var p: Dictionary = map["projection"]
	return Vector2((lon - p["lon0"]) * p["sx"], (p["lat0"] - lat) * p["sy"])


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
func portrait_path(person_id: String, gender: String) -> String:
	for e in portraits["entries"]:
		if e["person"] == person_id:
			return e["file"]
	return portraits["defaults"]["f" if gender == "f" else "m"]
