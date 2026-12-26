class_name Corp
extends RefCounted
## 현대와 미래의 규칙: 나라가 아니라 기업 가문을 이끈다. 미래(2030~)에만 있는 것은 future.gd. 화면은 scripts/ui/corp_screen.gd, 설명은 docs/corp.md.
##
## 전쟁 규칙(game_state.gd)과 따로 돈다. 자료는 data/era_contemporary/corp.json(업종·기업·출신)과 corp_events.json(역사 사건).
## 플레이어의 행동은 act_로 시작하고 {ok, msg}를 돌려준다. 플레이어가 답해야 하는 일은 prompts에 쌓이고 resolve()로 답한다.

const DIR := "res://data/era_contemporary/"
const SAVE_VERSION := 1
const FUTURE_YEAR := 2030        # 이 해부터 미래
const MODERN_END := 2029
const FUTURE_END := 2130
const SEASONS := ["봄", "여름", "가을", "겨울"]
const STATS := ["경영", "추진", "안목", "협상", "인망"]
const AP := 4                    # 계절마다 회장이 결재하는 횟수
const UNIT := 0.06               # 설비 한 단위 = 그 해 전국 시장의 6%
const FIXED := 0.05              # 설비는 놀아도 해마다가 아니라 계절마다 이만큼 든다 (설비 매출 능력 대비)
const FAIL_AT := 4               # 자금난이 이만큼 이어지면 부도
const WAR_TURNS := 4
const SPRAWL := 0.006            # 업종이 SPRAWL_FROM을 넘으면 하나마다 모든 사업의 이익률이 이만큼 깎인다
const SPRAWL_FROM := 5
const AI_EDGE := 0.015           # 컴퓨터 기업의 이익률 덤 (플레이어보다 서투른 몫)
const REACH := [0.8, 0.95, 1.1, 1.25]   # 해외 지사 단계마다 그 나라 손님에게 보이는 정도
const GUARD := 0.5               # 둑을 쌓은 도시가 재해에 다치는 몫
const REPAIR := 0.7              # 부서진 설비를 고치는 값 (새로 짓는 값의 몇 배)
const MIN_RIVALS := 5            # 경쟁 기업이 이보다 적으면 새 기업이 일어선다
const NEWCOMERS := ["가온누리", "두레박", "먼동", "솔바람", "미리내", "너울가지", "한마루터", "샛별돌", "별마루", "온새미", "한울벗", "늘봄터", "아라찬", "도담길", "하늬누리", "여울목", "새녘", "마루벼리"]
const ADULT := 20
## 해마다 아이가 태어날 확률: [이 해 전까지, 이미 있는 자녀 수 차례의 확률]. 끝을 넘으면 더 낳지 않는다.
## 평생 낳는 수가 1950·60년대에 혼인하면 서넛, 70·80년대는 둘이나 셋, 90년대는 1.5명쯤, 2000년부터는 하나도 귀하게 맞췄다.
const BIRTH_P := [[1970, [0.45, 0.4, 0.3, 0.15, 0.05]], [1990, [0.45, 0.25, 0.06, 0.02]], [2000, [0.35, 0.04, 0.01]], [9999, [0.07, 0.01]]]
const PRICE := {-1: "싸게", 0: "보통", 1: "비싸게"}
const RD := ["안 함", "조금", "넉넉히", "전력"]
const RD_COST := [0.0, 0.015, 0.035, 0.06]
const RD_GOAL := [0.55, 0.85, 1.08, 1.3]
const WAGE := ["짜게", "남들만큼", "후하게"]
const SURNAMES := ["강", "고", "권", "김", "나", "남", "문", "민", "박", "배", "백", "서", "성", "손", "송", "신", "안", "양", "오", "유", "윤", "이", "임", "장", "전", "정", "조", "차", "천", "최", "하", "한", "허", "홍", "황"]
const KIN := {"plain": ["연애결혼", "인망과 평판이 오른다"], "official": ["관료 집안", "정·관계 영향력이 오르고 유착도 조금 쌓인다"],
	"scholar": ["학자 집안", "모든 사업의 기술이 오른다"], "banker": ["은행가 집안", "대출 한도가 늘어난다"]}

var trial: Dictionary = {}                      # 도전 모드로 시작한 판 (trials.gd). 보통 판이면 비어 있다
static var save_path := "user://save_corp.save"   # 시험은 다른 파일을 쓴다

var rng := RandomNumberGenerator.new()
var inds: Array = []             # 업종 정의 (corp.json)
var scale_pts: Array = []
var rate_pts: Array = []
var estates: Array = []
var exports: Array = []          # 수출 시장 정의 (corp.json)
var event_defs: Array = []
var _cities: Dictionary = {}     # 도시 id -> 정의 (map.json)
var _open: Array = []            # 기업이 들어갈 수 있는 도시 id

# ── 저장하는 값 ──
var t := 0
var start_year := 1953
var variant := ""                # 가상 역사 (GameData.variant). ""이면 실제 역사
var end_year := MODERN_END
var stage := "contemporary"      # "contemporary" | "future". 저장에 남아 어느 시대인지 알려 준다
var fut: Dictionary = {}         # 미래의 위기, 기술, 달, 화성, 통일 (future.gd)
var me := ""                     # 플레이어 기업 id
var firms: Dictionary = {}
var people: Dictionary = {}
var ap := AP
var mods: Array = []             # 경기·이익률·금리에 붙은 한시 효과 {k, ind, v, until}. 수출(export)은 to에 시장 id가 더 붙는다
var wars: Array = []             # 출혈 경쟁 {a, b, ind, until}
var ties: Dictionary = {}        # 우리와 다른 기업의 은혜와 원한 {기업: {v, why}} (corp_kin.gd)
var sale: Array = []             # 나온 매물 {from, ind, plants, until}
var fired: Dictionary = {}
var stories: Array = []          # 화면에 보여 줄 사건 {id, title, date, lines}
var prompts: Array = []          # 플레이어가 답할 일 {kind, title, text, options, ...}
var log_lines: Array = []
var chron: Array = []
var trail: Array = []            # 해마다의 재계 순위와 회장 {y, rank, h}. 엔딩의 돌아보기에 쓴다 (epilogue.gd)
var births: Array = []           # 이번 계절에 우리 가문에 태어났고 아직 창으로 알리지 않은 아이 {id, parent, notes}. 답이 없어도 놀이는 이어진다
var over := ""                   # "" | "bankrupt" | "line" | "end" | "mars" | "union"
var gen := 1                     # 몇 대 회장인가
var next_id := 0
var feats: Dictionary = {}       # 이 회사가 이룬 업적 {id: 해} (feats.gd)
var market: Dictionary = {}      # 업종 -> {size, share: {기업: 몫}}
var city_share: Dictionary = {}  # 도시 -> {기업: 매출}, "_all" = 도시 내수 전체
var diff: Dictionary = {}        # 난이도 {칸: 단계} (difficulty.gd). 비어 있으면 보통
var diff_low: Dictionary = {}    # 이 판에서 가장 낮았던 단계 {칸: 번호}
var guide: Dictionary = {}       # 길잡이가 어디까지 왔는지 (scripts/ui/guide.gd)

const SAVED := ["variant", "t", "start_year", "end_year", "me", "firms", "people", "ap", "mods", "wars", "sale", "fired", "stories", "prompts",
	"log_lines", "chron", "over", "gen", "next_id", "market", "city_share", "guide", "stage", "fut", "trail", "feats", "diff", "diff_low", "ties", "trial"]


func _init() -> void:
	rng.randomize()
	var d := _read("corp.json")
	inds = d["industries"]
	scale_pts = d["scale"]
	rate_pts = d["rate"]
	estates = d["estates"]
	exports = d["exports"]
	event_defs = _read("corp_events.json")["events"]
	variant = GameData.variant
	if variant != "":
		estates = GameData.variant_data["corp"]["estates"]
		GameData._merge_by_id(exports, GameData.variant_data["corp"].get("exports", []))
		event_defs = GameData.variant_data["events"].duplicate()
	event_defs = event_defs + Future.events(variant)
	for c in GameData.map["cities"]:
		_cities[c["id"]] = c
		if not c.get("closed", false):
			_open.append(c["id"])


static func _read(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + file))


static func origins() -> Array:
	return _read("corp.json")["origins"]


# ───────────── 시간과 자료 ─────────────
func year() -> int:
	return start_year + t / 4

func season() -> int:
	return t % 4

func date_str() -> String:
	return when_str(t, start_year, end_year)

## 마지막 겨울을 넘기면 t는 이듬해 봄을 가리킨 채 결산한다. 없는 해가 보이지 않게 마지막 해의 겨울로 적는다
static func when_str(at_t: int, from: int, last: int) -> String:
	var n := mini(at_t, (last + 1 - from) * 4 - 1)
	return "%d년 %s" % [from + n / 4, SEASONS[n % 4]]

func now() -> float:
	return start_year + t / 4.0

## [[해, 값], ...]을 곧은 선으로 이어 읽는다.
static func at(pts: Array, y: float) -> float:
	if y <= pts[0][0]:
		return pts[0][1]
	for i in pts.size() - 1:
		if y <= pts[i + 1][0]:
			return lerpf(pts[i][1], pts[i + 1][1], (y - pts[i][0]) / (pts[i + 1][0] - pts[i][0]))
	return pts[-1][1]

## 그 해의 돈 크기. 사건과 행동의 비용에 곱한다.
func scale() -> float:
	return at(scale_pts, now())

func ind(id: String) -> Dictionary:
	for i in inds:
		if i["id"] == id:
			return i
	return {}

func iname(id: String) -> String:
	return ind(id)["name"]

func open_inds() -> Array:
	return inds.filter(func(i): return year() >= int(i["from"]))

func mod(kind: String, id: String = "") -> float:
	var v := 1.0 if kind in ["demand", "limit"] else 0.0
	for m in mods:
		if m["k"] != kind or not (m.get("ind", "all") in ["all", id]):
			continue
		if kind in ["demand", "limit"]:
			v *= m["v"]
		else:
			v += m["v"]
	return v

func demand(id: String) -> float:
	return at(ind(id)["demand"], now()) * mod("demand", id) * Future.demand(self, id)

## 수출 시장마다 한 계절에 사 가는 양 {시장: 양}. 업종마다 잘 팔리는 나라가 다르고(likes), 사건이 시장을 따로 흔든다.
func outside(id: String) -> Dictionary:
	var all: float = demand(id) * (1.0 - float(ind(id)["dom"]))
	var out := {}
	var sum := 0.0
	for m in exports:
		out[m["id"]] = at(m["weight"], now()) * float(m["likes"].get(id, 1.0))
		sum += out[m["id"]]
	for k in out:
		out[k] *= all / sum * export_mod(k, id)
	return out

## 사건이 이 수출 시장을 몇 배로 만들었는가
func export_mod(to: String, id: String) -> float:
	var v := 1.0
	for m in mods:
		if m["k"] == "export" and m["to"] in ["all", to] and m["ind"] in ["all", id]:
			v *= m["v"]
	return v

## 국내와 수출을 합친 한 계절 시장
func size_of(id: String) -> float:
	var v: float = demand(id) * float(ind(id)["dom"])
	for q in outside(id).values():
		v += q
	return v

func export_def(to: String) -> Dictionary:
	for m in exports:
		if m["id"] == to:
			return m
	return {}

func office(f: Dictionary, to: String) -> int:
	return f.get("office", {}).get(to, 0)

## 설비 한 단위의 크기(한 계절 매출 능력)와 값
func unit(id: String) -> float:
	return at(ind(id)["demand"], now()) * UNIT

## f를 주면 그 회장의 추진만큼 깎은 값
func unit_cost(id: String, city: String = "", f: Dictionary = {}) -> float:
	return unit(id) * float(ind(id)["k"]) * (0.85 if estate(city, id) != "" else 1.0) * (1.0 - (drive_cut(f) if not f.is_empty() else 0.0))

## 회장의 추진이 깎아 주는 공장 값의 비율: 50을 넘는 3마다 1%, 많아야 15%
func drive_cut(f: Dictionary) -> float:
	return clampf((chair_stat(f, 1) - 50) / 300.0, 0.0, 0.15)

## 이 도시가 이 업종을 밀어주는 단지면 단지 이름
func estate(city: String, id: String) -> String:
	for e in estates:
		if e["city"] == city and year() >= int(e["from"]) and id in e["inds"]:
			return e["name"]
	return ""

func city_def(id: String) -> Dictionary:
	return _cities[id]

## 닫혀 있던 도시를 연다 (통일이나 연합이 한 걸음 나아갔을 때). 지도 자료를 바꾸므로 불러올 때도 다시 부른다.
func open_city(id: String, w: float, port: bool) -> void:
	var d := city_def(id)
	d.merge({"closed": false, "weight": [[FUTURE_YEAR, w]], "port": port}, true)
	if not id in _open:
		_open.append(id)

## 기업이 들어갈 수 있는 도시 id
func open_cities() -> Array:
	return _open.duplicate()

func weight(city: String) -> float:
	return at(city_def(city)["weight"], now())

func rate() -> float:
	return maxf(0.03, at(rate_pts, now()) + mod("rate"))

static func money(v: float) -> String:
	var a := absf(v)
	var s := ("%.1f억" % a) if a < 100 else (("%d억" % roundi(a)) if a < 10000 else ("%.1f조" % (a / 10000.0)))
	return ("-" if v < 0 else "") + s


