extends Node
## 진행 중인 게임 상태와 규칙. 화면과 분리되어 있어서 테스트 스크립트에서도 그대로 돌릴 수 있다.

signal changed
signal log_added(text: String, kind: String)

const SEASONS := ["봄", "여름", "가을", "겨울"]
const POP_PER_AGRI := 120     # 농업 1이 먹여 살리는 인구 (인구 상한 = 농업 × 이 값 + 1만)
const AI_GOLD_CAP := 20000    # 컴퓨터 나라 창고 상한 (성 하나마다 1500씩 더)
const AI_FOOD_CAP := 100000   # 컴퓨터 나라 군량 상한 (성 하나마다 8000씩 더)
const UPKEEP_DIV := 60.0   # 병사 60명이 한 계절에 군량 1을 먹는다
const DEV := {
	"agri": {"label": "농업", "cost": 80, "stat": 3},
	"comm": {"label": "상업", "cost": 80, "stat": 3},
	"def": {"label": "성벽", "cost": 100, "stat": 0},
}

var t = 0
var start_year = 551
var player = ""
var facs: Dictionary = {}
var cities: Dictionary = {}
var people: Dictionary = {}
var rel: Dictionary = {}
var ally: Dictionary = {}
var trade: Dictionary = Trade.fresh()   # 교역로 (trade.gd)
var intel: Dictionary = {}       # 첩보로 알아낸 남의 성 (spy.gd)
var prowl: Dictionary = Prowl.fresh()   # 우리 성에 숨어든 첩자 (prowl.gd)
var tech: Dictionary = Tech.fresh()     # 기술 (tech.gd)
var goals: Dictionary = Goals.fresh()   # 나라의 목표 (goals.gd)
var dip: Dictionary = Pacts.fresh()   # 조약, 신의, 관계의 까닭, 찾아온 사신 (pacts.gd)
var peril: Dictionary = Peril.fresh()       # 벼슬길의 위기와 귀양, 가문의 억울함 (peril.gd)
var affairs: Dictionary = Affairs.fresh()   # 찾아오는 일과 저울, 큰일, 벼슬에 머문 햇수 (affairs.gd)
var lords: Dictionary = {}        # 속국 id -> {to: 종주국 id, since: 맺은 해}
var log_lines: Array = []
var chron: Array = []
var trail: Array = []             # 판도와 이끄는 사람의 자취 {y, p: 플레이어의 나라, h: 이끄는 사람, n: {나라: 성 수}}. 엔딩의 돌아보기에 쓴다 (epilogue.gd)
var trail_who: Dictionary = {}    # 자취에 나온 나라 -> [이름, 색]
var over = false
var unified = ""
var dip_used = false
var now_event := ""              # 지금 처리하는 역사 사건의 id. 그동안 남긴 연표 줄에 역사 배경이 붙는다
var pending_choices: Array = []   # 플레이어가 골라야 하는 분기점
var reports: Array = []           # AI 턴에 일어난, 플레이어가 볼 전투 결과
var fired: Dictionary = {}        # 이미 처리한 분기점·사건 id
var stories: Array = []           # 화면에 보여 줄 사건 설명 장면 (story()가 채운다)
var outcomes: Dictionary = {}     # 특수 국면 결과: 사건 id -> "repelled" | "pushed" | "conquered" | "none"
var phases: Array = []            # 진행 중인 특수 국면 (원정 등)
var era_id = ""                   # 지금 시대 (data/eras.json의 id)
var era_end = ""                  # 다음 시대로 넘어갈 수 있게 된 이유: "unified" | "year" | ""
var heir_n = 0                    # 지금까지 태어난 가상 후손 수 (id 만들기)
var mode = "nation"               # 시작 방식: "nation"(국가) | "clan"(가문) | "person"(인물)
var lead = ""                     # 가문 모드의 가문 id, 인물 모드의 처음 인물 id
var hero = ""                     # 인물 모드에서 지금 플레이어가 맡은 인물 (죽으면 자녀가 잇는다)
var over_reason = ""              # "fall"(나라 멸망) | "line"(가문·혈통이 끊김)
var facts: Dictionary = {}        # 세계에 남은 사실: 이름 -> 일어난 해 (생애 사건·분기점의 결과)
var houses: Dictionary = {}       # 가문 사이의 은혜와 원한, 맞수, 가풍 (houses.gd)
var feats: Dictionary = {}        # 이 판에서 이룬 업적 {id: 해} (feats.gd)
var trial: Dictionary = {}        # 도전 모드로 시작한 판 (trials.gd). 보통 판이면 비어 있다
var vows: Dictionary = {}         # 스스로 건 제약 {id: 지키고 있는가} (trials.gd)
var fixity = "silrok"             # 역사 고정도: silrok(실록) | yeonui(연의) | cheonha(천하)
var battle_ui := Callable()       # 플레이어가 낀 싸움을 직접 지휘하는 화면. 끝난 Skirmish나 null(자동 처리)을 돌려준다. 비어 있으면 자동 판정
var diff: Dictionary = {}         # 난이도 {칸: 단계} (difficulty.gd). 비어 있으면 모두 보통
var diff_low: Dictionary = {}     # 이 판에서 가장 낮았던 단계 {칸: 번호}
var woes: Array = []              # 다가오거나 닥친 자연재해 (woes.gd)
var big_woe: Dictionary = {}      # 나라마다 마지막으로 큰 재해가 든 해
var in_turn := false              # end_turn이 도는 중 (자동 처리한 싸움은 턴 끝에 보고한다)
var skipping = false              # 인물의 일생 시작 전, 역사를 빨리 흘려보내는 중


# ───────────── 시작 ─────────────
## 시대 팩을 읽어 새 게임을 시작한다. era를 비우면 사국시대.
## 시작 방식(play_mode): 국가는 나라를 맡고 나라가 망하면 끝. 가문은 한 가문(lead=가문 id)을, 인물은 한 사람(lead=인물 id)과
## 그 자손을 따라가며, 그들이 섬기는 나라를 맡는다. 섬기는 나라가 바뀌면 맡는 나라도 바뀌고, 혈통이 끊기면 끝.
func new_game(faction_id: String, era: String = "", play_mode: String = "nation", lead_id: String = "") -> void:
	GameData.load_era(era)
	era_id = GameData.era_id
	start_year = int(GameData.era["start_year"])
	_reset()
	mode = play_mode
	lead = lead_id
	hero = lead_id if play_mode == "person" else ""
	player = faction_id
	_populate()
	Tech.settle(self)
	Goals.settle(self)
	_begin()


func _reset() -> void:
	t = 0
	player = ""
	over = false
	unified = ""
	era_end = ""
	over_reason = ""
	mode = "nation"
	lead = ""
	hero = ""
	heir_n = 0
	facts.clear()
	feats = {}
	houses = {}
	trial = {}
	vows = {}
	fixity = "silrok"
	skipping = false
	dip_used = false
	meet_ap = Bonds.MEET_AP
	recall = {}; plot = {}
	trail.clear(); trail_who.clear()
	log_lines.clear(); chron.clear(); pending_choices.clear(); reports.clear(); fired.clear()
	stories.clear(); outcomes.clear(); phases.clear()
	woes.clear(); big_woe.clear(); diff = {}; diff_low = {}
	births.clear()
	guide = {}
	steward_keep = Steward.KEEP; steward_news.clear(); travel_news.clear()
	posting = {}; posting_why.clear()
	crowns.clear(); crown_why.clear()
	facs.clear(); cities.clear(); people.clear(); rel.clear(); ally.clear(); lords.clear()
	dip = Pacts.fresh()
	affairs = Affairs.fresh()
	peril = Peril.fresh()
	trade = Trade.fresh()
	intel = {}
	prowl = Prowl.fresh()
	tech = Tech.fresh()
	goals = Goals.fresh()


## 판을 접는다. 시작 화면에서는 시대를 바꿔 고를 때마다 GameData가 달라지므로, 끝난 판이 남아 있으면 지도가 없는 성과 세력을 찾다 멈춘다.
func close() -> void:
	_reset()


## 시대 팩의 기본 판도(세력·성·인물·관계)를 그대로 놓는다.
func _city(c: Dictionary) -> Dictionary:
	return {"id": c["id"], "name": c["name"], "f": c["owner"], "pop": int(c["pop"]),
		"agri": int(c["agri"]), "comm": int(c["comm"]), "def": int(c["def"]), "tr": int(c["troops"]),
		"train": 55, "loy": 70, "used": 0, "trained": false}

func _populate() -> void:
	for f in GameData.factions:
		_add_fac(f)
	for c in GameData.map["cities"]:
		cities[c["id"]] = _city(c)
	for p in GameData.people:
		var g := _person(p)
		people[g["id"]] = g
		if p["ruler"]:
			facs[g["f"]]["ruler"] = g["id"]
	for f in facs:
		if cities_of(f).is_empty():
			facs[f]["alive"] = false
	for r in GameData.relations:
		set_rel(r["a"], r["b"], r["value"])
		if r["allied"]:
			ally[key(r["a"], r["b"])] = true
	for v in GameData.start_vassals:
		lords[v["vassal"]] = {"to": v["to"], "since": start_year}
	if GameData.variant != "" or GameData.mod_start != "" or not GameData.mod_people.is_empty():
		# 시작 판도가 성 주인을 바꾸면, 남의 성에 있게 된 인물은 자기 나라 도읍으로 간다. 꾸러미가 더한 인물도 그렇다
		var all: bool = GameData.variant != "" or GameData.mod_start != ""
		for g in people.values():
			if (all or GameData.mod_people.has(g["id"]) and facs[g["f"]]["alive"]) and g["st"] == "act" and cities[g["c"]]["f"] != g["f"]:
				g["c"] = capital(g["f"])


func _add_fac(f: Dictionary) -> void:
	facs[f["id"]] = {"id": f["id"], "name": f["name"], "gold": int(f["gold"]), "food": int(f["food"]),
		"alive": true, "ruler": "", "cap": f["capital"]}


func _person(p: Dictionary) -> Dictionary:
	var s: Dictionary = p["stats"]
	return {"id": p["id"], "name": p["name"], "f": p["faction"], "home": p["home"], "c": p["home"],
		"s": [int(s["lead"]), int(s["war"]), int(s["int"]), int(s["pol"]), int(s["cha"])],
		"a": int(p["appear"]), "d": int(p["death"]), "royal": p["royal"], "unnamed": p["unnamed"],
		"gender": p["gender"], "clan": p["clan"], "father": p["father"], "of": p["faction"],
		"bd": p["historical_violent_death"], "bio": p["bio"], "loy": 100 if p["royal"] else 85,
		"st": "act" if int(p["appear"]) <= start_year else "wait"}.merged({"mod": GameData.mod_people[p["id"]]} if GameData.mod_people.has(p["id"]) else {})


func _begin() -> void:
	add_log("%d년 봄, %s의 역사가 시작되었다." % [start_year, fname(player)], "good")
	add_chron("%s의 이야기가 시작되다. 군주 %s." % [fname(player), ruler_name(player)], "turn")
	if mode != "nation":
		add_chron("시작: %s." % mode_label(), "turn")
	Party.setup(self)
	Epilogue.mark(self)
	story("intro")
	if GameData.variant != "":
		story("intro_variant")
	Crown.seen(self)
	changed.emit()


# ───────────── 조회 ─────────────
func key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a

func get_rel(a: String, b: String) -> int:
	return rel.get(key(a, b), 0)

func set_rel(a: String, b: String, v: float) -> void:
	rel[key(a, b)] = clampi(roundi(v), -100, 100)

## 시대 규칙의 오랜 평화 (era.json rules.peace): 그 기간에는 컴퓨터 세력끼리, 또 컴퓨터가 먼저 상대를 치지 않는다.
## 어느 한쪽이 먼저 공격하면 그 평화는 깨진다.
func at_peace(a: String, b: String) -> bool:
	if Goals.opens(self, a, b):   # 땅을 노리는 동안만. 뜻을 접으면 평화가 돌아온다
		return false
	# 다물을 내건 나라(a)는 옛 땅을 쥔 상대(b)와의 오랜 평화를 먼저 깬다. 상대가 먼저 쳐들어오지는 않는다.
	if dammul_on(a) and b in GameData.rule("dammul").get("break_peace_with", []):
		return false
	for p in GameData.era.get("rules", {}).get("peace", []):
		# b가 "*"이면 a는 누구에게도 먼저 싸움을 걸지 않는다 (지도 밖 사정에 바쁜 중원·일본 등)
		var hit: bool = (p["a"] == a and (p["b"] == b or p["b"] == "*")) or (p["a"] == b and (p["b"] == a or p["b"] == "*"))
		if not hit:
			continue
		# except: "*" 평화에서 빠지는 상대 (예: 밖으로 쳐 나가지 않는 고려도 반란 세력과는 싸운다)
		if p["b"] == "*" and (a if p["a"] == b else b) in p.get("except", []):
			continue
		if year() < int(p.get("from", 0)) or year() > int(p["until"]):
			continue
		# from_facts: 이 사실들이 있어야 시작되는 평화 (예: 몽골과의 강화). end_facts: 이 사실이 생기면 끝난다 (예: 공민왕의 반원 개혁)
		if p.get("from_facts", []).any(func(n): return not facts.has(n)) or p.get("end_facts", []).any(func(n): return facts.has(n)):
			continue
		if not fired.has("peace_broken|" + key(a, b)):
			return true
	return false

## 다물(옛 땅 되찾기)을 깃발로 삼은 나라인가
func dammul_on(f: String) -> bool:
	var dm: Dictionary = GameData.rule("dammul")
	return not dm.is_empty() and dm["faction"] == f and facts.has(dm["fact"])

## 다물을 깃발로 삼은 나라가 옛 땅을 칠 때 더 낮은 승산에도 나선다
func dammul_bonus(f: String, cid: String) -> float:
	if not dammul_on(f):
		return 0.0
	var dm: Dictionary = GameData.rule("dammul")
	return float(dm.get("bonus", 0.0)) if cid in dm.get("targets", []) else 0.0

## 바다 건너 노략질 (era.json rules.sea_raid): 이 길로 나서는 공격이 노략질이면 그 규칙을, 아니면 빈 사전을 돌려준다.
## 컴퓨터가 움직이는 나라(factions)가 바닷길로 한반도 성을 칠 때만 해당한다. 플레이어가 그 나라를 맡으면 적용하지 않는다.
func sea_raid(af: String, src_id: String, tgt_id: String) -> Dictionary:
	var r: Dictionary = GameData.rule("sea_raid")
	if r.is_empty() or not af in r["factions"] or (af == player and commands_nation()):
		return {}
	if not GameData.sea.has(src_id + "|" + tgt_id) or not tgt_id in GameData.map["peninsula"]:
		return {}
	return r

## 노략질은 cooldown 계절에 한 번만 나선다
func raid_ready(r: Dictionary) -> bool:
	return t - int(fired.get("sea_raid_t", -9999)) >= int(r["cooldown"])

func allied(a: String, b: String) -> bool:
	return ally.has(key(a, b))

## 이 나라의 종주국. 없으면 ""
func lord_of(f: String) -> String:
	var l: String = lords.get(f, {}).get("to", "")
	return l if l != "" and facs.has(l) and facs[l]["alive"] and facs.has(f) and facs[f]["alive"] else ""

func vassals_of(f: String) -> Array:
	return lords.keys().filter(func(v): return lord_of(v) == f)

## 서로 먼저 치지 않는 사이: 동맹, 종주국과 속국, 같은 종주국을 섬기는 속국끼리
func bonded(a: String, b: String) -> bool:
	return allied(a, b) or lord_of(a) == b or lord_of(b) == a or (lord_of(a) != "" and lord_of(a) == lord_of(b))

## 서로 먼저 치지 않기로 한 사이: 묶인 나라와, 불가침을 맺은 나라
func no_strike(a: String, b: String) -> bool:
	return bonded(a, b) or Pacts.has(self, a, b, "truce")

## 두 나라 사이를 화면에 적는 말: " (동맹)", " (우리 속국)", " (우리 종주국)", " (신라의 속국)"
func bond_label(f: String) -> String:
	if lord_of(f) == player:
		return " (우리 속국)"
	if lord_of(player) == f:
		return " (우리 종주국)"
	var s := " (동맹)" if allied(player, f) else (" (불가침)" if Pacts.has(self, player, f, "truce") else "")
	return s + (" (%s의 속국)" % fname(lord_of(f)) if lord_of(f) != "" else "")

func year() -> int:
	return start_year + t / 4

func season() -> int:
	return t % 4

func date_str() -> String:
	return "%d년 %s" % [year(), SEASONS[season()]]

func fname(f: String) -> String:
	return facs[f]["name"]

func color_of(f: String) -> Color:
	return Color(GameData.faction_def(f)["color"])

func cities_of(f: String) -> Array:
	return cities.values().filter(func(c): return c["f"] == f)

## 이 성에서 일하는 사람들. 길을 가다 묵는 사람(travel.gd)은 빠진다
func gens_in(cid: String, f: String = "") -> Array:
	return staying_in(cid, f).filter(func(g): return not Travel.on(g))

## 이 성에 있는 벼슬아치 모두. 길을 가다 묵는 사람도 성이 함락되면 함께 사로잡히거나 달아난다
func staying_in(cid: String, f: String = "") -> Array:
	return people.values().filter(func(g): return g["st"] == "act" and g["c"] == cid and (f == "" or g["f"] == f))

func free_in(cid: String) -> Array:
	return people.values().filter(func(g): return g["st"] == "free" and g["c"] == cid)

func gens_of(f: String) -> Array:
	return people.values().filter(func(g): return g["st"] == "act" and g["f"] == f)

func ruler_name(f: String) -> String:
	var r: String = facs[f]["ruler"]
	return people[r]["name"] if r != "" else fname(f) + " 수장"

func max_act(c: Dictionary) -> int:
	return clampi(gens_in(c["id"], c["f"]).size(), 1, 3)

func best(cid: String, f: String, k: int) -> int:
	var gs = gens_in(cid, f)
	if gs.is_empty():
		return 40
	var m = 0
	for g in gs:
		m = maxi(m, g["s"][k])
	return m

func best_gen(cid: String, f: String) -> String:
	var gs = gens_in(cid, f)
	if gs.is_empty():
		return ""
	gs.sort_custom(func(a, b): return a["s"][0] * 1.2 + a["s"][1] > b["s"][0] * 1.2 + b["s"][1])
	return gs[0]["id"]

func total_troops(f: String) -> int:
	var s = 0
	for c in cities_of(f):
		s += c["tr"]
	return s

func capital(f: String) -> String:
	var F: Dictionary = facs[f]
	if cities.has(F["cap"]) and cities[F["cap"]]["f"] == f:
		return F["cap"]
	var cs = cities_of(f)
	cs.sort_custom(func(a, b): return a["pop"] > b["pop"])
	F["cap"] = cs[0]["id"] if not cs.is_empty() else ""
	return F["cap"]

func neighbors(cid: String) -> Array:
	return GameData.adj[cid].map(func(id): return cities[id])

func add_log(text: String, kind: String = "") -> void:
	text = Josa.fix(text)
	log_lines.append({"d": date_str(), "t": text, "k": kind})
	if log_lines.size() > 200:
		log_lines.pop_front()
	log_added.emit(text, kind)

func add_chron(text: String, kind: String = "") -> void:
	var e := {"d": date_str(), "t": Josa.fix(text), "k": kind}
	var bg: String = GameData.background_of(now_event)
	if bg != "":
		e["bg"] = bg   # 연표에서 역사 배경 창을 연다
	if GameData.mod_events.has(now_event):
		e["mod"] = GameData.mod_events[now_event]
	if Epilogue.ours(self, text):
		e["me"] = true
	chron.append(e)


# ───────────── 내정 명령 ─────────────
## 명령에 드는 금·군량을 꺼내는 곳: 주인공이 성주로 다스리는 성은 성 창고, 나머지는 나라 창고
func purse(c: Dictionary) -> Dictionary:
	return c["store"] if c.has("store") else facs[c["f"]]

## 성벽·농업·상업을 올릴 수 있는 끝. 성은 999, 군락은 그보다 낮다.
const DEV_MAX := 999
const VILLAGE_MAX := {"def": 250, "agri": 450, "comm": 450}

func dev_cap(cid: String, k: String) -> int:
	return VILLAGE_MAX.get(k, DEV_MAX) if GameData.is_village(cid) else DEV_MAX

## 끝을 넘지 않게 올린다. 이미 끝을 넘은 값(옛 저장)은 깎지 않는다.
func raise_dev(c: Dictionary, k: String, n: int) -> void:
	c[k] = maxi(c[k], mini(dev_cap(c["id"], k), c[k] + n))

func cmd_dev(c: Dictionary, k: String) -> String:
	var F: Dictionary = purse(c)
	var d: Dictionary = DEV[k]
	if F["gold"] < d["cost"] or c[k] >= dev_cap(c["id"], k):
		return ""
	F["gold"] -= d["cost"]
	var inc = roundi(8 + best(c["id"], c["f"], d["stat"]) * 0.22 + randf() * 8)
	raise_dev(c, k, inc)
	c["loy"] = mini(100, c["loy"] + 1)
	c["used"] += 1
	return "%s %s +%d" % [c["name"], d["label"], inc]

func cmd_relief(c: Dictionary) -> String:
	var F: Dictionary = purse(c)
	if F["food"] < 500 or c["loy"] >= 100:
		return ""
	F["food"] -= 500
	var inc = roundi(5 + best(c["id"], c["f"], 4) / 12.0 + randf() * 3)
	c["loy"] = mini(100, c["loy"] + inc)
	c["used"] += 1
	Woes.soothe(self, c)
	return "%s 민심 +%d" % [c["name"], inc]

## 재해 대비 시설을 한 단계 짓는다: dike(둑과 저수지), granary(구휼 창고), clinic(의원)
func cmd_works(c: Dictionary, k: String) -> String:
	if not Woes.can_build(self, c, k):
		return ""
	purse(c)["gold"] -= Woes.work_cost(c, k)
	if not c.has("works"):
		c["works"] = {}
	c["works"][k] = Woes.level(c, k) + 1
	c["loy"] = mini(100, c["loy"] + 2)
	c["used"] += 1
	return "%s %s %d단계" % [c["name"], Woes.work_def(k)["name"], c["works"][k]]

## 훈련할 수 없는 까닭: [버튼에 쓸 짧은 말, 풀어 쓴 설명]. 할 수 있으면 [].
## 금이 들지 않으므로 성마다 한 계절에 한 번만 한다 (남은 명령을 몰아 써서 한 계절에 100까지 올리지 못하게).
func train_block(c: Dictionary) -> Array:
	if c["train"] >= 100:
		return ["이미 최고", "훈련이 이미 100이라 더 오를 수 없습니다."]
	if c.get("trained", false):
		return ["이미 훈련함", "훈련은 성마다 한 계절에 한 번만 할 수 있습니다. 다음 계절에 다시 할 수 있습니다."]
	if c["used"] >= max_act(c):
		return ["명령 다 씀", "이번 계절에 이 성에서 내릴 수 있는 명령을 다 썼습니다. 다음 계절에 다시 할 수 있습니다."]
	return []

func cmd_train(c: Dictionary) -> String:
	if not train_block(c).is_empty():
		return ""
	var inc = roundi((8 + best(c["id"], c["f"], 0) * 0.12 + randf() * 4) * (1.0 + Trade.arms(self, c["f"])))
	c["train"] = mini(100, c["train"] + inc)
	c["trained"] = true
	c["used"] += 1
	return "%s 훈련 +%d" % [c["name"], inc]

## 천 명을 뽑는 데 드는 금. 말과 쇠를 들여오는 교역로가 있으면 싸진다.
## 시대 팩. Houses는 GameData를 바로 부르지 않는다: 아래 기술과 같은 까닭이다.
func pack() -> Node:
	return GameData

## 기술. Troops와 Travel은 Tech를 바로 부르지 않는다: 자동 로드보다 먼저 읽히는 시험에서도 열리게.
func has_tech(f: String, id: String) -> bool:
	return Tech.has(self, f, id)

func tech_k(f: String, key: String) -> float:
	return Tech.k(self, f, key)

func tech_war(f: String) -> float:
	return Tech.war(self, f)

func recruit_price(c: Dictionary) -> int:
	return roundi(100 * (1.0 - Trade.arms(self, c["f"])) * (1.0 - Tech.k(self, c["f"], "recruit")))

func recruit_max(c: Dictionary) -> int:
	return maxi(0, mini(mini(int(c["pop"] * 0.15 / 1000) * 1000, int(purse(c)["gold"] / recruit_price(c)) * 1000), 10000))

## 징병할 수 없는 까닭: [버튼에 쓸 짧은 말, 풀어 쓴 설명]. 할 수 있으면 [].
func recruit_block(c: Dictionary) -> Array:
	if c["used"] >= max_act(c):
		return ["명령 다 씀", "이번 계절에 이 성에서 내릴 수 있는 명령을 다 썼습니다. 다음 계절에 다시 할 수 있습니다."]
	if recruit_max(c) >= 1000:
		return []
	if int(c["pop"] * 0.15 / 1000) < 1:
		return ["인구 부족", "인구가 모자랍니다. 한 번에 인구의 15%까지만 뽑을 수 있어, 1천 명을 뽑으려면 인구가 약 6,700명은 있어야 합니다."]
	var why := "%s의 금이 모자랍니다 (금 %d, 1천 명에 금 %d)." % ["성 창고" if c.has("store") else "나라 창고", purse(c)["gold"], recruit_price(c)]
	if mode == "clan" and people.has(hero):
		why += " 주인공의 재산은 징병에 쓰이지 않습니다."
	return ["금 부족", why]

