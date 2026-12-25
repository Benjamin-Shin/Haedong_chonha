class_name Ladder
extends RefCounted
## 벼슬 사다리: 큰 단계(off)를 나라마다 다른 품계로 잘게 나눈 칸(rung). 자료는 data/world/ladders.json, 설명은 docs/ladder.md.
##
## 다른 규칙은 모두 off로 셈하므로 여기서는 그 안의 칸만 다룬다. 주인공의 칸과 갈림길은 game.affairs의 rung, path에 있고,
## 다른 사람의 칸은 쌓은 공적으로 짐작해 이름에만 쓴다. 사다리가 없는 나라와 시대에서는 아무것도 하지 않는다.

const PATH := "res://data/world/ladders.json"
const FORK_AT := 4          # 갈림길을 고르는 칸
const WIDE_AT := 2          # 건의가 모든 성에 닿는 칸
const TWICE_AT := 5         # 건의가 두 번이 되는 칸
const HAND_AT := 8          # 할 일이 한 번 느는 칸
const TRUST_AT := 9         # 간언이 노여움을 사지 않는 칸
const KING_NEED := 10       # 당상에 오르는 데 드는 왕과의 친밀도. 저울이 공론으로 많이 기울었으면 보지 않는다
const PAY := [0, 10, 15, 25]    # 큰 단계 안에서 한 칸마다 더 받는 녹봉

static var _all: Dictionary = {}


## 이 나라의 사다리. 없으면 {}
static func system(f: String) -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var s: Dictionary = _all.get(f, {}) if f != "_doc" else {}
	var data: Node = Engine.get_main_loop().root.get_node("GameData")
	return s if not s.is_empty() and data.era_id in s["eras"] else {}

## 큰 단계 off에 든 첫 칸의 번호. 없으면 -1
static func first(f: String, off: int) -> int:
	var rows: Array = system(f).get("rungs", [])
	for i in rows.size():
		if int(rows[i]["off"]) == off:
			return i
	return -1

## 큰 단계 off가 몇 칸인가
static func size(f: String, off: int) -> int:
	return system(f).get("rungs", []).filter(func(r): return int(r["off"]) == off).size()

## 주인공의 사다리가 도는가: 찾아오는 일이 도는 판의, 사다리가 있는 나라
static func on(game) -> bool:
	return Affairs.on(game) and game.people.has(game.hero) and not system(game.people[game.hero]["f"]).is_empty()

## 이 사람이 선 칸의 번호. 벼슬이 없거나 사다리가 없으면 -1
static func at(game, g: Dictionary) -> int:
	var off := int(g.get("off", 0))
	var i := first(g["f"], off) if g["st"] == "act" else -1
	if i < 0:
		return -1
	var n := size(g["f"], off)
	if g["id"] == game.hero and Affairs.on(game):
		return i + (clampi(int(game.affairs["rung"]), 0, n - 1) if int(game.affairs["off"]) == off else 0)
	return i + clampi(int(g.get("merit", 0)) * n / int(game.MERIT_UP[off]), 0, n - 1)

## 주인공이 k번째 칸(0부터)이나 그 위에 섰는가
static func reached(game, k: int) -> bool:
	return on(game) and at(game, game.people[game.hero]) >= k


# ───────────── 이름 ─────────────
static func _name(f: String, i: int, trk: String, y: int, path := "") -> String:
	var r: Dictionary = system(f)["rungs"][i]
	return Offices.at_year(r.get("paths", {}).get(path, r[trk]), y)

## 맡은 자리: "홍문관 교리". 사다리가 없으면 ""
static func post(game, g: Dictionary) -> String:
	var i := at(game, g)
	if i < 0:
		return ""
	return _name(g["f"], i, Offices.track(g), game.year(), game.affairs["path"] if g["id"] == game.hero else "")

## 큰 단계의 첫 자리. 누구인지 모를 때 쓴다
static func first_post(f: String, trk: String, off: int, y: int) -> String:
	var i := first(f, off)
	return _name(f, i, trk, y) if i >= 0 else ""

## 품계: "정5품"
static func rank(game, g: Dictionary) -> String:
	var i := at(game, g)
	return system(g["f"])["rungs"][i]["name"] if i >= 0 else ""

static func path_name(game) -> String:
	var p: String = game.affairs["path"]
	return system(game.people[game.hero]["f"])["paths"][p]["name"] if on(game) and p != "" else ""


# ───────────── 오르내리기 ─────────────
## 큰 단계 안의 k번째 칸에 서려면 머물러야 하는 계절
static func _wait(game, k: int, n: int) -> int:
	return ceili(Affairs.stay(game) * float(k) / n)

static func _merit(game, k: int, n: int) -> int:
	return ceili(int(game.MERIT_UP[int(game.affairs["off"])]) * float(k) / n)

