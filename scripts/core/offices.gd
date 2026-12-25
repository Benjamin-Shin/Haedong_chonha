class_name Offices
extends RefCounted
## 관등(몸에 붙는 지위)과 관직(맡은 자리)의 이름. 자료는 data/world/offices.json, 설명은 docs/offices.md.
## 규칙에 쓰는 값은 관직 단계 off(0~5)와 명예 관등 hon(0~7)뿐이고, 여기서는 그 값을 나라와 해에 맞는 이름으로 바꾼다.

const PATH := "res://data/world/offices.json"
const HON_MAX := 7            # 명예 관등의 끝 (신라: 태대각간)
const LOW_HON_MAX := 3        # 진골이 아닌 신라 사람의 명예 관등 끝 (사중아찬)
const COMMON := {"civ": ["벼슬 없음", "하급 문관", "중급 문관", "대신", "재상", "군주"],
	"mil": ["벼슬 없음", "하급 무관", "중급 무관", "장군", "대장군", "군주"]}
const COMMON_HON := ["", "5등 공신", "4등 공신", "3등 공신", "2등 공신", "1등 공신", "원훈", "으뜸 원훈"]

static var _systems: Dictionary = {}


static func system(f: String) -> Dictionary:
	if _systems.is_empty():
		_systems = JSON.parse_string(FileAccess.get_file_as_string(PATH))["systems"]
	return _systems.get(f, {})


## 문관("civ")인가 무관("mil")인가. 처음 볼 때 능력으로 정하고 그 뒤로는 바뀌지 않는다.
static func track(g: Dictionary) -> String:
	if not g.has("trk"):
		g["trk"] = "mil" if g["s"][0] + g["s"][1] > g["s"][2] + g["s"][3] else "civ"
	return g["trk"]

static func track_name(g: Dictionary) -> String:
	return "무관" if track(g) == "mil" else "문관"


## [시작 해, 이름] 목록에서 그 해의 이름
static func at_year(rows: Array, y: int) -> String:
	var out := ""
	for r in rows:
		if y >= int(r[0]):
			out = r[1]
	return out


## 골품. 신라에만 있고, 다른 나라는 ""
static func bone(game, g: Dictionary) -> String:
	var sys := system(g["f"])
	if not sys.get("bone", false):
		return ""
	if not g.has("bone"):
		game.pv(g)
		var clan := str(g["clan"])
		var high: bool = g["royal"] or clan in sys["bone_clans"] or (g["off"] >= 3 and not clan in sys["no_bone_clans"])
		g["bone"] = "진골" if high else "6두품"
	return g["bone"]

## 골품 때문에 대아찬 이상에 오를 수 없는가
static func capped(game, g: Dictionary) -> bool:
	return not bone(game, g) in ["", "진골"]


## 관직 단계의 이름 (지금 맡은 성은 따지지 않는다)
static func court_post(f: String, trk: String, off: int, y: int) -> String:
	var rung := Ladder.first_post(f, trk, off, y)
	if rung != "":
		return rung
	var rows: Dictionary = system(f).get("posts", {}).get(trk, {})
	return at_year(rows[str(off)], y) if rows.has(str(off)) else COMMON[trk][clampi(off, 0, 5)]

## 이 사람의 관직 이름 (맡은 성은 따지지 않는다). 벼슬 사다리가 있는 나라는 품계까지 적는다
static func own_post(game, g: Dictionary) -> String:
	var rung := Ladder.post(game, g)
	return "%s %s" % [Ladder.rank(game, g), rung] if rung != "" else court_post(g["f"], track(g), g["off"], game.year())

## 성을 맡은 사람의 직함: 큰 고을인지, 작은 성인지에 따라 다르다
static func governor_title(f: String, cid: String, trk: String, y: int) -> String:
	var gov: Dictionary = system(f).get("governor", {})
	if gov.is_empty():
		return "성주"
	if gov["special"].has(cid):
		return gov["special"][cid]
	if y >= int(gov["secondary"]["from"]) and cid in gov["secondary"]["cities"]:
		return at_year(gov["secondary"]["any"], y)
	if cid in gov["province"]["cities"]:
		return at_year(gov["province"]["any"], y)
	return at_year(gov["town"][trk], y)

