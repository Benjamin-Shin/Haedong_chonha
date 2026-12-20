extends Node
## 시대 팩(data/<era>/*.json)을 읽어 정적 데이터를 제공한다.
## 게임 진행 중 바뀌는 값은 Game(game_state.gd)이 가진다.

const DEFAULT_ERA := "res://data/era_four"

var era: Dictionary = {}
var factions: Array = []
var relations: Array = []
var map: Dictionary = {}
var people: Array = []
var forks: Dictionary = {}
var forced_events: Array = []
var scripts: Dictionary = {}     # 사건 설명 스크립트: id -> 조건별 판본 목록 (event_scripts.json)
var clans: Dictionary = {}       # clan id -> {name, desc, sources}
var portraits: Dictionary = {}   # 초상화 출처 목록 (data/portraits.json)

var adj: Dictionary = {}        # city id -> Array[String]
var sea: Dictionary = {}        # "a|b" -> true (바닷길)
var city_pos: Dictionary = {}   # city id -> Vector2 (지도 좌표)


func load_era(dir: String = DEFAULT_ERA) -> void:
	era = _read(dir + "/era.json")
	var f: Dictionary = _read(dir + "/factions.json")
	factions = f["factions"]
	relations = f["relations"]
	map = _read(dir + "/map.json")
	people = _read(dir + "/people.json")["people"]
	forks = _read(dir + "/forks.json")
	forced_events = _read(dir + "/forced_events.json")["events"]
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