func cmd_recruit(c: Dictionary, n: int) -> String:
	n = mini(n, recruit_max(c))
	if n < 1000:
		return ""
	purse(c)["gold"] -= n / 1000 * recruit_price(c)
	c["pop"] -= n
	c["train"] = roundi((c["train"] * c["tr"] + 25 * n) / float(c["tr"] + n))
	c["tr"] += n
	c["loy"] = maxi(0, c["loy"] - roundi(n / 1000.0 * 1.5))
	c["used"] += 1
	return "%s 징병 %d명" % [c["name"], n]

func cmd_move(src: Dictionary, dst: Dictionary, n: int, gids: Array) -> String:
	n = mini(n, src["tr"])
	src["tr"] -= n
	if dst["tr"] + n > 0:
		dst["train"] = roundi((dst["train"] * dst["tr"] + src["train"] * n) / float(dst["tr"] + n))
	dst["tr"] += n
	for id in gids:
		people[id]["c"] = dst["id"]
	if hero in gids:
		if commands_nation():
			Posting.seen(self)   # 왕이 스스로 옮긴 것은 따로 알리지 않는다
		else:
			Posting.note(self, hero, "%s을(를) 떠나 %s(으)로 옮겨 갔다." % [src["name"], dst["name"]])
	src["used"] += 1
	return "%s → %s 이동 (병력 %d)" % [src["name"], dst["name"], n]

func recruit_chance(f: String, g: Dictionary) -> int:
	var r: String = facs[f]["ruler"]
	var cha: int = people[r]["s"][4] if r != "" else 50
	return clampi(roundi(35 + (cha - 50) * 0.8 + (100 - g["loy"]) * 0.3) + Bonds.hire_bonus(self, f, g["id"]), 5, 95)

func cmd_hire(c: Dictionary, gid: String) -> String:
	var g: Dictionary = people[gid]
	meet(gid, "출사를 권함")
	c["used"] += 1
	var yes: bool = randf() * 100 < recruit_chance(c["f"], g)
	var line := Speech.say(self, gid, Bonds.me(self), "hire_yes" if yes else "hire_no")   # 아직 재야일 때의 말투로
	var said := "" if line == "" else "%s: \"%s\" " % [g["name"], line]
	if yes:
		g["st"] = "act"; g["f"] = c["f"]; g["loy"] = 75
		return Offices.josa(said + "%s이(가) 출사했다!" % g["name"])
	return Offices.josa(said + "%s이(가) 거절했다." % g["name"])


# ───────────── 전쟁 ─────────────
## 공격을 처리하고 결과를 돌려준다. 플레이어가 공격한 경우 포로는 result["captives"]에 담겨
## 화면에서 처분(resolve_captive)을 고른다.
func attack(src: Dictionary, tgt: Dictionary, gid: String, n: int, tactic: String = "front") -> Dictionary:
	var af: String = src["f"]
	var df: String = tgt["f"]
	src["used"] += 1
	src["tr"] -= n
	facs[af]["food"] = maxi(0, facs[af]["food"] - roundi(n / 20.0))
	if at_peace(af, df):
		fired["peace_broken|" + key(af, df)] = true
		add_chron("%s, %s과(와) 오랜 평화를 깨다." % [fname(af), fname(df)], "fork")
	var was_ally := allied(af, df)
	if Prowl.eyes(self, af, tgt["id"]):
		add_log("%s은(는) 첩자를 보내 %s의 사정을 미리 알고 있었다." % [fname(af), tgt["name"]], "bad")
	Pacts.struck(self, af, df)
	if lord_of(af) == df:
		_end_vassal(af, "%s, %s에 반기를 들다." % [fname(af), fname(df)])
	elif lord_of(df) == af:
		_end_vassal(df, "%s, 속국 %s을(를) 치다." % [fname(af), fname(df)])
		for v in vassals_of(af):
			set_rel(af, v, get_rel(af, v) - 25)
	if was_ally:
		add_log("%s이(가) %s과(와)의 동맹을 깨뜨렸다!" % [fname(af), fname(df)], "bad")
		add_chron("%s, %s과(와)의 동맹을 깨다." % [fname(af), fname(df)], "fork")
	Pacts.move(self, af, df, -20, "싸움")
	if af == player:
		Spy.reveal(self, tgt["id"], Spy.AFTER_BATTLE)   # 성 앞까지 가 보았다
	var A = {"g": gid, "f": af, "tr": n, "train": src["train"], "tactic": tactic}
	var own: int = tgt["tr"]
	var aid: Array = aid_for(tgt, af)
	var D = {"g": best_gen(tgt["id"], df), "f": df, "tr": own + aid_total(aid), "own": own, "train": tgt["train"], "def": tgt["def"],
		"terrain": battlefield(src["id"], tgt["id"])}
	if lord_of(df) != "":
		Pacts.move(self, af, lord_of(df), -15, "싸움")
	var res: Dictionary = await _fight(A, D, src, tgt)
	_settle_aid(res, own, aid)
	res["src"] = src["id"]; res["tgt"] = tgt["id"]; res["af"] = af; res["df"] = df
	res["A"] = A; res["D"] = D; res["captives"] = []
	if res["duel"] != null and res["duel"]["kill"]:
		kill_gen(res["duel"]["lose"], "일기토에서 전사했다")
	for id in res.get("killed", []):
		kill_gen(id, "일기토에서 전사했다")
	var raid := sea_raid(af, src["id"], tgt["id"])
	if not raid.is_empty():
		fired["sea_raid_t"] = t
	res["raid"] = not raid.is_empty()
	var g2 = gid if gid != "" and people[gid]["st"] == "act" else ""
	if gid != "" and people.has(gid):
		_gain(people[gid], 12 if res["win"] else 3, 6 if res["win"] else 0)
		if res["win"]:
			Affairs.deed(self, gid)
	if res["win"] and res["raid"]:
		_plunder(src, tgt, res, raid)
	elif res["win"]:
		var was_cap: bool = facs[df]["cap"] == tgt["id"]
		tgt["tr"] = roundi(res["at"]); tgt["def"] = roundi(res["def"]); tgt["f"] = af
		Trials.taken(self, tgt["id"], df)
		if af == player and commands_nation():
			Trials.break_vow(self, "one_city")
		for cv in people.values():
			if cv["st"] == "civ" and cv["c"] == tgt["id"]:
				cv["f"] = af
		tgt["train"] = src["train"]; tgt["loy"] = maxi(25, tgt["loy"] - 20); tgt["used"] = 9
		if g2 != "":
			people[g2]["c"] = tgt["id"]
			Posting.note(self, g2, "%s을(를) 함락하고 군사와 함께 그 성에 들어갔다." % tgt["name"])
		add_log("%s이(가) %s의 %s을(를) 점령했다." % [fname(af), fname(df), tgt["name"]], "good" if af == player else ("bad" if df == player else ""))
		if af == player or df == player or was_cap:
			add_chron("%s, %s의 %s%s을(를) 함락하다." % [fname(af), fname(df), tgt["name"], "(도읍)" if was_cap else ""], "")
		res["captives"] = _take_captives(tgt, af, df)
		capital(df)
		check_dead(df, af)
		check_unify()
	else:
		tgt["tr"] = roundi(res["dt"]); tgt["def"] = roundi(res["def"])
		src["tr"] += roundi(res["at"])
		add_log("%s의 %s 공격이 실패했다." % [fname(af), tgt["name"]], "good" if df == player else ("bad" if af == player else ""))
	_meet_battle(res)
	if (df == player or res.has("report")) and not res.has("seen"):
		reports.append(res)
	changed.emit()
	return res

## 이 길로 쳐들어갈 때의 전장: 길의 지형(강, 고개)에 바닷길, 언 강, 성의 갈래를 더한다.
## {river, pass, sea(바다를 건너는가), frozen(얼어붙은 강 이름), site: "" | "fort"(산성) | "town"(시가), look(성의 생김새)}
func battlefield(from: String, to: String) -> Dictionary:
	var t: Dictionary = {"river": "", "pass": ""}
	t.merge(GameData.terrain(from, to), true)
	t["sea"] = GameData.sea.has(from + "|" + to)
	t["site"] = GameData.city_def(to).get("field", "")
	t["look"] = GameData.city_def(to).get("look", "korea")
	t["frozen"] = ""
	if season() == 3 and t["river"] in GameData.battle["ice_rivers"]:
		t["frozen"] = t["river"]
		t["river"] = ""
	return t


func troops_data() -> Dictionary:
	return GameData.troops


func ships_data() -> Dictionary:
	return GameData.ships


## 바닷길이 닿는 성인가
func is_port(id: String) -> bool:
	return GameData.adj[id].any(func(o): return GameData.sea.has(id + "|" + o))


func weather_def(id: String) -> Dictionary:
	return GameData.battle["weather"].get(id, {})


## 싸움이 열리는 철에 맞는 날씨 (data/battle.json)
func roll_weather() -> String:
	var x := randf() * 100.0
	for id in GameData.battle["weather"]:
		x -= float(GameData.battle["weather"][id].get("seasons", [0, 0, 0, 0])[season()])
		if x < 0.0:
			return id
	return "clear"


## 싸움 한 판. 플레이어가 낀 싸움이면 화면(battle_ui)에 직접 지휘할지 묻고, 자동으로 맡기거나 컴퓨터끼리면 바로 판정한다.
func _fight(A: Dictionary, D: Dictionary, src: Dictionary, tgt: Dictionary) -> Dictionary:
	D["weather"] = roll_weather()
	if D["terrain"].get("sea", false):
		var sea: Dictionary = await _at_sea(A, D, src, tgt)
		if sea.has("rounds"):
			if sea.has("lost"):
				return sea
			var land: Dictionary = await _fight_land(A, D, src, tgt)
			land["rounds"] = sea["rounds"] + land["rounds"]
			return land
	return await _fight_land(A, D, src, tgt)


func _fight_land(A: Dictionary, D: Dictionary, src: Dictionary, tgt: Dictionary) -> Dictionary:
	var part := battle_part(A, src, tgt)
	if part.is_empty() or not battle_ui.is_valid():
		return Battle.fight(self, A, D)
	var sk = await battle_ui.call({"A": A, "D": D, "src": src, "tgt": tgt, "side": part["side"], "role": part["role"]})
	if sk == null:
		var auto := Battle.fight(self, A, D)
		if in_turn:
			auto["report"] = true
		return auto
	_battle_merit(sk)
	return sk.result()


func _battle_merit(sk) -> void:
	if mode != "nation" and hero != "" and people.has(hero):
		var m: Dictionary = sk.hero_merit()
		_gain(people[hero], m["merit"], m["fame"])


# ───────────── 해전 (docs/naval.md) ─────────────
## 바다를 건너오는 군사를 배로 막을 때 벌일 싸움: {A, D, part(배를 보낸 성들)}. 배가 모자라면 빈 사전
func sea_sides(A: Dictionary, D: Dictionary, src: Dictionary, tgt: Dictionary) -> Dictionary:
	var m := Naval.muster(self, tgt)
	if m["n"] < Naval.MIN_FLEET:
		return {}
	return {"A": {"g": A["g"], "f": A["f"], "tr": A["tr"], "train": A["train"], "tactic": "front"},
		"D": {"g": m["g"], "f": D["f"], "tr": m["n"], "train": tgt["train"], "def": 0, "weather": D.get("weather", "clear"),
			"terrain": {"naval": true, "water": Naval.water_of(self, src["id"], tgt["id"]), "look": D["terrain"].get("look", "korea")}},
		"part": m["from"]}


## 컴퓨터가 배를 내어 막는가: 힘이 웬만큼 맞설 때. 플레이어의 원정은 더 자주 막아선다
func sea_sortie(s: Dictionary, against_player: bool) -> bool:
	return Naval.force(self, s["D"]) >= Naval.force(self, s["A"]) * (0.4 if against_player else 0.85)


## 상륙에 앞선 해전. 싸우지 않았으면 빈 사전, 공격군이 이겼으면 {rounds}, 막혔으면 _fight와 같은 모양의 결과({lost})를 돌려준다.
## 이기면 A와 D의 병력이 줄고 상륙이 쉬워진다. 져도 성은 다치지 않는다.
func _at_sea(A: Dictionary, D: Dictionary, src: Dictionary, tgt: Dictionary) -> Dictionary:
	var s := sea_sides(A, D, src, tgt)
	if s.is_empty():
		return {}
	var part := battle_part(A, src, tgt)
	var asks: bool = battle_ui.is_valid() and not part.is_empty() and part["role"] != "officer"
	var defends: bool = asks and part["side"] == "d"
	if not defends and not sea_sortie(s, asks):
		return {}
	var sk = null
	if asks:
		sk = await battle_ui.call({"A": s["A"], "D": s["D"], "src": src, "tgt": tgt, "side": part["side"], "role": part["role"],
			"sea": {"title": "%s 앞바다 해전" % tgt["name"], "stay": defends, "sortie": sea_sortie(s, false)}})
		if sk is String:      # 배를 내지 않고 성에서 기다린다
			return {}
	var r: Dictionary = Naval.auto(self, s["A"], s["D"]) if sk == null else sk.result()
	if sk != null:
		_battle_merit(sk)
		r["rounds"] = [{"at": r["at"], "dt": r["dt"], "def": 0.0, "key": true, "text": "해전: %s." % sk.reason}]
	# 배를 보낸 성마다 잃은 몫을 나눈다. 이 성의 몫은 이어질 싸움의 병력에서 뺀다
	var gone: float = 1.0 - r["dt"] / float(s["D"]["tr"])
	for p in s["part"]:
		var n := roundi(p["n"] * gone)
		if p["c"] == tgt["id"]:
			D["tr"] = maxi(0, D["tr"] - n)
			D["own"] = maxi(0, D["own"] - n)
		else:
			cities[p["c"]]["tr"] -= n
	var line := Josa.fix("%s 앞바다에서 %s의 수군이 %s의 수군을 깨뜨렸다." % [tgt["name"], fname(A["f"] if r["win"] else D["f"]), fname(D["f"] if r["win"] else A["f"])])
	if A["f"] == player or D["f"] == player:
		add_log(line, "good" if (A["f"] == player) == r["win"] else "bad")
		add_chron(line)
	if not r["win"]:
		var out := {"rounds": r["rounds"], "win": false, "at": r["at"], "dt": float(D["tr"]), "def": float(D["def"]), "duel": r.get("duel"), "rout": true,
			"tactic": A.get("tactic", "front"), "tactic_ok": false, "killed": r.get("killed", []), "retreat": "", "lost": true}
		if sk != null:
			out["seen"] = true
		elif asks and in_turn:
			out["report"] = true
		return out
	for id in r.get("killed", []):
		kill_gen(id, "해전에서 전사했다")
	if A["g"] != "" and people[A["g"]]["st"] != "act":
		A["g"] = ""
	D["g"] = best_gen(tgt["id"], D["f"])
	A["tr"] = roundi(r["at"])
	D["terrain"]["sea_won"] = true
	return {"rounds": r["rounds"]}


## 역사 속 해전 (ships.json의 battles). 갈림길이나 사건에 "sea"가 적혀 있고 플레이어가 그 자리에 있으면 결과를 미루고 줄을 세운다.
var sea_queue: Array = []

func _sea_calls(id: String) -> bool:
	if id == "" or skipping or not battle_ui.is_valid():
		return false
	var b: Dictionary = GameData.ships["battles"][id]
	if not _cond(b.get("needs", {}), {}):
		return false
	for sd in ["a", "d"]:
		if b[sd]["f"] == player and facs[player]["alive"]:
			return commands_nation() or hero in b[sd]["gens"]
	return false


## 줄 선 해전을 치르고 결과를 역사에 적는다. 턴의 끝과 갈림길을 고른 뒤에 부른다.
func run_sea() -> void:
	while not sea_queue.is_empty():
		var q: Dictionary = sea_queue.pop_front()
		var b: Dictionary = GameData.ships["battles"][q["sea"]]
		var me := "a" if b["a"]["f"] == player else "d"
		var side := func(sd: String) -> Dictionary:
			var x: Dictionary = b[sd]
			var gens: Array = x["gens"].filter(func(id): return people.has(id) and people[id]["st"] == "act")
			var out := {"g": gens[0] if not gens.is_empty() else "", "gens": gens, "f": x["f"], "tr": int(x["tr"]), "train": int(x["train"]), "tactic": "front"}
			if x.has("fleet"):
				out["fleet"] = x["fleet"]
			return out
		var A: Dictionary = side.call("a")
		var D: Dictionary = side.call("d")
		D["def"] = 0
		D["weather"] = b.get("weather", "clear")
		D["terrain"] = {"naval": true, "water": b["water"], "name": b["name"]}
		for k in ["flow", "storm", "moored"]:
			if b.has(k):
				D["terrain"][k] = b[k]
		var sk = await battle_ui.call({"A": A, "D": D, "src": {"id": q["sea"] + "_a", "name": b["name"], "f": A["f"]}, "tgt": {"id": q["sea"] + "_d", "name": b["name"], "f": D["f"]},
			"side": me, "role": "command" if commands_nation() else "governor", "sea": {"title": b["title"], "desc": b["desc"], "set": true}})
		if sk == null or sk is String:
			_sea_outcome(q, q["opt"], true)
			continue
		_battle_merit(sk)
		if hero in (A if me == "a" else D)["gens"] and sk.win != (me == "a"):
			Trials.mark(self, "sea_lost")
		var end: Dictionary = q["opt"]
		var same: bool = sk.win == (b["for"] == "a")
		if not same:
			end = b["lost"]
		elif b.has("spared"):
			var sp: Dictionary = b["spared"]
			for u in sk.units:
				if u["gid"] == sp["person"] and u["tr"] >= u["max"] * float(sp["keep"]):
					end = sp
		_sea_outcome(q, end, is_same(end, q["opt"]))
		for id in sk.killed:
			if people[id]["st"] != "dead":
				kill_gen(id, "해전에서 전사했다")
		if mode != "nation" and people.has(hero) and people[hero]["st"] == "dead":
			follow_line()
	changed.emit()


func _sea_outcome(q: Dictionary, end: Dictionary, historical: bool) -> void:
	if q["event"]:
		now_event = q["fk"]["id"]
		apply_effects(end["effects"])
		for n in end.get("facts", []):
			facts[n] = year()
		add_chron(end["chron"] + ("" if historical else " 실제 역사와 다른 길."), "turn" if historical else "fork")
		add_log(end["chron"], "info")
		if q["fk"].has("script"):
			story(q["fk"]["script"])
		now_event = ""
	else:
		_settle_fork(q["fk"], end, historical)
		if q.get("pick", false):
			chron[-1]["pick"] = true

## 이 싸움에서 플레이어가 맡는 몫. 끼지 않으면 빈 사전.
## side: "a"(공격) | "d"(수비), role: "command"(나라를 명령) | "governor"(성주나 싸움을 이끄는 장수) | "officer"(그 성에 있는 장수: 제 부대만)
func battle_part(A: Dictionary, src: Dictionary, tgt: Dictionary) -> Dictionary:
	if skipping:
		return {}
	var here: Dictionary = {}
	if tgt["f"] == player:
		here = {"side": "d", "city": tgt, "lead": best_gen(tgt["id"], player)}
	elif src["f"] == player:
		here = {"side": "a", "city": src, "lead": A["g"]}
	else:
		return {}
	if commands_nation():
		return {"side": here["side"], "role": "command"}
	if hero == "" or not people.has(hero) or people[hero]["st"] != "act" or people[hero]["f"] != player:
		return {}
	if controlled_cities().has(here["city"]) or here["lead"] == hero:
		return {"side": here["side"], "role": "governor"}
	if here["side"] == "d" and people[hero]["c"] == tgt["id"]:
		return {"side": "d", "role": "officer"}
	return {}


## 원군: 동맹, 종주국과 속국은 이웃한 성이 남에게 공격받으면 군사를 보내 함께 막는다.
## 한 성에서 AID_MAX명까지, 자기 성에 AID_KEEP명은 남긴다. 공격하는 나라와 동맹이거나 엮인 나라는 나서지 않는다.
const AID_MAX := 4000
const AID_KEEP := 5000

func aid_for(tgt: Dictionary, af: String) -> Array:
	var df: String = tgt["f"]
	var friends: Array = vassals_of(df)
	if lord_of(df) != "":
		friends.append(lord_of(df))
	friends += GameData.faction_ids().filter(func(f): return f != df and allied(df, f))
	var out: Array = []
	for c in neighbors(tgt["id"]):
		if c["f"] == af or not c["f"] in friends or no_strike(c["f"], af):
			continue
		var n: int = mini(AID_MAX, int((c["tr"] - AID_KEEP) * 0.5))
		if n >= 500:
			out.append({"c": c["id"], "f": c["f"], "n": n})
	return out

func aid_total(aid: Array) -> int:
	return aid.reduce(func(s, a): return s + a["n"], 0)

## 싸움이 끝나면 원군의 손실을 병력 비율대로 나누고, res["dt"]에는 그 성의 군사만 남긴다.
func _settle_aid(res: Dictionary, own: int, aid: Array) -> void:
	var fled: bool = res.get("retreat", "") != ""      # 성을 버리고 물러나면 성에는 낙오병만 남는다
	res["own"] = roundi(own * (1.0 - Skirmish.RETREAT_SAVE)) if fled else own
	res["aid"] = aid
	if aid.is_empty():
		return
	var total: float = own + aid_total(aid)
	# 직접 싸우며 부른 구원군은 이 성의 군사로 남으므로 원군의 몫은 1을 넘지 않는다
	var alive_share: float = minf(1.0, float(res.get("fled_share", res["dt"] / total)))
	var back := 0.0
	for a in aid:
		back += a["n"] * alive_share
		cities[a["c"]]["tr"] -= a["n"] - roundi(a["n"] * alive_share)
		add_log("%s이(가) 원군 %d명을 보냈다." % [fname(a["f"]), a["n"]], "info")
	if not res["win"]:
		res["dt"] = maxf(0.0, res["dt"] - back)


## 노략질에 성공한 군사는 성을 쥐지 않고 재물을 실어 돌아간다. 성은 주인이 그대로이고 흩어진 수비군 일부가 돌아온다.
func _plunder(src: Dictionary, tgt: Dictionary, res: Dictionary, r: Dictionary) -> void:
	var af: String = src["f"]
	var df: String = tgt["f"]
	var g: int = mini(int(r["gold"]), maxi(0, facs[df]["gold"]))
	var fd: int = mini(int(r["food"]), maxi(0, facs[df]["food"]))
	facs[df]["gold"] -= g; facs[af]["gold"] += g
	facs[df]["food"] -= fd; facs[af]["food"] += fd
	src["tr"] += roundi(res["at"])
	tgt["tr"] = roundi(res["own"] * float(r["rally"]))
	tgt["def"] = roundi(res["def"])
	tgt["pop"] = roundi(tgt["pop"] * 0.97)
	tgt["loy"] = maxi(20, tgt["loy"] - 8)
	res["loot"] = {"gold": g, "food": fd}
	add_log("%s의 군사가 %s의 %s을(를) 노략질하고 바다로 물러갔다. 금 %d, 군량 %d을(를) 빼앗겼다." % [fname(af), fname(df), tgt["name"], g, fd], "bad" if df == player else "")
	if df == player:
		add_chron("%s, 바다를 건너와 %s을(를) 노략질하고 물러가다." % [fname(af), tgt["name"]])


func _take_captives(city: Dictionary, af: String, df: String) -> Array:
	var caught: Array = []
	for g in staying_in(city["id"], df):
		g.erase("trip")
		var escape_to = neighbors(city["id"]).filter(func(c): return c["f"] == df)
		var is_ruler: bool = facs[df]["ruler"] == g["id"]
		if not escape_to.is_empty() and randf() * 100 < 45 + g["s"][2] / 3.0 + (20 if is_ruler else 0):
			var to: Dictionary = escape_to.pick_random()
			g["c"] = to["id"]
			add_log("%s은(는) %s(으)로 달아났다." % [g["name"], to["name"]])
			Posting.note(self, g["id"], "%s이(가) 함락되어 %s(으)로 달아났다." % [city["name"], to["name"]])
			continue
		if af == player and commands_nation():
			g["st"] = "captive"
			caught.append(g["id"])
		elif not is_ruler and randf() < 0.3:
			g["f"] = af; g["loy"] = 60
			Posting.note(self, g["id"], "%s이(가) 함락되어 사로잡혔고, %s이(가) 그대를 등용했다." % [city["name"], fname(af)])
			add_log("%s이(가) %s에 등용되었다." % [g["name"], fname(af)], "bad" if df == player else "")
		else:
			release(g, df)
			if g["st"] == "act":
				Posting.note(self, g["id"], "%s이(가) 함락되어 사로잡혔다가 풀려나 %s(으)로 돌아왔다." % [city["name"], cities[g["c"]]["name"]])
	return caught

## 플레이어가 잡은 포로 처분: "hire" | "free" | "kill". 결과 문구를 돌려준다.
func resolve_captive(gid: String, df: String, action: String) -> String:
	var g: Dictionary = people[gid]
	g["st"] = "act"
	match action:
		"hire":
			if randf() * 100 < recruit_chance(player, g):
				g["f"] = player; g["loy"] = 65
				return "%s이(가) 우리 편이 되었다." % g["name"]
			release(g, df)
			return "%s이(가) 등용을 거절해 돌려보냈다." % g["name"]
		"kill":
			kill_gen(gid, "처형되었다")
			set_rel(player, df, get_rel(player, df) - 15)
			return "%s을(를) 처형했다." % g["name"]
		_:
			release(g, df)
			set_rel(player, df, get_rel(player, df) + 8)
			return "%s을(를) 풀어 주었다." % g["name"]