# ───────────── 새 게임 ─────────────
## o: {name(회사 이름), surname, given, sex, origin(출신 id), city}, 근대에서 이어 오면 legacy(Legacy.of)도
func new_game(o: Dictionary, seed_n: int = -1) -> void:
	if seed_n >= 0:
		rng.seed = seed_n
	var d := _read("corp.json")
	var org: Dictionary = d["origins"][0]
	for x in d["origins"]:
		if x["id"] == o["origin"]:
			org = x
	me = "me"
	var s: Array = org["s"].map(func(v): return 58 + int(v) + rng.randi_range(-3, 8))
	_found(me, o["name"], o["surname"], o["given"], o.get("sex", "m"), "#c94f3d", o["city"], org["ind"], float(org["cash"]), s, {"risk": 0.5, "rd": 1, "likes": []})
	if org["id"] == "mill":
		firms[me]["rel"]["textile"] = 0.95
	if variant != "":
		GameData._merge_by_id(d["rivals"], GameData.variant_data["corp"]["rivals"])
	for r in d["rivals"]:
		var nm: String = r["chair"]
		var sur := "선우" if nm.begins_with("선우") else nm.substr(0, 1)
		_found(r["id"], r["name"], sur, nm.trim_prefix(sur), "m", r["color"], r["home"], r["start"], 12.0,
			[0, 0, 0, 0, 0].map(func(_v): return rng.randi_range(55, 80)), r)
	_chron("%s, %s에서 %s을(를) 세우다." % [person(firm()["chair"])["name"], city_def(firm()["home"])["name"], firm()["name"]], "turn")
	var intro: Array = GameData.variant_data.get("intro", ["1953년 봄. 전쟁은 아직 끝나지 않았지만, 사람들은 벌써 장터로 돌아오고 있습니다."])
	stories.append({"id": "corp_intro", "title": "폐허에서", "date": date_str(), "lines": intro + [
		"%s의 작은 공장에 간판이 걸렸습니다. '%s'. 창업주 %s의 손에 남은 돈은 %s." % [city_def(firm()["home"])["name"], firm()["name"], person(firm()["chair"])["name"], money(firm()["cash"])],
		"이 가게를 키워 자식에게, 다시 그 자식에게 물려주는 것. 그것이 이 이야기의 전부입니다."]})
	if o.has("legacy"):
		var past := Legacy.grant(self, o["legacy"], GameData.variant_data.get("legacy", []))
		if not past.is_empty():
			stories.append({"id": "corp_legacy", "title": "앞 시대가 남긴 것", "date": date_str(), "lines": past})
	_log("지도에서 도시를 눌러 공장을 짓고, 오른쪽 패널에서 사업을 다스리십시오. 다 했으면 '다음 계절'을 누릅니다.")
	_run_events()
	_market()
	Epilogue.mark_corp(self)

## 현대에서 미래로 넘어간다: 회사와 가문은 그대로이고 끝나는 해와 앞날의 일이 달라진다.
func enter_future() -> void:
	var r := result()
	stage = "future"
	end_year = FUTURE_END
	over = ""
	ap = AP
	Future.start(self, [20, 15, 11, 8, 6][mini(r["rank"], 5) - 1] + mini(gen * 2, 10))
	guide["step"] = 0
	_chron("%s, 미래를 향해 문을 열다." % firm()["name"], "turn")
	stories.append({"id": "future_intro", "title": "2030년", "date": date_str(), "lines": [
		"여기서부터는 아무도 겪지 않은 시간입니다. 나오는 일은 모두 지어낸 것입니다.",
		"사람은 줄고, 바다는 뜨거워지고, 기계는 사람보다 먼저 답을 내놓습니다. %d년을 이어 온 %s이(가) 재계 %d위로 이 해를 맞습니다." % [year() - start_year, firm()["name"], r["rank"]],
		"%d년까지 화성에 스스로 살아가는 도시를 세우거나 %s을(를) 이루십시오. 위쪽의 '앞날'에서 시작합니다." % [FUTURE_END, Future.union_def(self)["name"]]]})
	_run_events()
	_market()

## 미래에서 바로 시작한다. o는 new_game과 같고 origin은 future.json의 것.
func new_future(o: Dictionary, seed_n: int = -1) -> void:
	if seed_n >= 0:
		rng.seed = seed_n
	start_year = FUTURE_YEAR
	end_year = FUTURE_END
	stage = "future"
	var fd := Future.data()
	var org: Dictionary = fd["origins"].filter(func(x): return x["id"] == o["origin"])[0]
	me = "me"
	var s: Array = org["s"].map(func(v): return 58 + int(v) + rng.randi_range(-3, 8))
	_found(me, o["name"], o["surname"], o["given"], o.get("sex", "m"), "#c94f3d", o["city"], org["inds"][0], float(org["cash"]) * scale(), s, {"risk": 0.5, "rd": 1, "likes": []})
	var f := firm()
	f["plants"].append({"city": o["city"], "ind": org["inds"][1], "cap": unit(org["inds"][1]), "at": 0})
	for i in org["inds"]:
		f["rel"][i] = 0.95
	var d := _read("corp.json")
	if variant != "":
		GameData._merge_by_id(d["rivals"], GameData.variant_data["corp"]["rivals"])
	for r in d["rivals"]:
		var sur := "선우" if r["chair"].begins_with("선우") else str(r["chair"]).substr(0, 1)
		var sex := "f" if rng.randf() < 0.4 else "m"
		_found(r["id"], r["name"], sur, _given(sex), sex, r["color"], r["home"], r["start"], scale() * rng.randf_range(10.0, 25.0),
			[0, 0, 0, 0, 0].map(func(_v): return rng.randi_range(55, 80)), r)
		_grow_rival(firm(r["id"]), fd["grown"])
	Future.start(self, 0)
	for k in org.get("tech", {}):
		fut["tech"][k] = float(org["tech"][k])
	_chron("%s, %s에서 %s을(를) 세우다." % [person(f["chair"])["name"], city_def(f["home"])["name"], f["name"]], "turn")
	stories.append({"id": "future_intro", "title": "2030년", "date": date_str(), "lines": [
		"여기서부터는 아무도 겪지 않은 시간입니다. 나오는 일은 모두 지어낸 것입니다.",
		"사람은 줄고, 바다는 뜨거워지고, 기계는 사람보다 먼저 답을 내놓습니다. %s의 작은 건물에 새 간판이 걸렸습니다. '%s'. 창업주 %s의 손에 남은 돈은 %s." % [city_def(f["home"])["name"], f["name"], person(f["chair"])["name"], money(f["cash"])],
		"%d년까지 화성에 스스로 살아가는 도시를 세우거나 %s을(를) 이루십시오. 위쪽의 '앞날'에서 시작합니다." % [FUTURE_END, Future.union_def(self)["name"]]]})
	_run_events()
	_market()
	Epilogue.mark_corp(self)

## 미래에서 시작할 때 경쟁 기업은 이미 큰 그룹이다: 좋아하는 업종마다 공장과 전국 지점을 준다.
func _grow_rival(f: Dictionary, fresh: Array) -> void:
	var likes: Array = f["ai"]["likes"].duplicate()
	for x in fresh:
		if rng.randf() < float(x[1]) / 10.0 and not x[0] in likes:
			likes.append(x[0])
	f["ai"]["likes"] = likes
	f["plants"].clear()
	for i in likes.slice(0, 6):
		f["lic"][i] = true
		f["rel"][i] = rng.randf_range(0.9, 1.15)
		for n in 2:
			f["plants"].append({"city": _ai_city(f, i), "ind": i, "cap": unit(i) * rng.randf_range(0.7, 1.4), "at": 0})
	_merge(f)
	for c in open_cities():
		f["branch"][c] = maxi(1, f["branch"].get(c, 0))
	for m in exports:
		_open_office(f, m["id"])
	f["debt"] = book(f) * 0.3
	f["rep"] = rng.randf_range(35, 55)
	f["infl"] = rng.randf_range(15, 35)

func _found(id: String, name: String, sur: String, given: String, sex: String, color: String, city: String, start: String, cash: float, s: Array, ai: Dictionary) -> void:
	var c := {"id": id, "name": name, "surname": sur, "color": color, "home": city, "cash": cash, "debt": 0.0, "policy": 0.0, "rep": 30.0, "infl": 5.0, "dirt": 0.0,
		"labor": 60.0, "wage": 1, "rd": 1, "stake": 100.0, "listed": false, "plants": [], "branch": {city: 1}, "rel": {}, "price": {}, "head": {}, "lic": {},
		"alive": true, "sales": {}, "gain": {}, "profit": 0.0, "hist": [], "distress": 0, "kin": {}, "bank": 0.0, "heir": "", "ai": ai, "desc": ai.get("desc", "")}
	firms[id] = c
	var p := _person(sur, given, sex, year() - rng.randi_range(29, 35), id, s)
	c["chair"] = p["id"]
	p["spouse"] = _fullname("f" if sex == "m" else "m")
	# 전쟁 중에 태어난 맏이 하나
	_child(p, year() - rng.randi_range(1, 4))
	c["plants"].append({"city": city, "ind": start, "cap": unit(start), "at": 0})
	c["rel"][start] = 0.75

func firm(id: String = "") -> Dictionary:
	return firms[me if id == "" else id]

func rivals() -> Array:
	return firms.values().filter(func(f): return f["alive"] and f["id"] != me)

func alive_firms() -> Array:
	return firms.values().filter(func(f): return f["alive"])


# ───────────── 사람 ─────────────
func person(id: String) -> Dictionary:
	return people.get(id, {})

func age(p: Dictionary) -> int:
	return (year() if p["alive"] else int(p["died"])) - int(p["born"])

func _person(sur: String, given: String, sex: String, born: int, fid: String, s: Array) -> Dictionary:
	next_id += 1
	var p := {"id": "p%d" % next_id, "name": sur + given, "sex": sex, "born": born, "firm": fid, "parent": "", "spouse": "", "kin": "", "kin_firm": "", "s": s,
		"alive": true, "died": 0, "pro": false, "edu": "", "born_y": -99, "bond": 60}
	people[p["id"]] = p
	return p

## 얼굴: portraits.json의 faces 가운데 하나. 한 번 정해지면 평생 같은 얼굴로 나이가 든다 (저장에 함께 남는다).
## 같은 기업 사람끼리, 그다음으로 살아 있는 사람끼리 겹치지 않게 고른다. 놀이의 난수는 쓰지 않는다.
func face(p: Dictionary) -> String:
	if not p.has("face"):
		for q in people.values():
			if not q.has("face"):
				q["face"] = _free_face(q)
	return p.get("face", "")

func _free_face(p: Dictionary) -> String:
	var pool: Array = GameData.portraits["faces"][p["sex"]]
	var load_of := {}
	for q in people.values():
		if q.has("face") and q["sex"] == p["sex"]:
			# 우리 기업의 산 사람과 겹치는 것이 가장 나쁘고, 그다음은 죽은 우리 사람, 다른 기업 사람 차례다
			var same: bool = q["firm"] == p["firm"]
			load_of[q["face"]] = load_of.get(q["face"], 0) + (100000 if same and q["alive"] else (100 if same else (10 if q["alive"] else 1)))
	var start := absi(hash(str(p["name"], p["born"]))) % pool.size()
	var best: String = pool[start]
	for i in pool.size():
		var x: String = pool[(start + i) % pool.size()]
		if load_of.get(x, 0) < load_of.get(best, 0):
			best = x
	return best

func _given(sex: String) -> String:
	return _pick(Game.GIVEN_A) + _pick(Game.GIVEN_F if sex == "f" else Game.GIVEN_B)

func _fullname(sex: String) -> String:
	return _pick(SURNAMES) + _given(sex)

func _pick(a: Array) -> Variant:
	return a[rng.randi() % a.size()]

func _child(p: Dictionary, born: int) -> Dictionary:
	var sex := "f" if rng.randf() < 0.5 else "m"
	var sur: String = firms[p["firm"]]["surname"]
	var s: Array = p["s"].map(func(v): return clampi(roundi(v * 0.45 + rng.randf_range(35, 88) * 0.55), 15, 95))
	var used: Array = people.values().map(func(x): return x["name"])
	var g := _given(sex)
	while sur + g in used:
		g = _given(sex)
	var k := _person(sur, g, sex, born, p["firm"], s)
	k["parent"] = p["id"]
	p["born_y"] = born
	return k

## 출생을 적는 글: [기록, 연표]
func _birth_text(k: Dictionary, p: Dictionary) -> Array:
	return [josa("%s에게 %s %s이(가) 태어났다." % [p["name"], "딸" if k["sex"] == "f" else "아들", k["name"]]), josa("%s 태어나다. 부모 %s." % [k["name"], p["name"]])]

## 새로 태어난 아이의 이름을 바꾼다. 이미 적은 기록과 연표도 고친다.
func name_child(b: Dictionary, full: String) -> void:
	if full == "":
		return
	var k := person(b["id"])
	k["name"] = full
	for i in 2:
		b["notes"][i]["t"] = _birth_text(k, person(b["parent"]))[i]

func birth_p(n: int) -> float:
	for row in BIRTH_P:
		if year() < row[0]:
			return minf(0.6, row[1][n] * (1.0 + mod("birth"))) if n < row[1].size() else 0.0
	return 0.0

func kids(pid: String) -> Array:
	return people.values().filter(func(p): return p["parent"] == pid)

## 기업 가문의 살아 있는 사람 (전문경영인은 뺀다)
func family(fid: String) -> Array:
	return people.values().filter(func(p): return p["firm"] == fid and p["alive"] and not p["pro"])

