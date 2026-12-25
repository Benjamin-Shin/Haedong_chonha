class_name Troops
extends RefCounted
## 싸움에 나오는 부대: 역할 다섯(보·기·궁·포·책)에 어느 나라가 언제 무엇을 세우는가. 자료는 data/troops.json, 설명은 docs/skirmish.md.

## 역할의 기본값. beats = 강한 상대 역할들, gate = 성문을 부수는 힘
const ROLES := {
	"foot": {"mark": "보", "move": 4, "range": 1, "atk": 1.0, "def": 1.15, "gate": 1.3, "beats": ["horse"]},
	"horse": {"mark": "기", "move": 6, "range": 1, "atk": 1.15, "def": 1.0, "gate": 0.7, "beats": ["bow", "siege"]},
	"bow": {"mark": "궁", "move": 4, "range": 2, "atk": 0.9, "def": 0.85, "gate": 0.4, "beats": ["foot"], "shot": "arrow"},
	"siege": {"mark": "포", "move": 3, "range": 3, "atk": 0.9, "def": 0.6, "gate": 2.2, "beats": [], "min": 2},
	"sage": {"mark": "책", "move": 4, "range": 1, "atk": 0.6, "def": 0.85, "gate": 0.4, "beats": []},
}


## 부대 하나의 값: 역할의 기본값에 자료를 덮은 것
static func spec(game, id: String) -> Dictionary:
	var u: Dictionary = game.troops_data()["units"][id]
	var out: Dictionary = ROLES[u["role"]].duplicate()
	out.merge(u, true)
	out["id"] = id
	return out


## 이 줄이 지금 이 나라에 맞는가. tech가 적힌 줄은 플레이어의 나라에서는 해가 아니라 기술이 연다 (tech.gd).
static func fits(game, r: Dictionary, f: String) -> bool:
	if r.has("era") and not game.era_id in r["era"]:
		return false
	if r.has("tech") and f == game.player:
		return game.has_tech(f, r["tech"]) and (r.get("any", false) or not r.has("f") or f in r["f"]) and not f in r.get("not", [])
	return game.year() >= int(r.get("year", 0)) and (not r.has("f") or f in r["f"])


## 이 나라가 지금 세울 수 있는 부대: 역할 → 부대 id들 (새것이 앞)
static func roster(game, f: String) -> Dictionary:
	var out := {}
	for r in game.troops_data()["roster"]:
		if not fits(game, r, f):
			continue
		if r["unit"] == "":
			out.erase(r["role"])
			continue
		var role: String = game.troops_data()["units"][r["unit"]]["role"]
		out[role] = [r["unit"]] + (out.get(role, []) if r.get("also", false) else [])
	return out


## 무기의 세대
static func level(game, f: String) -> int:
	var lv := 1
	for r in game.troops_data()["levels"]:
		if fits(game, r, f):
			lv = int(r["level"])
	return lv


## 세대가 앞선 쪽의 병력이 몇 배인 셈인가: [공격 측, 수비 측]
static func edge(game, af: String, df: String) -> Array:
	if af == "" or df == "":
		return [1.0, 1.0]
	var gap := level(game, af) - level(game, df)
	var k := 1.0 + minf(absf(gap) * float(game.troops_data()["step"]), float(game.troops_data()["most"]))
	var out := [k, 1.0] if gap > 0 else [1.0, k]
	# 비행기처럼 세대와 따로 힘을 보태는 기술. 둘 다 가졌으면 비긴다
	var air: float = game.tech_war(af) - game.tech_war(df)
	if absf(air) > 0.001:
		out[0 if air > 0 else 1] *= 1.0 + absf(air)
	var low := minf(out[0], out[1])
	return [out[0] / low, out[1] / low]


static func edge_text(game, af: String, df: String) -> String:
	var e := edge(game, af, df)
	var k: float = maxf(e[0], e[1])
	if k <= 1.0:
		return ""
	return Josa.fix("%s의 무기가 앞선다 (병력이 %d%% 많은 셈)" % [game.fname(af if e[0] > 1.0 else df), roundi((k - 1.0) * 100)])