func release(g: Dictionary, df: String) -> void:
	var cap = capital(df) if facs[df]["alive"] else ""
	if cap != "":
		g["c"] = cap
		g["st"] = "act"
	else:
		g["st"] = "free"

func kill_gen(gid: String, why: String) -> void:
	var g: Dictionary = people[gid]
	if g["st"] == "dead":
		return
	var f: String = g["f"]
	var was_ruler: bool = g["st"] == "act" and facs.has(f) and facs[f]["ruler"] == gid
	g["st"] = "dead"
	g["dy"] = year()
	add_log("%s, %s." % [g["name"], why], "bad" if f == player else "")
	Posting.note(self, gid, "%s, %s." % [g["name"], why])
	Crown.note(self, gid, why, f if was_ruler else "")
	_inherit(g)
	if was_ruler:
		add_chron("%s의 군주 %s, %s." % [fname(f), g["name"], why], "fork")
		succeed(f, gid)

## 이 나라의 왕위를 이을 수 있는 왕족들. 다툼이 없으면 맨 앞 사람이 잇는다. prev는 앞 군주.
func royals_of(f: String, prev: String) -> Array:
	var royals: Array = gens_of(f).filter(func(g): return g["royal"])
	if HOUSES.has(f):
		# 한 왕실이 끝까지 이어진 나라는 다른 성의 왕족(예: 훗날 발해를 세울 대씨)에게 왕위가 넘어가지 않는다. 찬탈했으면 찬탈한 가문이 왕실이다
		var house := _house_of(f, prev)
		royals = royals.filter(func(g): return g["clan"] == house)
	# 이 나라에서 난 왕족이 먼저다. 붙잡아 온 남의 나라 왕족이 왕위를 잇지 않게 한다 (예: 북제에 끌려간 백제 왕자)
	var own: Array = royals.filter(func(g): return g.get("of", f) == f)
	if not own.is_empty():
		royals = own
	var rank = func(g): return 0 if not g.get("fic", false) else (1 if g["father"] == prev and prev != "" else 2)
	# 형제가 같은 해에 등장하면 명단에 먼저 적힌 쪽(형)이 잇는다 (예: 성왕의 맏아들 부여창과 둘째 부여계)
	var order: Array = people.keys()
	var pos := {}
	for r in royals:
		pos[r["id"]] = order.find(r["id"])
	royals.sort_custom(func(a, b): return [rank.call(a), a["a"], pos[a["id"]]] < [rank.call(b), b["a"], pos[b["id"]]])
	return royals

## 왕위 계승. 역사 인물인 왕족을 먼저(등장이 이른 순), 없으면 죽은 군주의 자녀, 그다음 다른 가상 왕족.
func succeed(f: String, prev: String = "") -> void:
	var gs = gens_of(f)
	var royals: Array = royals_of(f, prev)
	var n = null
	var crown := Heirs.crown(self, f, prev)   # 왕인 주인공이 태자를 세워 두었으면 그 사람이 잇는다
	if crown == "":
		crown = Princes.decide(self, f, prev, royals[0]["id"] if not royals.is_empty() else "")   # 왕자들이 왕위를 다툰다
	if crown != "":
		n = people[crown]
		n["royal"] = true
		royals = []
	if not royals.is_empty():
		n = royals[0]
	elif n != null:
		pass
	elif _from_before(f) or HOUSES.has(f) and not gs.is_empty():
		# 앞 시대에서 이어 온 나라(예: 조선 시대의 고구려)는 이 시대 명단에 왕족이 없다. 남의 역사 인물이 왕이 되지 않게 왕실의 먼 핏줄이 잇는다
		n = _royal_kin(f, prev)
	elif not gs.is_empty():
		gs.sort_custom(func(a, b): return a["s"][0] + a["s"][3] + a["s"][4] > b["s"][0] + b["s"][3] + b["s"][4])
		n = gs[0]
	facs[f]["ruler"] = n["id"] if n != null else ""
	if n != null:
		n["loy"] = 100
		if n["royal"] and n["clan"] != null:
			facs[f]["house"] = n["clan"]
		_log_crown(f, n["id"])
		add_chron("%s, %s의 군주가 되다." % [n["name"], fname(f)])
		Princes.settle(self, f, n["id"])

## 이 시대 팩에는 없고 앞 시대에서 이어져 온 나라인가
func _from_before(f: String) -> bool:
	return GameData.extra_factions.any(func(d): return d["id"] == f)

const HOUSES := {"goguryeo": ["goguryeo_go", "고구려 고씨", "고"], "baekje": ["buyeo", "백제 부여씨", "부여"]}   # 왕실의 성을 알 길이 없을 때 (옛 저장)

## 지금 왕실의 가문 id: 앞 군주(prev)가 왕족이면 그 가문, 아니면 적어 둔 왕실, 그것도 없으면 본디 왕실. 모르면 ""
func _house_of(f: String, prev: String) -> String:
	if people.has(prev) and people[prev]["royal"] and people[prev]["clan"] != null:
		return people[prev]["clan"]
	var house: String = facs[f].get("house", "")
	return house if house != "" else (HOUSES[f][0] if HOUSES.has(f) else "")

## 왕실의 대가 끊긴 나라에 왕실의 먼 핏줄 한 사람을 세운다 (가상 인물). 왕실 가문을 알 수 없으면 null.
func _royal_kin(f: String, prev: String) -> Variant:
	var house := _house_of(f, prev)
	if house == "":
		return null
	if not GameData.clans.has(house):
		var h: Array = HOUSES.get(f, [])
		if h.is_empty() or h[0] != house:
			return null
		GameData.clans[house] = {"id": house, "name": h[1], "desc": "%s 왕실" % fname(f), "surname": h[2], "sources": []}
	heir_n += 1
	var c := capital(f)
	var g := {"id": "x%d" % heir_n, "name": _heir_name(house, false), "f": f, "home": c, "c": c,
		"s": range(5).map(func(_i): return randi_range(45, 80)), "a": year(), "d": year() + randi_range(20, 42), "royal": true, "unnamed": false,
		"gender": "m", "clan": house, "father": null, "bd": null, "fic": true, "of": f,
		"bio": "%s 왕실의 먼 핏줄. 왕위를 이을 사람이 없자 궁으로 불려 왔다. 이 세계의 가상 인물." % fname(f), "loy": 100, "st": "act"}
	people[g["id"]] = g
	return g

func _log_crown(f: String, id: String) -> void:
	add_log(Offices.josa("%s이(가) %s의 새 군주가 되었다." % [people[id]["name"], fname(f)]), "good" if f == player else "")

# ───────────── 가문 모드: 주인공 ─────────────
## 가문 모드(mode == "clan")는 한 가문(lead)을 고르고, 그 가문의 한 사람(hero)을 주인공으로 움직인다.
## 나라들은 컴퓨터가 움직이는 사건의 축이다. 주인공이 왕이면 나라 전체를, 성주면 자기 성을 명령하고,
## 그 밖의 신분(대신·장수·상인·기술자·하인·노예 등)은 계절마다 개인 행동을 한다.
## 주인공이 죽으면 자녀가, 자녀가 없으면 가문의 다른 사람이 잇는다. 가문이 끊기면 끝.

const OWN_MOVES := ["leave", "wander", "serve", "enlist", "donate", "flee"]   # 스스로 자리를 옮기는 행동: 사건 화면으로 다시 알리지 않는다
const HERO_AP := 2                          # 주인공의 계절당 개인 행동 횟수
const OFFICES := ["벼슬 없음", "하급 관리", "중급 관리", "대신", "재상", "군주"]
const MERIT_UP := [15, 30, 55, 90, 999]     # 다음 관직에 오르는 데 필요한 공적
const SALARY := [0, 30, 60, 120, 200, 0]       # 녹봉: 관직마다 계절마다 나라 창고에서 받는 금 (군주는 나라 창고가 곧 제 것)
const GOVERNOR_PAY := 40                     # 성주가 더 받는 몫
const CLASSES := {"noble": "귀족", "commoner": "평민", "merchant": "상인", "artisan": "기술자", "servant": "하인", "slave": "노예"}
var hero_ap = 0
var meet_ap = Bonds.MEET_AP                  # 이번 계절에 사람을 만날 수 있는 남은 횟수 (bonds.gd)
var start_t = 0                              # 가문 모드를 시작한 해 (이어 온 해 = 지금 해 - 이 값)
var best_prestige = 0
var recall: Dictionary = {}                  # 답을 기다리는 왕의 부름 (Court.start가 만든다)
var plot: Dictionary = {}                    # 답을 기다리는 상대 계파의 계략 (Scheme.start가 만든다)
var plot_t = 0                               # 마지막으로 계략을 당한 계절
var scheme_t = -1                            # 마지막으로 계략을 쓴 계절
var recall_t = 0                             # 마지막 부름이 있었던 계절
var posting: Dictionary = {}                 # 마지막으로 알린 주인공의 자리 (posting.gd)
var posting_why: Array = []                  # 그 뒤로 자리가 바뀐 까닭
var steward_keep := Steward.KEEP             # 성을 맡은 성주들이 건드리지 않고 나라 창고에 남겨 둘 금 (steward.gd)
var guide: Dictionary = {}                    # 길잡이가 어디까지 왔는지 (scripts/ui/era_guide.gd)
var steward_news: Array = []                 # 왕이 머물게 되어 플레이어에게 돌아온 성: 아직 창으로 알리지 않은 글
var travel_news: Array = []                  # 길이 끊겨 멈춘 관리: 아직 창으로 알리지 않은 글 (travel.gd)
var births: Array = []                       # 이번 계절에 가문에 태어났고 아직 창으로 알리지 않은 아이 {id, parent, notes}
var crowns: Dictionary = {}                  # 마지막으로 알린 나라마다의 군주 (crown.gd)
var crown_why: Dictionary = {}               # 그 뒤로 죽은 사람과 까닭

## 개인 값(신분·관직·재산·명성·공적·영향력)은 처음 쓸 때 채운다.
func pv(g: Dictionary) -> Dictionary:
	if not g.has("cls"):
		g["cls"] = "noble"
		var ssum: int = g["s"][0] + g["s"][1] + g["s"][2] + g["s"][3] + g["s"][4]
		g["off"] = 3 if g["royal"] or ssum >= 360 else (2 if ssum >= 310 else 1)
		g["gold"] = 300 if g["royal"] else 100
		g["fame"] = clampi((ssum - 250) / 4, 0, 60)
		g["merit"] = 0
		g["infl"] = 30 if g["royal"] else 10
	return g

## 그 성을 다스리는 사람: 군주가 있으면 군주, 임명된 성주(cities[cid]["lord"]), 없으면 관직이 가장 높은 사람.
func governor(cid: String) -> String:
	var gs: Array = gens_in(cid, cities[cid]["f"])
	var best = Court.appointed(self, cid)
	if best != "" and not gs.any(func(g): return facs[g["f"]]["ruler"] == g["id"]):
		return best
	best = ""
	var key = -1
	for g in gs:
		pv(g)
		var k: int = (10000 if facs[g["f"]]["ruler"] == g["id"] else 0) + g["off"] * 1000 + g["s"][0] + g["s"][3]
		if k > key:
			key = k
			best = g["id"]
	return best

## 신분·직위 이름: 왕, 권신, 충신, 대신, 성주, 무신, 문신, 일개 장수, 하급 관리, 재야, 상인, 기술자, 평민, 하인, 노예, 포로.
func role(g: Dictionary) -> String:
	pv(g)
	match g["st"]:
		"dead": return "고인"
		"wait": return "아직 어림"
		"captive": return "포로"
		"civ": return CLASSES.get(g["cls"], "평민")
		"free": return "귀양살이" if Peril.exiled(self, g) else "재야"
	if facs.has(g["f"]) and facs[g["f"]]["ruler"] == g["id"]:
		return "왕"
	var military: bool = Offices.track(g) == "mil"
	# 도읍 밖의 성을 맡았으면 관직이 높아도 성주다 (대신·재상은 도읍의 자리)
	if Court.is_lord(self, g):
		return "성주"
	if g["off"] >= 3:
		if g["infl"] >= 60 and g["loy"] < 75:
			return "권신"
		if g["loy"] >= 95:
			return "충신"
		return "대신"
	if governor(g["c"]) == g["id"]:
		return "성주"
	if g["off"] == 2:
		return "무신" if military else "문신"
	return "일개 장수" if military else "하급 관리"

func hero_is_ruler() -> bool:
	return hero != "" and people.has(hero) and people[hero]["st"] == "act" and facs.has(people[hero]["f"]) and facs[people[hero]["f"]]["ruler"] == hero

## 플레이어가 나라 전체를 명령하는가 (국가 모드이거나 주인공이 왕일 때).
func commands_nation() -> bool:
	if skipping:
		return false
	return mode == "nation" or hero_is_ruler()

## 플레이어가 명령할 수 있는 성: 나라 전체, 또는 주인공이 성주로 다스리는 성.
func controlled_cities() -> Array:
	if commands_nation():
		return cities_of(player)
	if hero != "" and people.has(hero) and people[hero]["st"] == "act" and cities.has(people[hero]["c"]):
		var c: Dictionary = cities[people[hero]["c"]]
		if c["f"] == people[hero]["f"] and governor(c["id"]) == hero:
			return [c]
	return []

## 공적과 명성을 쌓는다. 주인공이면 기록에 남긴다.
func _gain(g: Dictionary, merit: int, fame: int) -> void:
	pv(g)
	g["merit"] += merit
	g["fame"] = mini(999, g["fame"] + fame)

## 해마다 관직 승진: 공적이 차면 한 단계 오른다 (귀족이고 나라를 섬기는 사람만).
func _promotions() -> void:
	for g in people.values():
		if g["st"] != "act" or not g.has("cls"):
			continue
		g["fame"] = maxi(0, g["fame"] - 1)
		Court.promote(self, g)

## 가문의 위세: 살아 있는 가문 사람의 관직·명성·재산, 왕이면 크게 더한다.
func prestige(clan: String) -> int:
	var p = 0
	for g in people.values():
		if g["clan"] != clan or g["st"] in ["dead", "wait"]:
			continue
		pv(g)
		p += g["off"] * 12 + g.get("hon", 0) * 6 + g["fame"] / 4 + g["gold"] / 100 + (60 if role(g) == "왕" else 0)
	return p

func survived_years() -> int:
	return year() - start_t


## 주인공의 개인 행동 목록: [id, 이름, 설명, 가능 여부]. 신분과 형편에 따라 달라진다.
func hero_actions() -> Array:
	var out: Array = []
	if hero == "" or not people.has(hero):
		return out
	var g: Dictionary = pv(people[hero])
	var r := role(g)
	var ok: bool = hero_ap > 0 and not over
	var here: bool = ok and not Travel.on(g)   # 길을 가는 동안에는 벼슬아치의 일을 하지 못한다
	var c: Dictionary = cities.get(g["c"], {})
	var military: bool = Offices.track(g) == "mil"
	var tk: int = 1 if military else 2
	if g["s"][tk] >= STAT_MAX:
		out.append(["train", "수련", "%s이 이미 최고치(%d)라 더 오를 수 없습니다" % ["무력" if military else "지력", STAT_MAX], false])
	else:
		out.append(["train", "수련", "무예나 학문을 닦는다 (%s +1~2)" % ("무력" if military else "지력"), ok])
	out.append(["socialize", "교류 · 금 50", "사람을 만나 이름을 알린다 (명성·영향력)", ok and g["gold"] >= 50])
	if not g.has("spouse"):
		out.append(["child", "혼인 · 금 120", "배우자를 맞는다. 그 뒤로 봄마다 자녀가 태어날 수 있다", ok and g["gold"] >= 120 and age(g) >= 16])
	match g["st"]:
		"act":
			if r == "왕":
				out.append(["feast", "연회 · 금 200", "신하들의 충성을 높인다", ok and facs[g["f"]]["gold"] >= 200])
			else:
				out.append(["duty", "출전·순찰" if military else "정무 보좌", ("공을 세운다 (공적, 머무는 성 민심 +%d, 같은 계절에 또 하면 +%d, 위험이 조금 있다)" if military else "공을 세운다 (공적, 머무는 성 민심 +%d, 같은 계절에 또 하면 +%d)") % Affairs.DUTY_LOY, here])
				out.append(["remonstrate", "간언", "왕에게 바른말을 올린다 (충성·명성, 미움을 살 수도 있다)", here and g["off"] >= 2])
				if g["infl"] >= 100:
					out.append(["faction", "세력 모으기 · 금 150", "영향력이 이미 100이라 더 오를 수 없습니다", false])
				else:
					out.append(["faction", "세력 모으기 · 금 150", "조정에 내 사람을 심는다 (영향력 +)", here and g["gold"] >= 150 and g["off"] >= 2])
				out.append(["usurp", "왕위를 노린다", "영향력과 병력으로 왕위를 빼앗는다. 실패하면 목숨을 잃는다", here and (g["off"] >= 3 or g.get("hon", 0) >= 3) and g["infl"] >= 70])
				if Court.can_ask_city(self, g):
					out.append(["ask_city", "외직을 청한다", "도읍의 자리를 내놓고 성주로 나간다. 대신·재상이면 명예 관등을 받는다", ok])
				if Tech.can_help(self):
					out.append(["research", "연구를 돌본다", "맡은 %s 연구를 앞당긴다 (공적 +2)" % Tech.def(tech["now"])["name"], here])
				out.append(["leave", "벼슬을 버린다", "재야로 물러난다", ok])
		"free":
			var freed: bool = not Peril.exiled(self, g)   # 귀양지에서는 떠날 수도 벼슬을 청할 수도 없다
			out.append(["serve", "출사 청원", "%s에 벼슬을 청한다" % fname(c.get("f", "")), freed and ok and not c.is_empty() and facs[c["f"]]["alive"]])
			out.append(["wander", "다른 성으로", "이웃 성으로 옮겨 간다", freed and ok])
			out.append(["teach", "글 가르치기", "고을 아이들을 가르쳐 사례를 받는다 (재산 +, 명성 조금)", ok])
		"civ":
			match g["cls"]:
				"merchant":
					out.append(["caravan", "상단을 꾸린다", "갈 곳과 물건을 골라 밑천을 건다. 멀고 귀할수록 많이 남지만 풍랑과 도적에게 잃기도 한다", ok and g["gold"] >= Trade.STAKES[0]])
					out.append(["trade", "가게를 본다", "머무는 성에서 장사한다. 성의 상업과 바닷길에 따라 재산을 벌고, 잃지 않는다", ok])
					out.append(["donate", "헌납 · 금 600", "나라에 재물을 바쳐 벼슬을 얻는다 (매관)", ok and g["gold"] >= 600])
				"artisan":
					out.append(["craft", "제작", "물건을 만들어 판다 (재산 +, 성 상업·성벽 +)", ok])
					if Tech.can_help(self):
						out.append(["research", "연구를 돕는다", "나라의 %s 연구에 손을 보탠다 (재산 조금, 명성 +2). 이룰 때까지 네 번 도우면 벼슬을 얻는다" % Tech.def(tech["now"])["name"], ok])
					out.append(["donate", "헌납 · 금 600", "나라에 재물을 바쳐 벼슬을 얻는다", ok and g["gold"] >= 600])
				"commoner":
					out.append(["farm", "농사", "땅을 일군다 (재산 +, 성 농업 +)", ok])
					out.append(["enlist", "입대", "군에 들어가 일개 장수가 된다", ok and g["s"][1] >= 45 and facs.has(c.get("f", "")) and facs[c["f"]]["alive"]])
					out.append(["become_merchant", "장사 밑천 · 금 200", "상인이 된다", ok and g["gold"] >= 200])
				"servant":
					out.append(["labor", "일하기", "주인을 섬긴다 (재산 조금, 면천에 가까워진다)", ok])
					out.append(["freedom", "면천 청원 · 금 250", "평민이 된다", ok and g["gold"] >= 250])
				"slave":
					out.append(["labor", "노역", "고된 일을 한다 (재산 아주 조금)", ok])
					out.append(["flee", "도망", "이웃 성으로 달아나 평민이 된다 (실패하면 벌을 받는다)", ok])
					out.append(["freedom", "속량 · 금 400", "값을 치르고 노비에서 벗어난다", ok and g["gold"] >= 400])
	return out

## 주인공의 개인 행동을 실행하고 결과 문구를 돌려준다.
func hero_act(id: String) -> String:
	if hero_ap <= 0 or not people.has(hero):
		return "이번 계절에는 더 할 수 있는 일이 없다."
	var g: Dictionary = pv(people[hero])
	var c: Dictionary = cities.get(g["c"], {})
	var military: bool = Offices.track(g) == "mil"
	var msg = ""
	hero_ap -= 1
	match id:
		"train":
			var k = 1 if military else 2
			var up = 1 + (1 if randf() < 0.4 else 0)
			g["s"][k] = mini(STAT_MAX, g["s"][k] + up)
			msg = "%s을(를) 닦았다. %s %d" % ["무예" if military else "학문", "무력" if military else "지력", g["s"][k]]
		"socialize":
			g["gold"] -= 50
			g["fame"] += 3 + g["s"][4] / 25
			g["infl"] = mini(100, g["infl"] + 2)
			msg = "여러 사람과 교류했다. 명성 %d" % g["fame"]
		"child":
			g["gold"] -= 120
			_wed(g)
			msg = "%s을(를) 배우자로 맞았다. 이제 봄마다 자녀가 태어날 수 있다." % g["spouse"]
		"feast":
			facs[g["f"]]["gold"] -= 200
			for o in gens_of(g["f"]):
				o["loy"] = mini(100, o["loy"] + 5)
			msg = "연회를 열어 신하들을 위로했다."
		"duty":
			var got: Array = Affairs.duty(self)
			Goals.hand(self)
			var calm := 0
			if not c.is_empty():
				calm = mini(100, c["loy"] + got[1]) - int(c["loy"])
				c["loy"] = mini(100, c["loy"] + got[1])
			var tail: String = " · %s 민심 +%d" % [c["name"], calm] if calm > 0 else ""
			if military:
				_gain(g, got[0], 2)
				msg = "변경을 지키며 공을 세웠다."
				if randf() < 0.04:
					g["s"][1] = maxi(10, g["s"][1] - 3)
					msg += " 그러나 크게 다쳤다."
			else:
				_gain(g, got[0], 1)
				msg = "정무를 도왔다."
			msg += " 공적 %d" % g["merit"] + tail
		"remonstrate":
			if randf() < 0.75 or Ladder.reached(self, Ladder.TRUST_AT):
				g["loy"] = mini(100, g["loy"] + 5)
				g["fame"] += 5
				_gain(g, 3, 0)
				msg = "왕이 간언을 받아들였다. 충신이라는 이름을 얻었다."
			else:
				g["infl"] = maxi(0, g["infl"] - 10)
				if Ladder.on(self):
					Ladder.demote(self)
				else:
					g["off"] = maxi(1, g["off"] - 1)
				msg = "왕의 노여움을 사서 %s(으)로 밀려났다." % Offices.own_post(self, g)
		"faction":
			g["gold"] -= 150
			g["infl"] = mini(100, g["infl"] + 6 + g["s"][4] / 20)
			g["loy"] = maxi(0, g["loy"] - 3)
			msg = "조정에 사람을 심었다. 영향력 %d" % g["infl"]
			var men: Array = Party.members(self, hero).filter(func(o): return o["id"] != hero)
			for o in men:
				Bonds.add(self, o["id"], hero, 4)
			if not men.is_empty():
				msg += " · 계파 사람 %d명과 친밀도 +4" % men.size()
		"ask_city":
			msg = Court.ask_city(self, g)
		"usurp":
			msg = _usurp(g)
		"leave":
			g["st"] = "free"
			g.erase("trip")
			msg = "벼슬을 버리고 재야로 물러났다."
		"serve":
			if randf() * 100 < recruit_chance(c["f"], g) + g["fame"] / 5:
				g["st"] = "act"; g["f"] = c["f"]; g["loy"] = 75; g["off"] = maxi(1, g["off"])
				msg = "%s에 출사했다." % fname(c["f"])
			else:
				msg = "%s이(가) 받아 주지 않았다." % fname(c["f"])
		"teach":
			var fee = Houses.earn(self, 20 + g["s"][2] / 4 + randi_range(0, 15))
			g["gold"] += fee
			g["fame"] += 1
			msg = "고을 아이들을 가르쳐 금 %d을(를) 받았다." % fee
		"wander":
			var to: Dictionary = neighbors(g["c"]).pick_random()
			g["c"] = to["id"]
			msg = "%s(으)로 옮겨 갔다." % to["name"]
		"trade":
			var earn = roundi(c["comm"] * 0.35 * _trade_mult(c) * (0.7 + randf() * 0.6) + g["s"][3] / 2.0)
			earn = Houses.earn(self, roundi(earn * Difficulty.v(self, "purse", "income")))
			g["gold"] += earn
			msg = "장사로 금 %d을(를) 벌었다." % earn
		"craft":
			var earn2 = Houses.earn(self, roundi((50 + g["s"][2] / 2 + randi_range(0, 40)) * Difficulty.v(self, "purse", "income")))
			g["gold"] += earn2
			raise_dev(c, "comm", 3)
			raise_dev(c, "def", 3)
			msg = "물건을 만들어 금 %d을(를) 벌었다." % earn2
		"research":
			msg = Tech.help(self)
		"farm":
			g["gold"] += Houses.earn(self, roundi((25 + randi_range(0, 15)) * Difficulty.v(self, "purse", "income")))
			raise_dev(c, "agri", 2)
			msg = "땅을 일구었다."
		"enlist":
			g["st"] = "act"; g["f"] = c["f"]; g["cls"] = "noble"; g["off"] = 1; g["loy"] = 80; g["trk"] = "mil"; g["bone"] = "평민 출신"
			msg = "%s의 군에 들어가 일개 장수가 되었다." % fname(c["f"])
		"become_merchant":
			g["gold"] -= 200
			g["cls"] = "merchant"
			msg = "밑천을 마련해 상인이 되었다."
		"donate":
			g["gold"] -= 600
			if facs.has(c["f"]) and facs[c["f"]]["alive"]:
				facs[c["f"]]["gold"] += 600
				g["st"] = "act"; g["f"] = c["f"]; g["cls"] = "noble"; g["off"] = 1; g["loy"] = 80; g["fame"] += 10; g["trk"] = "civ"; g["bone"] = "평민 출신"
				msg = "재물을 바치고 %s의 벼슬을 얻었다." % fname(c["f"])
				add_chron("%s, 재물을 바쳐 %s의 벼슬을 얻다." % [g["name"], fname(c["f"])], "turn")
		"labor":
			g["gold"] += 12 if g["cls"] == "servant" else 5
			msg = "묵묵히 일했다."
		"freedom":
			g["gold"] -= 250 if g["cls"] == "servant" else 400
			g["cls"] = "commoner"
			msg = "천인의 굴레를 벗고 평민이 되었다."
			add_chron("%s, 천인의 신분을 벗다." % g["name"], "turn")
		"flee":
			if randf() < 0.35:
				g["c"] = neighbors(g["c"]).pick_random()["id"]
				g["cls"] = "commoner"
				g["f"] = cities[g["c"]]["f"]
				msg = "%s(으)로 달아나 평민으로 숨어 살게 되었다." % cities[g["c"]]["name"]
			else:
				g["s"][1] = maxi(10, g["s"][1] - 2)
				msg = "붙잡혀 매를 맞았다."
	add_log(msg, "good")
	if id in OWN_MOVES:
		Posting.seen(self)
	else:
		Posting.note(self, hero, msg)
	sync_fief()
	changed.emit()
	return msg