func staff(fid: String) -> Array:
	return people.values().filter(func(p): return p["firm"] == fid and p["alive"] and age(p) >= ADULT)

## 이 사람이 사장으로 맡은 업종 ("" = 없음)
func job(p: Dictionary) -> String:
	if not firms.has(p["firm"]):
		return ""
	var h: Dictionary = firms[p["firm"]]["head"]
	for i in h:
		if h[i] == p["id"]:
			return i
	return ""

## 회장의 능력치. 아직 어리면 대리 경영이라 낮게 친다.
func chair_stat(f: Dictionary, i: int) -> int:
	var p := person(f["chair"])
	return p["s"][i] if age(p) >= ADULT else 40


# ───────────── 기업의 셈 ─────────────
func cap(f: Dictionary, id: String, ready: bool = true) -> float:
	var v := 0.0
	for p in f["plants"]:
		if p["ind"] == id and (not ready or p["at"] <= t):
			v += p["cap"]
	return v

func businesses(f: Dictionary) -> Array:
	var out: Array = []
	for i in inds:
		if f["plants"].any(func(p): return p["ind"] == i["id"]):
			out.append(i["id"])
	return out

func book_of(f: Dictionary, id: String) -> float:
	return cap(f, id, false) * float(ind(id)["k"]) * 0.8

func book(f: Dictionary) -> float:
	var v := 0.0
	for id in businesses(f):
		v += book_of(f, id)
	return v

func debt(f: Dictionary) -> float:
	return f["debt"] + f["policy"]

func equity(f: Dictionary) -> float:
	return f["cash"] + book(f) - debt(f)

func year_profit(f: Dictionary) -> float:
	var v := 0.0
	for h in f["hist"].slice(-4):
		v += h[1]
	return v

func year_sales(f: Dictionary) -> float:
	var v := 0.0
	for h in f["hist"].slice(-4):
		v += h[0]
	return v

func value(f: Dictionary) -> float:
	return maxf(0.0, equity(f) + maxf(0.0, year_profit(f)) * 4.0)

func limit(f: Dictionary) -> float:
	var fin := 0.15 if "fin" in businesses(f) else 0.0
	return (book(f) * (0.75 + f["infl"] / 300.0 + f["bank"] + fin) + scale() * 5.0) * mod("limit")

func ranking() -> Array:
	var a := alive_firms()
	a.sort_custom(func(x, y): return value(x) > value(y))
	return a

func rank(fid: String) -> int:
	return ranking().map(func(f): return f["id"]).find(fid) + 1

## 품질 0.2~1.5 (1이면 그 시대의 표준)
func rel(f: Dictionary, id: String) -> float:
	return f["rel"].get(id, 0.55)

## 도시에서 이 기업의 물건이 얼마나 눈에 띄는가
func presence(f: Dictionary, city: String, id: String, own: Dictionary) -> float:
	var v: float = 0.25 + 0.25 * f["branch"].get(city, 0) * (1.4 if id == "retail" else 1.0)
	if own.has(city):
		v += 0.5
	else:
		for n in GameData.adj[city]:
			if own.has(n):
				v += 0.25
				break
	return v

func pull(f: Dictionary, id: String) -> float:
	var a: float = pow(rel(f, id), 1.6) * {-1: 1.45, 0: 1.0, 1: 0.68}[int(f["price"].get(id, 0))] * (0.7 + f["rep"] / 125.0)
	for w in wars:
		if w["ind"] == id:
			if w["a"] == f["id"]:
				a *= 1.35
			elif w["b"] == f["id"]:
				a *= 0.75
	return a

## 사장이 있으면 그 사람, 없으면 회장이 두 업종까지 직접 챙긴다. 이익률에 더하는 값.
func head_bonus(f: Dictionary, id: String) -> float:
	var p := person(f["head"].get(id, ""))
	if not p.is_empty():
		return (p["s"][0] - 55) / 900.0
	var loose: Array = businesses(f).filter(func(i): return not f["head"].has(i))
	if loose.find(id) < 2:
		return (chair_stat(f, 0) - 60) / 1200.0
	return -0.05

func margin(f: Dictionary, id: String) -> float:
	var d := ind(id)
	var m: float = d["margin"] + 0.06 * f["price"].get(id, 0) + head_bonus(f, id) + mod("margin", id) - float(d["oil"]) * mod("oil")
	m -= 0.02 * (f["wage"] - 1)
	m -= SPRAWL * maxi(0, businesses(f).size() - SPRAWL_FROM)   # 문어발 확장
	if f["id"] != me:
		m += AI_EDGE
	m += (f["labor"] - 50) / 1500.0
	m += Future.margin(self, f)
	for k in f.get("self", []):
		if k["ind"] in ["all", id]:
			m += k["v"]
	for w in wars:
		if w["ind"] == id:
			if w["a"] == f["id"]:
				m -= 0.07
			elif w["b"] == f["id"]:
				m -= 0.03
	return m

## 한 계절의 시장: 업종마다 내수는 도시별로, 수출은 네 시장별로 나눈다. 설비보다 많이 팔 수는 없고 남은 손님은 한 번 더 나눈다.
func _market() -> void:
	market.clear()
	city_share.clear()
	var cs := open_cities()
	var wt := {}
	var tw := 0.0
	for c in cs:
		wt[c] = weight(c)
		tw += wt[c]
		city_share[c] = {"_all": 0.0}
	var fs := alive_firms()
	for f in fs:
		f["sales"] = {}
		f["out"] = {}   # 시장마다 판 수출
	for d in open_inds():
		var id: String = d["id"]
		var home: float = demand(id) * float(d["dom"])
		var out := outside(id)
		var size := home
		for k in out:
			size += out[k]
		var rest := lerpf(2.4, 1.0, clampf((now() - 1953) / 40.0, 0, 1))   # 중소기업과 외국 제품
		var players: Array = []
		for f in fs:
			var cp := cap(f, id)
			if cp <= 0:
				continue
			if f.get("strike", 0) > t:
				cp *= 0.45
			var own := {}
			for p in f["plants"]:
				if p["ind"] == id and p["at"] <= t:
					own[p["city"]] = true
			players.append({"f": f, "cap": cp, "a": pull(f, id), "own": own, "want": 0.0, "city": {}, "out": {}})
		for c in cs:
			var q: float = home * wt[c] / tw
			city_share[c]["_all"] += q
			var sum := rest
			for p in players:
				p["_x"] = p["a"] * presence(p["f"], c, id, p["own"])
				sum += p["_x"]
			for p in players:
				var g: float = q * p["_x"] / sum
				p["city"][c] = g
				p["want"] += g
		for k in out:
			var xsum := rest
			for p in players:
				xsum += p["a"] * REACH[office(p["f"], k)]
			for p in players:
				var g: float = out[k] * p["a"] * REACH[office(p["f"], k)] / xsum
				p["out"][k] = g
				p["want"] += g
		for p in players:
			if p["f"]["id"] == me:
				p["want"] *= Difficulty.v(self, "market", "want")
		# 설비가 모자란 기업이 놓친 손님의 6할은 여유 있는 기업이 가져간다
		var spill := 0.0
		var room := 0.0
		for p in players:
			spill += maxf(0.0, p["want"] - p["cap"])
			room += maxf(0.0, p["cap"] - p["want"])
		var share := {}
		for p in players:
			var sold: float = minf(p["cap"], p["want"])
			if room > 0 and p["cap"] > p["want"]:
				sold += (p["cap"] - p["want"]) * minf(1.0, spill * 0.6 / room)
			p["f"]["sales"][id] = sold
			share[p["f"]["id"]] = sold / size
			for c in p["city"]:
				if p["want"] > 0:
					city_share[c][p["f"]["id"]] = city_share[c].get(p["f"]["id"], 0.0) + p["city"][c] * sold / p["want"]
			for k in p["out"]:
				if p["want"] > 0:
					p["f"]["out"][k] = p["f"]["out"].get(k, 0.0) + p["out"][k] * sold / p["want"]
		market[id] = {"size": size, "share": share}

## 도시에서 가장 많이 파는 기업 [id, 몫]. 몫이 너무 작으면 ["", 0].
func city_leader(c: String) -> Array:
	var best := ["", 0.0]
	for k in city_share.get(c, {}):
		if k != "_all" and city_share[c][k] > best[1]:
			best = [k, city_share[c][k]]
	var share: float = best[1] / maxf(0.001, city_share.get(c, {}).get("_all", 1.0))
	return [best[0], share] if share >= 0.02 else ["", 0.0]

func _books(f: Dictionary) -> void:
	var total := 0.0
	var gain := 0.0
	f["gain"] = {}
	for id in f["sales"]:
		var s: float = f["sales"][id]
		var g: float = s * (margin(f, id) - RD_COST[f["rd"]]) - cap(f, id) * FIXED
		f["gain"][id] = g
		total += s
		gain += g
	var br := 0.0
	for c in f["branch"]:
		br += f["branch"][c] * weight(c)
	gain -= br * scale() * 0.004
	for k in f.get("office", {}):
		gain -= f["office"][k] * scale() * 0.01
	gain -= people.values().filter(func(p): return p["pro"] and p["alive"] and p["firm"] == f["id"]).size() * scale() * 0.03
	gain += Future.moon_income(self, f["id"])
	gain -= f["debt"] * rate() / 4.0 + f["policy"] * minf(0.08, rate()) / 4.0
	if gain > 0:
		gain *= 0.8   # 세금
	f["cash"] += gain
	f["profit"] = gain
	f["hist"].append([total, gain])
	if f["hist"].size() > 8:
		f["hist"].pop_front()
	# 기술: 연구비가 정하는 자리로 조금씩 다가간다
	for id in businesses(f):
		var h := person(f["head"].get(id, f["chair"]))
		var goal: float = RD_GOAL[f["rd"]] + (h["s"][2] - 60) / 250.0
		f["rel"][id] = clampf(rel(f, id) + (goal - rel(f, id)) * 0.05, 0.2, 1.5)
	f["labor"] = clampf(f["labor"] + ([35, 58, 80][f["wage"]] + (chair_stat(f, 4) - 60) / 4.0 - f["labor"]) * 0.06, 0, 100)
	f["rep"] = clampf(f["rep"] + (30 + rel_avg(f) * 15 - f["rep"]) * 0.01, 0, 100)
	f["infl"] = maxf(0, f["infl"] * 0.992)
	f["dirt"] = maxf(0, f["dirt"] - 0.25)
	if f["cash"] < 0:
		f["debt"] -= f["cash"]
		f["cash"] = 0.0
	if debt(f) > limit(f):
		f["distress"] += 1
		if f["id"] == me:
			_log("빚이 은행 한도를 넘었다. 자금난 %d계절째 (%d계절이면 부도)." % [f["distress"], FAIL_AT], "bad")
	else:
		f["distress"] = 0

func rel_avg(f: Dictionary) -> float:
	var b := businesses(f)
	var v := 0.0
	for i in b:
		v += rel(f, i)
	return v / maxi(1, b.size())


# ───────────── 플레이어의 결재 ─────────────
func _r(ok: bool, msg: String) -> Dictionary:
	return {"ok": ok, "msg": msg}

func _spend_ap() -> void:
	ap -= 1

## 쓸 수 있는 돈 (자금 + 더 빌릴 수 있는 돈)
func means(f: Dictionary) -> float:
	return f["cash"] + maxf(0.0, limit(f) - debt(f))

## 돈을 쓴다. 자금이 모자라면 그만큼 빌린다.
func _pay(f: Dictionary, v: float) -> void:
	f["cash"] -= v
	if f["cash"] < 0:
		f["debt"] -= f["cash"]
		f["cash"] = 0.0

## 이 도시에 이 업종을 열 수 없는 까닭. 열 수 있으면 "".
func build_block(f: Dictionary, city: String, id: String) -> String:
	var d := ind(id)
	if year() < int(d["from"]):
		return "%d년부터" % int(d["from"])
	if d.get("port", false) and not city_def(city)["port"]:
		return "항구 도시에서만"
	if d.get("license", false) and not f["lic"].get(id, false):
		return "정부 인가가 있어야"
	return ""

func act_build(city: String, id: String, n: int) -> Dictionary:
	var f := firm()
	var why := build_block(f, city, id)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if why != "":
		return _r(false, "%s 열 수 있다." % why)
	var cost := unit_cost(id, city, f) * n
	if cost > means(f):
		return _r(false, "돈이 모자란다. 필요한 돈 %s, 쓸 수 있는 돈 %s." % [money(cost), money(means(f))])
	_spend_ap()
	var first: bool = not id in businesses(f)
	_build(f, city, id, n)
	if first:
		_chron("%s, %s 사업에 뛰어들다." % [f["name"], iname(id)], "turn")
	return _r(true, "%s에 %s 설비를 짓는다 (%s). 두 계절 뒤에 돌아간다." % [city_def(city)["name"], iname(id), money(cost)])

func _build(f: Dictionary, city: String, id: String, n: int) -> void:
	_pay(f, unit_cost(id, city, f) * n)
	f["plants"].append({"city": city, "ind": id, "cap": unit(id) * n, "at": t + 2})
	if not f["rel"].has(id):
		f["rel"][id] = 0.55 + (chair_stat(f, 2) - 60) / 200.0
	_merge(f)

## 같은 도시·업종에서 이미 돌아가는 설비는 하나로 합친다.
func _merge(f: Dictionary) -> void:
	var out: Array = []
	for p in f["plants"]:
		var hit := false
		for q in out:
			if q["city"] == p["city"] and q["ind"] == p["ind"] and (q["at"] == p["at"] or (q["at"] <= t and p["at"] <= t)):
				q["cap"] += p["cap"]
				hit = true
				break
		if not hit:
			out.append(p)
	f["plants"] = out