## 다음 칸이 같은 큰 단계 안에 있으면 [칸의 이름, 드는 공적, 남은 계절], 아니면 []
static func next(game) -> Array:
	if not on(game):
		return []
	var g: Dictionary = game.people[game.hero]
	var a: Dictionary = game.affairs
	var n := size(g["f"], int(a["off"]))
	var k := int(a["rung"]) + 1
	if g["st"] != "act" or k >= n:
		return []
	return [system(g["f"])["rungs"][first(g["f"], int(a["off"])) + k]["name"], _merit(game, k, n), maxi(0, int(a["since"]) + _wait(game, k, n) - game.t)]

## 계절마다: 머문 햇수와 공적이 차면 한 칸 오르고, 봄에는 걷는 길의 덕과 탓이 쌓인다.
static func season(game) -> void:
	if not on(game) or not Affairs.eligible(game):
		return
	var g: Dictionary = game.pv(game.people[game.hero])
	if game.season() == 0 and game.affairs["path"] != "":
		var p: Dictionary = system(g["f"])["paths"][game.affairs["path"]]
		var told := Affairs.apply_plain(game, p["yearly"])
		game.add_log("%s을(를) 걸은 지 또 한 해. %s" % [p["name"], told], "info")
	var nx := next(game)
	if nx.is_empty() or int(nx[2]) > 0 or int(g["merit"]) < int(nx[1]):
		return
	game.affairs["rung"] = int(game.affairs["rung"]) + 1
	var text := "%s에 올랐다." % nx[0]
	game.add_log("%s, %s" % [g["name"], text], "good")
	Posting.note(game, g["id"], text + gain_text(game, g))

## 새 칸에서 달라지는 것
static func gain_text(game, g: Dictionary) -> String:
	var i := at(game, g)
	var gain: String = system(g["f"])["rungs"][i]["gain"] if i >= 0 else ""
	return " 이제 %s." % gain if gain != "" else ""

## 작은 잘못으로 한 칸 내려간다. 큰 단계의 첫 칸이면 아래 단계의 끝 칸으로 간다. 더 내려갈 데가 없으면 false
static func demote(game) -> bool:
	if not on(game):
		return false
	Affairs.sync(game)
	var g: Dictionary = game.pv(game.people[game.hero])
	var a: Dictionary = game.affairs
	if int(a["rung"]) > 0:
		a["rung"] = int(a["rung"]) - 1
	elif int(g["off"]) > 1:
		g["off"] = int(g["off"]) - 1
		a["off"] = g["off"]
		a["rung"] = size(g["f"], int(g["off"])) - 1
	else:
		return false
	a["since"] = maxi(int(a["since"]), game.t - _wait(game, int(a["rung"]), size(g["f"], int(a["off"]))))
	return true


# ───────────── 칸이 주는 것 ─────────────
static func hands(game) -> int:
	return 1 if reached(game, HAND_AT) else 0

static func pay(game, g: Dictionary) -> int:
	var i := at(game, g)
	return (i - first(g["f"], int(g["off"]))) * PAY[clampi(int(g["off"]), 0, 3)] if i >= 0 else 0

## 당상에 오를 만큼 왕의 마음을 얻었는가: [지금, 드는 값]. 이 문턱이 없는 자리이거나 공론이 받쳐 주면 []
static func favor(game, g: Dictionary) -> Array:
	var king: String = game.facs.get(g["f"], {}).get("ruler", "")
	if king == "" or int(g["off"]) != 2 or not on(game) or int(game.affairs["scale"]) >= Affairs.LEAN:
		return []
	return [Bonds.bond(game, king, g["id"]), KING_NEED]


# ───────────── 관직표 ─────────────
static func table_text(game, f: String) -> String:
	var s := system(f)
	var mine := at(game, game.people[game.hero]) if game.people.has(game.hero) and game.people[game.hero]["f"] == f else -1
	var t := ""
	for i in range(s["rungs"].size() - 1, -1, -1):
		var r: Dictionary = s["rungs"][i]
		t += "[color=#%s]%s[/color]  문관 %s · 무관 %s\n" % ["9fd0ff" if i == mine else "e8b64a", r["name"], _name(f, i, "civ", game.year()), _name(f, i, "mil", game.year())]
		if r["gain"] != "":
			t += "　　%s\n" % r["gain"]
	t += "\n[color=#e8b64a]당상[/color]  정3품 당상에 오르려면 왕과의 친밀도가 %d은(는) 되어야 합니다. 저울이 공론 쪽으로 많이 기울었으면 왕도 막지 못합니다.\n" % KING_NEED
	t += "\n[color=#9fd0ff]기록에 있는 것[/color]\n" + "".join(s["source"].map(func(x): return "· %s\n" % x))
	return t + "\n[color=#f0a48f]게임에서 정한 것[/color]\n" + "".join(s["invented"].map(func(x): return "· %s\n" % x))
