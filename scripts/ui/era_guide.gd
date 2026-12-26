class_name EraGuide
extends Guide
## 옛 시대(사국~근대)의 길잡이와 도움말. 설명은 docs/guide.md.
## 글은 data/world/guide.json에 함께 두고, 시대마다 다른 이야기만 시대 팩의 guide.json {title, text, topic}이 채운다.
## 걸음은 시작할 때의 처지(kind)에 맞는 것만 남긴다. 도중에 처지가 바뀌면 r_ 귀띔이 새로 할 일을 알린다.

const FILE := "res://data/world/guide.json"
const LATE := 3               # 이만큼 계절을 넘겼으면 시키는 대로 하지 않았어도 걸음을 넘긴다
const RICH := 5000            # 나라 창고에 이만큼 쌓이면 쓰라고 알린다
const STORE_RICH := 800       # 성 창고
const HERO_JOBS := {"act_lord": ["duty"], "act_officer": ["duty"], "act_free": ["serve"], "act_merchant": ["trade"], "act_artisan": ["craft"],
	"act_commoner": ["enlist", "farm"], "act_servant": ["labor"], "act_slave": ["flee"], "wed": ["child"], "heir": ["child"], "usurp": ["usurp"],
	"r_officer": ["duty"], "r_free": ["serve"], "r_merchant": ["trade"], "r_commoner": ["enlist"], "rise_money": ["donate"]}

var _shown := ""              # 마지막으로 펼쳐 보인 걸음과 화면


func _init(main: Node) -> void:
	super(main, FILE, Game.guide)
	if not state.has("kind"):
		state["kind"] = kind()
		state["t0"] = Game.t
	var who: String = "free" if state["kind"] == "exile" else state["kind"]
	var affairs := func(x: Dictionary) -> bool: return not x.has("affairs") or x["affairs"] == Affairs.on(Game)
	steps = steps.filter(func(x): return (not x.has("for") or who in x["for"]) and affairs.call(x))
	topics = topics.filter(affairs)
	if Taster.on():
		steps = Taster.data()["steps"].duplicate(true)     # 한성을 치는 데 드는 것만 (docs/taster.md)
	var e := era_text()
	for x in steps + topics:
		if x["id"] == "era":
			x["title"] = e["title"]
			x["text"] = e["text"] if x.has("text") and x in steps else e["topic"]
	tips.push_front({"id": _era_tip(), "title": e["title"], "text": e["text"]})


static func era_text() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s/guide.json" % GameData.era_def(GameData.era_id)["dir"]))

static func _era_tip() -> String:
	return "era_" + GameData.era_id


## 지금 처지: nation(나라로 시작), king, lord(성주), officer, free(재야), 벼슬 없는 신분(cls). 포로처럼 할 일이 없으면 "".
static func kind() -> String:
	if Game.mode == "nation":
		return "nation"
	if Game.commands_nation():
		return "king"
	if not Game.people.has(Game.hero):
		return ""
	if not Game.controlled_cities().is_empty():
		return "lord"
	var g: Dictionary = Game.pv(Game.people[Game.hero])
	match g["st"]:
		"act": return "officer"
		"free": return "exile" if Peril.exiled(Game, g) else "free"
		"civ": return g["cls"]
	return ""


## 길잡이가 말하는 "이 성": 성주면 맡은 성, 아니면 도읍
static func home() -> String:
	if kind() == "lord":
		return Game.controlled_cities()[0]["id"]
	return Game.capital(Game.player)


func update() -> void:
	# 저장한 뒤 시대가 바뀌면 계절을 다시 센다
	state["t0"] = mini(state["t0"], Game.t)
	if Game.mode != "nation" and Game.hero_ap < Game.HERO_AP:
		state["acted"] = true
	if Game.meet_ap < Bonds.MEET_AP:
		state["met"] = true
	if Game.controlled_cities().any(func(c): return c["used"] > 0):
		state["cmd"] = true
	super()
	var cur := current()
	var now: String = "" if cur.is_empty() else "%s|%s" % [cur["id"], host.selected]
	if now != _shown:
		_shown = now
		if now != "":
			_reveal(cur["id"])


func step_read(id: String) -> bool:
	return not id in ["capital", "lord_city", "cmd", "end", "affair", "t_attack"] and not (id.begins_with("act_"))


func step_done(id: String) -> bool:
	var late: bool = Game.t > state["t0"] + LATE
	match id:
		"give":
			return Game.controlled_cities().any(func(c): return Steward.on(Game, c))
		"capital", "lord_city":
			return late or host.selected == home() or state.has("cmd")
		"cmd":
			return late or state.has("cmd") or Game.controlled_cities().is_empty()
		"t_attack":
			return late or Game.cities["hanseong"]["f"] == Game.player
		"meet":
			return state.has("met")
		"petition":
			return not Petition.eligible(Game) or Petition.left(Game) == 0
		"affair":
			return late or not Affairs.eligible(Game) or not Game.affairs["picks"].is_empty() or Game.affairs["cards"].is_empty()
		"end":
			return Game.t > state["t0"]
		"wed":
			return not Game.people.has(Game.hero) or Game.people[Game.hero].has("spouse")
	if id.begins_with("rise_"):
		return not kind() in _find(steps, id)["for"]   # 그 사이 처지가 바뀌었다
	return id.begins_with("act_") and (late or state.has("acted"))