func sell_price(f: Dictionary, city: String, id: String) -> float:
	var v := 0.0
	for p in f["plants"]:
		if p["city"] == city and p["ind"] == id:
			v += p["cap"]
	return v * float(ind(id)["k"]) * 0.55

func act_sell(city: String, id: String) -> Dictionary:
	var f := firm()
	if f["plants"].filter(func(p): return p["city"] != city or p["ind"] != id).is_empty():
		return _r(false, "마지막 남은 사업장은 팔 수 없다.")
	var v := sell_price(f, city, id)
	f["plants"] = f["plants"].filter(func(p): return p["city"] != city or p["ind"] != id)
	f["cash"] += v
	_drop_heads(f)
	return _r(true, "%s의 %s 설비를 %s에 팔았다." % [city_def(city)["name"], iname(id), money(v)])

func _drop_heads(f: Dictionary) -> void:
	var b := businesses(f)
	for id in f["head"].keys():
		if not id in b:
			f["head"].erase(id)

## 해외 지사를 한 단계 키우는 값
func office_cost(f: Dictionary, to: String) -> float:
	return scale() * (0.1 + at(export_def(to)["weight"], now()) * 0.6) * (office(f, to) + 1)

func act_office(to: String) -> Dictionary:
	var f := firm()
	var d := export_def(to)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if year() < int(d["from"]):
		return _r(false, "%s에는 %d년부터 지사를 낼 수 있다." % [d["name"], int(d["from"])])
	if office(f, to) >= REACH.size() - 1:
		return _r(false, "이 시장의 지사는 더 키울 수 없다.")
	var cost := office_cost(f, to)
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, cost)
	_open_office(f, to)
	return _r(true, "%s 지사를 %d단계로 키웠다 (%s)." % [d["name"], office(f, to), money(cost)])

func _open_office(f: Dictionary, to: String) -> void:
	if not f.has("office"):
		f["office"] = {}
	f["office"][to] = mini(REACH.size() - 1, office(f, to) + 1)

## 이 도시에 있는 이 기업 공장의 값
func _worth(f: Dictionary, city: String) -> float:
	var v := 0.0
	for p in f["plants"]:
		if p["city"] == city:
			v += p["cap"] * float(ind(p["ind"])["k"])
	return v

func guarded(f: Dictionary, city: String) -> bool:
	return f.get("guard", {}).has(city)

func guard_cost(f: Dictionary, city: String) -> float:
	return maxf(scale() * 0.15, _worth(f, city) * 0.08)

func _build_guard(f: Dictionary, city: String) -> void:
	_pay(f, guard_cost(f, city))
	if not f.has("guard"):
		f["guard"] = {}
	f["guard"][city] = true

## 공장을 지키는 둑과 배수로. 그 도시의 태풍과 큰물 피해가 절반이 된다.
func act_guard(city: String) -> Dictionary:
	var f := firm()
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if guarded(f, city):
		return _r(false, "이미 둑을 쌓았다.")
	var cost := guard_cost(f, city)
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_build_guard(f, city)
	return _r(true, "%s의 공장 둘레에 둑을 쌓았다 (%s)." % [city_def(city)["name"], money(cost)])

func branch_cost(city: String) -> float:
	return scale() * (0.25 + weight(city) * 0.06)

func act_branch(city: String) -> Dictionary:
	var f := firm()
	var lv: int = f["branch"].get(city, 0)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if lv >= 3:
		return _r(false, "이 도시의 지점은 더 키울 수 없다.")
	var cost := branch_cost(city) * (lv + 1)
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, cost)
	f["branch"][city] = lv + 1
	return _r(true, "%s에 %s (%s)." % [city_def(city)["name"], "지점을 냈다" if lv == 0 else "있는 지점을 %d단계로 키웠다" % (lv + 1), money(cost)])

## 지점이 없는 큰 도시부터 다섯 곳에 한꺼번에
func network_targets(f: Dictionary) -> Array:
	var a := open_cities().filter(func(c): return not f["branch"].has(c))
	a.sort_custom(func(x, y): return weight(x) > weight(y))
	return a.slice(0, 5)

func act_network() -> Dictionary:
	var f := firm()
	var tg := network_targets(f)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if tg.is_empty():
		return _r(false, "이미 모든 도시에 지점이 있다.")
	var cost := 0.0
	for c in tg:
		cost += branch_cost(c)
	if cost > means(f):
		return _r(false, "돈이 모자란다. %s이(가) 든다." % money(cost))
	_spend_ap()
	_pay(f, cost)
	for c in tg:
		f["branch"][c] = 1
	return _r(true, "%s에 지점을 냈다 (%s)." % [", ".join(tg.map(func(c): return city_def(c)["name"])), money(cost)])

func tech_cost(id: String) -> float:
	return maxf(scale() * 0.4, unit(id) * 1.2)

func act_tech(id: String) -> Dictionary:
	var f := firm()
	var cost := tech_cost(id)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, cost)
	var up := 0.12 + chair_stat(f, 2) / 1500.0
	f["rel"][id] = minf(1.5, rel(f, id) + up)
	return _r(true, "외국 기술을 들여왔다. %s 품질이 %d이(가) 되었다 (%s)." % [iname(id), roundi(rel(f, id) * 100), money(cost)])

func act_ad() -> Dictionary:
	var f := firm()
	var cost := scale() * 0.5
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, cost)
	f["rep"] = minf(100, f["rep"] + 6 + chair_stat(f, 4) / 25.0)
	return _r(true, "광고와 사회 공헌으로 평판이 올랐다 (%s)." % money(cost))

## 출혈 경쟁: 네 계절 동안 값을 후려쳐 상대의 손님을 빼앗는다.
func act_war(rid: String, id: String) -> Dictionary:
	var f := firm()
	var r := firm(rid)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if in_laws(me, rid):
		return _r(false, "사돈 기업과는 싸울 수 없다.")
	if wars.any(func(w): return w["a"] == me and w["ind"] == id):
		return _r(false, "이미 %s 시장에서 싸우고 있다." % iname(id))
	_spend_ap()
	_start_war(f, r, id)
	CorpKin.add(self, rid, -15, "출혈 경쟁을 걸었음")
	return _r(true, "%s 시장에서 %s을(를) 상대로 출혈 경쟁에 들어갔다." % [iname(id), r["name"]])

func _start_war(a: Dictionary, b: Dictionary, id: String) -> void:
	wars.append({"a": a["id"], "b": b["id"], "ind": id, "until": t + WAR_TURNS})
	if b["id"] != me and rng.randf() < 0.25 + b["ai"].get("risk", 0.5) * 0.5:
		wars.append({"a": b["id"], "b": a["id"], "ind": id, "until": t + WAR_TURNS})
		_log("%s이(가) %s 시장에서 맞불을 놓았다." % [b["name"], iname(id)], "bad" if a["id"] == me else "")
	elif b["id"] == me:
		_log("%s이(가) %s 시장에서 우리를 겨냥해 값을 내렸다." % [a["name"], iname(id)], "bad")
		CorpKin.add(self, a["id"], -10, "출혈 경쟁을 걸어 옴")

func in_laws(a: String, b: String) -> bool:
	return firms[a]["kin"].has(b)

# ── 인수전 ──
const BID := [[1.1, "제값 (장부가의 1.1배)"], [1.6, "웃돈 (1.6배)"], [2.2, "큰 웃돈 (2.2배)"]]

func bid_price(rid: String, id: String, lv: int) -> float:
	return maxf(book_of(firm(rid), id), scale() * 0.5) * BID[lv][0]

func bid_chance(rid: String, id: String, lv: int) -> float:
	var f := firm()
	var r := firm(rid)
	var p: float = [0.05, 0.25, 0.5][lv] + f["infl"] / 500.0 + (chair_stat(f, 3) - 60) / 250.0
	p += 0.3 if r["distress"] > 0 else 0.0
	p += 0.2 if in_laws(me, rid) else 0.0
	p -= 0.15 if businesses(r).find(id) == 0 else 0.0
	p += 0.1 if r["gain"].get(id, 0.0) < 0 else 0.0
	p += CorpKin.tie(self, rid) / 400.0
	return clampf(p, 0.02, 0.92)

func bid_block(rid: String, id: String) -> String:
	if year() < 1962:
		return "기업 인수는 1962년부터 할 수 있다."
	if ap <= 0:
		return "이번 계절의 결재를 다 썼다."
	if businesses(firm(rid)).size() < 2:
		return "하나뿐인 사업은 팔지 않는다."
	if t < int(firm(rid).get("no_bid", {}).get(id, 0)):
		return "거절당한 지 얼마 되지 않았다."
	return ""

func act_bid(rid: String, id: String, lv: int) -> Dictionary:
	var why := bid_block(rid, id)
	if why != "":
		return _r(false, why)
	var price := bid_price(rid, id, lv)
	if price > means(firm()):
		return _r(false, "돈이 모자란다. 필요한 돈 %s, 쓸 수 있는 돈 %s." % [money(price), money(means(firm()))])
	_spend_ap()
	var r := firm(rid)
	if rng.randf() >= bid_chance(rid, id, lv):
		if not r.has("no_bid"):
			r["no_bid"] = {}
		r["no_bid"][id] = t + 6
		return _r(false, "%s이(가) 제안을 뿌리쳤다. 한동안 다시 말을 꺼내기 어렵다." % r["name"])
	# 더 높은 값을 부르는 경쟁자
	var others := rivals().filter(func(x): return x["id"] != rid and means(x) > price * 1.5 and id in x["ai"].get("likes", []))
	if not others.is_empty() and rng.randf() < 0.45:
		var o: Dictionary = _pick(others)
		prompts.append({"kind": "raise", "title": "인수전", "text": "%s의 %s 사업을 두고 %s이(가) 더 높은 값을 불렀습니다.\n이기려면 %s을(를) 내야 합니다. (쓸 수 있는 돈 %s)" % [r["name"], iname(id), o["name"], money(price * 1.35), money(means(firm()))],
			"options": ["%s을(를) 부른다" % money(price * 1.35), "물러선다"], "firm": rid, "ind": id, "price": price * 1.35, "other": o["id"], "other_price": price * 1.2})
		return _r(true, "인수전이 벌어졌다.")
	if r["distress"] > 0:
		CorpKin.add(self, rid, -15, "어려울 때 사업을 사 감")
	_transfer(r, firm(), id, price)
	return _r(true, "%s의 %s 사업을 %s에 인수했다!" % [r["name"], iname(id), money(price)])

func _transfer(from: Dictionary, to: Dictionary, id: String, price: float) -> void:
	_pay(to, price)
	from["cash"] += price
	var pay: float = minf(from["cash"], from["debt"])
	from["cash"] -= pay
	from["debt"] -= pay
	to["rel"][id] = maxf(rel(to, id), rel(from, id))
	to["lic"][id] = true
	for p in from["plants"]:
		if p["ind"] == id:
			to["plants"].append(p)
	from["plants"] = from["plants"].filter(func(p): return p["ind"] != id)
	_drop_heads(from)
	_merge(to)
	_chron("%s, %s의 %s 사업을 인수하다." % [to["name"], from["name"], iname(id)], "turn" if me in [to["id"], from["id"]] else "")

func sale_price(s: Dictionary) -> float:
	var v := 0.0
	for p in s["plants"]:
		v += p["cap"]
	return v * float(ind(s["ind"])["k"]) * 0.45

func act_buy_sale(i: int) -> Dictionary:
	var s: Dictionary = sale[i]
	var price := sale_price(s)
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if price > means(firm()):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_take_sale(firm(), i)
	return _r(true, "%s의 %s 공장을 %s에 사들였다." % [s["from"], iname(s["ind"]), money(price)])

func _take_sale(f: Dictionary, i: int) -> void:
	var s: Dictionary = sale[i]
	_pay(f, sale_price(s))
	f["plants"].append_array(s["plants"])
	f["lic"][s["ind"]] = true
	f["rel"][s["ind"]] = maxf(rel(f, s["ind"]), 0.75)
	sale.remove_at(i)
	_merge(f)
	_chron("%s, 무너진 %s의 %s 공장을 사들이다." % [f["name"], s["from"], iname(s["ind"])], "turn" if f["id"] == me else "")

# ── 정·관계 ──
func license_chance(id: String, lobby: bool) -> float:
	var f := firm()
	var p: float = 0.12 + (f["infl"] / 130.0 + 0.2 if lobby else f["rep"] / 220.0 + maxf(0, rel_avg(f) - 0.8) * 0.4)
	if lobby:
		p += (chair_stat(f, 3) - 60) / 200.0
	return clampf(p, 0.03, 0.9)

func license_cost(lobby: bool) -> float:
	return scale() * (0.6 if lobby else 0.25)

func act_license(id: String, lobby: bool) -> Dictionary:
	var f := firm()
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if license_cost(lobby) > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, license_cost(lobby))
	var win := rng.randf() < license_chance(id, lobby)
	if lobby:
		f["dirt"] = minf(100, f["dirt"] + 10)
	if not win:
		return _r(false, "%s 인가를 얻지 못했다." % iname(id))
	f["lic"][id] = true
	_chron("%s, %s 사업 인가를 얻다." % [f["name"], iname(id)], "turn")
	return _r(true, "%s 사업 인가를 얻었다. 이제 설비를 지을 수 있다." % iname(id))