## 주인공의 찬탈: 영향력·매력·머무는 성의 병력 대 도읍 병력과 왕의 매력. 성공하면 왕조가 바뀐다.
func _usurp(g: Dictionary) -> String:
	var f: String = g["f"]
	var r: String = facs[f]["ruler"]
	var cap: Dictionary = cities[capital(f)]
	var mine: int = cities[g["c"]]["tr"] if cities[g["c"]]["f"] == f else 0
	var rcha: int = people[r]["s"][4] if r != "" else 40
	var p = clampf(0.15 + (g["infl"] - 70) / 100.0 + (g["s"][4] - rcha) / 200.0 + (mine - cap["tr"]) / 60000.0 + Party.my_share(self, g["id"]) * 0.35, 0.05, 0.85)
	# 계파의 우두머리일 때만 계파가 함께 움직인다
	var men: Array = Party.members(self, g["id"]).filter(func(o): return o["id"] != g["id"])
	if randf() < p:
		var old_name: String = people[r]["name"] if r != "" else ""
		for o in gens_of(f):
			if o["royal"] and o["clan"] != g["clan"]:
				o["royal"] = false
				o["loy"] = maxi(20, o["loy"] - 25)
		if r != "":
			Houses.with(self, r, -70, "왕위를 빼앗음")
		g["royal"] = true
		g["off"] = 5
		g["loy"] = 100
		facs[f]["ruler"] = g["id"]
		for o in people.values():
			if o["clan"] == g["clan"] and o["st"] == "act" and o["f"] == f:
				o["royal"] = true
		if r != "":
			kill_gen(r, "왕위에서 쫓겨나 죽었다")
			facs[f]["ruler"] = g["id"]
		_log_crown(f, g["id"])
		add_chron("%s, %s을(를) 몰아내고 %s의 왕이 되다. 왕조가 바뀌다." % [g["name"], old_name, fname(f)], "fork")
		Party.usurped(self, men, true)
		g["party"] = ""
		return "왕위를 빼앗았다! 이제 %s의 왕이다. (성공 확률 %d%%)" % [fname(f), roundi(p * 100)]
	add_chron("%s, 왕위를 노리다 실패하다." % g["name"], "fork")
	for o in people.values():
		if o["clan"] == g["clan"] and o["st"] == "act" and o["f"] == f:
			o["loy"] = maxi(0, o["loy"] - 20)
			pv(o)["off"] = maxi(1, o["off"] - 1)
	Party.usurped(self, men.filter(func(o): return o["clan"] != g["clan"]), false)
	g["party"] = ""
	Peril.condemn(self, g["id"])
	kill_gen(g["id"], "역모가 드러나 처형되었다")
	return "역모가 드러났다. (성공 확률 %d%%)" % roundi(p * 100)

## ───────────── 혼인과 출생 (가문 모드) ─────────────
const STAT_MAX := 99  # 능력치 상한 (인물 데이터와 후손 능력치도 10~99)
const FERTILE_TO := {"m": 60, "f": 45}
const MAX_KIDS := 6
const BIRTH_P := 0.3

## 배우자를 맞는다. 배우자는 이름만 남는다 (같은 나라의 다른 가문에서 온다). house가 있으면 혼담을 넣은 그 집안의 성씨를 쓴다.
func _wed(g: Dictionary, house: String = "") -> void:
	var sur := ""
	var pool: Array = []
	for o in people.values():
		if o["f"] == g["f"] and o["clan"] != null and o["clan"] != g["clan"]:
			var s2: String = GameData.clans.get(o["clan"], {}).get("surname", "")
			if s2 != "" and not s2 in pool:
				pool.append(s2)
	sur = pool.pick_random() if not pool.is_empty() else "박"
	if house != "":
		sur = Houses.surname(self, house)
		if g["clan"] == lead:
			Trials.break_vow(self, "no_wed")
	var female: bool = g.get("gender", "m") == "m"
	g["spouse"] = sur + GIVEN_A.pick_random() + (GIVEN_F.pick_random() if female else GIVEN_B.pick_random())
	g["wed_y"] = year()

## 기록에 남은 자녀: 아버지가 이 사람이고 아직 어른이 되지 않은 역사 인물.
func recorded_kids(g: Dictionary) -> Array:
	return people.values().filter(func(o): return o["father"] == g["id"] and not o.get("fic", false) and o["st"] == "wait")

## 봄마다 주인공 가문에서 아이가 태어난다. 기록에 남은 자녀는 실제 태어난 무렵(어른이 되기 20년 전)에,
## 가상 자녀는 혼인한 사람에게서 확률로 태어난다.
func _births() -> void:
	var y := year()
	for g in people.values():
		if g["clan"] != lead or not g["st"] in ["act", "civ", "free"]:
			continue
		var due := false
		for k in recorded_kids(g):
			if k.get("born", false) or y < int(k["a"]) - 20:
				continue
			k["born"] = true
			if y - (int(k["a"]) - 20) > 1:
				continue  # 게임이 시작되기 전에 이미 태어나 있던 아이
			if not g.has("spouse"):
				_wed(g)
			due = true
			g["born_y"] = y
			_note_birth(k, g)
		if due or not g.has("spouse") or y - int(g.get("born_y", -99)) < 2:
			continue
		if age(g) < 16 or age(g) > FERTILE_TO.get(g.get("gender", "m"), 60):
			continue
		var kids = people.values().filter(func(o): return o["father"] == g["id"]).size()
		if kids >= MAX_KIDS or randf() >= BIRTH_P:
			continue
		var kid := _make_child(g, y + 20)
		kid["born"] = true
		g["born_y"] = y
		_note_birth(kid, g)

func _birth_text(k: Dictionary, g: Dictionary) -> String:
	return Offices.josa("%s의 %s %s이(가) 태어났다 (%s, %d년에 장성)." % [g["name"], "딸" if k.get("gender", "m") == "f" else "아들", k["name"],
		"가상 인물" if k.get("fic", false) else "기록에 남은 인물", int(k["a"])])

## 출생을 기록하고 화면에 알릴 것으로 남긴다. 가상 인물은 추천한 이름을 달고 나오고, 창에서 name_child로 바꾼다.
func _note_birth(k: Dictionary, g: Dictionary) -> void:
	var text := _birth_text(k, g)
	add_log(text, "good")
	add_chron(text, "turn")
	if not skipping:
		births.append({"id": k["id"], "parent": g["id"], "notes": [log_lines[-1], chron[-1]]})

## 새로 태어난 가상 인물의 이름을 바꾼다. 이미 적은 기록과 연표도 고친다.
func name_child(b: Dictionary, full: String) -> void:
	var k: Dictionary = people[b["id"]]
	if not k.get("fic", false) or full == "" or full == k["name"]:
		return
	k["name"] = full
	for n in b["notes"]:
		n["t"] = _birth_text(k, people[b["parent"]])

## 살아 있는 부모에게서 자녀를 얻는다 (가문 모드의 출생).
func _make_child(g: Dictionary, appear: int) -> Dictionary:
	heir_n += 1
	var female: bool = randf() < 0.4
	var s2: Array = []
	for v in g["s"]:
		s2.append(clampi(roundi(v * 0.5 + randf_range(35, 85) * 0.5 + randi_range(-5, 5)), 10, 99))
	Houses.raise(self, g["clan"], s2)
	var k = {"id": "x%d" % heir_n, "name": _heir_name(str(g["clan"]), female), "f": g["f"], "home": g["c"] if cities.has(g["c"]) else g["home"], "c": g["c"],
		"s": s2, "a": appear, "d": appear + randi_range(30, 50), "royal": g["royal"], "unnamed": false,
		"gender": "f" if female else "m", "clan": g["clan"], "father": g["id"], "bd": null, "fic": true,
		"bio": "%s의 %s. 이 세계에서 태어난 가상의 인물." % [g["name"], "딸" if female else "아들"], "loy": 85, "st": "wait"}
	pv(g)
	if g["cls"] != "noble":
		k["cls"] = g["cls"]; k["off"] = 0; k["gold"] = 30; k["fame"] = 0; k["merit"] = 0; k["infl"] = 0
	people[k["id"]] = k
	return k

## 새 가문 세우기: 성씨, 신분, 고향 성으로 주인공 한 사람과 가문을 만든다.
func found_clan(surname: String, cls: String, city: String) -> String:
	var cid = "new_%s_%d" % [cls, randi() % 100000]
	GameData.clans[cid] = {"id": cid, "name": "%s %s씨" % [cities[city]["name"], surname], "desc": "새로 일어선 %s 가문" % CLASSES.get(cls, ""),
		"surname": surname, "sources": [], "custom": true}
	var base = {"noble": [55, 55, 55, 55, 55], "commoner": [45, 50, 45, 40, 50], "merchant": [40, 35, 60, 60, 60],
		"artisan": [35, 40, 65, 45, 45], "servant": [35, 45, 45, 35, 50], "slave": [35, 55, 40, 30, 45]}.get(cls, [45, 45, 45, 45, 45])
	heir_n += 1
	var st2: Array = base.map(func(v): return clampi(v + randi_range(-10, 15), 10, 99))
	var g = {"id": "x%d" % heir_n, "name": "", "f": cities[city]["f"], "home": city, "c": city, "s": st2, "a": start_year - 5, "d": start_year + randi_range(30, 45),
		"royal": false, "unnamed": false, "gender": "m", "clan": cid, "father": null, "bd": null, "fic": true,
		"bio": "새 가문을 일으킨 사람. 이 세계의 가상 인물.", "loy": 80, "st": "act" if cls == "noble" else "civ",
		"cls": cls, "off": 1 if cls == "noble" else 0, "gold": {"merchant": 300, "noble": 150, "artisan": 120}.get(cls, 40),
		"fame": 5, "merit": 0, "infl": 5}
	g["name"] = _heir_name(cid, false)
	people[g["id"]] = g
	return g["id"]

## 인물의 일생 시작: 그 해가 될 때까지 모든 나라를 컴퓨터가 움직여 역사를 흘려보낸다.
## 그동안의 분기점과 생애 사건은 역사 고정도대로 정해진다.
func skip_to(y: int) -> void:
	skipping = true
	while year() < y and not over:
		await end_turn()
		pending_choices.clear()
		reports.clear()
	stories.clear()
	skipping = false
	if not facs[player]["alive"]:
		for o in facs:
			if facs[o]["alive"]:
				player = o
				break

const FIXITY := {"silrok": ["실록", "다른 인물들은 역사대로 삽니다. 주인공의 선택만 역사를 바꿉니다."],
	"yeonui": ["연의", "다른 인물들도 가끔 역사를 비틉니다. 판마다 역사가 조금씩 달라집니다."],
	"cheonha": ["천하", "누구도 역사에 묶이지 않습니다. 역사는 출발점일 뿐입니다."]}

## 가문 모드 시작: new_game 뒤에 부른다. 새 가문이면 found_clan으로 만든 사람을 주인공으로.
func start_clan(clan: String, hero_id: String) -> void:
	mode = "clan"
	lead = clan
	hero = hero_id
	start_t = year()
	trail.clear(); trail_who.clear()
	recall = {}
	recall_t = t
	plot = {}
	plot_t = t
	scheme_t = -1
	hero_ap = HERO_AP
	best_prestige = 0
	pv(people[hero])
	var hf: String = people[hero]["f"]
	if hf != "" and facs.has(hf) and facs[hf]["alive"]:
		player = hf
	elif cities.has(people[hero]["c"]):
		player = cities[people[hero]["c"]]["f"]
	Tech.settle(self)
	goals = Goals.fresh()
	Goals.settle(self)
	Party.setup(self)
	Houses.setup(self)
	affairs = Affairs.fresh()
	peril = Peril.fresh()
	Affairs.sync(self)
	Affairs.draw(self, 1)
	add_chron("%s의 이야기가 시작되다. 주인공 %s (%s)." % [GameData.clans.get(clan, {}).get("name", clan), people[hero]["name"], role(people[hero])], "turn")
	sync_fief()
	Epilogue.mark(self)
	Posting.seen(self)
	Crown.seen(self)
	changed.emit()

## 주인공이 죽었으면 뒤를 이을 사람: 자손 → 가문에서 위세가 가장 큰 사람. 없으면 "".
func line_head() -> String:
	if mode == "person" or mode == "clan":
		if hero != "" and people.has(hero) and people[hero]["st"] in ["act", "free", "civ", "captive"]:
			return hero
		var h := Peril.heir(self) if people.has(hero) and Peril.is_stain(self, hero) else Heirs.choose(self, hero)
		if h == "" and mode == "clan":
			var best = -1
			for g in people.values():
				if g["clan"] == lead and g["st"] in ["act", "free", "civ"] and not g.get("barred", false) and not Heirs.is_out(self, g["id"]):
					pv(g)
					var sc: int = g["off"] * 100 + g["fame"] + g["s"][4]
					if sc > best:
						best = sc
						h = g["id"]
		if h == "" and (Heirs.recall(self) or Peril.unbar(self)):
			return line_head()
		if h != "":
			var old: String = people[hero]["name"] if people.has(hero) else ""
			if not Trials.descends(self, h, hero):
				Trials.break_vow(self, "blood")
			Heirs.pass_on(self, hero, h)
			Bonds.inherit(self, hero, h)
			Party.inherit(self, hero, h)
			hero = h
			pv(people[h])
			add_chron("%s의 뒤를 %s이(가) 잇다." % [old, people[h]["name"]], "turn")
			add_log("이제 %s을(를) 맡는다. (%s)" % [people[h]["name"], role(people[h])], "good")
		return h
	return ""

## 주인공을 따라 맡는 나라(지도 색, 상단 표시)를 바꾼다. 가문이 끊기면 게임이 끝난다.
func follow_line() -> void:
	if mode == "nation" or over:
		return
	var h := line_head()
	if h == "":
		# 아직 자라지 않은 가문 사람이 있으면 기다린다
		if people.values().any(func(g): return g["clan"] == lead and g["st"] == "wait"):
			return
		over = true
		over_reason = "line"
		add_chron("%s의 대가 끊기다. %d년을 이어 왔다." % [GameData.clans.get(lead, {}).get("name", ""), survived_years()], "fork")
		return
	var g: Dictionary = people[h]
	var f: String = g["f"]
	if g["st"] in ["civ", "free"] and cities.has(g["c"]):
		f = cities[g["c"]]["f"]
		if g["st"] == "civ":
			g["f"] = f
	if f != player and facs.has(f) and facs[f]["alive"]:
		player = f
		add_log("%s은(는) 이제 %s 땅에 산다." % [g["name"], fname(f)], "info")
	elif not facs[player]["alive"]:
		for o in facs:
			if facs[o]["alive"]:
				player = o
				break

func mode_label() -> String:
	if mode == "nation":
		return "국가"
	if hero != "" and people.has(hero):
		return "%s · %s %s" % [GameData.clans.get(lead, {}).get("name", lead), role(people[hero]), people[hero]["name"]]
	return GameData.clans.get(lead, {}).get("name", lead)


# ───────────── 대물림 (족보) ─────────────
const GIVEN_A := ["문", "무", "광", "명", "준", "수", "영", "덕", "원", "정", "충", "효", "인", "의", "예", "지", "신", "성", "경", "흥", "태", "진", "현", "윤", "승", "우", "선", "언", "순", "보"]
const GIVEN_B := ["량", "후", "종", "필", "석", "명", "훈", "운", "겸", "상", "휘", "철", "기", "주", "하", "림", "열", "개", "직", "선", "청", "단", "민", "회"]
const GIVEN_F := ["희", "화", "란", "옥", "숙", "정", "명", "선", "연", "향"]
const JP_A := ["나가", "요시", "다다", "모토", "가즈", "히로", "기요", "마사", "도시", "스케", "도모", "사네"]
const JP_B := ["후사", "쓰네", "나리", "마로", "미치", "모리", "히토", "토모", "카타", "무네"]
const STEPPE := ["덕", "륭", "적렬", "사온", "해리", "우지", "철", "알로", "도", "말리", "실", "골"]

## 가문이 있는 인물이 죽으면, 아직 살아 있거나 등장을 기다리는 자녀가 명단에 없을 때 자녀 하나가 뒤를 잇는다.
## 자녀는 부모의 세력·고향·왕족 신분을 이어받고, 능력치는 부모를 닮되 절반은 새로 정해진다.
func _inherit(g: Dictionary) -> void:
	var plain: bool = g["clan"] == null or str(g["clan"]) == ""   # 가문이 밝혀지지 않은 사람
	if plain and not Houses.keeps(self, g) or Peril.is_stain(self, g["id"]):
		return
	for o in people.values():
		if o["father"] == g["id"] and o["st"] != "dead":
			return
	var y: int = year()
	heir_n += 1
	var female: bool = randf() < 0.2
	var s: Array = []
	for v in g["s"]:
		s.append(clampi(roundi(v * 0.5 + randf_range(35, 85) * 0.5 + randi_range(-5, 5)), 10, 99))
	Houses.raise(self, g["clan"], s)
	var alive_f: bool = facs.has(g["f"]) and facs[g["f"]]["alive"]
	var h = {"id": "x%d" % heir_n, "name": _heir_name(str(g["clan"]), female), "f": g["f"], "home": g["home"], "c": g["c"],
		"s": s, "a": y, "d": y + randi_range(25, 45), "royal": g["royal"], "unnamed": false,
		"gender": "f" if female else "m", "clan": g["clan"], "father": g["id"], "bd": null, "fic": true,
		"bio": "%s의 %s. 이 세계에서 가문을 이은 가상의 인물." % [g["name"], "딸" if female else "아들"],
		"loy": 100 if g["royal"] else 85, "st": "act" if alive_f and g["f"] != "" else "free"}
	if h["st"] == "act" and (not cities.has(h["c"]) or cities[h["c"]]["f"] != h["f"]):
		h["c"] = capital(h["f"])
	if plain:
		h["name"] = Houses.surname(self, Houses.of(self, g)) + h["name"]
		# 높은 벼슬아치의 자손이면 하급 관리로 벼슬길에 나선다
		h["loy"] = 80
	people[h["id"]] = h
	add_log("%s의 %s %s이(가) 가문을 이었다." % [g["name"], "딸" if female else "아들", h["name"]], "good" if g["f"] == player else "")

func _heir_name(clan: String, female: bool) -> String:
	var c: Dictionary = GameData.clans.get(clan, {})
	var sur: String = c.get("surname", "")
	var style: String = c.get("name_style", "kr")
	for i in 20:
		var nm = ""
		match style:
			"jp":
				nm = sur + JP_A.pick_random() + JP_B.pick_random()
			"jp_royal":
				nm = JP_A.pick_random() + JP_B.pick_random() + (" 황녀" if female else " 황자")
			"steppe":
				nm = sur + STEPPE.pick_random()
			_:
				nm = sur + GIVEN_A.pick_random() + (GIVEN_F.pick_random() if female else GIVEN_B.pick_random())
		if not people.values().any(func(o): return o["name"] == nm):
			return nm
	return sur + GIVEN_A.pick_random() + str(heir_n)

## 한 가문의 족보: 뿌리(아버지가 명단에 없는 사람)부터 자녀를 따라 내려간다. [인물, 세대] 목록.
func family_tree(clan: String) -> Array:
	var out: Array = []
	var members: Array = people.values().filter(func(g): return g["clan"] == clan and (g["st"] != "wait" or g.get("born", false)))
	members.sort_custom(func(a, b): return a["a"] < b["a"])
	for g in members:
		if g["father"] == null or not people.has(g["father"]) or people[g["father"]]["clan"] != clan:
			_tree_walk(g, 0, members, out)
	return out

func _tree_walk(g: Dictionary, depth: int, members: Array, out: Array) -> void:
	out.append([g, depth])
	for c in members:
		if c["father"] == g["id"]:
			_tree_walk(c, depth + 1, members, out)


func check_dead(f: String, by: String = "") -> void:
	if not facs[f]["alive"] or not cities_of(f).is_empty():
		return
	story("fall", {"f": f, "name": fname(f), "by": fname(by) if by != "" else "적"})
	facs[f]["alive"] = false
	facs[f]["ruler"] = ""
	for g in gens_of(f):
		g["st"] = "free"
	for k in ally.keys():
		if f in k.split("|"):
			ally.erase(k)
	add_log("%s이(가) 멸망했다." % fname(f), "bad")
	add_chron("%s 멸망." % fname(f), "fork")
	if f == player:
		if skipping:
			pass
		elif mode == "nation":
			over = true
			over_reason = "fall"
		else:
			follow_line()

## 통일 대상 성을 모두 쥔 나라. 없으면 ""
func _holder_of_all() -> String:
	var pen: Array = GameData.map["peninsula"]
	var o: String = cities[pen[0]]["f"]
	return o if pen.all(func(id): return cities[id]["f"] == o) else ""

func check_unify() -> void:
	if unified != "":
		return
	var o := _holder_of_all()
	if o == "":
		return
	unified = o
	add_chron("%s, %s을(를) 이루다. 새로운 시대가 열리다." % [fname(o), GameData.era.get("unify_label", "한반도 통일")], "turn")
	if era_end == "":
		era_end = "unified"


# ───────────── 외교 ─────────────
## who: 사신으로 보낼 사람. 비우면 왕의 이름으로 한다
func diplomacy(f: String, action: String, who: String = "") -> String:
	if dip_used:
		return "이번 계절에는 이미 외교를 했다."
	for ph in phases:
		if ph["target"] == player and ph["attacker"] == f:
			return "%s 중에는 %s과(와) 외교를 할 수 없다." % [ph["name"], fname(f)]
	meet(facs[f]["ruler"], "외교로 마주한 군주")
	var me = player
	var F: Dictionary = facs[me]
	var cha: int = people[F["ruler"]]["s"][4] if F["ruler"] != "" else 50
	var msg = ""
	match action:
		"vassal":
			var p := vassal_chance(me, f)
			if p < 0:
				return vassal_block(f)
			if randf() * 100 < p:
				make_vassal(f, me)
				msg = "%s이(가) 우리를 종주국으로 섬기기로 했다. 해마다 봄에 조공을 바친다." % fname(f)
			else:
				Pacts.move(self, me, f, -10, "거절한 제안")
				msg = "%s이(가) 속국이 되기를 거절했다. (성공률 %d%%)" % [fname(f), roundi(p)]
		"submit":
			if lord_of(me) != "":
				return "이미 %s을(를) 섬기고 있다." % fname(lord_of(me))
			if lord_of(f) != "":
				return "%s은(는) 다른 나라의 속국이라 섬길 수 없다." % fname(f)
			if total_troops(f) <= total_troops(me):
				return "우리보다 약한 나라를 섬길 까닭이 없다."
			var p := clampf(70 + get_rel(me, f) / 2.0 + Difficulty.v(self, "dip", "chance"), 10, 95)
			if randf() * 100 < p:
				make_vassal(me, f)
				msg = "%s을(를) 종주국으로 섬기기로 했다. 해마다 봄에 조공을 바친다." % fname(f)
			else:
				msg = "%s이(가) 우리의 조공을 물리쳤다. (성공률 %d%%)" % [fname(f), roundi(p)]
		"release":
			if lord_of(f) != me:
				return "%s은(는) 우리 속국이 아니다." % fname(f)
			_end_vassal(f, "%s, 속국 %s을(를) 놓아주다." % [fname(me), fname(f)])
			Pacts.move(self, me, f, 20, "놓아준 속국")
			msg = "%s을(를) 속국에서 놓아주었다. 관계 +20" % fname(f)
		"independence":
			if lord_of(me) != f:
				return "%s은(는) 우리 종주국이 아니다." % fname(f)
			_end_vassal(me, "%s, %s에서 독립을 선언하다." % [fname(me), fname(f)])
			Pacts.move(self, me, f, -40, "독립 선언")
			msg = "%s에 조공을 끊고 독립을 선언했다. 관계 -40" % fname(f)
		"surrender":
			var ratio = Spy.ratio(self, f)
			var p = clampf((ratio - 3) * 12 + get_rel(me, f) / 3.0 + cha / 10.0 - cities_of(f).size() * 6 + Difficulty.v(self, "dip", "chance"), 0, 90)
			if randf() * 100 < p:
				for c in cities_of(f):
					c["f"] = me
				for g in gens_of(f):
					g["f"] = me; g["loy"] = 60
				facs[f]["alive"] = false
				facs[f]["ruler"] = ""
				msg = "%s이(가) 항복해 우리 땅이 되었다!" % fname(f)
				add_chron("%s, %s에 항복하다." % [fname(f), fname(me)], "turn")
				check_unify()
			else:
				Pacts.move(self, me, f, -10, "거절한 제안")
				msg = "%s이(가) 항복 권고를 거절했다. (성공률 %d%%)" % [fname(f), roundi(p)]
		_:
			var res := Pacts.act(self, f, action, who)
			if not res.has("used"):
				return res["text"]
			msg = res["text"]
			if people.has(who):
				_gain(people[who], 3 if res["ok"] else 0, 1 if res["ok"] else 0)
	dip_used = true
	add_log(msg, "info")
	changed.emit()
	return msg