func _on_next() -> void:
	if tip == "" and current().get("id", "") == "era":
		state["seen"][_era_tip()] = true   # 걸음에서 읽은 시대 이야기를 귀띔으로 또 보여 주지 않는다
	super()


func restart() -> void:
	state["kind"] = kind()
	state["t0"] = Game.t
	for k in ["acted", "met", "cmd"]:
		state.erase(k)
	super()
	host.rebuild_guide.call_deferred()   # 처지가 달라졌으면 걸음도 달라진다


func tip_urgent(id: String) -> bool:
	return id in ["food", "phase"] or id.begins_with("r_")


func tip_ready(id: String) -> bool:
	var rule: bool = Game.commands_nation()
	var ctl: Array = Game.controlled_cities()
	var g: Dictionary = Game.pv(Game.people[Game.hero]) if Game.people.has(Game.hero) else {}
	if Game.over:
		return false
	if id.begins_with("r_"):
		return id == "r_" + kind() and kind() != state["kind"]
	match id:
		"food":
			if ctl.is_empty():
				return false
			var troops: int = Game.total_troops(Game.player) if rule else ctl[0]["tr"]
			return Game.purse(ctl[0])["food"] < troops / Game.UPKEEP_DIV * 2 and Game.season() != 2
		"phase":
			return rule and Game.phases.any(func(p): return p["target"] == Game.player)
		"rich":
			return rule and Game.facs[Game.player]["gold"] >= RICH and Game.t >= state["t0"] + 4 \
				and ctl.any(func(c): return c["used"] < Game.max_act(c) and Steward.block(Game, c) == "" and not Steward.on(Game, c))
		"store":
			return kind() == "lord" and ctl[0].has("store") and ctl[0]["store"]["gold"] >= STORE_RICH
		"woe":
			return not _omen().is_empty()
		"trade":
			return rule and not Game.trade["routes"].is_empty()
		"tech":
			return rule and Game.t >= state["t0"] + 2 and Game.tech["now"] == "" and Game.facs[Game.player]["gold"] >= Tech.COST * 3 and not Tech.open(Game).is_empty()
		"loy":
			return _sad() != ""
		"hire":
			return _guest() != ""
		"heir":
			return not g.is_empty() and Game.mode != "nation" and not g.has("spouse") and Game.age(g) >= 30 \
				and not Game.people.values().any(func(o): return o["clan"] == Game.lead and o["id"] != Game.hero and o["st"] != "dead")
		"campaign":
			return Campaign.eligible(Game) and Campaign.wait(Game) == 0
		"party":
			return Game.mode != "nation" and not rule and Party.can_lead(Game)
		"usurp":
			return Game.hero_actions().any(func(a): return a[0] == "usurp" and a[3])
	return id == _era_tip() and Game.fired.has("_carried")


## 민심이 50 아래인 성 가운데 가장 낮은 곳. 맡긴 성은 성주가 돌보므로 뺀다.
func _sad() -> String:
	var bad: Array = Game.controlled_cities().filter(func(c): return c["loy"] < 50 and not Steward.on(Game, c))
	bad.sort_custom(func(a, b): return a["loy"] < b["loy"])
	return bad[0]["id"] if not bad.is_empty() else ""

## 플레이어가 다스리는 성에 보이는 재해의 조짐. 없으면 {}
func _omen() -> Dictionary:
	for c in Game.controlled_cities():
		var w := Woes.at_city(Game, c["id"])
		if w.get("st", "") == "omen":
			return {"w": w, "c": c["id"]}
	return {}

func _guest() -> String:
	for c in Game.controlled_cities():
		if not Game.free_in(c["id"]).is_empty():
			return c["id"]
	return ""