func act_network_gov() -> Dictionary:
	var f := firm()
	var cost := scale() * 0.4
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if cost > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, cost)
	f["infl"] = minf(100, f["infl"] + 6 + chair_stat(f, 3) / 15.0)
	f["dirt"] = minf(100, f["dirt"] + 4)
	return _r(true, "관청과 국회에 아는 얼굴이 늘었다. 영향력 %d." % roundi(f["infl"]))

func policy_amount(f: Dictionary) -> float:
	return scale() * 1.5 + book(f) * 0.12

func act_policy_loan() -> Dictionary:
	var f := firm()
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if year() < 1962:
		return _r(false, "정책금융은 1962년부터 나온다.")
	if f["policy"] > book(f) * 0.5:
		return _r(false, "이미 정책금융을 많이 썼다.")
	_spend_ap()
	f["dirt"] = minf(100, f["dirt"] + 6)
	if rng.randf() >= clampf(0.15 + f["infl"] / 100.0, 0, 0.9):
		return _r(false, "심사에서 밀렸다. 영향력이 더 있어야 한다.")
	var v := policy_amount(f)
	f["policy"] += v
	f["cash"] += v
	return _r(true, "값싼 정책자금 %s을(를) 빌렸다." % money(v))

func act_clean() -> Dictionary:
	var f := firm()
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	_spend_ap()
	_pay(f, scale() * 0.2)
	f["dirt"] = maxf(0, f["dirt"] - 14)
	f["infl"] = maxf(0, f["infl"] - 4)
	return _r(true, "장부를 바로잡았다. 유착 %d." % roundi(f["dirt"]))

# ── 돈 ──
func act_repay(v: float) -> Dictionary:
	var f := firm()
	v = minf(v, minf(f["cash"], debt(f)))
	if v <= 0:
		return _r(false, "갚을 돈이 없다.")
	var a: float = minf(v, f["debt"])
	f["debt"] -= a
	f["policy"] -= v - a
	f["cash"] -= v
	return _r(true, "빚 %s을(를) 갚았다." % money(v))

func act_borrow(v: float) -> Dictionary:
	var f := firm()
	v = minf(v, limit(f) - debt(f))
	if v <= 0:
		return _r(false, "은행이 더 빌려주지 않는다.")
	f["debt"] += v
	f["cash"] += v
	return _r(true, "%s을(를) 빌렸다." % money(v))

func act_ipo() -> Dictionary:
	var f := firm()
	if year() < 1968:
		return _r(false, "기업 공개는 1968년부터 할 수 있다.")
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if f["stake"] <= 25:
		return _r(false, "더 팔면 회사를 잃는다.")
	_spend_ap()
	var v := value(f) * 0.15
	f["cash"] += v
	f["stake"] -= 12
	if not f["listed"]:
		f["listed"] = true
		f["rep"] = minf(100, f["rep"] + 8)
		_chron("%s, 기업을 공개하다." % f["name"], "turn")
	return _r(true, "주식을 팔아 %s을(를) 모았다. 가문 지분 %d%%." % [money(v), roundi(f["stake"])])

func act_buyback() -> Dictionary:
	var f := firm()
	var cost := value(f) * 0.08
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if f["stake"] >= 100:
		return _r(false, "이미 모든 지분이 가문의 것이다.")
	if cost > f["cash"]:
		return _r(false, "자금이 모자란다. %s이(가) 든다." % money(cost))
	_spend_ap()
	f["cash"] -= cost
	f["stake"] = minf(100, f["stake"] + 5)
	return _r(true, "가문 지분을 %d%%로 늘렸다." % roundi(f["stake"]))

# ── 사람 쓰기 ──
## 사장 임명 (결재를 쓰지 않는다). pid가 ""이면 자리를 비운다.
func act_head(id: String, pid: String) -> Dictionary:
	var f := firm()
	if pid == "":
		f["head"].erase(id)
		return _r(true, "%s 사장 자리를 비웠다." % iname(id))
	var p := person(pid)
	var old := job(p)
	if old != "":
		f["head"].erase(old)
	f["head"][id] = pid
	return _r(true, "%s을(를) %s 사장으로 세웠다." % [p["name"], iname(id)])

func hire_cost() -> float:
	return scale() * 0.25

func act_hire() -> Dictionary:
	var f := firm()
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	if hire_cost() > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, hire_cost())
	var p := _hire(f)
	return _r(true, "전문경영인 %s을(를) 모셔 왔다. 경영 %d, 안목 %d." % [p["name"], p["s"][0], p["s"][2]])

func _hire(f: Dictionary) -> Dictionary:
	var sex := "f" if rng.randf() < clampf((year() - 1960) / 120.0, 0.03, 0.5) else "m"
	var nm := _fullname(sex)
	var lift := int(f["rep"] / 12.0)
	var p := _person(nm.substr(0, 1), nm.substr(1), sex, year() - rng.randi_range(36, 50), f["id"], [0, 0, 0, 0, 0].map(func(_x): return clampi(rng.randi_range(50, 80) + lift, 20, 95)))
	p["pro"] = true
	return p

func act_heir(pid: String) -> Dictionary:
	var why := CorpKin.heir_block(self, pid)
	return _r(false, why) if why != "" else _r(true, CorpKin.name_heir(self, pid))

## 입양: 아이가 귀해진 2000년부터. 가문에 스무 살이 안 된 아이가 둘보다 적을 때 회장이나 혼인한 가족의 아이로 들인다.
func adopt_block() -> String:
	if year() < 2000:
		return "입양은 2000년부터 할 수 있다."
	if ap <= 0:
		return "이번 계절의 결재를 다 썼다."
	if family(me).filter(func(p): return age(p) < ADULT).size() >= 2:
		return "아직 자라는 아이가 둘 있다."
	if t < int(firm().get("adopted", -99)) + 8:
		return "입양한 지 두 해가 지나야 한다."
	return ""

func adopt_cost() -> float:
	return scale() * 0.2

func act_adopt() -> Dictionary:
	var why := adopt_block()
	if why != "":
		return _r(false, why)
	var f := firm()
	if adopt_cost() > means(f):
		return _r(false, "돈이 모자란다.")
	_spend_ap()
	_pay(f, adopt_cost())
	f["adopted"] = t
	# 회장이 예순이 넘었으면 혼인한 젊은 가족의 아이가 된다
	var p := person(f["chair"])
	if age(p) >= 60:
		for q in family(me):
			if q["spouse"] != "" and not q.get("wed_out", false) and age(q) >= 28 and age(q) < 55:
				p = q
				break
	var last: int = p["born_y"]
	var k := _child(p, year() - rng.randi_range(4, 11))
	p["born_y"] = last
	k["adopted"] = true
	f["rep"] = minf(100, f["rep"] + 2)
	_chron("%s, %s의 집에 입양되다." % [k["name"], p["name"]], "turn")
	return _r(true, "%d살 %s을(를) %s의 아이로 맞았다." % [age(k), k["name"], p["name"]])

func act_mentor(pid: String) -> Dictionary:
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	var p := person(pid)
	if int(p.get("taught", -9)) > t - 4:
		return _r(false, "경영 수업은 한 해에 한 번이다.")
	_spend_ap()
	p["taught"] = t
	var i := rng.randi() % 5
	p["s"][i] = mini(95, p["s"][i] + rng.randi_range(2, 5))
	p["bond"] = mini(100, p["bond"] + 8)
	return _r(true, "%s에게 회사를 가르쳤다. %s %d." % [p["name"], STATS[i], p["s"][i]])

## 살아 있는 동안 회장 자리를 물려준다.
func act_retire() -> Dictionary:
	var f := firm()
	var h := person(f["heir"])
	if h.is_empty() or not h["alive"] or age(h) < 30:
		return _r(false, "30살이 넘은 후계자를 먼저 정해야 한다.")
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	_spend_ap()
	_succeed(f, h["id"], true)
	return _r(true, "%s이(가) %d대 회장에 올랐다." % [h["name"], gen])

## 혼인할 수 있는 가족
func singles(fid: String) -> Array:
	return family(fid).filter(func(p): return p["spouse"] == "" and age(p) >= 23 and age(p) <= 45)

## 혼처: [{kind, label, desc}] 다른 기업 가문은 혼기의 자녀가 있을 때만
func matches(pid: String) -> Array:
	var p := person(pid)
	var out: Array = []
	for k in KIN:
		out.append({"kind": k, "label": KIN[k][0], "desc": KIN[k][1]})
	for r in rivals():
		if in_laws(me, r["id"]):
			continue
		for q in singles(r["id"]):
			if q["sex"] != p["sex"]:
				out.append({"kind": "firm", "label": "%s 가문의 %s (%d세)" % [r["name"], q["name"], age(q)], "desc": "사돈이 된다. 서로 출혈 경쟁을 하지 않고 인수 이야기가 쉬워진다", "who": q["id"], "firm": r["id"]})
				break
	return out

func act_marry(pid: String, m: Dictionary) -> Dictionary:
	if ap <= 0:
		return _r(false, "이번 계절의 결재를 다 썼다.")
	var f := firm()
	var p := person(pid)
	_spend_ap()
	if m["kind"] == "firm":
		var r := firm(m["firm"])
		var ok := clampf(0.35 + (value(f) / maxf(1.0, value(r))) * 0.3 + f["rep"] / 300.0 + CorpKin.tie(self, r["id"]) / 300.0, 0.05, 0.95)
		if rng.randf() >= ok:
			return _r(false, "%s 집안에서 혼담을 물렸다." % r["name"])
		var q := person(m["who"])
		p["spouse"] = q["name"]
		q["spouse"] = p["name"]
		q["wed_out"] = true   # 자녀는 우리 가문에서 태어난 것으로 센다
		p["kin_firm"] = r["id"]
		f["kin"][r["id"]] = true
		r["kin"][me] = true
		wars = wars.filter(func(w): return not (w["a"] in [me, r["id"]] and w["b"] in [me, r["id"]]))
		p["bond"] = maxi(0, p["bond"] - 6)
		CorpKin.add(self, r["id"], 30, "혼인")
		_chron("%s의 %s, %s 가문의 %s과(와) 혼인하다." % [f["name"], p["name"], r["name"], q["name"]], "turn")
		return _r(true, "%s과(와) 사돈이 되었다." % r["name"])
	p["spouse"] = _fullname("f" if p["sex"] == "m" else "m")
	p["kin"] = m["kind"]
	match m["kind"]:
		"plain":
			p["s"][4] = mini(95, p["s"][4] + 6)
			p["bond"] = mini(100, p["bond"] + 15)
			f["rep"] = minf(100, f["rep"] + 4)
		"official":
			f["infl"] = minf(100, f["infl"] + 18)
			f["dirt"] = minf(100, f["dirt"] + 6)
			p["bond"] = maxi(0, p["bond"] - 6)
		"scholar":
			for i in businesses(f):
				f["rel"][i] = minf(1.5, rel(f, i) + 0.08)
		"banker":
			f["bank"] = minf(0.4, f["bank"] + 0.12)
			p["bond"] = maxi(0, p["bond"] - 6)
	_chron("%s, %s과(와) 혼인하다 (%s)." % [p["name"], p["spouse"], KIN[m["kind"]][0]], "")
	return _r(true, "%s이(가) %s과(와) 혼인했다." % [p["name"], p["spouse"]])


# ───────────── 계절 넘기기 ─────────────
func end_turn() -> void:
	if over != "" or not prompts.is_empty():
		return
	births.clear()
	for f in alive_firms():
		if f["id"] != me:
			_ai(f)
	_market()
	for f in alive_firms():
		_books(f)
	for f in alive_firms():
		if f["distress"] >= FAIL_AT:
			_bankrupt(f)
	if over != "":
		return
	t += 1
	ap = AP
	mods = mods.filter(func(m): return m["until"] > t)
	wars = wars.filter(func(w): return w["until"] > t and firms[w["a"]]["alive"] and firms[w["b"]]["alive"])
	for f in alive_firms():
		if f.has("self"):
			f["self"] = f["self"].filter(func(k): return k["until"] > t)
		_merge(f)
	for i in range(sale.size() - 1, -1, -1):
		if sale[i]["until"] <= t:
			sale.remove_at(i)
	if season() == 0:
		_yearly()
		Epilogue.mark_corp(self)
	if over != "":
		return
	Future.season(self)
	if over != "":
		Feats.check_corp(self)
		Trials.check(self)
		return
	if year() > end_year:
		over = "end"
		Feats.check_corp(self)
		Trials.check(self)
		return
	if t == (2001 - start_year) * 4 and start_year < 2000:
		_millennium()
	_open_season()
	Feats.check_corp(self)
	Trials.check(self)

## 새 계절에 벌어지는 일
func _open_season() -> void:
	_run_events()
	_weather()
	_offers()
	CorpKin.season(self)
	_strikes()
	_market()   # 지도와 창에 이번 계절의 전망을 보여 준다

func _bankrupt(f: Dictionary) -> void:
	if f["id"] != me and not f.get("saved", false):
		# 처음 한 번은 은행이 빚을 덜어 주고 관리한다
		f["saved"] = true
		f["debt"] *= 0.45
		f["policy"] *= 0.45
		f["distress"] = 0
		_chron("%s, 은행 관리에 들어가다." % f["name"], "")
		_log("%s이(가) 은행 관리에 들어갔다." % f["name"])
		return
	_chron("%s, 부도를 내고 무너지다." % f["name"], "fork" if f["id"] == me else "turn")
	_log("%s이(가) 부도를 냈다." % f["name"], "bad" if f["id"] == me else "")
	if f["id"] == me:
		over = "bankrupt"
		return
	for id in businesses(f):
		sale.append({"from": f["name"], "ind": id, "plants": f["plants"].filter(func(p): return p["ind"] == id), "until": t + 7})
	f["alive"] = false
	f["plants"] = []