# ───────────── 속국과 조공 ─────────────
## 속국은 해마다 봄에 종주국에 조공하고, 서로 먼저 치지 않으며, 이웃 성이 공격받으면 원군을 보낸다 (aid_for).
const TRIBUTE_GOLD := 0.1    # 성의 상업 1마다 바치는 금 (한 해 수입의 10% 안팎)
const TRIBUTE_FOOD := 0.4    # 성의 농업 1마다 바치는 군량 (가을 추수의 10% 안팎)

## 속국이 될 수 없는 까닭. 될 수 있으면 ""
func vassal_block(f: String) -> String:
	if lord_of(f) != "":
		return "%s은(는) 이미 %s의 속국이다." % [fname(f), fname(lord_of(f))]
	if lord_of(player) != "":
		return "다른 나라를 섬기는 동안에는 속국을 둘 수 없다."
	if not GameData.faction_def(f).get("hinterland", []).is_empty():
		return "%s은(는) 지도 밖에 큰 땅을 둔 나라라 속국으로 삼을 수 없다." % fname(f)
	return ""

## 속국 요구가 받아들여질 확률(%). 안 되는 상대면 -1. 병력 차이가 클수록, 사이가 좋을수록 높다.
func vassal_chance(me: String, f: String) -> float:
	if vassal_block(f) != "":
		return -1.0
	var r: String = facs[me]["ruler"]
	var cha: int = people[r]["s"][4] if r != "" else 50
	var ratio: float = Spy.ratio(self, f) if me == player else total_troops(me) / maxf(1.0, total_troops(f))
	var near: bool = cities_of(me).any(func(c): return neighbors(c["id"]).any(func(o): return o["f"] == f))
	return clampf((ratio - 1.5) * 18 + get_rel(me, f) / 2.0 + cha / 10.0 - cities_of(f).size() * 3 - (0 if near else 25)
		+ (Difficulty.v(self, "dip", "chance") if me == player else 0.0), 0, 90)

func make_vassal(v: String, l: String) -> void:
	for x in vassals_of(v):
		_end_vassal(x, "%s이(가) %s을(를) 섬기게 되어 %s이(가) 속국에서 벗어나다." % [fname(v), fname(l), fname(x)])
	Pacts.drop(self, v, l, "ally")
	Pacts.drop(self, v, l, "truce")
	lords[v] = {"to": l, "since": year()}
	set_rel(v, l, maxi(get_rel(v, l), 30))
	add_chron("%s, %s의 속국이 되어 조공을 바치기로 하다." % [fname(v), fname(l)], "fork")

func _end_vassal(v: String, text: String) -> void:
	lords.erase(v)
	add_log(text, "bad" if v == player else "info")
	add_chron(text, "fork")

## 이 나라가 한 해에 바칠 조공 (창고에 있는 만큼까지)
func tribute_of(v: String) -> Dictionary:
	var g := 0.0
	var fd := 0.0
	for c in cities_of(v):
		g += c["comm"] * TRIBUTE_GOLD
		fd += c["agri"] * TRIBUTE_FOOD
	return {"gold": mini(roundi(g), maxi(0, facs[v]["gold"])), "food": mini(roundi(fd), maxi(0, facs[v]["food"]))}

## 해마다 봄: 조공을 바치고, 컴퓨터가 움직이는 속국은 종주국이 약해지거나 미워지면 독립한다.
func _vassals() -> void:
	for v in lords.keys():
		var l := lord_of(v)
		if l == "":
			lords.erase(v)
			continue
		if year() - int(lords[v]["since"]) >= 3 and not (v == player and commands_nation()):
			var p := 0.0
			if total_troops(l) < total_troops(v) * 1.5:
				p += 0.25
			if get_rel(v, l) < 0:
				p += 0.15
			if randf() < p:
				_end_vassal(v, "%s, 조공을 끊고 %s에서 독립하다." % [fname(v), fname(l)])
				set_rel(v, l, get_rel(v, l) - 30)
				continue
		var tb := tribute_of(v)
		facs[v]["gold"] -= tb["gold"]; facs[l]["gold"] += tb["gold"]
		facs[v]["food"] -= tb["food"]; facs[l]["food"] += tb["food"]
		if v == player or l == player:
			add_log("%s이(가) %s에 조공으로 금 %d, 군량 %d을(를) 바쳤다." % [fname(v), fname(l), tb["gold"], tb["food"]], "bad" if v == player else "good")


# ───────────── 턴 진행 ─────────────
## AI 행동 → 계절 진행 → 경제 → 인물 등장·사망 → 분기점·강제 사건.
## 플레이어가 골라야 할 분기점은 pending_choices에 쌓인다.
## battle_ui가 있으면 플레이어가 낀 싸움에서 멈춰서 기다린다 (await로 부른다). 없으면 한 번에 끝난다.
func end_turn() -> void:
	if over:
		return
	reports.clear()
	births.clear()
	Steward.season(self)   # 플레이어가 쓰고 남긴 명령을 성주들이 쓴다
	in_turn = true
	var order = GameData.faction_ids().filter(func(f): return f != player or not commands_nation())
	order.shuffle()
	for f in order:
		await AI.run(self, f)
	await _run_phases()
	in_turn = false
	if over:
		changed.emit()
		return
	t += 1
	hero_ap = HERO_AP + Ladder.hands(self)
	meet_ap = Bonds.MEET_AP
	Travel.season(self)   # 봄의 죽음과 왕의 부름보다 먼저, 길 가는 관리들이 걸음을 옮긴다
	Woes.season(self)     # 재해가 추수를 깎으므로 살림보다 먼저
	_economy()
	_pay_salaries()
	Relief.season(self)
	Royal.season(self)    # 봄 세금이 들어온 뒤에 왕이 쓰고, 추수가 들어온 뒤에 묵은 것이 축난다
	_drift_relations()
	dip_used = false
	if hero != "" and people.has(hero) and Pacts.held(self, people[hero]):
		hero_ap = 0
	Pacts.season(self)
	Prowl.season(self)
	Trade.season(self)
	Tech.season(self)
	Goals.season(self)
	if season() == 0:
		_yearly()
		_checkpoints()
		if mode == "clan":
			_births()
	_run_forks()
	_run_life_events()
	_run_forced_events()
	await run_sea()
	Talent.season(self)
	if mode != "nation":
		follow_line()
		Court.season(self)
		Scheme.season(self)
		Affairs.season(self)
		follow_line()   # 추국에 답하지 않아 처형되었을 수 있다
		best_prestige = maxi(best_prestige, prestige(lead))
		sync_fief()
	Epilogue.mark(self)
	# 통일한 뒤 이 시대를 계속했으면 마지막 해에 다시 묻는다. 통일을 아직 알리지 않았으면 그것이 먼저다
	if (era_end == "" or (era_end == "unified" and fired.has("_era_prompt_unified"))) and year() >= int(GameData.era["end_year"]):
		era_end = "year"
		add_chron("%s이(가) 저물다." % GameData.era["name"], "turn")
	if randf() < 0.06:
		_random_event()
	add_log("── %s ──" % date_str(), "good")
	Steward.sync(self)
	note_circle()
	Feats.check(self)
	Trials.check(self)
	changed.emit()

## 이 사람이 이번 계절에 받을 녹봉 (벼슬이 있을 때만)
func salary(g: Dictionary) -> int:
	if g.get("st", "") != "act" or not g.has("cls") or not facs.has(g["f"]) or facs[g["f"]]["ruler"] == g["id"]:
		return 0
	var pay: int = SALARY[clampi(int(g["off"]), 0, SALARY.size() - 1)] + Ladder.pay(self, g)
	if cities.has(g["c"]) and governor(g["c"]) == g["id"]:
		pay += GOVERNOR_PAY + (Court.HON_PAY * mini(5, g.get("hon", 0)) if g["off"] <= 2 else 0)
	return pay

## 녹봉: 가문 모드에서 주인공 가문의 벼슬아치는 계절마다 나라 창고에서 녹봉을 받는다. 창고가 비면 받지 못한다.
func _pay_salaries() -> void:
	if mode == "nation" or lead == "":
		return
	for g in people.values():
		if g["clan"] != lead:
			continue
		var pay := salary(g)
		if pay <= 0:
			continue
		# 성주 몫은 자기 성 창고가 있으면 거기서, 관직 녹봉은 나라 창고에서
		var parts: Array = [[pay, facs[g["f"]], "나라 창고"]]
		var c: Dictionary = cities.get(g["c"], {})
		if c.has("store") and governor(c["id"]) == g["id"]:
			parts = [[pay - GOVERNOR_PAY, facs[g["f"]], "나라 창고"], [GOVERNOR_PAY, c["store"], "성 창고"]]
		for pt in parts:
			if pt[0] <= 0:
				continue
			if pt[1]["gold"] >= pt[0]:
				pt[1]["gold"] -= pt[0]
				g["gold"] += pt[0]
			elif g["id"] == hero:
				add_log("%s이(가) 비어 녹봉을 받지 못했다." % pt[2], "bad")

# ───────────── 성주의 성 창고와 상납 ─────────────
## 가문 모드에서 주인공이 (왕이 아닌) 성주로 다스리는 성은 나라 창고와 따로 성 창고(store)를 가진다.
## 그 성의 세금·장터 세금·추수는 성 창고로 들어오고, 병사 군량과 성주 몫도 성 창고에서 나간다.
## 봄 세금과 가을 추수 때 정한 몫(tribute)을 왕에게 바친다.
## 규정은 TRIBUTE_RULE이고, 군사를 많이 먹여야 하는 국경 성은 TRIBUTE_EDGE로 낮다. 나머지 고를 거리는 규정에서 더하고 뺀 몫이다.
const TRIBUTE_RULE := 0.5
const TRIBUTE_EDGE := 0.3
const TRIBUTE := {"more": [0.2, "더 바친다 (%d%%)", "왕의 신임을 얻는다 (공적·영향력 +)"],
	"rule": [0.0, "규정대로 (%d%%)", "아무 일도 없다"],
	"less": [-0.2, "덜 바친다 (%d%%)", "들키면 문책을 받는다 (공적·영향력 -)"],
	"none": [-1.0, "바치지 않는다", "역심을 의심받아 성을 빼앗기고 도읍으로 불려 갈 수 있다"]}

## 남의 나라 성과 길이나 바닷길로 맞닿은 국경 성인가. 동맹이나 속국도 남의 나라로 친다 (무역의 국경과 같다).
func on_border(c: Dictionary) -> bool:
	return neighbors(c["id"]).any(func(o): return o["f"] != c["f"])

## 이 성이 규정대로 왕에게 바칠 몫. 왕의 성격에 따라 더 걷기도 덜 걷기도 한다 (royal.gd)
func tribute_rule(c: Dictionary) -> float:
	return (TRIBUTE_EDGE if on_border(c) else TRIBUTE_RULE) + Royal.def(self, c["f"])["share"]

## k를 골랐을 때 이 성이 바치는 몫
func tribute_share(c: Dictionary, k: String) -> float:
	return clampf(tribute_rule(c) + TRIBUTE[k][0], 0.0, 1.0)

func tribute_label(c: Dictionary, k: String) -> String:
	var s: String = TRIBUTE[k][1]
	return s % roundi(tribute_share(c, k) * 100) if "%d" in s else s

## 국경이 옮겨지거나 왕이 바뀌어 규정이 달라지면 알린다. 바뀐 규정은 다음 봄 세금이나 가을 추수부터 든다.
func _note_edge(c: Dictionary) -> void:
	var edge := on_border(c)
	if c["store"].get("edge", edge) != edge:
		var p := roundi(tribute_rule(c) * 100)
		if edge:
			add_log("%s이(가) 남의 나라와 맞닿은 국경 성이 되었다. 왕에게 바칠 규정이 %d%%로 낮아졌다." % [c["name"], p], "good")
		else:
			add_log("%s이(가) 더는 국경 성이 아니다. 왕에게 바칠 규정이 %d%%로 돌아갔다." % [c["name"], p], "")
	else:
		var r := tribute_rule(c)
		if not is_equal_approx(float(c["store"].get("rule", r)), r):
			add_log("왕이 %s에서 걷는 규정을 %d%%로 바꾸었다." % [c["name"], roundi(r * 100)], "bad" if r > float(c["store"]["rule"]) else "good")
	c["store"]["edge"] = edge
	c["store"]["rule"] = tribute_rule(c)

func fief() -> Dictionary:
	for c in cities.values():
		if c.has("store"):
			return c
	return {}

## 주인공이 성주인 성을 찾아 성 창고를 열고, 성주가 아니게 되면 남은 것을 나라 창고로 돌린다.
func sync_fief() -> void:
	var want := ""
	if mode == "clan" and not commands_nation():
		var ctl := controlled_cities()
		if not ctl.is_empty():
			want = ctl[0]["id"]
	for c in cities.values():
		if c.has("store") and c["id"] != want:
			var F: Dictionary = facs[c["f"]]
			F["gold"] += c["store"]["gold"]; F["food"] += c["store"]["food"]
			c.erase("store")
	if want != "" and not cities[want].has("store"):
		var c: Dictionary = cities[want]
		var F: Dictionary = facs[c["f"]]
		# 왕이 성을 맡기며 한 해 먹을 군량과 얼마의 금을 내려 준다
		var food: int = mini(F["food"], roundi(c["tr"] / UPKEEP_DIV) * 4 + 1000)
		var gold: int = mini(F["gold"], 200)
		F["food"] -= food; F["gold"] -= gold
		c["store"] = {"gold": gold, "food": food, "edge": on_border(c), "rule": tribute_rule(c)}
		add_log("%s의 성주가 되었다. 이제 이 성의 세금과 추수는 성 창고에 쌓이고, 봄·가을에 왕에게 몫을 바친다." % c["name"], "good")

func tribute_key() -> String:
	return people[hero].get("tribute", "rule") if people.has(hero) else "rule"

func set_tribute(k: String) -> void:
	if people.has(hero) and TRIBUTE.has(k):
		people[hero]["tribute"] = k

## 봄 세금·가을 추수 가운데 왕에게 바칠 몫을 성 창고에서 나라 창고로 옮기고, 그 결과를 따진다.
func _pay_tribute(c: Dictionary, tax: int, harvest: int) -> void:
	var k := tribute_key()
	var r := tribute_share(c, k)
	var gold: int = mini(c["store"]["gold"], roundi(tax * r))
	var food: int = mini(c["store"]["food"], roundi(harvest * r))
	c["store"]["gold"] -= gold; c["store"]["food"] -= food
	var F: Dictionary = facs[c["f"]]
	F["gold"] += gold; F["food"] += food
	if tax <= 0 and harvest <= 0:
		return
	var what := ("금 %d" % gold) if tax > 0 else ("군량 %d" % food)
	var g: Dictionary = pv(people[hero])
	var when := "봄 세금" if tax > 0 else "가을 추수"
	match k:
		"more":
			_gain(g, 4, 1)
			g["infl"] = mini(100, g["infl"] + 2)
			add_log("%s의 %s 가운데 %s을(를) 바쳤다. 왕이 기뻐했다." % [c["name"], when, what], "good")
		"rule":
			add_log("%s의 %s 가운데 %s을(를) 바쳤다." % [c["name"], when, what], "")
		"less":
			add_log("%s의 %s 가운데 %s만 바쳤다." % [c["name"], when, what], "")
			if randf() < 0.25:
				g["merit"] = maxi(0, g["merit"] - 8)
				g["infl"] = maxi(0, g["infl"] - 5)
				add_log("상납을 줄인 것이 드러나 문책을 받았다.", "bad")
		"none":
			add_log("%s의 %s을(를) 왕에게 바치지 않았다." % [c["name"], when], "bad")
			g["infl"] = maxi(0, g["infl"] - 4)
			if randf() < 0.4:
				Court.replace_lord(self, c["id"])
				g["merit"] = maxi(0, g["merit"] - 15)
				g["loy"] = maxi(0, g["loy"] - 10)
				add_log("역심을 의심받아 성주 자리에서 밀려나 도읍으로 불려 갔다.", "bad")
				Posting.note(self, hero, "%s을(를) 왕에게 바치지 않아 역심을 의심받았다. %s의 성주에서 밀려나 도읍으로 불려 갔다." % [when, c["name"]])
				add_chron("%s, 상납을 끊었다가 %s 성주 자리에서 밀려나다." % [g["name"], c["name"]], "turn")

## 나이: 출사 해(a)를 스무 살로 친다
func age(g: Dictionary) -> int:
	return year() - (int(g["a"]) - 20)

## 한 성이 나라 창고에 보태는 몫. 민심이 높을수록 잘 걷힌다.
## market: 계절마다 장터 세금 (상업, 무역항이면 더) · tax: 봄에 한꺼번에 걷는 세금 (농토와 인구)
## harvest: 가을 추수 군량 (농업) · eat: 병사가 계절마다 먹는 군량
const MARKET_RATE := 0.1
const TAX_AGRI := 0.25
const TAX_POP := 0.002
const HARVEST_RATE := 5.0

## 난이도의 살림 칸은 플레이어가 살림을 맡은 성에만 든다. 재해는 추수(blight)를 깎고, 덜어 준 세금(taxfree)과 닫은 장터(shut)는 걷지 않는다.
func city_income(c: Dictionary) -> Dictionary:
	var lf: float = 0.5 + c["loy"] / 200.0
	if c.has("store") or (c["f"] == player and commands_nation()):
		lf *= Difficulty.v(self, "purse", "income")
	return {"market": 0 if c.has("shut") else roundi(c["comm"] * MARKET_RATE * lf * _trade_mult(c) * (1.0 + Tech.k(self, c["f"], "market", c["id"]))),
		"tax": 0 if c.get("taxfree", false) else roundi((c["agri"] * TAX_AGRI + c["pop"] * TAX_POP) * lf),
		"harvest": roundi(c["agri"] * HARVEST_RATE * lf * (1.0 - float(c.get("blight", 0.0))) * (1.0 + Tech.k(self, c["f"], "harvest", c["id"]))), "eat": roundi(c["tr"] / UPKEEP_DIV)}

func _economy() -> void:
	var got_tax = 0
	var got_harvest = 0
	for c in cities.values():
		var F: Dictionary = purse(c)
		# 계절의 살림: 봄에 세금, 가을에 추수, 장터 세금과 군량 소비는 계절마다
		var inc := city_income(c)
		F["gold"] += inc["market"]
		if season() == 0:
			F["gold"] += inc["tax"]
			if c["f"] == player and not c.has("store"):
				got_tax += inc["tax"]
		if season() == 2:
			F["food"] += inc["harvest"]
			if c["f"] == player and not c.has("store"):
				got_harvest += inc["harvest"]
		if c.has("store"):
			_note_edge(c)
		if c.has("store") and season() in [0, 2]:
			# 군량은 이 성 병사가 한 해 먹을 몫을 남긴 나머지에서만 바친다
			_pay_tribute(c, inc["tax"] if season() == 0 else 0, maxi(0, inc["harvest"] - inc["eat"] * 4) if season() == 2 else 0)
		c.erase("taxfree" if season() == 0 else ("blight" if season() == 2 else ""))
		F["food"] -= inc["eat"]
		if c.has("store") and F["food"] < 0:
			F["food"] = 0
			c["tr"] = roundi(c["tr"] * 0.9)
			c["loy"] = maxi(0, c["loy"] - 5)
			add_log("%s 성 창고의 군량이 바닥나 병사들이 흩어지고 있다!" % c["name"], "bad")
		# 인구는 땅(농업)이 먹여 살릴 수 있는 만큼만 는다. 이게 없으면 수백 년 시대에서 인구와 병력이 끝없이 불어난다.
		if c["pop"] < c["agri"] * POP_PER_AGRI + 10000:
			c["pop"] = roundi(c["pop"] * (1.0 + 0.004 * c["loy"] / 100.0))
		c["used"] = 0
		c["trained"] = false
		if c["loy"] < 50: c["loy"] += 1
		if c["loy"] > 80: c["loy"] -= 1
	if got_tax > 0:
		add_log("봄 세금으로 금 %d을(를) 거두었다." % got_tax, "good")
	if got_harvest > 0:
		add_log("가을 추수로 군량 %d을(를) 거두었다." % got_harvest, "good")
	for f in facs:
		var F: Dictionary = facs[f]
		# 컴퓨터가 움직이는 나라는 쓸 데 없이 창고만 불리지 않는다 (나중에 플레이어가 이어받을 때 수백만 금이 되지 않게)
		if f != player or not commands_nation():
			var n: int = cities_of(f).size()
			F["gold"] = mini(F["gold"], AI_GOLD_CAP + 1500 * n)
			F["food"] = mini(F["food"], AI_FOOD_CAP + 8000 * n)
		if F["food"] < 0:
			F["food"] = 0
			for c in cities_of(f):
				c["tr"] = roundi(c["tr"] * 0.9)
				c["loy"] = maxi(0, c["loy"] - 5)
			if f == player:
				add_log("군량이 바닥나 병사들이 흩어지고 있다!", "bad")

func _drift_relations() -> void:
	var ids = GameData.faction_ids()
	for a in ids:
		for b in ids:
			if a >= b or not facs[a]["alive"] or not facs[b]["alive"]:
				continue
			var border = cities_of(a).any(func(c): return GameData.adj[c["id"]].any(func(id): return cities[id]["f"] == b))
			var r = get_rel(a, b)
			if lord_of(a) == b or lord_of(b) == a:
				r += 1 if r < 30 else 0
			elif allied(a, b):
				r += 1
			elif border:
				if randf() < 0.5 and not Pacts.has(self, a, b, "truce"):
					Pacts.move(self, a, b, -1, "국경 다툼")
					r = get_rel(a, b)
			else:
				r += 1 if r < 0 else (-1 if r > 0 else 0)
			set_rel(a, b, r)
			Pacts.drift(self, a, b)
			var ai_pair = a != player and b != player
			if ai_pair and allied(a, b) and r < 15 and randf() < 0.3:
				Pacts.drop(self, a, b, "ally")
				add_log("%s과(와) %s의 동맹이 끊어졌다." % [fname(a), fname(b)])
			elif ai_pair and not bonded(a, b) and r >= 65 and randf() < 0.2:
				ally[key(a, b)] = true
				add_log("%s과(와) %s이(가) 동맹을 맺었다." % [fname(a), fname(b)], "info")

func _yearly() -> void:
	var y = year()
	for g in people.values():
		if g["st"] == "wait" and g["a"] <= y and g.get("cls", "noble") != "noble":
			# 평민·상인·천인 집안의 자녀는 그 신분으로 자란다
			g["st"] = "civ"
			g["c"] = g["home"]
			g["f"] = cities[g["home"]]["f"]
		elif g["st"] == "wait" and g["a"] <= y:
			if facs[g["f"]]["alive"] and not Talent.starts_free(self, g):
				g["st"] = "act"
				g["c"] = g["home"] if cities[g["home"]]["f"] == g["f"] else capital(g["f"])
				add_log("%s이(가) %s에 출사했다." % [g["name"], fname(g["f"])], "good" if g["f"] == player else "")
			else:
				g["st"] = "free"
				g["c"] = g["home"]
				if cities[g["home"]]["f"] == player:
					add_log("%s이(가) %s에 재야로 나타났다." % [g["name"], cities[g["home"]]["name"]])
	# 나타날 사람이 모두 나타난 뒤에 죽음을 센다. 그래야 그해 즉위하는 실제 왕이 가상 후손보다 먼저 왕위를 잇는다.
	for g in people.values():
		if g["st"] in ["act", "free", "civ"] and y >= g["d"]:
			kill_gen(g["id"], "세상을 떠났다")
		if g["st"] == "act" and g["bd"] != null and int(g["bd"]) == y - 1:
			add_chron("실제 역사에서 %s은(는) %d년에 죽었다. 이 세계의 %s은(는) 살아 있다." % [g["name"], int(g["bd"]), g["name"]], "fork")
	for f in facs:
		if facs[f]["alive"] and facs[f]["ruler"] == "":
			succeed(f)
	_hinterland()
	_tribute()
	_vassals()
	_unrest()
	_promotions()
	Bonds.yearly(self)
	Party.yearly(self)
	Houses.yearly(self)
	Heirs.yearly(self)
	Princes.yearly(self)