## 가리킬 것의 이름들. main.gd의 spots와 지도 위의 성("@성 id")
func _keys(id: String) -> Array:
	# 주인공이나 나라 화면에서 할 일인데 성을 보고 있으면 돌아가는 단추부터 가리킨다
	if host.selected != "" and (HERO_JOBS.has(id) or id in ["give", "rich", "r_king", "meet", "affair", "party", "petition", "campaign"]):
		return ["back"]
	if HERO_JOBS.has(id):
		# 여럿이면 지금 할 수 있는 첫 일
		var jobs: Array = HERO_JOBS[id].map(func(a): return "hero:" + a)
		var can: Array = jobs.filter(func(k): return host.spots.has(k) and not host.spots[k].disabled)
		return [can[0] if not can.is_empty() else jobs[0]]
	match id:
		"give", "rich", "r_king": return ["steward"]
		"capital", "lord_city", "r_lord": return ["@" + home()]
		"cmd": return ["cmd:comm", "cmd:train"] if host.selected == home() else ["@" + home()]
		"store": return ["@" + home()]
		"woe": return [] if _omen().is_empty() else (["cmd:craft"] if host.selected == _omen()["c"] else ["@" + _omen()["c"]])
		"loy": return ["cmd:relief"] if host.selected == _sad() else ["@" + _sad()]
		"hire": return ["cmd:hire"] if host.selected == _guest() else ["@" + _guest()]
		"t_attack": return ["@hanseong"] if host.mode == "attack" else (["cmd:attack"] if host.selected == home() else ["@" + home()])
		"meet", "party": return ["people"]
		"petition": return ["petition"]
		"affair": return ["affair:0"]
		"campaign": return ["campaign"]
		"end": return ["end"]
		"trade": return ["trade"]
		"tech": return ["tech"]
		"war": return ["dip"]
		"phase": return ["phase"]
		"free": return ["help"]
	return []


func marks(id: String) -> Array:
	var out: Array = []
	for k in _keys(id):
		if k.begins_with("@"):
			out.append(_city_mark(k.substr(1)))
			continue
		var w := alive(host.spots, k)
		if w == null or not w.is_visible_in_tree():
			continue
		var r := w.get_global_rect()
		if host.side_scroll.is_ancestor_of(w):
			# 굴려서 가려진 단추는 가리키지 않는다
			var view: Rect2 = host.side_scroll.get_global_rect()
			if not view.has_point(r.get_center()):
				continue
			r = r.intersection(view)
		out.append(r)
	return out


## 지도 위의 성. 화면 밖에 있으면 도읍으로 가는 ⌂ 단추를 가리킨다.
func _city_mark(cid: String) -> Rect2:
	if not GameData.city_pos.has(cid):
		return Rect2()
	var p: Vector2 = host.map_view.get_global_transform_with_canvas() * GameData.city_pos[cid]
	var map_area := Rect2(0, 58, size.x - host.PANEL_W, size.y - 58)
	if not map_area.has_point(p):
		return host.spots["home"].get_global_rect()
	return Rect2(p - Vector2(80, 80), Vector2(160, 140)).intersection(map_area)


## 가리킬 단추가 오른쪽 칸 아래에 묻혀 있으면 굴려서 보여 준다. 새로 그린 칸의 자리가 잡힐 때까지 기다린다.
func _reveal(id: String) -> void:
	for i in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	host.side_scroll.scroll_vertical = 0   # 앞 화면에서 굴린 자리에 머물지 않게
	for k in _keys(id):
		var w := alive(host.spots, k)
		if w != null and host.side_scroll.is_ancestor_of(w):
			host.side_scroll.ensure_control_visible(w)


func values() -> Dictionary:
	var g: Dictionary = Game.pv(Game.people[Game.hero]) if Game.people.has(Game.hero) else {}
	var h := home()
	var omen := _omen()
	var cname := func(id: String) -> String: return Game.cities[id]["name"] if Game.cities.has(id) else ""
	return {"nation": Game.fname(Game.player), "goal": GameData.era.get("goal_text", ""), "end": int(GameData.era["end_year"]),
		"hero": g.get("name", ""), "role": Game.role(g) if not g.is_empty() else "", "city": cname.call(h),
		"acts": Game.max_act(Game.cities[h]) if Game.cities.has(h) else 1, "sad": cname.call(_sad()), "guest": cname.call(_guest()),
		"duty": "출전·순찰" if not g.is_empty() and Offices.track(g) == "mil" else "정무 보좌",
		"travel": Travel.step(Game, Game.player), "tech_cost": Tech.COST, "tech_late": Tech.LATE,
		"woe": "" if omen.is_empty() else Woes.label(omen["w"]), "woe_city": "" if omen.is_empty() else cname.call(omen["c"]),
		"people_more": "" if kind() == "lord" else "\n도읍처럼 장수가 셋 넘게 모인 성에서 [b]관리 이동[/b]으로 나누어 보내도 좋습니다.",
		"hero_ap": Game.HERO_AP, "meet_ap": Bonds.MEET_AP, "learn": Bonds.LEARN_BOND, "recommend": Bonds.RECOMMEND_BOND, "join": Party.JOIN_BOND,
		"up1": Game.MERIT_UP[1], "up2": Game.MERIT_UP[2], "up3": Game.MERIT_UP[3], "probe": Court.PROBE_COST, "seek": Talent.SEEK_COST, "spy": Spy.COST, "spy_last": Spy.LAST, "spy_held": Spy.HELD, "petition": Petition.COST,
		"war_yes": Campaign.WAIT_YES, "war_no": Campaign.WAIT_NO, "turns": Skirmish.TURNS, "sea_turns": Naval.SEA_TURNS, "flow_turns": Naval.FLOW_TURNS,
		"plans": ", ".join(Steward.PLANS.values().map(func(p): return p["name"]))}