func _yearly() -> void:
	for p in people.values():
		if not p["alive"] or not firms.has(p["firm"]) or not firms[p["firm"]]["alive"]:
			continue
		var a := age(p)
		var f: Dictionary = firms[p["firm"]]
		if p["pro"]:
			if a >= 66:
				if job(p) != "":
					f["head"].erase(job(p))
				p["alive"] = false
				p["died"] = year()
				if f["id"] == me:
					_log("전문경영인 %s이(가) 물러났다." % p["name"])
			continue
		# 일하며 배운다
		if job(p) != "" and a < 55 and rng.randf() < 0.5:
			var i := rng.randi() % 5
			p["s"][i] = mini(95, p["s"][i] + 1)
		# 출생
		if p["spouse"] != "" and not p.get("wed_out", false) and a <= (42 if p["sex"] == "f" else 48) and year() - int(p["born_y"]) >= 2 and rng.randf() < birth_p(kids(p["id"]).size()):
			var k := _child(p, year())
			if f["id"] == me:
				_log(_birth_text(k, p)[0], "good")
				_chron(_birth_text(k, p)[1], "")
				births.append({"id": k["id"], "parent": p["id"], "notes": [log_lines[-1], chron[-1]]})
		if f["id"] == me and a == 19 and p["edu"] == "":
			prompts.append({"kind": "edu", "title": "%s의 앞날" % p["name"], "text": "%s의 %s %s이(가) 20살을 앞두고 있습니다. 무엇을 배우게 할까요?" % [person(p["parent"]).get("name", ""), "딸" if p["sex"] == "f" else "아들", p["name"]],
				"options": ["유학을 보낸다 · 안목 +8, 협상 +4 (%s)" % money(scale() * 0.2), "공장 말단에서 시작하게 한다 · 추진 +6, 인망 +8", "국내 대학에서 경영을 배운다 · 경영 +7, 협상 +3"], "who": p["id"]})
		elif f["id"] != me and p["spouse"] == "" and a >= 26 and a <= 42 and rng.randf() < 0.12:
			p["spouse"] = _fullname("f" if p["sex"] == "m" else "m")
		# 죽음
		if rng.randf() < 0.001 + 0.011 * exp((a - 60 - Future.longer(self)) * 0.1) * (1.0 if a >= 40 else 0.3):
			_die(p)
			if over != "":
				return
	_new_likes()
	_scandals()
	if rivals().size() < MIN_RIVALS + (2 if variant != "" else 0):   # 넓은 나라에는 둘이 더 있다
		_newcomer()

## 새 업종이 열리면 경쟁 기업의 일부가 눈독을 들인다 (2000년부터. 그 전의 업종은 corp.json의 likes에 있다).
func _new_likes() -> void:
	for d in inds:
		if int(d["from"]) != year() or year() < 2000:
			continue
		for r in rivals():
			if rng.randf() < 0.5 and not d["id"] in r["ai"]["likes"]:
				r["ai"]["likes"] = r["ai"]["likes"] + [d["id"]]

## 2000년이 저문 뒤의 중간 결산. 이야기는 2029년까지 이어진다.
func _millennium() -> void:
	var r := result()
	_chron("새천년. %s은(는) 재계 %d위였다." % [firm()["name"], r["rank"]], "turn")
	stories.append({"id": "corp_millennium", "title": "새천년 중간 결산", "date": date_str(), "lines": [
		"20세기가 저물었습니다. 폐허의 작은 가게에서 %d년, %s은(는) 재계 %d위에 섰습니다." % [2000 - start_year, firm()["name"], r["rank"]],
		"기업 가치 %s, %d대 회장 %s. 사람들은 이 집안을 '%s'(이)라고 부릅니다." % [money(r["value"]), gen, person(firm()["chair"])["name"], r["title"]],
		"이야기는 아직 끝나지 않았습니다. 2029년까지 회사를 지키면 미래 시대로 넘어갑니다."]})

## 무너진 자리에 새 기업이 일어선다. 크기는 그 해의 경제에 맞춘다.
func _newcomer() -> void:
	var names := NEWCOMERS.filter(func(n): return not firms.values().any(func(f): return f["name"] == n))
	if names.is_empty():
		return
	var likes := open_inds().map(func(i): return i["id"])
	while likes.size() > 4:
		likes.remove_at(rng.randi() % likes.size())
	var start: String = _pick(likes)
	var city: String = _pick(open_cities().filter(func(c): return city_def(c)["port"] or not ind(start).get("port", false)))
	var id := "new%d" % next_id
	var nm: String = _pick(names)
	_found(id, nm, _pick(["배", "석", "표", "마", "탁", "방", "용", "예"]), _given("m"), "m", Color.from_hsv(rng.randf(), 0.45, 0.65).to_html(false), city, start, scale() * 10.0,
		[0, 0, 0, 0, 0].map(func(_v): return rng.randi_range(58, 82)), {"risk": rng.randf_range(0.35, 0.8), "rd": rng.randi_range(1, 2), "likes": likes, "desc": "%d년에 새로 일어선 기업." % year()})
	firms[id]["plants"][0]["cap"] *= 3.0
	firms[id]["rel"][start] = 0.95
	for i in likes:
		firms[id]["lic"][i] = true
	_chron("새 기업 %s이(가) %s에서 일어서다." % [nm, city_def(city)["name"]], "")

func _die(p: Dictionary) -> void:
	p["alive"] = false
	p["died"] = year()
	var f: Dictionary = firms[p["firm"]]
	if job(p) != "":
		f["head"].erase(job(p))
	if f["heir"] == p["id"]:
		f["heir"] = ""
	if f["id"] == me:
		_log("%s이(가) %d세로 세상을 떠났다." % [p["name"], age(p)], "bad")
		_chron("%s, %d세로 세상을 떠나다." % [p["name"], age(p)], "turn")
	if f["chair"] != p["id"]:
		return
	var cand := heirs(f)
	if cand.is_empty():
		if f["id"] == me:
			over = "line"
		else:
			# 컴퓨터 가문은 끊기지 않게 먼 친척이 잇는다
			var n := _person(f["surname"], _given("m"), "m", year() - 38, f["id"], [60, 60, 60, 60, 60])
			n["spouse"] = _fullname("f")
			_succeed(f, n["id"], false)
		return
	if f["id"] != me:
		_succeed(f, cand[0]["id"], false)
		return
	var h := person(f["heir"])
	if not h.is_empty():
		_after_death(h["id"])
		return
	var ls := CorpKin.rivals(self)
	var top: Array = ls.map(func(x): return person(x["id"])) if not ls.is_empty() else cand.slice(0, 4)
	prompts.append({"kind": "succeed", "title": "후계자를 정하지 못했습니다", "text": "%s 회장이 유언 없이 세상을 떠났습니다. 누가 회사를 이어야 합니까?\n정해 둔 후계자가 없어 노사와 평판이 흔들립니다." % p["name"],
		"options": top.map(func(x): return "%s (%d세) · %s" % [x["name"], age(x), CorpKin.line(ls[top.find(x)]) if not ls.is_empty() else stat_line(x)]), "who": top.map(func(x): return x["id"])})
	f["labor"] = maxf(0, f["labor"] - 10)
	f["rep"] = maxf(0, f["rep"] - 5)

static func stat_line(p: Dictionary) -> String:
	var a: Array = []
	for i in 5:
		a.append("%s %d" % [STATS[i], p["s"][i]])
	return " ".join(a)

## 뒤를 이을 수 있는 사람: 어른이 먼저, 그 안에서는 능력이 높은 순
func heirs(f: Dictionary) -> Array:
	var a := family(f["id"]).filter(func(x): return x["id"] != f["chair"])
	var score := func(x): return (1000 if age(x) >= ADULT else 0) + x["s"].reduce(func(m, v): return m + v, 0)
	a.sort_custom(func(x, y): return score.call(x) > score.call(y))
	return a

func _after_death(hid: String) -> void:
	var f := firm()
	var ls := CorpKin.rivals(self)
	var was_named: bool = f["heir"] == hid
	_succeed(f, hid, false)
	var tax := maxf(0.0, equity(f)) * 0.12
	prompts.append({"kind": "tax", "title": "상속세", "text": "%s이(가) %d대 회장이 되었습니다. 물려받은 지분에 상속세가 나왔습니다." % [person(hid)["name"], gen],
		"options": ["다 낸다 · %s, 평판 +12" % money(tax), "주식으로 낸다 · 가문 지분 -12%p", "재단을 세워 줄인다 · %s, 유착 +25, 평판 -4" % money(tax * 0.2)], "tax": tax})
	if CorpKin.feud(self, ls, hid, was_named):
		return
	# 사업을 맡은 형제자매가 몫을 달라고 한다
	var sib := family(me).filter(func(x): return x["id"] != hid and job(x) != "" and x["bond"] < 75 and age(x) >= 28)
	if not sib.is_empty() and businesses(f).size() >= 2:
		var s: Dictionary = sib[0]
		prompts.append({"kind": "split", "title": "갈라지는 가문", "text": "%s이(가) 맡아 키운 %s 사업을 들고 나가겠다고 합니다. (새 회장과의 우애 %d)" % [s["name"], iname(job(s)), s["bond"]],
			"options": ["떼어 준다 · 사돈처럼 가까운 새 기업이 된다", "주식을 나눠 달랜다 · 가문 지분 -10%p", "막는다 · 자리에서 내쫓고 평판 -12, 절반의 확률로 소송"], "who": s["id"], "ind": job(s)})

func _succeed(f: Dictionary, pid: String, living: bool) -> void:
	var old := person(f["chair"])
	f["chair"] = pid
	f["heir"] = ""
	var p := person(pid)
	if job(p) != "":
		f["head"].erase(job(p))
	if f["id"] != me:
		return
	gen += 1
	_chron("%s, %d대 회장에 오르다%s" % [p["name"], gen, "." if not living else ". %s은(는) 물러나다." % old["name"]], "turn")
	_log("%s이(가) %d대 회장이 되었다." % [p["name"], gen], "good")
	if living:
		f["stake"] = maxf(5, f["stake"] - 6)
		f["labor"] = minf(100, f["labor"] + 4)

func _scandals() -> void:
	for f in alive_firms():
		if f["dirt"] < 25 or rng.randf() >= (f["dirt"] - 20) / 350.0:
			continue
		if f["id"] != me:
			f["cash"] *= 0.9
			f["rep"] = maxf(0, f["rep"] - 8)
			f["dirt"] *= 0.6
			continue
		_scandal_prompt()

func _scandal_prompt() -> void:
	var f := firm()
	if prompts.any(func(p): return p["kind"] == "scandal"):
		return
	var fine: float = scale() * 0.6 + maxf(0, equity(f)) * f["dirt"] / 900.0
	prompts.append({"kind": "scandal", "title": "검찰 수사", "text": "정·관계와 주고받은 돈이 드러났습니다. 유착 %d." % roundi(f["dirt"]),
		"options": ["잘못을 인정하고 벌금을 낸다 · %s, 평판 -6, 유착이 크게 준다" % money(fine), "아는 사람을 움직인다 · 영향력 %d(으)로 덮어 본다 (성공 %d%%)" % [roundi(f["infl"]), roundi(_cover() * 100)]], "fine": fine})

func _cover() -> float:
	return clampf(firm()["infl"] / 120.0, 0.05, 0.75)

## 다른 기업이 우리 사업을 사겠다고 하거나, 지분이 적으면 빼앗으려 든다.
func _offers() -> void:
	var f := firm()
	if year() < 1964 or not prompts.is_empty() or rng.randf() > 0.045:
		return
	var b := businesses(f)
	if b.size() < 2:
		return
	var id: String = _pick(b)
	var who := rivals().filter(func(r): return means(r) > book_of(f, id) * 1.5 and not in_laws(me, r["id"]))
	if who.is_empty():
		return
	var r: Dictionary = _pick(who)
	var hostile: bool = f["stake"] < 45 and rng.randf() < 0.6
	var price := book_of(f, id) * (1.1 if hostile else rng.randf_range(1.3, 1.9))
	if hostile:
		CorpKin.add(self, r["id"], -25, "경영권을 노림")
		prompts.append({"kind": "raid", "title": "경영권 공격", "text": "%s이(가) 시장에서 우리 주식을 사 모아 %s 사업을 내놓으라고 합니다. 가문 지분이 %d%%뿐이라 막으려면 돈이 듭니다." % [r["name"], iname(id), roundi(f["stake"])],
			"options": ["주식을 되사 막는다 · %s, 지분 +6%%p" % money(value(f) * 0.07), "사업을 넘긴다 · %s을(를) 받는다" % money(price)], "ind": id, "firm": r["id"], "price": price, "cost": value(f) * 0.07})
	else:
		prompts.append({"kind": "offer", "title": "인수 제안", "text": "%s이(가) 우리 %s 사업을 %s에 사고 싶어 합니다. 장부가는 %s입니다." % [r["name"], iname(id), money(price), money(book_of(f, id))],
			"options": ["판다", "거절한다"], "ind": id, "firm": r["id"], "price": price})

func _strikes() -> void:
	for f in alive_firms():
		if f["labor"] < 38 and f.get("strike", 0) <= t and rng.randf() < (38 - f["labor"]) / 220.0:
			f["strike"] = t + 1
			f["labor"] += 8
			if f["id"] == me:
				_log("파업이 일어났다! 이번 계절 공장이 절반도 돌지 않는다.", "bad")


