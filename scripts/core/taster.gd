class_name Taster
extends RefCounted
## 웹 맛보기판: 짧고 쉬운 판 하나만 여는 빌드. 설명은 docs/taster.md, 판의 내용은 data/world/taster.json.
## 내보낼 때 붙인 기능 이름(taster)으로 켜진다. 시험에서는 forced로 켠다. 본편에서는 on()이 늘 거짓이다.

const FILE := "res://data/world/taster.json"
const ID := "taster"
const HOME := "https://haedongchonha-homepage.vercel.app"

static var forced := false
static var _data: Dictionary = {}


static func on() -> bool:
	return forced or OS.has_feature("taster")


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## 도전(Trials)과 같은 꼴의 판 정의
static func trial() -> Dictionary:
	return data()["trial"]


## 새로 시작한 판의 형편을 쉽게 고친다
static func setup(game) -> void:
	var s: Dictionary = data()["setup"]
	for k in s["nation"]:
		game.facs[game.player][k] = int(s["nation"][k])
	for id in s["cities"]:
		for k in s["cities"][id]:
			game.cities[id][k] = int(s["cities"][id][k])
	for k in s["diff"]:
		Difficulty.put(game, k, s["diff"][k])
	for id in s["known"]:
		Spy.reveal(game, id, 99)          # 칠 성은 처음부터 승산이 보인다
	for x in Goals.SPANS:
		game.goals["wait"][x] = 9999      # 네 해짜리 판이라 나라의 목표는 묻지 않는다