## 지도 밖 본국을 둔 세력(중원 왕조, 돌궐)은 해마다 본국에서 병력과 물자가 온다.
## 지도에 보이는 성은 국경 일부일 뿐이라서, 이게 없으면 몇 년 만에 허무하게 사라진다.
func _hinterland() -> void:
	for f in facs:
		if not facs[f]["alive"] or f == player:
			continue
		var steps: Array = GameData.faction_def(f).get("hinterland", [])
		var cur = {}
		for h in steps:
			if year() >= int(h["from"]):
				cur = h
		if cur.is_empty() or int(cur["troops"]) <= 0:
			continue
		# 본국 지원은 국경 방어용이다. 지도 위 영토가 시작 때보다 3성 넘게 늘면 끊긴다.
		var start_n = GameData.map["cities"].filter(func(c): return c["owner"] == f).size()
		if cities_of(f).size() > start_n + 3:
			continue
		facs[f]["gold"] += int(cur["gold"])
		facs[f]["food"] += int(cur["food"])
		var mine: Array = cities_of(f)
		var front: Array = mine.filter(func(c): return neighbors(c["id"]).any(func(o): return o["f"] != f))
		if front.is_empty():
			front = mine
		front.sort_custom(func(a, b): return a["tr"] < b["tr"])
		# 본국 병력은 국경을 지킬 만큼만 채워 준다 (cap까지). 원정군은 따로 특수 국면에서 다룬다.
		var room = int(cur.get("cap", 20000)) - int(front[0]["tr"])
		if room > 0:
			front[0]["tr"] += mini(room, int(cur["troops"]))

func _checkpoints() -> void:
	for cp in GameData.forks.get("checkpoints", []):
		if int(cp["year"]) != year():
			continue
		var cond: PackedStringArray = cp["text_if"].split(":")
		var hit = false
		match cond[0]:
			"alive": hit = facs[cond[1]]["alive"]
			"owner_not": hit = cities[cond[1]]["f"] != cond[2]
			"fact": hit = facts.has(cond[1])
		if hit:
			var text: String = cp["text"]
			for id in cities:
				text = text.replace("{owner:%s}" % id, fname(cities[id]["f"]))
			add_chron(text, "fork")

# ───────────── 분기점 ─────────────
func _run_forks() -> void:
	for fk in GameData.forks.get("forks", []):
		if fired.has(fk["id"]) or int(fk["year"]) != year() or int(fk["season"]) != season():
			continue
		fired[fk["id"]] = true
		if not fits(fk):
			continue
		if not _fork_open(fk):
			_lost(fk)
			continue
		if fk["chooser"] == player and commands_nation():
			if fk.has("script"):
				story(fk["script"])
			pending_choices.append(fk)
		else:
			var opt = fk["history"] if randf() < history_chance(fk) else fk["alts"][randi() % fk["alts"].size()]
			_apply_fork(fk, opt, opt == fk["history"])

func _fork_open(fk: Dictionary) -> bool:
	var req: Dictionary = fk.get("requires", {})
	for f in req.get("faction_alive", []):
		if not facs[f]["alive"]:
			return false
	for n in req.get("facts", []):
		if not facts.has(n):
			return false
	for n in req.get("no_facts", []):
		if facts.has(n):
			return false
	for pid in req.get("alive", []):
		if not _lives(pid):
			return false
	for pid in req.get("in", {}):
		if not _lives(pid) or people[pid]["f"] != req["in"][pid]:
			return false
	for pid in req.get("ruler", {}):
		var rf: String = req["ruler"][pid]
		if not (facs.has(rf) and facs[rf]["alive"] and facs[rf]["ruler"] == pid):
			return false
	for pid in req.get("not_ruler", []):
		if facs.values().any(func(F): return F["alive"] and F["ruler"] == pid):
			return false
	if req.has("allied") and not allied(req["allied"][0], req["allied"][1]):
		return false
	if req.has("not_bonded") and bonded(req["not_bonded"][0], req["not_bonded"][1]):
		return false
	if req.has("phase") and not _phase_on(req["phase"]):
		return false
	if req.has("person_in"):
		var g: Dictionary = people[req["person_in"]["person"]]
		if g["st"] != "act" or g["f"] != req["person_in"]["faction"]:
			return false
	return true

## 그 원정이 지금 진행 중인가 (예: 병자호란이 이어지고 있어야 삼전도의 갈림길이 온다)
func _phase_on(id: String) -> bool:
	return phases.any(func(ph): return ph["id"] == id)

## 살아서 세상에 나와 있는가 (벼슬·재야·백성)
func _lives(pid: String) -> bool:
	return people.has(pid) and people[pid]["st"] in ["act", "free", "civ"]

## 역사대로 갈 확률: 실록이면 반드시, 연의면 사건에 적힌 값, 천하면 반반.
## 지어낸 갈림길(fiction)에는 역사대로라는 것이 없으므로 고정하지 않는다.
func history_chance(ev: Dictionary) -> float:
	if ev.get("fiction", false):
		return float(ev.get("ai_history_chance", 0.5))
	match fixity:
		"silrok": return 1.0
		"cheonha": return 0.5
	return float(ev.get("ai_history_chance", 0.8))

## 조건이 깨져 일어나지 못한 사건: 연표에 '사라진 역사'로 남는다.
func _lost(ev: Dictionary) -> void:
	var text: String = ev.get("lost", "%s, 이 일은 일어나지 않았다." % ev["history"]["label"])
	facts["lost:" + ev["id"]] = year()
	now_event = ev["id"]
	add_chron("사라진 역사: " + text, "lost")
	now_event = ""

## 생애 사건 (data/<시대>/life_events.json). 그 인물이 주인공이면 플레이어가 고른다.
func _run_life_events() -> void:
	for ev in GameData.life_events:
		if fired.has(ev["id"]) or int(ev["year"]) != year() or int(ev["season"]) != season():
			continue
		fired[ev["id"]] = true
		if not fits(ev):
			continue
		var pid := life_person(ev)
		if pid == "" or not _lives(pid) or not _fork_open(ev):
			_lost(ev)
			continue
		if hero_decides(ev):
			pending_choices.append(ev)
		else:
			var opt = ev["history"] if randf() < history_chance(ev) else ev["alts"][randi() % ev["alts"].size()]
			_apply_fork(ev, opt, opt == ev["history"])

## 생애 사건의 주인: 인물 id, 또는 "ruler:세력"이면 그때의 군주.
func life_person(ev: Dictionary) -> String:
	var p: String = ev["person"]
	if p.begins_with("ruler:"):
		var f := p.substr(6)
		return facs[f]["ruler"] if facs.has(f) and facs[f]["alive"] else ""
	return p

func hero_decides(ev: Dictionary) -> bool:
	if skipping or mode != "clan" or hero == "" or not ev.has("person"):
		return false
	return life_person(ev) == hero

## 플레이어가 고른 분기점 처리. option_index 0 = 역사대로, 1 이상 = 비틀기.
func resolve_fork(fk: Dictionary, option_index: int) -> void:
	pending_choices.erase(fk)
	var opt = fk["history"] if option_index == 0 else fk["alts"][option_index - 1]
	facts["pick:%s:%s" % [fk["id"], "history" if option_index == 0 else "alt"]] = year()   # 업적이 본다
	if _apply_fork(fk, opt, option_index == 0):
		chron[-1]["pick"] = true
	else:
		sea_queue[-1]["pick"] = true
	# 주인공이 이 갈림길에서 죽었으면 바로 뒤를 잇는다 (예: 관산성의 성왕)
	if mode != "nation" and people.has(hero) and people[hero]["st"] == "dead":
		follow_line()
	Feats.check(self)
	changed.emit()

## 갈림길의 결과를 적는다. 플레이어가 직접 치를 해전이 있으면 줄에 세우고 false (run_sea가 이어서 적는다)
func _apply_fork(fk: Dictionary, opt: Dictionary, historical: bool) -> bool:
	if _sea_calls(opt.get("sea", "")):
		sea_queue.append({"sea": opt["sea"], "fk": fk, "opt": opt, "event": false})
		return false
	_settle_fork(fk, opt, historical)
	return true

func _settle_fork(fk: Dictionary, opt: Dictionary, historical: bool) -> void:
	now_event = fk["id"]
	apply_effects(opt["effects"])
	facts[("fork:%s:" % fk["id"]) + ("history" if historical else "alt")] = year()
	for n in opt.get("facts", []):
		facts[n] = year()
	if fk.get("fiction", false):
		add_chron(opt["chron"], "fiction")
	else:
		add_chron(opt["chron"] + ("" if historical else " 실제 역사와 다른 길."), "" if historical else "fork")
	add_log(opt["chron"], "info")
	story(fk["id"] + "_result", {"outcome": "history" if historical else "alt"})
	now_event = ""

## 갈림길·생애 사건·강제 사건이 함께 쓰는 효과 목록
func apply_effects(effects: Array) -> void:
	for e in effects:
		match e["type"]:
			"move_people":
				for id in e["people"]:
					var g: Dictionary = people.get(id, {})     # 인물 규모가 작으면 없는 사람도 있다
					if g.get("st", "") == "act" and facs[e["to"]]["alive"]:
						g["f"] = e["to"]
						g["c"] = capital(e["to"])
			"break_alliance":
				Pacts.drop(self, e["a"], e["b"], "ally")
			"kill_people":
				for id in e["people"]:
					if people.has(id) and people[id]["st"] != "dead":
						kill_gen(id, e.get("why", "세상을 떠났다"))
			"transfer_city":
				# 조건(from)의 세력이 가진 성만 넘긴다. 플레이어 도읍은 넘기지 않는다.
				var c: Dictionary = cities[e["city"]]
				if c["f"] == e["from"] and facs[e["to"]]["alive"] and not (c["f"] == player and facs[player]["cap"] == c["id"]):
					c["f"] = e["to"]
					capital(e["from"])
					check_dead(e["from"], e["to"])
			"gold":
				facs[e["faction"]]["gold"] += int(e["add"])
			"fact":
				facts[e["name"]] = year()
			"calamity":
				calamity(e)
			"grow":
				# 한 나라의 성들이 자란다 (예: 철도, 새 씨앗). cities를 주면 그 성만
				for c in cities_of(e["faction"]):
					if not e.has("cities") or c["id"] in e["cities"]:
						for k in ["agri", "comm", "def"]:
							raise_dev(c, k, int(e.get(k, 0)))
			"revolt":
				for cid in e["cities"]:
					if cities.has(cid) and cities[cid]["f"] == e["from"]:
						_defect(cities[cid], e["to"])
			"make_ruler":
				var g: Dictionary = people.get(e["person"], {})
				var rf: String = e["faction"]
				if not g.is_empty() and g["st"] != "dead" and facs[rf]["alive"]:
					var prev: String = facs[rf]["ruler"]
					g["f"] = rf; g["st"] = "act"; g["royal"] = true; g["loy"] = 100
					if not cities.has(g["c"]) or cities[g["c"]]["f"] != rf:
						g["c"] = capital(rf)
					facs[rf]["ruler"] = g["id"]
					pv(g)["off"] = OFFICES.size() - 1
					if prev != "" and prev != g["id"] and people.has(prev):
						if e.get("kill_prev", false):
							kill_gen(prev, e.get("why", "쫓겨나 죽었다"))
							facs[rf]["ruler"] = g["id"]
						else:
							people[prev]["royal"] = false
					if prev != g["id"]:
						_log_crown(rf, g["id"])
			"gain":
				var g: Dictionary = people.get(e["person"], {})
				if not g.is_empty() and g["st"] != "dead":
					var v := pv(g)
					for k in ["merit", "fame", "infl", "gold"]:
						v[k] = maxi(0, int(v[k]) + int(e.get(k, 0)))
					if e.has("off"):
						v["off"] = maxi(int(v["off"]), int(e["off"]))
			"loyalty":
				for c in cities_of(e["faction"]):
					c["loy"] = clampi(c["loy"] + int(e["add"]), 0, 100)
			"city_loyalty":
				if cities.has(e["city"]):
					cities[e["city"]]["loy"] = mini(cities[e["city"]]["loy"], int(e["max"]))
			"relation":
				if facs.has(e["a"]) and facs.has(e["b"]):
					if e.has("set"):
						set_rel(e["a"], e["b"], e["set"])
					else:
						set_rel(e["a"], e["b"], get_rel(e["a"], e["b"]) + e["add"])
			"invasion":
				# 원정이 시작된다 (예: 서희가 담판 대신 싸우면 거란의 1차 침입). 효과 자체가 원정 정의다.
				if facs.has(e["attacker"]) and facs.has(e["target"]):
					start_invasion(e)
			"phase_army":
				# 진행 중인 원정군이 크게 꺾인다 (예: 귀주대첩)
				for ph in phases.duplicate():
					if ph["id"] == e["phase"]:
						ph["army"] = roundi(ph["army"] * float(e["mult"]))
						if ph["army"] < ph["max"] * 0.12:
							_end_phase(ph)
			"capital":
				# 도읍을 옮긴다 (예: 강화 천도). 그 성을 가지고 있을 때만.
				var cf: String = e["faction"]
				if facs.has(cf) and facs[cf]["alive"] and cities.has(e["city"]) and cities[e["city"]]["f"] == cf:
					facs[cf]["cap"] = e["city"]
			"cede":
				# 성 몇 곳의 주인이 바뀐다 (예: 573년 진의 회남 수복). from이 아직 쥔 성만, 도읍은 빼고. 그 성의 인물은 도읍으로 물러난다.
				if facs.has(e["from"]) and facs.has(e["to"]) and facs[e["to"]]["alive"]:
					for cid in e["cities"]:
						if _can_cede(cid, e["from"]):
							for g in gens_in(cid, e["from"]):
								g["c"] = capital(e["from"])
							cities[cid]["f"] = e["to"]
							cities[cid]["loy"] = 60
			"annex":
				# 한 세력을 통째로 다른 세력에 넘긴다 (예: 민란 평정). 효과로 쓸 때는 연표를 사건이 적는다
				_annex({"faction": e["faction"], "to": e["to"]})
			"live_on":
				# 역사에서 일찍 죽은 인물이 이 세계에서는 더 산다 (예: 소현세자, 단종)
				var lg: Dictionary = people.get(e["person"], {})
				if not lg.is_empty() and lg["st"] != "dead":
					lg["d"] = maxi(int(lg["d"]), int(e["to"]))
			"break_peace":
				fired["peace_broken|" + key(e["a"], e["b"])] = true

## 성을 넘기는 효과인데 넘길 성이나 받을 나라가 없는가. 다른 효과면 false
func _hands_over_nothing(x: Dictionary) -> bool:
	match x["type"]:
		"cede": return not facs[x["to"]]["alive"] or not x["cities"].any(func(cid): return _can_cede(cid, x["from"]))
		"transfer_city": return not facs[x["to"]]["alive"] or cities[x["city"]]["f"] != x["from"]
	return false

func _can_cede(cid: String, from: String) -> bool:
	return cities.has(cid) and cities[cid]["f"] == from and capital(from) != cid

func _run_forced_events() -> void:
	for ev in Pacts.due(self):   # 외교로 미루어 둔 원정
		now_event = ev["id"]
		start_invasion(Pacts.temper(self, ev, true))
	for ev in GameData.forced_events:
		if fired.has(ev["id"]):
			continue
		now_event = ev["id"]
		if ev.get("check", "") == "every_spring":
			if season() == 0 and fits(ev) and _facts_allow(ev) and _spawn_ready(ev):
				fired[ev["id"]] = true
				spawn_faction(ev)
			continue
		if int(ev["year"]) != year() or int(ev["season"]) != season():
			continue
		fired[ev["id"]] = true
		if not fits(ev):
			continue
		if not _facts_allow(ev):
			if ev.has("lost"):
				add_chron("사라진 역사: " + ev["lost"], "lost")
			if ev["type"] == "annex" and ev.has("script"):
				story(ev["script"] + "_none")
			continue
		if ev.has("goal") and not Goals.tells(self, ev["goal"]):
			continue
		match ev["type"]:
			"rename_faction":
				var f: String = ev["faction"]
				if not facs[f]["alive"]:
					continue
				var old: String = fname(f)
				var r: Dictionary = people.get(ev["ruler"], {})
				var r_ok: bool = not r.is_empty() and r["st"] == "act" and r["f"] == f
				# requires_ruler: 새 왕조를 세울 인물이 그 세력에 없으면 일어나지 않는다 (예: 왕건의 고려 건국)
				if ev.get("requires_ruler", false) and not r_ok:
					add_chron("%s의 왕조 교체가 일어나지 않았다." % old, "fork")
					continue
				facs[f]["name"] = ev["name"]
				if r_ok:
					var prev_ruler: String = facs[f]["ruler"]
					facs[f]["ruler"] = ev["ruler"]
					r["royal"] = true
					if ev.get("depose", false) and prev_ruler != "" and prev_ruler != ev["ruler"]:
						kill_gen(prev_ruler, ev.get("depose_why", "쫓겨나 죽었다"))
						facs[f]["ruler"] = ev["ruler"]
					if prev_ruler != ev["ruler"]:
						_log_crown(f, r["id"])
				# capital: 새 왕조가 도읍을 옮긴다 (예: 수의 장안). 그 성을 가지고 있을 때만
				if ev.has("capital") and cities.has(ev["capital"]) and cities[ev["capital"]]["f"] == f:
					facs[f]["cap"] = ev["capital"]
				if ev.get("keep_dynasty", false):
					# 왕조는 그대로이고 나라 이름만 바뀐다 (예: 궁예의 후고구려 → 태봉)
					add_log(ev["chron"], "info")
					add_chron(ev["chron"])
				else:
					add_log("%s이(가) 무너지고 %s" % [old, ev["chron"]], "info")
					add_chron("%s%s이(가) 무너지고 %s" % [ev["region"] + "의 " if ev.has("region") else "", old, ev["chron"]])
				if ev.has("script"):
					story(ev["script"])
			"story":
				_mod_happens(ev)
				story(ev["script"])
			"calamity":
				calamity(ev)
				add_chron(ev["chron"], "fiction" if ev.get("fiction", false) else "turn")
				add_log(ev["chron"], "bad" if ev["faction"] == player else "info")
				if ev.has("script"):
					story(ev["script"])
			"special_phase":
				if ev["phase"] == "invasion":
					var war := Pacts.temper(self, ev)   # 외교가 원정을 줄이거나 늦추거나 막는다
					if not war.is_empty():
						start_invasion(war)
			"effects":
				# 효과 묶음 (예: 금이 요의 동경을 빼앗다, 최충헌이 왕을 바꾸다)
				# 성을 넘기는 효과뿐인데 넘길 성이 없으면 일어나지 않은 일이다
				if ev["effects"].all(func(x): return _hands_over_nothing(x)):
					continue
				_mod_happens(ev)
				if _sea_calls(ev.get("sea", "")):
					sea_queue.append({"sea": ev["sea"], "fk": ev, "opt": ev, "event": true})
					continue
				apply_effects(ev["effects"])
				add_chron(ev["chron"], "fiction" if ev.get("fiction", false) else "turn")
				add_log(ev["chron"], "info")
				if ev.has("script"):
					story(ev["script"])
			"annex":
				_annex(ev)
	now_event = ""

## 꾸러미의 사건이 일어났다: replaces에 적은 본디 사건은 이제 일어나지 않는다. fired에는 "mod"로 적어 시험 판이 일어난 것과 지나간 것을 가른다.
func _mod_happens(ev: Dictionary) -> void:
	if GameData.mod_events.has(ev["id"]):
		fired[ev["id"]] = "mod"
		for id in ev.get("replaces", []):
			fired[id] = true

## 재난과 수탈: 기근·역병·가렴주구가 한 나라의 성들을 깎는다.
## loyalty(민심 더하기), troops·pop·agri(곱하기), food·gold(나라 창고 곱하기). cities를 주면 그 성만, 아니면 모든 성.
## woe {k, hurt}를 주면 자연재해로 이어져 대응을 고른다 (docs/woes.md)
func calamity(e: Dictionary) -> void:
	var f: String = e["faction"]
	if cities.has(e.get("at", "")):
		f = cities[e["at"]]["f"]   # 땅에 닥치는 일은 그 성을 쥔 나라가 겪는다 (예: 백두산 분화)
	if not facs.has(f) or not facs[f]["alive"]:
		return
	for c in cities_of(f):
		if e.has("cities") and not c["id"] in e["cities"]:
			continue
		if e.get("spare_capital", false) and c["id"] == facs[f]["cap"]:
			continue
		c["loy"] = clampi(c["loy"] + int(e.get("loyalty", 0)), 0, 100)
		c["tr"] = int(c["tr"] * float(e.get("troops", 1.0)))
		c["pop"] = int(c["pop"] * float(e.get("pop", 1.0)))
		c["agri"] = int(c["agri"] * float(e.get("agri", 1.0)))
	facs[f]["food"] = int(facs[f]["food"] * float(e.get("food", 1.0)))
	facs[f]["gold"] = int(facs[f]["gold"] * float(e.get("gold", 1.0)))
	if e.has("woe"):
		Woes.from_history(self, f, e["woe"], e.get("cities", []))

## 이 사건이 지금 세계에 맞는가 (사건의 needs, 낱말은 _cond와 같다). 맞지 않으면 창도 연표도 남기지 않고 지나간다.
## 예: 고구려가 한반도를 쥔 세계에는 조선이 없으므로 을미사변도 3·1운동도 일어나지 않는다. 규칙은 docs/worlds.md
func fits(ev: Dictionary) -> bool:
	return _cond(ev.get("needs", {}), {})

const LEAD_SHARE := 0.6   # 이 몫이 넘는 한반도의 성을 쥐면 그 나라가 이끄는 세계로 본다

## 한반도의 성 가운데 이 나라가 쥔 몫 (0~1)
func share_of(f: String) -> float:
	var all: Array = GameData.map["cities"].filter(func(c): return c.get("region", "") == "peninsula")
	return all.filter(func(c): return cities[c["id"]]["f"] == f).size() / float(maxi(1, all.size()))

func leads(f: String) -> bool:
	return facs.has(f) and facs[f]["alive"] and share_of(f) >= LEAD_SHARE

## 사건이 기다리는 사실(requires_facts)이 있고, 막는 사실(blocked_by_facts)이 없는가
func _facts_allow(ev: Dictionary) -> bool:
	for n in ev.get("requires_facts", []):
		if not facts.has(n):
			return false
	for n in ev.get("blocked_by_facts", []):
		if facts.has(n):
			return false
	if ev.has("requires_phase") and not _phase_on(ev["requires_phase"]):
		return false
	return true

func _spawn_ready(ev: Dictionary) -> bool:
	var w: Dictionary = ev["when"]
	if w.has("year_min") and year() < int(w["year_min"]):
		return false
	if w.has("year_max") and year() > int(w["year_max"]):
		return false
	if w.has("faction_dead") and facs.has(w["faction_dead"]) and facs[w["faction_dead"]]["alive"]:
		return false
	if w.has("faction_alive") and not (facs.has(w["faction_alive"]) and facs[w["faction_alive"]]["alive"]):
		return false
	if w.has("max_loyalty"):
		# 민심이 이 값 이하인 후보 성이 있어야 일어난다 (다스림이 좋으면 반란도 없다)
		var any_low = false
		for id in ev["cities_pref"]:
			if cities.has(id) and cities[id]["loy"] <= int(w["max_loyalty"]):
				any_low = true
		if not any_low:
			return false
	return true

## 역사를 강제하는 세력 생성 (예: 고구려가 무너지면 발해). 플레이어 도읍은 빼앗지 않는다.
func spawn_faction(ev: Dictionary) -> void:
	var f: String = ev["faction"]
	var base = null
	var max_loy: int = int(ev["when"].get("max_loyalty", 100))
	for id in ev["cities_pref"]:
		var c: Dictionary = cities[id]
		if c["f"] != f and c["loy"] <= max_loy and not (facs.has(c["f"]) and facs[c["f"]]["cap"] == id and c["f"] == player):
			base = c
			break
	if base == null:
		add_chron("%s을(를) 세울 땅이 없어 일어나지 못했다." % fname(f), "fork")
		return
	var old: String = base["f"]
	base["f"] = f
	base["tr"] = maxi(base["tr"], int(ev["troops"]))
	base["loy"] = 80
	# 함께 일어나는 성 (take): 같은 주인의 성이고 그 주인의 도읍이 아니면 넘어온다
	for id in ev.get("take", []):
		var c: Dictionary = cities[id]
		if c["f"] == old and facs[old]["cap"] != id:
			c["f"] = f
			c["tr"] = maxi(c["tr"], int(ev["troops"]) / 2)
			c["loy"] = 70
	# absorb: 주변 호족이 새 나라 아래로 모인다 (예: 양길의 무리를 거둔 궁예). 그 성과 군사, 사람이 넘어온다.
	var ab: Dictionary = ev.get("absorb", {})
	for id in ab.get("cities", []):
		var c: Dictionary = cities.get(id, {})
		if not c.is_empty() and c["f"] == ab["from"] and not (c["f"] == player and commands_nation()):
			for g in gens_in(id, ab["from"]):
				if g["id"] != facs[ab["from"]]["ruler"]:
					g["f"] = f
			c["f"] = f
			c["loy"] = maxi(c["loy"], 70)
	facs[f]["alive"] = true
	facs[f]["cap"] = base["id"]
	facs[f]["gold"] = int(GameData.faction_def(f)["gold"])
	facs[f]["food"] = int(GameData.faction_def(f)["food"])
	for g in people.values():
		# 역사에서 이 나라 사람이었던 인물(of)은 다른 나라에 벼슬하고 있어도 따라온다 (예: 신라에 있던 왕건이 궁예에게)
		if g.get("of", "") == f and g["st"] == "act" and g["f"] != f and not facs.values().any(func(F): return F["ruler"] == g["id"]):
			g["f"] = f
			g["c"] = base["id"]
			g["loy"] = 85
		if g["f"] in [ev.get("absorb_free_people_of", ""), f] and (g["st"] == "free" or g["st"] == "wait"):
			g["f"] = f
			if g["st"] == "free":
				g["st"] = "act"
				g["c"] = base["id"]
	var founder: Dictionary = people.get(ev["founder"], {})
	if not founder.is_empty() and founder["st"] != "dead":
		founder["f"] = f
		founder["st"] = "act"
		founder["c"] = base["id"]
		facs[f]["ruler"] = founder["id"]
	else:
		succeed(f)
	capital(old)
	check_dead(old)
	if ab.has("from") and facs.has(ab["from"]):
		capital(ab["from"])
		check_dead(ab["from"], f)
	add_log("%s이(가) %s에서 일어났다." % [fname(f), base["name"]], "info")
	add_chron(ev["chron"] + " (%s)" % base["name"], "turn")
	if ev.has("script"):
		story(ev["script"])