# ───────────── 답하기 ─────────────
func resolve(i: int) -> String:
	if prompts.is_empty():
		return ""
	var p: Dictionary = prompts.pop_front()
	var f := firm()
	i = clampi(i, 0, p["options"].size() - 1)
	match p["kind"]:
		"event":
			var c: Dictionary = p["choices"][i]
			_chron("「%s」에서: %s" % [p["title"], c["label"]], "")
			return _apply(c["effects"])
		"edu":
			var k := person(p["who"])
			var up: Array = [[0, 0, 8, 4, 0], [0, 6, 0, 0, 8], [7, 0, 0, 3, 0]][i]
			k["edu"] = ["유학", "현장", "대학"][i]
			if i == 0:
				_pay(f, scale() * 0.2)
			for n in 5:
				k["s"][n] = mini(95, k["s"][n] + up[n])
			return ""
		"succeed":
			_after_death(p["who"][i])
			return ""
		"tax":
			match i:
				0:
					_pay(f, p["tax"])
					f["rep"] = minf(100, f["rep"] + 12)
				1:
					f["stake"] = maxf(5, f["stake"] - 12)
				2:
					_pay(f, p["tax"] * 0.2)
					f["dirt"] = minf(100, f["dirt"] + 25)
					f["rep"] = maxf(0, f["rep"] - 4)
			return ""
		"split":
			return _split(p, i)
		"feud":
			return CorpKin.answer(self, p, i)
		"aid", "plea":
			return CorpKin.help(self, p, i)
		"storm":
			if i == 0:
				_pay(f, p["cost"])
				_mend(f, p["lost"])
			elif i == 1:
				_pay(f, p["aid"])
				f["rep"] = minf(100, f["rep"] + 9)
				f["labor"] = minf(100, f["labor"] + 6)
			return ""
		"union":
			return Future.finish_union(self, i)
		"scandal":
			if i == 0:
				_pay(f, p["fine"])
				f["rep"] = maxf(0, f["rep"] - 6)
				f["dirt"] *= 0.3
				_chron("%s, 검찰 수사를 받고 벌금을 내다." % f["name"], "")
				return "벌금 %s을(를) 냈다." % money(p["fine"])
			if rng.randf() < _cover():
				f["infl"] = maxf(0, f["infl"] - 15)
				f["dirt"] = minf(100, f["dirt"] + 6)
				return "수사가 흐지부지되었다. 신세를 졌다."
			_pay(f, p["fine"] * 2)
			f["rep"] = maxf(0, f["rep"] - 18)
			f["dirt"] *= 0.4
			f["infl"] = maxf(0, f["infl"] - 10)
			_chron("%s, 수사를 덮으려다 들통나다." % f["name"], "fork")
			return "덮으려던 일까지 드러났다. 벌금 %s, 평판이 크게 떨어졌다." % money(p["fine"] * 2)
		"raise":
			if i == 0 and p["price"] <= means(f):
				CorpKin.add(self, p["other"], -12, "인수전에서 밀려남")
				_transfer(firm(p["firm"]), f, p["ind"], p["price"])
				return "%s 사업을 따냈다!" % iname(p["ind"])
			_transfer(firm(p["firm"]), firm(p["other"]), p["ind"], p["other_price"])
			return ("돈이 모자라 " if i == 0 else "") + "%s 사업이 %s에 넘어갔다." % [iname(p["ind"]), firm(p["other"])["name"]]
		"offer":
			if i == 0:
				CorpKin.add(self, p["firm"], 12, "사업을 넘겨줌")
				_transfer(f, firm(p["firm"]), p["ind"], p["price"])
				return "%s 사업을 %s에 넘겼다." % [iname(p["ind"]), money(p["price"])]
			return ""
		"raid":
			if i == 0:
				_pay(f, p["cost"])
				f["stake"] = minf(100, f["stake"] + 6)
				return "경영권을 지켰다."
			_transfer(f, firm(p["firm"]), p["ind"], p["price"])
			return "%s 사업을 잃었다." % iname(p["ind"])
	return ""

## s와 그 자녀가 업종 하나를 들고 나가 새 기업을 세운다. 새 기업의 id를 돌려준다.
func split_off(s: Dictionary, id: String) -> String:
	var f := firm()
	var nid := "split%d" % next_id
	var nm: String = f["name"] + iname(id).get_slice("·", 0)
	var c: Dictionary = f.duplicate(true)
	c.merge({"id": nid, "name": nm, "color": Color(f["color"]).lightened(0.35).to_html(false), "cash": f["cash"] * 0.1, "debt": f["debt"] * 0.15, "policy": 0.0, "plants": [],
		"branch": f["branch"].duplicate(), "rel": {id: rel(f, id)}, "head": {}, "lic": {id: true}, "sales": {}, "gain": {}, "hist": [], "distress": 0, "stake": 60.0,
		"kin": {me: true}, "chair": s["id"], "heir": "", "dirt": 0.0, "infl": 5.0, "ai": {"risk": 0.5, "rd": 2, "likes": [id]}, "desc": "%s에서 갈라져 나온 집안." % f["name"]}, true)
	c.erase("self")
	f["cash"] *= 0.9
	f["debt"] *= 0.85
	firms[nid] = c
	c["plants"] = f["plants"].filter(func(x): return x["ind"] == id)
	f["plants"] = f["plants"].filter(func(x): return x["ind"] != id)
	f["kin"][nid] = true
	_drop_heads(f)
	var line: Array = [s["id"]]
	while not line.is_empty():
		var x: String = line.pop_back()
		people[x]["firm"] = nid
		line.append_array(kids(x).map(func(k): return k["id"]))
	_chron("%s, %s을(를) 들고 갈라져 %s을(를) 세우다." % [s["name"], iname(id), nm], "fork")
	return nid

func _split(p: Dictionary, i: int) -> String:
	var f := firm()
	var s := person(p["who"])
	match i:
		0:
			var nid := split_off(s, p["ind"])
			CorpKin.add(self, nid, 40, "좋게 갈라섬")
			return "%s이(가) 새 기업 %s을(를) 세웠다." % [s["name"], firms[nid]["name"]]
		1:
			f["stake"] = maxf(5, f["stake"] - 10)
			s["bond"] = 85
			return "%s이(가) 남기로 했다." % s["name"]
	f["head"].erase(p["ind"])
	f["rep"] = maxf(0, f["rep"] - 12)
	s["bond"] = 0
	if rng.randf() < 0.5:
		var v := maxf(scale(), equity(f) * 0.08)
		_pay(f, v)
		_chron("%s, 형제 사이의 소송에 휘말리다." % f["name"], "fork")
		return "소송 끝에 %s을(를) 물어 주었다." % money(v)
	return "%s을(를) 내쫓았다. 세상이 수군거린다." % s["name"]


# ───────────── 역사 사건 ─────────────
func _run_events() -> void:
	for e in event_defs:
		if fired.has(e["id"]) or int(e["year"]) != year() or int(e["season"]) != season() or not Future.has(self, e.get("need", "")):
			continue
		fired[e["id"]] = true
		_chron(e["title"], "", background_of(e["id"]))
		stories.append({"id": "corp_" + e["id"], "title": e["title"], "date": date_str(), "lines": e["lines"], "bg": background_of(e["id"])})
		_apply(e.get("effects", []))
		for r in rivals():
			_ai_event(r, e)
		if e.has("choices"):
			prompts.append({"kind": "event", "bg": background_of(e["id"]), "title": e["title"], "text": "\n".join(e["lines"]), "options": e["choices"].map(func(c): return "%s · %s" % [c["label"], c["hint"]]), "choices": e["choices"]})

# ───────────── 태풍과 큰물 ─────────────
## 해마다 가을에는 태풍이, 여름에는 큰물이 들 수 있다 (미래의 큰물은 기후 위기가 정한다, future.gd _crises). 사건으로 온 해에는 더 오지 않는다.
func _weather() -> void:
	if stage == "future" or not season() in [1, 2]:
		return
	if event_defs.any(func(e): return int(e["year"]) == year() and e.get("effects", []).any(func(x): return x.has("storm"))):
		return
	var sea := season() == 2
	if rng.randf() >= (0.1 if sea else 0.05) * Difficulty.v(self, "crisis", "rate"):
		return
	var spots: Array = open_cities().filter(func(x): return (not sea or city_def(x)["port"]) and alive_firms().any(func(f): return _worth(f, x) > 0))
	if spots.is_empty():
		return
	var hit: Array = [_pick(spots)]
	if sea:
		hit += GameData.adj[hit[0]].filter(func(x): return x in open_cities()).slice(0, 2)
	var name := "태풍" if sea else "큰물"
	var names := "·".join(hit.map(func(x): return city_def(x)["name"]))
	if not storm(hit, rng.randf_range(0.1, 0.22) if sea else rng.randf_range(0.07, 0.16), name):
		return
	_chron("%s, %s을(를) 덮치다." % [name, names], "")
	stories.append({"id": "corp_storm", "title": name, "date": date_str(), "lines": [
		"밤새 바람이 지붕을 뜯고 바닷물이 부두를 넘었습니다. %s의 공장이 물에 잠겼습니다." % names if sea else "사흘 내린 비에 강이 둑을 넘었습니다. %s의 공장 바닥까지 흙탕물이 찼습니다." % names,
		"이 이야기에서만 일어난, 지어낸 재해입니다."]})

## cities의 공장이 v만큼 부서진다. 우리 공장이 다쳤으면 어떻게 할지 묻고 true. 경쟁 기업은 돈이 있으면 고친다.
func storm(cities: Array, v: float, name: String) -> bool:
	var mine := false
	for f in alive_firms():
		var lost: Array = []
		var worth := 0.0
		for p in f["plants"]:
			if not p["city"] in cities:
				continue
			var part: float = minf(0.6, v * (GUARD if guarded(f, p["city"]) else 1.0) * (Difficulty.v(self, "crisis", "harm") if f["id"] == me else 1.0))
			lost.append([p["city"], p["ind"], p["cap"] * part])
			worth += p["cap"] * part * float(ind(p["ind"])["k"])
			p["cap"] *= 1.0 - part
		if lost.is_empty():
			continue
		var cost := worth * REPAIR
		if f["id"] != me:
			if f["cash"] > cost:
				_pay(f, cost)
				_mend(f, lost)
			continue
		mine = true
		f["hit"] = true   # 길잡이의 귀띔
		var where: Array = []
		for x in lost:
			if not city_def(x[0])["name"] in where:
				where.append(city_def(x[0])["name"])
		_log("%s에 우리 공장이 부서졌다: %s" % [name, "·".join(where)], "bad")
		var aid := worth * 0.25 + scale() * 0.1
		prompts.append({"kind": "storm", "title": "%s이(가) 지나간 뒤" % name, "text": "%s의 공장이 부서져 설비 %s어치를 잃었습니다. 무엇부터 할까요?" % ["·".join(where), money(worth)],
			"options": ["공장부터 고친다 · %s, 다음 계절에 다시 돈다" % money(cost), "집을 잃은 이웃부터 돕는다 · %s, 평판과 노사가 오르고 공장은 부서진 채로 남는다" % money(aid), "그대로 둔다 · 돈을 아낀다"],
			"lost": lost, "cost": cost, "aid": aid})
	return mine

## 부서진 설비를 다음 계절까지 되살린다.
func _mend(f: Dictionary, lost: Array) -> void:
	for x in lost:
		f["plants"].append({"city": x[0], "ind": x[1], "cap": x[2], "at": t + 1})
	_merge(f)

## 난이도가 나쁜 효과의 깊이를 바꾼다. 좋은 효과는 그대로 둔다.
func _deep(kind: String, v: float) -> float:
	var h := Difficulty.v(self, "crisis", "harm")
	if kind in ["demand", "limit", "export"]:
		return maxf(0.1, 1.0 - (1.0 - v) * h) if v < 1.0 else v
	return v * h if (v > 0) == (kind in ["rate", "oil"]) else v