## 이 사람이 지금 맡은 자리의 이름
static func post(game, g: Dictionary) -> String:
	game.pv(g)
	if g["st"] != "act":
		return "벼슬 없음"
	if game.facs.has(g["f"]) and game.facs[g["f"]]["ruler"] == g["id"]:
		return "군주"
	if Court.is_lord(game, g):
		return "%s %s" % [game.cities[g["c"]]["name"], governor_title(g["f"], g["c"], track(g), game.year())]
	var rung := Ladder.post(game, g)
	return rung if rung != "" else court_post(g["f"], track(g), g["off"], game.year())


## 관등의 이름. 관직 단계와 공적으로 정해지고, 명예 관등이 더 높으면 그것을 쓴다. 관등이 없는 나라는 공신 등급만 있다.
static func grade(game, g: Dictionary) -> String:
	game.pv(g)
	var off: int = g["off"]
	if g["st"] != "act" or off < 1 or off > 4 or game.facs.get(g["f"], {}).get("ruler", "") == g["id"]:
		return ""
	var sys := system(g["f"])
	var hon: int = g.get("hon", 0)
	if sys.is_empty():
		var rank := Ladder.rank(game, g)
		var given: String = COMMON_HON[clampi(hon, 0, HON_MAX)]
		return rank + " · " + given if rank != "" and given != "" else rank + given
	if capped(game, g):
		if hon > 0:
			return sys["low_honors"][mini(hon, LOW_HON_MAX) - 1]
	elif hon > 5:
		return sys["top_grades"][mini(hon, HON_MAX) - 6]
	var m := float(g["merit"])
	var n := 17
	match off:
		1: n = 17 - mini(5, int(m / 30.0 * 6))
		2: n = 11 - mini(5, int(m / 55.0 * 6))
		3: n = 5 - mini(2, int(m / 90.0 * 3))
		4: n = 1 if m >= 60 else 2
	if hon > 0:
		n = mini(n, 6 - hon)
	return sys["grades"][n - 1]

## 한 줄 요약: "사벌 군주 · 대아찬"
static func label(game, g: Dictionary) -> String:
	var gr := grade(game, g)
	return post(game, g) + (" · " + gr if gr != "" else "")


static func josa(text: String) -> String:
	return Josa.fix(text)


## 관직표 화면의 글 (BBCode)
static func table_text(f: String, fname: String, y: int) -> String:
	var t := "[color=#b9aa92]%s, %d년[/color]\n\n" % [fname, y]
	for off in [4, 3, 2, 1]:
		t += "[color=#e8b64a]%s[/color]  문관 %s · 무관 %s\n" % [["", "하급", "중급", "대신", "재상"][off], court_post(f, "civ", off, y), court_post(f, "mil", off, y)]
	t += "\n대신과 재상은 도읍에서 일합니다. 성주가 이 자리에 오르려면 성을 내놓고 도읍으로 가야 합니다. 성에 남으면 자리 대신 명예 관등을 받습니다.\n"
	var sys := system(f)
	if sys.is_empty():
		return t + "\n[color=#e8b64a]명예[/color]  %s\n\n[color=#b9aa92]이 나라의 이름은 아직 게임에서 정한 공통 이름입니다.[/color]" % " → ".join(COMMON_HON.slice(1))
	t += "\n[color=#e8b64a]관등[/color]  %s\n" % " · ".join(range(17).map(func(i): return "%d %s" % [i + 1, sys["grades"][i]]))
	t += "[color=#e8b64a]명예[/color]  진골: %s → %s\n　　　6두품: %s\n" % [" → ".join([5, 4, 3, 2, 1].map(func(i): return sys["grades"][i - 1])),
		" → ".join(sys["top_grades"]), " → ".join(sys["low_honors"])]
	t += "\n[color=#9fd0ff]기록에 있는 것[/color]\n"
	for s in sys["history"]:
		t += "· %s\n" % s
	t += "\n[color=#f0a48f]게임에서 정한 것[/color]\n"
	for s in sys["invented"]:
		t += "· %s\n" % s
	return t
