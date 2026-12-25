class_name Difficulty
extends RefCounted
## 난이도: 싸움, 살림, 재해, 외교, 조정 다섯 칸을 이야기·보통·어려움으로 맞춘다. 설명은 docs/difficulty.md, 값은 data/world/difficulty.json.
## 상태는 Game.diff {칸: 단계 id}와 Game.diff_low {칸: 가장 낮았던 단계의 번호}에 담겨 함께 저장된다. 현대와 미래는 Corp의 같은 이름에 담긴다. 적히지 않은 칸은 보통이다.

const FILE := "res://data/world/difficulty.json"
const NORMAL := "normal"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data

static func levels() -> Array:
	return data()["levels"]

## 칸 목록. 현대와 미래(Corp)는 시장과 위기 두 칸이다
static func knobs(game = null) -> Array:
	return data()["corp_knobs" if game != null and "firms" in game else "knobs"]

static func _index(level: String) -> int:
	for i in levels().size():
		if levels()[i]["id"] == level:
			return i
	return 1


static func level(game, knob: String) -> String:
	return game.diff.get(knob, NORMAL)


## 칸 하나의 지금 값. 예: v(game, "fight", "grace")
static func v(game, knob: String, key: String) -> float:
	for k in knobs(game):
		if k["id"] == knob:
			return float(k["values"][key][_index(level(game, knob))])
	return 0.0


static func put(game, knob: String, lvl: String) -> void:
	game.diff[knob] = lvl
	game.diff_low[knob] = mini(int(game.diff_low.get(knob, 9)), _index(lvl))


static func put_all(game, lvl: String) -> void:
	for k in knobs(game):
		put(game, k["id"], lvl)


## 새 판의 난이도: {칸: 단계}. 지난 판의 기록은 지운다.
static func begin(game, picks: Dictionary) -> void:
	game.diff.clear()
	game.diff_low.clear()
	for k in knobs(game):
		put(game, k["id"], picks.get(k["id"], NORMAL))


static func _name(i: int) -> String:
	return levels()[i]["name"]

static func _describe(game, at: Callable) -> String:
	var ks := knobs(game)
	var ns: Array = ks.map(at)
	if ns.all(func(n): return n == ns[0]):
		return _name(ns[0])
	var parts: Array = []
	for i in ns.size():
		parts.append("%s %s" % [ks[i]["name"], _name(ns[i])])
	return " · ".join(parts)

## 지금 난이도를 적는 말: "보통", 칸마다 다르면 "싸움 어려움 · 살림 보통 · …"
static func text(game) -> String:
	return _describe(game, func(k): return _index(level(game, k["id"])))

## 이 판에서 가장 낮았던 난이도 (결산 창)
static func lowest(game) -> String:
	return _describe(game, func(k): return mini(int(game.diff_low.get(k["id"], 1)), _index(level(game, k["id"]))))