## 효과 묶음. 알릴 말이 있으면 돌려준다.
func _apply(effects: Array) -> String:
	var f := firm()
	var out: Array = []
	for e in effects:
		if e.has("mod"):
			mods.append({"k": e["mod"], "ind": e.get("ind", "all"), "v": _deep(e["mod"], e["v"]), "until": t + int(e["turns"])})
			if e.has("to"):
				mods[-1]["to"] = e["to"]
			continue
		for k in e:
			var v = e[k]
			match k:
				"cash":
					if v < 0:
						_pay(f, -v * scale())
					else:
						f["cash"] += v * scale()
				"cash_pct":
					for x in alive_firms():
						x["cash"] *= 1.0 + v
				"debt":
					f["debt"] += v * scale()
					f["cash"] += v * scale() * 0.3
				"debt_pct":
					for x in alive_firms():
						x["debt"] *= 1.0 + v
				"policy":
					f["policy"] += v * scale()
					f["cash"] += v * scale()
				"rep", "infl", "dirt", "labor":
					f[k] = clampf(f[k] + v, 0, 100)
				"stake":
					f["stake"] = clampf(f["stake"] + v, 5, 100)
				"tech":
					for i in businesses(f):
						f["rel"][i] = minf(1.5, rel(f, i) + v)
				"tech_ind":
					f["rel"][v] = minf(1.5, rel(f, v) + e["v"])
				"self_margin":
					_self_mod("all", v, int(e["turns"]))
				"self_ind_margin":
					_self_mod(v, e["v"], int(e["turns"]))
				"license_one":
					for i in v:
						if not f["lic"].get(i, false):
							f["lic"][i] = true
							out.append("%s 사업 인가를 얻었다." % iname(i))
							break
				"plant":
					var id: String = businesses(f)[0]
					f["plants"].append({"city": f["home"], "ind": id, "cap": unit(id) * v, "at": t + 2})
					out.append("%s에 %s 공장을 짓기로 했다." % [city_def(f["home"])["name"], iname(id)])
				"cash_dirt":
					var fine: float = v * maxf(scale() * 4, equity(f)) * (0.4 + f["dirt"] / 60.0)
					_pay(f, fine)
					out.append("벌과금 %s을(를) 냈다." % money(fine))
				"dirt_gamble":
					if rng.randf() * 60 < f["dirt"]:
						var fine: float = 0.3 * maxf(scale() * 4, equity(f))
						_pay(f, fine)
						f["rep"] = maxf(0, f["rep"] - 15)
						out.append("장부가 드러나 %s을(를) 빼앗기고 이름이 땅에 떨어졌다." % money(fine))
					else:
						f["rep"] = minf(100, f["rep"] + 15)
						out.append("털어도 나온 것이 없었다. 평판이 크게 올랐다.")
				"dirt_hit":
					for x in alive_firms():
						if x["dirt"] > 20 and rng.randf() < v + x["dirt"] / 200.0:
							if x["id"] == me:
								_scandal_prompt()
							else:
								x["cash"] *= 0.8
								x["rep"] = maxf(0, x["rep"] - 10)
								x["dirt"] *= 0.4
				"trim":
					out.append(_trim(f, v))
				"strike":
					f["strike"] = t + int(v)
				"strike_gamble":
					if f["labor"] < v:
						f["strike"] = t + 2
						f["labor"] = maxf(0, f["labor"] - 5)
						out.append("쌓인 불만이 터졌다. 두 계절 동안 공장이 절반도 돌지 않는다.")
					else:
						f["labor"] = minf(100, f["labor"] + 8)
						out.append("평소에 쌓은 믿음 덕분에 큰 다툼 없이 넘어갔다.")
				"crisis", "fame", "mars", "flood", "mood":
					Future.effect(self, k, v)
				"storm":
					storm(v["at"], v["v"], v["name"])
				"office":
					_open_office(f, v)
				"dump_sale":
					for x in rivals():
						var b := businesses(x)
						if b.size() >= 4:
							var worst: String = _worst(x)
							sale.append({"from": x["name"], "ind": worst, "plants": x["plants"].filter(func(p): return p["ind"] == worst), "until": t + 6})
							x["plants"] = x["plants"].filter(func(p): return p["ind"] != worst)
							x["cash"] += sale_price(sale[-1])
							_drop_heads(x)
	return "\n".join(out)

func _self_mod(id: String, v: float, turns: int) -> void:
	var f := firm()
	if not f.has("self"):
		f["self"] = []
	f["self"].append({"ind": id, "v": v, "until": t + turns})

func _worst(f: Dictionary) -> String:
	var b := businesses(f)
	b.sort_custom(func(x, y): return f["gain"].get(x, 0.0) / maxf(1, book_of(f, x)) < f["gain"].get(y, 0.0) / maxf(1, book_of(f, y)))
	return b[0]

## 가장 안 되는 사업의 설비를 덜어 판 돈으로 빚을 갚는다.
func _trim(f: Dictionary, part: float) -> String:
	var id := _worst(f)
	var v := book_of(f, id) * part * 0.8
	for p in f["plants"]:
		if p["ind"] == id:
			p["cap"] *= 1.0 - part
	f["cash"] += v
	var pay: float = minf(f["cash"], f["debt"])
	f["debt"] -= pay
	f["cash"] -= pay
	return "%s 설비를 덜어 %s을(를) 만들었다." % [iname(id), money(v)]


# ───────────── 컴퓨터 기업 ─────────────
func _ai(f: Dictionary) -> void:
	var ai: Dictionary = f["ai"]
	f["rd"] = clampi(int(ai.get("rd", 1)) + (1 if year() >= 1980 else 0), 0, 3)
	if f["distress"] > 0:
		_trim(f, 0.25)
		return
	# 놀리는 설비는 덜어 낸다
	for id in businesses(f):
		var c := cap(f, id)
		if c > 0 and f["sales"].get(id, 0.0) < c * 0.6 and not f["plants"].any(func(p): return p["ind"] == id and p["at"] > t - 2):
			f["cash"] += c * 0.08 * float(ind(id)["k"]) * 0.5
			for p in f["plants"]:
				if p["ind"] == id:
					p["cap"] *= 0.92
	# 인가와 인맥
	for d in open_inds():
		if d.get("license", false) and not f["lic"].get(d["id"], false) and d["id"] in ai["likes"] and rng.randf() < 0.12:
			f["lic"][d["id"]] = true
			f["dirt"] += 8
	f["infl"] = minf(60, f["infl"] + 0.4)
	# 빚은 성격만큼만 쓴다
	var room: float = f["cash"] * 0.85 + maxf(0.0, limit(f) * ai["risk"] * 0.85 - debt(f))
	if f["debt"] > 0 and f["cash"] > scale() * 2:
		var pay: float = minf(f["debt"], f["cash"] * 0.25)
		f["debt"] -= pay
		f["cash"] -= pay
	for i in sale.size():
		if sale_price(sale[i]) < room and rng.randf() < 0.12:
			_take_sale(f, i)
			return
	if rng.randf() < 0.35:
		var a := network_targets(f)
		if not a.is_empty() and branch_cost(a[0]) < room * 0.2:
			_pay(f, branch_cost(a[0]))
			f["branch"][a[0]] = 1
	if rng.randf() < 0.06 and businesses(f).any(func(x): return float(ind(x)["dom"]) < 0.7):
		var to: Dictionary = _pick(exports)
		if year() >= int(to["from"]) and office(f, to["id"]) < 2 and office_cost(f, to["id"]) < room * 0.15:
			_pay(f, office_cost(f, to["id"]))
			_open_office(f, to["id"])
	if rng.randf() < 0.03:
		var bare: Array = f["plants"].map(func(p): return p["city"]).filter(func(x): return city_def(x)["port"] and not guarded(f, x))
		if not bare.is_empty() and guard_cost(f, bare[0]) < room * 0.1:
			_build_guard(f, bare[0])
	# 투자: 잘 팔리는 사업을 늘리거나 좋아하는 새 업종에 들어간다
	var best := ""
	var best_v := 0.0
	var mine := businesses(f)
	for d in open_inds():
		var id: String = d["id"]
		if d.get("license", false) and not f["lic"].get(id, false):
			continue
		var full := 0.75
		if id in mine:
			if f["plants"].any(func(p): return p["ind"] == id and p["at"] > t):
				continue
			full = f["sales"].get(id, 0.0) / maxf(0.01, cap(f, id))
			if full < 0.93:
				continue
		elif not id in ai["likes"] and rng.randf() > 0.004:
			continue
		var v: float = (margin(f, id) * full - FIXED) / float(d["k"]) * (1.4 if id in ai["likes"] else 1.0) * rng.randf_range(0.7, 1.3)
		if v > best_v and unit_cost(id, "", f) < room:
			best = id
			best_v = v
	if best != "" and best_v > rate() / 8.0:
		_build(f, _ai_city(f, best), best, clampi(int(room / unit_cost(best, "", f) / 2.0), 1, 2))
	if rng.randf() < 0.02:
		_ai_war(f)

func _ai_city(f: Dictionary, id: String) -> String:
	var own := {}
	for p in f["plants"]:
		if p["ind"] == id:
			own[p["city"]] = true
	var best: String = ""
	var bv := -1.0
	for c in open_cities():
		if ind(id).get("port", false) and not city_def(c)["port"]:
			continue
		var v: float = weight(c) * float(ind(id)["dom"]) * (0.4 if own.has(c) else 1.0) + (8.0 if estate(c, id) != "" else 0.0) + (4.0 if c == f["home"] else 0.0) + rng.randf_range(0, 5)
		if v > bv:
			bv = v
			best = c
	return best

func _ai_war(f: Dictionary) -> void:
	var opts: Array = []
	for id in businesses(f):
		for g in alive_firms():
			if g["id"] != f["id"] and not in_laws(f["id"], g["id"]) and g["sales"].get(id, 0.0) > f["sales"].get(id, 0.0) * 1.1:
				opts.append([g, id])
	if opts.is_empty() or wars.any(func(w): return w["a"] == f["id"]):
		return
	var o: Array = _pick(opts)
	_start_war(f, o[0], o[1])

func _ai_event(f: Dictionary, e: Dictionary) -> void:
	match e["id"]:
		"imf":
			if debt(f) > limit(f) * 0.9 and rng.randf() > f["ai"]["risk"]:
				_trim(f, 0.4)
		"labor87", "g_labor":
			f["labor"] = maxf(0, f["labor"] - 10)
			if f["labor"] < 50:
				f["strike"] = t + 1
		"hci", "g_plan":
			for i in ["machine", "ship", "auto"]:
				if i in f["ai"]["likes"]:
					f["lic"][i] = true
					f["policy"] += scale() * 3
					f["cash"] += scale() * 3
					break


# ───────────── 기록과 성적 ─────────────
static func josa(s: String) -> String:
	return Josa.fix(s)

func _log(s: String, kind: String = "") -> void:
	log_lines.append({"d": date_str(), "t": josa(s), "k": kind})
	if log_lines.size() > 60:
		log_lines.pop_front()

func _chron(s: String, kind: String = "", bg: String = "") -> void:
	chron.append({"d": date_str(), "t": josa(s), "k": kind})
	if bg != "":
		chron[-1]["bg"] = bg

## 사건의 역사 배경 글 id. 가상 역사에서는 일어난 일이 실제와 달라 보여 주지 않는다.
func background_of(id: String) -> String:
	return "" if variant != "" else GameData.background_of(id)

## 마지막 성적: 재계 순위, 가문 지분의 값, 이어 온 대.
func result() -> Dictionary:
	var f := firm()
	var v: float = value(f) * f["stake"] / 100.0
	if stage == "future":
		return Future.result(self)
	var r := rank(me)
	var title := "이름을 남긴 장사꾼"
	if r == 1:
		title = "나라 경제를 짊어진 가문"
	elif r <= 3:
		title = "재계의 거인"
	elif r <= 5:
		title = "탄탄한 중견 그룹"
	if r <= 3 and f["dirt"] < 15 and f["rep"] >= 60:
		title += " · 존경받는 기업"
	return {"rank": r, "of": alive_firms().size(), "value": value(f), "legacy": v, "gen": gen, "title": title}

func save_game() -> bool:
	var f := FileAccess.open(save_path if trial.is_empty() else Trials.CORP_SAVE, FileAccess.WRITE)
	if f == null:
		return false
	var d := {"v": SAVE_VERSION}
	for k in SAVED:
		d[k] = get(k)
	f.store_var(d)
	return true

func load_game(from: String = save_path) -> bool:
	var f := FileAccess.open(from, FileAccess.READ)
	if f == null:
		return false
	var d = f.get_var()
	if not d is Dictionary or d.get("v", 0) != SAVE_VERSION:
		return false
	var reopened := _lengthen(d)
	for k in SAVED:
		if d.has(k):
			set(k, d[k])
	if stage == "contemporary":
		end_year = MODERN_END   # 2000년에 끝나던 예전 저장도 이어서 할 수 있다
	Future.reopen(self)
	if reopened:
		# 결산하느라 열지 못한 2101년 봄을 이제 연다
		Epilogue.mark_corp(self)
		Future.century(self)
		_open_season()
	return true

## 2100년에 끝나던 예전 미래의 저장을 FUTURE_END까지 늘린다. 이미 2100년 결산을 마친 판이면 다시 열고 true.
## 이기고 마친 판과 끝난 도전은 그대로 둔다.
static func _lengthen(d: Variant) -> bool:
	if not d is Dictionary or d.get("stage", "") != "future" or int(d.get("end_year", FUTURE_END)) >= FUTURE_END:
		return false
	var ended: bool = d.get("over", "") == "end"
	if ended and not d.get("trial", {}).is_empty():
		return false
	d["end_year"] = FUTURE_END
	if ended:
		d["over"] = ""
	return ended

## 저장된 판의 {variant, stage, name, when, over}. over는 더 이어 할 것이 없고 결말만 볼 수 있는 판인가. 없거나 읽지 못하면 {}.
## 가상 역사는 지도가 달라지므로 Corp를 만들기 전에 이것으로 시대를 다시 읽는다 (use_world).
static func saved_info(from: String = save_path) -> Dictionary:
	var f := FileAccess.open(from, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	_lengthen(d)
	if not d is Dictionary or not d.has("t") or not d.has("firms"):
		return {}
	var st: String = d.get("stage", "contemporary")
	var end: String = d.get("over", "")
	return {"variant": d.get("variant", ""), "stage": st, "name": d["firms"][d["me"]]["name"],
		"when": when_str(int(d["t"]), int(d["start_year"]), MODERN_END if st == "contemporary" else int(d["end_year"])),
		"over": end != "" and not (end == "end" and st == "contemporary")}   # 현대 결산은 미래로 이어진다

## 이 시대의 지도와 자료를 이 가상 역사로 맞춘다. ""이면 실제 역사
static func use_world(v: String, era: String = "contemporary") -> void:
	GameData.variant = v
	GameData.load_era(era)