## 한 세력이 다른 세력에 귀순한다 (예: 935년 신라 경순왕의 고려 귀순). 플레이어 세력은 귀순하지 않는다.
func _annex(ev: Dictionary) -> void:
	var a: String = ev["faction"]
	var to: String = ev["to"]
	if not facs.has(a) or not facs.has(to):
		# 이 판에 없는 세력 (예: 남북국시대에서 넘어오지 않은 새 고려 판의 후백제)
		return
	if (a == player and not ev.has("requires_facts")) or not facs[a]["alive"] or not facs[to]["alive"] or (ev.has("requires_name") and fname(to) != ev["requires_name"]):
		if ev.has("script"):
			story(ev["script"] + "_none")
		return
	for c in cities_of(a):
		c["f"] = to
	for g in gens_of(a):
		g["f"] = to; g["loy"] = 70
		if not ev.get("keep_royal", false):
			g["royal"] = false
	facs[a]["alive"] = false
	facs[a]["ruler"] = ""
	for k in ally.keys():
		if a in k.split("|"):
			ally.erase(k)
	# conquest: 귀순이 아니라 정복일 때 알리는 말 (예: 589년 수의 진 정복)
	add_log(ev.get("conquest", "%s이(가) %s에 귀순했다." % [fname(a), fname(to)]), "info")
	if ev.has("chron"):
		add_chron(ev["chron"], "turn")
	if ev.has("script"):
		story(ev["script"])
	check_unify()


# ───────────── 시대별 규칙 ─────────────
## 해상 무역 (era.json rules.sea_trade): 바닷길이 닿는 성은 상업 수입이 늘고, 무역항(hubs)은 더 는다.
func _trade_mult(c: Dictionary) -> float:
	var r: Dictionary = GameData.rule("sea_trade")
	if r.is_empty() or year() < int(r.get("from", 0)):
		return 1.0
	var m = 1.0
	if is_port(c["id"]):
		m += float(r.get("bonus", 0.0))
	m += float(r.get("hubs", {}).get(c["id"], 0.0))
	return m

## 조공 (era.json rules.tribute): 정해진 사실이 있는 동안 해마다 payer가 to에게 금과 군량을 바친다 (예: 원 간섭기의 고려).
func _tribute() -> void:
	for r in GameData.era.get("rules", {}).get("tribute", []):
		var a: String = r["payer"]
		var b: String = r["to"]
		if not (facs.has(a) and facs.has(b) and facs[a]["alive"] and facs[b]["alive"]):
			continue
		if r.get("from_facts", []).any(func(n): return not facts.has(n)) or r.get("end_facts", []).any(func(n): return facts.has(n)):
			continue
		var g: int = mini(int(r.get("gold", 0)), maxi(0, facs[a]["gold"]))
		var fd: int = mini(int(r.get("food", 0)), maxi(0, facs[a]["food"]))
		facs[a]["gold"] -= g; facs[b]["gold"] += g
		facs[a]["food"] -= fd; facs[b]["food"] += fd
		if a == player:
			add_log("%s에 공물로 금 %d, 군량 %d을(를) 바쳤다." % [fname(b), g, fd], "bad")

## 호족의 이반 (era.json rules.unrest): 정해진 해부터 해당 세력의 지방 성은 해마다 민심이 깎이고,
## 민심이 바닥인 성은 호족 세력(to)으로 떨어져 나간다. 구휼로 민심을 지키면 막을 수 있다.
func _unrest() -> void:
	var r: Dictionary = GameData.rule("unrest")
	if r.is_empty() or year() < int(r["from"]):
		return
	var to: String = r["to"]
	for f in r["factions"]:
		if not facs.has(f) or not facs[f]["alive"]:
			continue
		# stages: 해가 갈수록 썩어 간다 (예: 진성여왕 때부터 더 빨리)
		var decay := int(r["decay"])
		var desertion := float(r.get("desertion", 0.0))
		var drain := 1.0
		for st in r.get("stages", []):
			if year() >= int(st["from"]):
				decay = int(st.get("decay", decay))
				desertion = float(st.get("desertion", desertion))
				drain = float(st.get("drain", drain))
		var mine: Array = cities_of(f)
		for c in mine:
			if c["id"] == facs[f]["cap"]:
				continue
			c["loy"] = maxi(0, c["loy"] - decay)
			# drain: 지방 군사가 진골 귀족과 호족의 사병이 되어 나라 군사에서 빠져나간다
			c["tr"] = roundi(c["tr"] * drain)
			# 민심이 낮은 성에서는 병사가 흩어진다
			if c["loy"] < 40:
				c["tr"] = roundi(c["tr"] * (1.0 - desertion))
			if mine.size() > 3 and c["loy"] < int(r["threshold"]) and randf() < float(r["chance"]):
				_defect(c, to)
				add_chron("%s의 호족이 %s에서 떨어져 나가다." % [c["name"], fname(f)], "fork")
				mine.erase(c)

## 성 하나가 등을 돌려 호족(to) 손에 들어간다. 그 성의 재야 인물(to 소속)도 함께 일어난다.
func _defect(c: Dictionary, to: String) -> void:
	var f: String = c["f"]
	if f == to or (facs.has(f) and facs[f]["cap"] == c["id"]):
		return
	c["f"] = to
	c["loy"] = 60
	if not facs[to]["alive"]:
		facs[to]["alive"] = true
		facs[to]["cap"] = c["id"]
		facs[to]["gold"] = int(GameData.faction_def(to)["gold"])
		facs[to]["food"] = int(GameData.faction_def(to)["food"])
	for g in gens_in(c["id"], f):
		if not g["royal"] and g["id"] != facs[f]["ruler"] and g["loy"] < 80:
			g["f"] = to
	for g in people.values():
		if g["f"] == to and g["st"] == "free" and g["c"] == c["id"]:
			g["st"] = "act"
	if facs[to]["ruler"] == "":
		succeed(to)
	add_log("%s의 %s 호족이 등을 돌렸다." % [fname(f), c["name"]], "bad" if f == player else "")
	capital(f)
	check_dead(f, to)


# ───────────── 시대 넘기기 ─────────────
## 지금 시대의 판도를 다음 시대의 출발점으로 삼아 새 시대를 연다.
## 성 주인은 같은 자리(id)의 성을 따르고, 세력은 carryover.faction_map으로 이어지며,
## 이 시대 팩에 없는 세력(예: 통일 고구려)은 앞 시대의 정의를 그대로 가져온다.
func can_advance() -> bool:
	return era_end != "" and not over and facs[player]["alive"] and GameData.era_ready(GameData.era.get("next_era", ""))

## 다음 시대를 이 세계에서 부르는 이름 (예: 고구려가 통일한 세계에는 '조선'이라는 시대가 없다)
func next_era_name() -> String:
	var next: String = GameData.era.get("next_era", "")
	for w in GameData.worlds_of(next):
		if _cond(w["needs"], {}):
			return w["era_name"]
	return GameData.era_def(next).get("name", "")

func advance_era() -> bool:
	if not can_advance():
		return false
	var prev = {"era": GameData.era["name"], "year": year(), "facs": facs.duplicate(true), "cities": cities.duplicate(true),
		"people": people.duplicate(true), "rel": rel.duplicate(), "ally": ally.duplicate(), "dip": dip.duplicate(true), "trade": trade.duplicate(true), "tech": tech.duplicate(true), "goals": goals.duplicate(true), "t": t, "lords": lords.duplicate(true), "chron": chron.duplicate(), "trail": trail.duplicate(), "trail_who": trail_who.duplicate(),
		"defs": GameData.factions.duplicate(true), "unified": unified}
	var old_player: String = player
	var custom: Array = _kept_clans()
	# 가상 역사의 선택(gg_로 시작하는 사실)과 꾸러미가 만든 사실은 시대를 넘어 남는다. 뒤 시대의 사건과 현대의 유산(goguryeo.json legacy)이 본다
	var kept := {}
	for n in facts:
		if str(n).begins_with("gg_") or GameData.mods.any(func(m): return str(n).begins_with(m["id"] + "_")):
			kept[n] = facts[n]
	var keep = [mode, lead, hero, steward_keep, diff, diff_low, feats, houses, era_id]
	GameData.load_era(GameData.era["next_era"])
	for c in custom:
		if not GameData.clans.has(c["id"]):
			GameData.clans[c["id"]] = c
	era_id = GameData.era_id
	start_year = maxi(int(GameData.era["start_year"]), int(prev["year"]))
	var was := posting
	var told := guide
	_reset()
	facts = kept
	posting = was
	guide = told
	recall = {}
	recall_t = 0
	plot = {}
	plot_t = 0
	scheme_t = -1
	mode = keep[0]; lead = keep[1]; hero = keep[2]; steward_keep = keep[3]; diff = keep[4]; diff_low = keep[5]; feats = keep[6]; houses = keep[7]
	var fmap: Dictionary = GameData.era.get("carryover", {}).get("faction_map", {})
	player = fmap.get(old_player, old_player)
	_populate()
	_carry_over(prev, fmap)
	for w in GameData.worlds:
		if _cond(w["needs"], {}):
			GameData.era["name"] = w["era_name"]
	Posting.note(self, hero, "%s이(가) 열렸다." % GameData.era["name"])
	chron = prev["chron"]
	trail = prev["trail"]; trail_who = prev["trail_who"]
	add_chron("── %s, %d년 ──" % [GameData.era["name"], start_year], "turn")
	add_log("%s이(가) 열렸다. %s의 이야기가 이어진다." % [GameData.era["name"], fname(player)], "good")
	fired["_carried"] = true
	story("intro_carry", {"prev": prev["era"]})
	if stories.is_empty():
		story("intro")
	follow_line()
	if Houses.on(self):
		Houses.carry(self, keep[8], era_id)
	Steward.sync(self)
	Crown.seen(self)
	changed.emit()
	return true

## 다음 시대와 저장에 함께 가져갈 가문: 플레이어가 만든 가문과, 살아 있는 사람이 있는 가문.
## 시대 팩에 없는 가문(예: 고려 시대의 고구려 고씨)을 잃으면 뒤에 태어난 사람이 성 없는 이름을 갖게 된다.
func _kept_clans() -> Array:
	var living := {}
	for g in people.values():
		if g["st"] != "dead" and g["clan"] != null:
			living[g["clan"]] = true
	for F in facs.values():
		living[F.get("house", "")] = true
	return GameData.clans.values().filter(func(c): return c.get("custom", false) or living.has(c["id"]))

func _carry_over(prev: Dictionary, fmap: Dictionary) -> void:
	var images = {}   # 이 시대에 살아 있는 앞 시대 세력의 이음 (새 id -> 앞 id)
	for f in prev["facs"]:
		if prev["facs"][f]["alive"]:
			images[fmap.get(f, f)] = f
	# 1. 앞 시대 세력 중 이 시대 팩에 없는 세력은 정의를 가져와 더한다
	for nf in images:
		if GameData.faction_def(nf).is_empty():
			for d in prev["defs"]:
				if d["id"] == images[nf]:
					var def: Dictionary = d.duplicate(true)
					def["id"] = nf
					def["spawn_only"] = false
					GameData.add_faction(def)
					_add_fac(def)
	# 2. 성: 같은 자리의 성은 앞 시대 주인을 따른다
	var resolved = {}
	for id in cities:
		if prev["cities"].has(id):
			var pc: Dictionary = prev["cities"][id]
			var o: String = fmap.get(pc["f"], pc["f"])
			if facs.has(o):
				cities[id]["f"] = o
				cities[id]["loy"] = int(pc["loy"])
				if pc.has("works"):
					cities[id]["works"] = pc["works"].duplicate()
				if pc.has("steward"):
					cities[id]["steward"] = pc["steward"].duplicate()
					cities[id]["steward"]["f"] = o
				cities[id]["tr"] = maxi(int(pc["tr"]), int(cities[id]["tr"] / 2))
				resolved[id] = true
	# 3. 새로 생긴 성: 앞 시대에 이어지는 세력이나 바깥 세력(external)의 성이면 그대로 두고,
	#    아니면 (예: 고구려가 살아 있는데 발해의 성) 가장 가까운 이어진 성의 주인에게 간다
	#    일본 열도의 성은 두 시대의 지도에 함께 있는 가장 가까운 열도의 성을 따른다
	var carried: Array = resolved.keys()
	for c in GameData.map["cities"]:
		if not resolved.has(c["id"]):
			var o := _island_owner(c, carried)
			if o != "":
				cities[c["id"]]["f"] = o
				resolved[c["id"]] = true
	var keep = func(o): return images.has(o) or GameData.faction_def(o).get("external", false)
	for id in cities:
		if not resolved.has(id) and keep.call(cities[id]["f"]):
			resolved[id] = true
	var queue: Array = resolved.keys()
	while not queue.is_empty():
		var id: String = queue.pop_front()
		for n in GameData.adj[id]:
			if not resolved.has(n):
				cities[n]["f"] = cities[id]["f"]
				resolved[n] = true
				queue.append(n)
	for f in facs:
		facs[f]["alive"] = not cities_of(f).is_empty()
	# 속국 관계도 두 나라가 모두 이어지면 이어진다
	for v in prev["lords"]:
		var nv: String = fmap.get(v, v)
		var nl: String = fmap.get(prev["lords"][v]["to"], prev["lords"][v]["to"])
		if images.has(nv) and images.has(nl) and nv != nl and facs[nv]["alive"] and facs[nl]["alive"]:
			lords[nv] = {"to": nl, "since": int(prev["lords"][v]["since"])}
	# 4. 세력의 재정과 도읍
	for nf in images:
		var pf: Dictionary = prev["facs"][images[nf]]
		if facs.has(nf) and facs[nf]["alive"]:
			facs[nf]["gold"] = int(pf["gold"])
			facs[nf]["food"] = int(pf["food"])
			# 왕실: 앞 시대 군주가 왕족이면 그 가문이 뒤를 잇는다 (_royal_kin)
			var pk: Dictionary = prev["people"].get(pf["ruler"], {})
			facs[nf]["house"] = str(pk["clan"]) if pk.get("royal", false) and pk.get("clan") != null else str(pf.get("house", ""))
			if cities.has(pf["cap"]) and cities[pf["cap"]]["f"] == nf:
				facs[nf]["cap"] = pf["cap"]
	# 5. 인물: 시대를 건너는 인물(같은 id)은 앞 시대의 처지를 잇는다
	for id in prev["people"]:
		var pg: Dictionary = prev["people"][id]
		var pf2: String = fmap.get(pg["f"], pg["f"])
		if people.has(id):
			var g: Dictionary = people[id]
			if pg["st"] == "dead":
				g["st"] = "dead"
			elif pg["st"] in ["act", "wait", "free"] and facs.has(pf2) and facs[pf2]["alive"]:
				# 앞 시대에 섬기던 세력이 이 시대에도 살아 있으면 그 세력에 남는다 (예: 고구려가 살아 있으면 대조영은 고구려 장수)
				g["f"] = pf2; g["royal"] = pg["royal"]
				if pg["st"] != "wait":
					g["loy"] = int(pg["loy"])
				if pg.has("bond"):
					g["bond"] = pg["bond"].duplicate()
				if pg.has("party"):
					g["party"] = pg["party"]
		elif pg["st"] == "act" and int(pg["d"]) > start_year and facs.has(pf2) and facs[pf2]["alive"]:
			# 이 시대 명단에는 없지만 아직 살아 있는 인물은 그대로 데려온다
			var g2: Dictionary = pg.duplicate(true)
			for k in ["met_t", "gift_t", "probed_t", "grudge_t", "left_t"]:
				g2.erase(k)   # 새 시대는 계절을 0부터 다시 센다
			g2["f"] = pf2
			if g2.has("trip"):
				g2["c"] = g2["trip"]["to"]   # 길을 가던 사람은 그 사이 닿은 것으로 친다
				g2.erase("trip")
			if not cities.has(g2["home"]):
				g2["home"] = capital(pf2)
			if not cities.has(g2["c"]):
				g2["c"] = g2["home"]
			people[id] = g2
	# 섬기던 세력이 이 시대에 없으면 고향 땅의 주인을 섬긴다 (왕족 대우는 잃는다)
	for g in people.values():
		if g["st"] == "dead" or (facs.has(g["f"]) and facs[g["f"]]["alive"]):
			continue
		if GameData.faction_def(g["f"]).get("spawn_only", false):
			continue
		var home_owner: String = cities[g["home"]]["f"] if cities.has(g["home"]) else ""
		if home_owner != "" and facs[home_owner]["alive"]:
			g["f"] = home_owner; g["royal"] = false; g["loy"] = 70
		if g["st"] == "act" and (not facs.has(g["f"]) or not facs[g["f"]]["alive"]):
			g["st"] = "free"
	for g in people.values():
		if g["st"] == "act" and cities.has(g["c"]) and cities[g["c"]]["f"] != g["f"]:
			g["c"] = capital(g["f"]) if facs[g["f"]]["alive"] else g["c"]
	# 6. 군주: 앞 시대 군주가 살아 있으면 그대로, 아니면 이 시대 명단의 군주, 그것도 없으면 계승
	for f in facs:
		if not facs[f]["alive"]:
			facs[f]["ruler"] = ""
			continue
		var r: String = facs[f]["ruler"]
		if images.has(f):
			var pr: String = prev["facs"][images[f]]["ruler"]
			if pr != "" and people.has(pr) and people[pr]["st"] == "act" and people[pr]["f"] == f:
				r = pr
		if r == "" or not people.has(r) or people[r]["st"] != "act" or people[r]["f"] != f:
			facs[f]["ruler"] = ""
			succeed(f)
		else:
			facs[f]["ruler"] = r
			people[r]["loy"] = 100
	# 7. 관계와 동맹은 둘 다 이어진 세력끼리만 잇는다
	for k in prev["rel"]:
		var ab: PackedStringArray = k.split("|")
		var a: String = fmap.get(ab[0], ab[0])
		var b: String = fmap.get(ab[1], ab[1])
		if images.has(a) and images.has(b) and a != b:
			set_rel(a, b, prev["rel"][k])
	for k in prev["ally"]:
		var ab2: PackedStringArray = k.split("|")
		var a2: String = fmap.get(ab2[0], ab2[0])
		var b2: String = fmap.get(ab2[1], ab2[1])
		if images.has(a2) and images.has(b2) and a2 != b2 and facs[a2]["alive"] and facs[b2]["alive"]:
			ally[key(a2, b2)] = true
	var now_id := func(f):
		var n: String = fmap.get(f, f)
		return n if images.has(n) else ""
	Pacts.carry(self, prev["dip"], prev["t"], now_id)
	Trade.carry(self, prev["trade"], now_id)
	Tech.carry(self, prev["tech"])
	Goals.carry(self, prev["goals"])
	for f in facs:
		if facs[f]["alive"]:
			capital(f)
	# 8. 앞 시대에 이미 이 시대의 목표를 다 이룬 나라가 있으면 통일 결산을 다시 띄우지 않는다. 시대는 마지막 해에 저문다
	unified = _holder_of_all()


# ───────────── 특수 국면: 원정 ─────────────
## 지도 밖에서 온 원정군이 여러 계절에 걸쳐 대상 세력의 국경 성을 친다 (수·당의 고구려 원정 등).
## 원정군은 공격 세력의 성 병력과 따로 움직이고, 계절마다 보급난·역병으로 줄어든다.
func start_invasion(ev: Dictionary) -> void:
	var a: String = ev["attacker"]
	var d: String = ev["target"]
	var sc: String = ev["script"]
	if not facs[a]["alive"] or not facs[d]["alive"] or _invasion_targets(a, d).is_empty():
		outcomes[ev["id"]] = "none"
		story(sc + "_none")
		return
	var gen = ""
	for id in ev["generals"]:
		if people.has(id) and people[id]["st"] == "act" and people[id]["f"] == a:
			gen = id
			break
	if gen == "":
		var best_lead = -1
		for g in gens_of(a):
			if g["s"][0] > best_lead:
				best_lead = g["s"][0]
				gen = g["id"]
	for k in Pacts.KINDS:
		Pacts.drop(self, a, d, k)
	if lord_of(d) == a:
		_end_vassal(d, "%s이(가) 종주국 %s의 원정을 맞다." % [fname(d), fname(a)])
	var army := int(ev["army"])
	if d == player and not skipping:
		army = roundi(army * Difficulty.v(self, "fight", "invasion") / 1000.0) * 1000
	phases.append({"id": ev["id"], "name": ev["name"], "attacker": a, "target": d, "army": army,
		"max": army, "gen": gen, "waves": int(ev["waves"]), "attr": float(ev["attrition"]),
		"train": int(ev["train"]), "took": [], "took_ids": [], "withdraw": ev.get("withdraw", false), "script": sc})
	story(sc + "_start")
	add_chron("%s이(가) 시작되다. 원정군 %d명." % [ev["name"], army], "turn")
	add_log("%s! 원정군 %d명이 국경에 나타났다." % [ev["name"], army], "bad" if d == player else "info")

## 원정군이 칠 수 있는 성: 공격 세력의 성과 맞닿은 대상 세력의 성.
func _invasion_targets(a: String, d: String) -> Array:
	return cities_of(d).filter(func(c): return neighbors(c["id"]).any(func(o): return o["f"] == a))

func _run_phases() -> void:
	for ph in phases.duplicate():
		var a: String = ph["attacker"]
		var d: String = ph["target"]
		if not facs[d]["alive"]:
			_end_phase(ph)
			continue
		var targets = _invasion_targets(a, d)
		if targets.is_empty() or not facs[a]["alive"]:
			_end_phase(ph)
			continue
		targets.sort_custom(func(x, y): return x["tr"] * (1000 + x["def"]) < y["tr"] * (1000 + y["def"]))
		var tgt: Dictionary = targets[0]
		var src: Dictionary = neighbors(tgt["id"]).filter(func(o): return o["f"] == a)[0]
		var gen: String = ph["gen"] if ph["gen"] != "" and people[ph["gen"]]["st"] == "act" else ""
		var A = {"g": gen, "f": a, "tr": ph["army"], "train": ph["train"]}
		var own: int = tgt["tr"]
		var aid: Array = aid_for(tgt, a) if d == player and not skipping else []
		var D = {"g": best_gen(tgt["id"], d), "f": d, "tr": own + aid_total(aid), "own": own, "train": tgt["train"], "def": tgt["def"],
			"terrain": battlefield(src["id"], tgt["id"])}
		var res: Dictionary = await _fight(A, D, src, tgt)
		_settle_aid(res, own, aid)
		res["src"] = src["id"]; res["tgt"] = tgt["id"]; res["af"] = a; res["df"] = d
		res["A"] = A; res["D"] = D; res["captives"] = []
		if res["duel"] != null and res["duel"]["kill"]:
			kill_gen(res["duel"]["lose"], "일기토에서 전사했다")
		for id in res.get("killed", []):
			kill_gen(id, "일기토에서 전사했다")
		if res["win"]:
			var was_cap: bool = facs[d]["cap"] == tgt["id"]
			Trials.taken(self, tgt["id"], d)
			tgt["f"] = a; tgt["tr"] = roundi(res["at"] * 0.3); tgt["def"] = roundi(res["def"])
			tgt["train"] = ph["train"]; tgt["loy"] = maxi(25, tgt["loy"] - 20); tgt["used"] = 9
			ph["army"] = roundi(res["at"] * 0.7)
			ph["took"].append(tgt["name"])
			ph.get("took_ids", []).append(tgt["id"])
			add_log("%s이(가) %s을(를) 함락했다." % [ph["name"], tgt["name"]], "bad" if d == player else "")
			add_chron("%s, %s의 %s%s을(를) 함락하다." % [fname(a), fname(d), tgt["name"], "(도읍)" if was_cap else ""])
			_take_captives(tgt, a, d)
			capital(d)
			check_dead(d, a)
		else:
			tgt["tr"] = roundi(res["dt"]); tgt["def"] = roundi(res["def"])
			ph["army"] = roundi(res["at"])
			add_log("%s의 원정군이 %s에서 막혔다." % [fname(a), tgt["name"]], "good" if d == player else "")
		_meet_battle(res)
		if d == player and not res.has("seen"):
			reports.append(res)
		ph["army"] = roundi(ph["army"] * ph["attr"])
		ph["waves"] -= 1
		if ph["waves"] <= 0 or ph["army"] < ph["max"] * 0.12 or not facs[d]["alive"]:
			_end_phase(ph)

func _end_phase(ph: Dictionary) -> void:
	phases.erase(ph)
	now_event = ph["id"]
	var a: String = ph["attacker"]
	var d: String = ph["target"]
	var took: Array = ph["took"]
	var outcome = "conquered" if not facs[d]["alive"] else ("pushed" if took.size() >= 2 else "repelled")
	outcomes[ph["id"]] = outcome
	# withdraw: 약탈하러 온 원정군은 성을 쥐지 않고 물러간다 (거란·몽골의 고려 침입). 성은 텅 빈 채로 돌아온다.
	if ph.get("withdraw", false) and facs[d]["alive"]:
		var back: Array = []
		for id in ph.get("took_ids", []):
			var c: Dictionary = cities[id]
			if c["f"] == a:
				c["f"] = d
				c["tr"] = mini(c["tr"], 2000)
				c["loy"] = maxi(20, c["loy"] - 10)
				c["pop"] = roundi(c["pop"] * 0.85)
				back.append(c["name"])
		if not back.is_empty():
			add_chron("%s의 군사가 %s을(를) 짓밟고 물러가다." % [fname(a), ", ".join(back)], "turn")
		capital(a)
		check_dead(a)
	if outcome == "repelled" and facs[d]["alive"]:
		# 원정을 막아 낸 쪽은 버려진 군수품을 거두고 민심이 오른다. 실패한 쪽은 민심이 떨어진다.
		facs[d]["gold"] += 1000
		facs[d]["food"] += 8000
		for c in cities_of(d):
			c["loy"] = mini(100, c["loy"] + 10)
		for c in cities_of(a):
			c["loy"] = maxi(0, c["loy"] - 10)
		add_chron("%s이(가) 실패로 끝나다." % ph["name"], "turn")
	else:
		add_chron("%s이(가) 끝나다. %s을(를) 빼앗기다." % [ph["name"], ", ".join(took)], "turn")
	story(ph["script"] + "_end", {"outcome": outcome, "took": ", ".join(took) if not took.is_empty() else "성"})
	# 다물: 원정을 버텨 낸 나라가 옛 땅 되찾기를 깃발로 삼는다 (era.json rules.dammul)
	var dm: Dictionary = GameData.rule("dammul")
	if not dm.is_empty() and dm["faction"] == d and facs[d]["alive"] and outcome in ["repelled", "pushed"]:
		facts[dm["fact"]] = year()
		for c in cities_of(d):
			c["loy"] = mini(100, c["loy"] + int(dm.get("loyalty", 0)))
		add_chron(dm["chron"], "fork")
		if dm.has("script"):
			story(dm["script"])
	now_event = ""

func phase_of(f: String) -> Dictionary:
	for ph in phases:
		if ph["target"] == f:
			return ph
	return {}


# ───────────── 사건 설명 스크립트 ─────────────
## id에 맞는 스크립트 판본 중 조건이 맞는 첫 판본을 장면 목록으로 만들어 stories에 넣는다.
## ctx는 스크립트 조건과 본문 자리표시({took} 등)에 쓰는 값이다.
func story(id: String, ctx: Dictionary = {}) -> void:
	for v in GameData.scripts.get(id, []):
		if not _cond(v.get("when", {}), ctx):
			continue
		var lines: Array = []
		for l in v["lines"]:
			if not _cond(l.get("when", {}), ctx):
				continue
			var who: String = l.get("who", "narr")
			if who.begins_with("ruler:"):
				who = facs[who.substr(6)]["ruler"]
			var nm = ""
			var por = ""
			if who != "narr" and people.has(who):
				nm = people[who]["name"]
				por = portrait(who)
			lines.append({"who": who if nm != "" else "", "name": nm, "portrait": por, "text": fill_text(l["text"], ctx)})
		if not lines.is_empty():
			# 삽화: 결말마다 다른 그림(events/<id>_<결말>.png)을 먼저 찾고, 없으면 events/<id>.png
			var art: Array = []
			if v.has("art"):
				art.append(v["art"])
			for key in ["outcome", "f"]:
				if ctx.has(key):
					art.append("%s_%s" % [id, ctx[key]])
			# 여러 결말이 한 장면을 같이 쓰면(예: pushed·conquered) 첫 결말 이름의 그림도 쓴다
			var vo = v.get("when", {}).get("ctx", {}).get("outcome", null)
			if vo is Array and not vo.is_empty():
				art.append("%s_%s" % [id, vo[0]])
			if id.ends_with("_none"):
				art.append("campaign_none")
			if id == "intro":
				art.append("intro_" + GameData.era_id)   # 시대마다 다른 첫 장면
			art.append(id)
			# 역사 배경: 멸망(fall)은 나라마다 글이 다르다 (fall_baekje 등)
			stories.append({"id": id, "art": art, "title": fill_text(v.get("title", ""), ctx), "date": date_str(), "lines": lines, "fiction": v.get("fiction", false), "mod": v.get("mod", ""), "by": v.get("by", ""), "sources": v.get("sources", []) if v.has("mod") else [],
				"bg": GameData.background_of("fall_" + str(ctx.get("f", "")) if id == "fall" else id),
				"outcome": "none" if id.ends_with("_none") else str(ctx.get("outcome", ""))})
		return

## 스크립트 조건. 키를 여러 개 쓰면 모두 맞아야 한다.
func _cond(w: Dictionary, ctx: Dictionary) -> bool:
	for k in w:
		var v = w[k]
		match k:
			"player_is":
				if not player in v: return false
			"player_not":
				if player in v: return false
			"alive":
				for f in v:
					if not (facs.has(f) and facs[f]["alive"]): return false
			"alive_any":
				if not v.any(func(f): return facs.has(f) and facs[f]["alive"]): return false
			"dead":
				for f in v:
					if facs.has(f) and facs[f]["alive"]: return false
			"person_in":
				for pid in v:
					var g: Dictionary = people.get(pid, {})
					if g.is_empty() or g["st"] != "act" or g["f"] != v[pid]: return false
			"person_not_in":
				for pid in v:
					var g: Dictionary = people.get(pid, {})
					if not g.is_empty() and g["st"] == "act" and g["f"] == v[pid]: return false
			"person_gone":
				for pid in v:
					if people.has(pid) and (people[pid]["st"] == "act" or people[pid]["st"] == "wait"): return false
			"ruler_is":
				for f in v:
					if not (facs.has(f) and facs[f]["alive"] and facs[f]["ruler"] == v[f]): return false
			"facts":
				for n in v:
					if not facts.has(n): return false
			"no_facts":
				for n in v:
					if facts.has(n): return false
			"leads":
				if not leads(v): return false
			"holds":
				for f in v:
					if not v[f].all(func(cid): return cities.has(cid) and cities[cid]["f"] == f): return false
			"holds_any":
				for f in v:
					if not v[f].any(func(cid): return cities.has(cid) and cities[cid]["f"] == f): return false
			"border":
				if not (facs.has(v[0]) and facs.has(v[1])) or _invasion_targets(v[0], v[1]).is_empty(): return false
			"owner":
				for cid in v:
					if not (cities.has(cid) and cities[cid]["f"] in (v[cid] if v[cid] is Array else [v[cid]])): return false
			"owner_not":
				for cid in v:
					if cities.has(cid) and cities[cid]["f"] in (v[cid] if v[cid] is Array else [v[cid]]): return false
			"outcome":
				for eid in v:
					var want = v[eid]
					var got: String = outcomes.get(eid, "none")
					if (want is Array and not got in want) or (want is String and got != want): return false
			"ctx":
				for ck in v:
					var want = v[ck]
					var got = ctx.get(ck, "")
					if (want is Array and not got in want) or (not (want is Array) and got != want): return false
	return true

## 자리표시 바꾸기: {year} {player} {f:고구려id} {ruler:세력} {city:성} {owner:성} 그리고 ctx의 키.
func fill_text(text: String, ctx: Dictionary) -> String:
	var re = RegEx.new()
	re.compile("\\{(\\w+)(?::(\\w+))?\\}")
	var out = text
	for m in re.search_all(text):
		var k: String = m.get_string(1)
		var arg: String = m.get_string(2)
		var val = ""
		match k:
			"year": val = str(year())
			"player": val = fname(player)
			"f": val = fname(arg)
			"ruler": val = ruler_name(arg)
			"city": val = cities[arg]["name"]
			"owner": val = fname(cities[arg]["f"])
			_: val = str(ctx.get(k, m.get_string()))
		out = out.replace(m.get_string(), val)
	return Josa.fix(out)

func portrait(gid: String) -> String:
	var g: Dictionary = people[gid]
	var own := Mods.pic("portraits/" + gid)     # 켠 꾸러미의 초상화가 먼저다
	return own if own != "" else GameData.portrait_path(gid, g.get("gender", "m"))

## 뜻밖의 좋은 일. 나쁜 일은 자연재해(woes.gd)가 맡는다
func _random_event() -> void:
	var c: Dictionary = cities.values().pick_random()
	var r = randf()
	var mine: bool = c["f"] == player
	if r < 0.7:
		raise_dev(c, "agri", 20); c["loy"] = mini(100, c["loy"] + 5)
		add_log("%s에 풍년이 들었다." % c["name"], "good" if mine else "")
	else:
		raise_dev(c, "comm", 25)
		add_log("%s에 먼 곳의 상인들이 모여들었다." % c["name"], "good" if mine else "")

## 플레이어 도시의 남은 명령을 자동 내정으로 채운다. 컴퓨터 세력과 같은 규칙(징병·훈련·개발)을 쓰고, 출진은 하지 않는다.
## 성주에게 맡긴 성(steward.gd)은 빼고, 이번 계절에 명령이 남은, 플레이어가 명령할 수 있는 성이 있는가
## 자동 내정은 한 계절에 한 번: 남은 명령을 모두 맡기고 나면 다음 계절까지 다시 누를 수 없다
var auto_t := -1

func can_auto_develop() -> bool:
	return not over and auto_t != t and controlled_cities().any(func(c): return c["used"] < max_act(c) and not Steward.on(self, c))

func auto_develop() -> int:
	if not can_auto_develop():
		return 0
	auto_t = t
	var n = 0
	for c in controlled_cities():
		if Steward.on(self, c):
			continue
		var F: Dictionary = purse(c)
		var guard = 0
		while c["used"] < max_act(c) and guard < 4:
			guard += 1
			var before: int = c["used"]
			var foes: Array = neighbors(c["id"]).filter(func(o): return o["f"] != player)
			AI.develop(self, F, c, foes)
			if c["used"] >= 9:
				c["used"] = before
				break
			n += 1
	if n > 0:
		add_log("자동 내정: %d건의 명령을 실행했다." % n, "good")
	changed.emit()
	return n


# ───────────── 백과: 만난 인물 ─────────────
## 플레이어가 겪거나 엮인 역사 인물만 백과에 실린다. 판이 바뀌어도 쌓이도록 저장 파일과 따로 둔다.
## 시대마다 같은 id를 다른 사람이 쓰기도 하므로 "id|이름"으로 구별한다.
var met_path := "" if DisplayServer.get_name() == "headless" else "user://encyclopedia.json"   # 빈 값이면 파일을 쓰지 않는다 (테스트)
var met: Dictionary = {}          # "id|이름" -> {id, name, era, y(만난 해), how(인연)}
var _met_dirty := false


func _ready() -> void:
	load_met()


func load_met() -> void:
	met.clear()
	if met_path == "" or not FileAccess.file_exists(met_path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(met_path))
	if d is Dictionary:
		met = d


func save_met() -> void:
	if met_path == "" or not _met_dirty:
		return
	var f = FileAccess.open(met_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(met))
		_met_dirty = false


## 이 인물을 백과에 싣는다. 처음 만난 때와 인연만 남긴다. 가상 인물과 이름이 전하지 않는 인물은 싣지 않는다.
func meet(pid: String, how: String) -> void:
	if skipping or not people.has(pid):
		return
	var g: Dictionary = people[pid]
	if g.get("fic", false) or g.get("unnamed", false):
		return
	var k: String = pid + "|" + g["name"]
	if met.has(k):
		return
	# 앞 시대에서 넘어온 인물은 정의가 있는 시대를 찾는다
	var era := ""
	for e in [era_id] + GameData.eras.map(func(x): return x["id"]):
		if GameData.pack_def(e, "people", pid).get("name", "") == g["name"]:
			era = e
			break
	if era == "":
		return
	met[k] = {"id": pid, "name": g["name"], "era": era, "y": year(), "how": how}
	_met_dirty = true


## 지금 곁에 있는 사람들. 나라를 다스리면 그 나라의 신하 모두, 아니면 주인공의 핏줄·가문·임금과 같은 성 사람.
func note_circle() -> void:
	if skipping or player == "" or not facs.has(player):
		return
	if mode != "nation" and people.has(hero):
		meet(hero, "주인공")
		var dad = people[hero].get("father")
		if dad != null:
			meet(dad, "주인공의 아버지")
		for g in people.values():
			if g["st"] in ["act", "free"]:
				if g.get("father") == hero:
					meet(g["id"], "주인공의 자녀")
				elif g["clan"] != null and g["clan"] == lead:
					meet(g["id"], "한 가문 사람")
		meet(facs[player]["ruler"], "섬긴 나라의 군주")
		for g in people.values():
			if g["st"] in ["act", "free"] and g["c"] == people[hero]["c"]:
				meet(g["id"], "%s에서 함께 지냄" % cities[g["c"]]["name"] if cities.has(g["c"]) else "함께 지냄")
	if mode == "nation" or commands_nation():
		for g in gens_of(player):
			meet(g["id"], "%s의 신하" % fname(player) if facs[player]["ruler"] != g["id"] else "%s의 군주" % fname(player))
	save_met()


## 우리 나라가 치르거나 당한 전투의 두 장수와 포로.
func _meet_battle(res: Dictionary) -> void:
	if res["af"] != player and res["df"] != player:
		return
	Relief.scar(self, cities[res["tgt"]], res["D"]["def"], res["win"])
	var place: String = cities[res["tgt"]]["name"]
	for side in ["A", "D"]:
		meet(res[side]["g"], "%s 전투" % place)
	for gid in res["captives"]:
		meet(gid, "%s 전투의 포로" % place)


# ───────────── 저장 ─────────────
const SAVE_PATH := "user://save_slot1.json"

## 도전은 저장 칸이 따로 있어 하던 보통 판을 덮지 않는다
func save_path() -> String:
	return SAVE_PATH if trial.is_empty() else Trials.SAVE

## left: 메뉴에서 저장했는가. 그 저장을 한 번 이어 하는 것은 되돌린 것으로 치지 않는다
func save_game(left := false) -> bool:
	var data = {"v": 2, "era": era_id, "era_name": GameData.era["name"], "era_end": era_end, "start_year": start_year, "heir_n": heir_n, "mode": mode, "lead": lead, "hero": hero, "over_reason": over_reason,
		"start_t": start_t, "hero_ap": hero_ap, "meet_ap": meet_ap, "dip_used": dip_used, "best_prestige": best_prestige, "recall": recall, "recall_t": recall_t, "plot": plot, "plot_t": plot_t, "scheme_t": scheme_t, "steward_keep": steward_keep, "custom_clans": _kept_clans(),
		"extra_factions": GameData.extra_factions, "t": t, "player": player, "facs": facs, "cities": cities, "people": people,
		"rel": rel, "ally": ally, "lords": lords, "variant": GameData.variant, "mods": GameData.mods, "log": log_lines, "chron": chron, "over": over, "unified": unified, "fired": fired,
		"trail": trail, "trail_who": trail_who, "outcomes": outcomes, "phases": phases, "facts": facts, "feats": feats, "houses": houses, "fixity": fixity, "roster": GameData.roster, "guide": guide,
		"diff": diff, "diff_low": diff_low, "woes": woes, "big_woe": big_woe, "dip": dip, "trade": trade, "intel": intel, "prowl": prowl, "tech": tech, "goals": goals, "affairs": affairs, "peril": peril, "trial": trial, "vows": vows, "left": left}
	var f = FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	return true

## 저장된 판이 이미 끝났는가 (멸망, 대 끊김). 이어 하면 결말만 다시 보여 준다
func saved_over(from: String = SAVE_PATH) -> bool:
	var d = JSON.parse_string(FileAccess.get_file_as_string(from)) if FileAccess.file_exists(from) else null
	return d is Dictionary and d.get("over", false)

func load_game(from: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(from):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(from))
	if data == null or not int(data.get("v", 0)) in [1, 2]:
		return false
	GameData.roster = int(data.get("roster", 1))
	GameData.variant = data.get("variant", "")
	GameData.mods = data.get("mods", [])
	GameData.load_era(data.get("era", GameData.DEFAULT_ERA))
	GameData.era["name"] = data.get("era_name", GameData.era["name"])
	for def in data.get("extra_factions", []):
		GameData.add_faction(def)
	era_id = GameData.era_id
	era_end = data.get("era_end", "")
	heir_n = int(data.get("heir_n", 0))
	mode = data.get("mode", "nation"); lead = data.get("lead", ""); hero = data.get("hero", "")
	over_reason = data.get("over_reason", "")
	start_t = int(data.get("start_t", 0)); hero_ap = int(data.get("hero_ap", HERO_AP)); meet_ap = int(data.get("meet_ap", Bonds.MEET_AP)); best_prestige = int(data.get("best_prestige", 0))
	recall = data.get("recall", {}); recall_t = int(data.get("recall_t", 0))
	plot = data.get("plot", {}); plot_t = int(data.get("plot_t", 0)); scheme_t = int(data.get("scheme_t", -1))
	steward_keep = int(data.get("steward_keep", Steward.KEEP)); steward_news.clear(); travel_news.clear()
	for c in data.get("custom_clans", []):
		if c.get("custom", false) or not GameData.clans.has(c["id"]):
			GameData.clans[c["id"]] = c
	start_year = int(data.get("start_year", GameData.era["start_year"]))
	t = int(data["t"]); player = data["player"]; facs = data["facs"]; cities = data["cities"]
	people = data["people"]; rel = data["rel"]; ally = data["ally"]; lords = data.get("lords", {}); log_lines = data["log"]
	trail = data.get("trail", []); trail_who = data.get("trail_who", {})
	chron = data["chron"]; over = data["over"]; unified = data["unified"]; fired = data["fired"]
	outcomes = data.get("outcomes", {}); phases = data.get("phases", [])
	facts = data.get("facts", {}); feats = data.get("feats", {}); houses = data.get("houses", {}); fixity = data.get("fixity", "silrok")
	for n in facts:
		facts[n] = int(facts[n])
	for ph in phases:
		for k in ["army", "max", "waves", "train"]:
			ph[k] = int(ph[k])
	diff = data.get("diff", {}); diff_low = data.get("diff_low", {})
	woes = data.get("woes", []); big_woe = data.get("big_woe", {})
	dip = Pacts.fresh().merged(data.get("dip", {}), true)
	trade = Trade.fresh().merged(data.get("trade", {}), true)
	intel = data.get("intel", {})
	prowl = Prowl.fresh().merged(data.get("prowl", {}), true)
	tech = Tech.fresh().merged(data.get("tech", {}), true)   # 옛 저장이면 비어 있다. 아래에서 채운다
	affairs = Affairs.load_state(data.get("affairs", {}))
	peril = Peril.load_state(data.get("peril", {}))
	goals = Goals.load_state(data.get("goals", {}))
	trial = data.get("trial", {}); vows = data.get("vows", {})
	guide = data.get("guide", {})
	for k in ["step", "t0"]:
		if guide.has(k):
			guide[k] = int(guide[k])
	stories.clear()
	births.clear()
	_add_new_cities()
	_add_new_people()
	_fix_ints()
	if tech["f"] == "":
		Tech.settle(self)
	if goals["f"] == "":
		Goals.settle(self)
	pending_choices.clear(); reports.clear(); dip_used = data.get("dip_used", false)
	Posting.seen(self)
	Crown.seen(self)
	if vows.get("no_load", false):
		if not data.get("left", false):
			Trials.break_vow(self, "no_load")
		save_game()      # 메뉴에서 남긴 저장도 한 번만 이어 할 수 있다
	changed.emit()
	return true

## 일본 열도의 새 성은 열도 안에서 가장 가까운 옛 성(old)의 주인을 따른다. 바다 건너 부산이 더 가까워도, 플레이어가 일본을 이미 차지했어도 어긋나지 않게.
## 열도의 성이 아니거나 견줄 옛 성이 없으면 "".
func _island_owner(c: Dictionary, old: Array) -> String:
	if c.get("region", "") != "japan":
		return ""
	var best := ""
	var gap := INF
	for o in GameData.map["cities"]:
		if o.get("region", "") == "japan" and o["id"] in old:
			var d: float = GameData.city_pos[c["id"]].distance_squared_to(GameData.city_pos[o["id"]])
			if d < gap:
				gap = d
				best = cities[o["id"]]["f"]
	return best

## 저장한 뒤에 지도에 더해진 성은 가장 가까운 저장된 성의 주인에게 준다. 이게 없으면 옛 저장이 이웃 성을 찾다 멈춘다.
## 바깥 세력(external)의 성은 본디 주인이, 그 주인도 저장에 없던 세력이면 뒤를 잇는 세력(heir)이 갖는다 (예: 서위의 장안은 북제나 당에게).
func _add_new_cities() -> void:
	var born := []   # 저장에 없던 세력. 뒤를 잇는 세력이 없거나 이미 망했으면 이 판에 새로 나타난다
	for def in GameData.factions:
		if not facs.has(def["id"]):
			_add_fac(def)
			facs[def["id"]]["alive"] = false
			born.append(def["id"])
	var saved: Array = cities.keys()
	for c in GameData.map["cities"]:
		if cities.has(c["id"]):
			continue
		var island := _island_owner(c, saved)
		var pos: Vector2 = GameData.city_pos[c["id"]]
		var near: String = saved[0]
		for id in saved:
			if GameData.city_pos.has(id) and pos.distance_squared_to(GameData.city_pos[id]) < pos.distance_squared_to(GameData.city_pos.get(near, Vector2.INF)):
				near = id
		cities[c["id"]] = _city(c)
		var own: String = cities[c["id"]]["f"]
		var def: Dictionary = GameData.faction_def(own)
		var heir: String = def.get("heir", "")
		if not def.get("external", false):
			own = cities[near]["f"]
		elif own in born and heir != "" and facs[heir]["alive"]:
			own = heir
		elif not own in born and not facs[own]["alive"]:
			own = cities[near]["f"]
		cities[c["id"]]["f"] = island if island != "" and not own in born else own
	for f in born:
		if not cities_of(f).is_empty():
			facs[f]["alive"] = true
			for p in GameData.people:
				if p["faction"] == f and not people.has(p["id"]) and int(p["appear"]) <= year() and int(p["death"]) > year():
					people[p["id"]] = _person(p)
					people[p["id"]]["st"] = "act"
			succeed(f)

## 저장한 뒤에 명단에 더해진 바깥 나라 사람(일본·송·거란 등)은 하던 판에도 나온다. 이미 죽었을 사람은 빼고, 아직 때가 아닌 사람은 제 해를 기다린다.
## 우리 쪽 나라는 이 판에서 이미 다른 길을 갔을 수 있어 그대로 둔다. 군주는 바꾸지 않는다.
func _add_new_people() -> void:
	for p in GameData.people:
		var f: String = p["faction"]
		if people.has(p["id"]) or not GameData.faction_def(f).get("external", false) or int(p["death"]) <= year():
			continue
		var g := _person(p)
		people[g["id"]] = g
		if g["a"] > year():
			g["st"] = "wait"
		elif facs[f]["alive"]:
			g["st"] = "act"
			g["c"] = g["home"] if cities[g["home"]]["f"] == f else capital(f)
		else:
			g["st"] = "free"

## JSON은 숫자를 실수로 읽으므로 정수 필드를 되돌린다.
func _fix_ints() -> void:
	for c in cities.values():
		for k in ["pop", "agri", "comm", "def", "tr", "train", "loy", "used"]:
			c[k] = int(c[k])
		for k in ["shut", "sick_t"]:
			if c.has(k):
				c[k] = int(c[k])
		for k in c.get("works", {}):
			c["works"][k] = int(c["works"][k])
	for w in woes:
		for k in ["at", "spread", "left", "soft"]:
			w[k] = int(w[k])
	for d in [diff_low, big_woe]:
		for k in d:
			d[k] = int(d[k])
	prowl["t"] = int(prowl["t"])
	for x in intel.values() + prowl["eyes"].values():
		for k in ["until", "tried"]:
			if x.has(k):
				x[k] = int(x[k])
	for F in facs.values():
		F["gold"] = int(F["gold"]); F["food"] = int(F["food"])
	for g in people.values():
		g["s"] = g["s"].map(func(v): return int(v))
		for k in ["a", "d", "loy", "off", "gold", "fame", "merit", "infl", "hon", "child_t", "met_t", "gift_t", "probed_t", "grudge_t", "left_t", "pet_t", "pet_n", "war_t", "policy_y", "wed_y", "born_y", "spy_t", "held_t"]:
			if g.has(k):
				g[k] = int(g[k])
		for o in g.get("bond", {}):
			g["bond"][o] = int(g["bond"][o])
	for k in rel:
		rel[k] = int(rel[k])
