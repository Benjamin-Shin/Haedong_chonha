extends SceneTree
## 시대 시나리오 테스트: 남북국시대 시작, 강제 사건, 시대 넘기기(판도 잇기), 저장·불러오기.
## 실행: godot --headless --path . --script res://tests/era_test.gd -- 80

var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _play(Game, turns: int) -> void:
	for i in turns:
		if Game.over:
			break
		Game.auto_develop()
		Game.end_turn()
		for fk in Game.pending_choices.duplicate():
			Game.resolve_fork(fk, 0)

func _initialize() -> void:
	var turns = 80
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		turns = int(args[0])
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")

	# 1. 시대 목록과 시대 팩: 준비된 시대는 모두 읽혀야 하고, 인물의 고향·세력·가문이 맞아야 한다
	for e in GameData.eras:
		if e["status"] != "ready":
			continue
		GameData.load_era(e["id"])
		var fids = GameData.faction_ids()
		for p in GameData.people:
			_check(GameData.adj.has(p["home"]), "%s: %s의 고향 %s 없음" % [e["id"], p["id"], p["home"]])
			_check(p["faction"] in fids, "%s: %s의 세력 %s 없음" % [e["id"], p["id"], p["faction"]])
			_check(p["clan"] == null or GameData.clans.has(p["clan"]), "%s: %s의 가문 %s 없음" % [e["id"], p["id"], str(p["clan"])])
		for id in GameData.map["peninsula"]:
			_check(GameData.adj.has(id), "%s: 통일 대상 %s 없음" % [e["id"], id])
		for ev in GameData.forced_events:
			var sc: String = ev.get("script", "")
			if sc != "" and ev["type"] == "special_phase":
				for suf in ["_start", "_none", "_end"]:
					_check(GameData.scripts.has(sc + suf), "%s: 스크립트 없음 %s" % [e["id"], sc + suf])
			elif sc != "":
				_check(GameData.scripts.has(sc), "%s: 스크립트 없음 %s" % [e["id"], sc])
		# 성씨 목록: 이 시대에 쓰는 성씨의 가문 id가 시대 팩에 있어야 하고, 한반도의 고를 수 있는 세력은 성씨 후보가 있어야 한다
		for s in GameData.surnames:
			var cid = s.get("clans", {}).get(e["id"], "")
			if cid != "":
				_check(GameData.clans.has(cid), "%s: 성씨 %s의 가문 %s 없음" % [e["id"], s["id"], cid])
		for f in GameData.factions.filter(func(x): return x["playable"] and x["id"] in ["goguryeo", "baekje", "silla", "gaya", "balhae"]):
			_check(GameData.surnames_for(f["id"]).size() > 0, "%s: %s의 성씨 후보 없음" % [e["id"], f["id"]])
		print("%s: 세력 %d, 성 %d, 인물 %d, 분기점 %d, 사건 %d" % [e["name"], fids.size(), GameData.map["cities"].size(),
			GameData.people.size(), GameData.forks["forks"].size(), GameData.forced_events.size()])

	# 2. 남북국시대 새 게임: 고를 수 있는 세력마다 N턴
	GameData.load_era("north_south")
	for f in GameData.factions.filter(func(x): return x["playable"]):
		Game.new_game(f["id"], "north_south")
		_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro", "남북국 시작 스크립트 없음")
		_check(Game.ruler_name("silla") == "효소왕" and Game.ruler_name("balhae") == "대조영", "시작 군주가 다름")
		_play(Game, turns)
		var alive = GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"])
		print("남북국 %s: %s, 도시 %d, 생존 %s, 연표 %d줄" % [f["name"], Game.date_str(), Game.cities_of(f["id"]).size(), ",".join(alive), Game.chron.size()])

	# 3. 후삼국: 민심이 낮으면 892년 이후 견훤, 901년 이후 궁예가 일어나고 918년 고려가 선다
	Game.new_game("balhae", "north_south")
	for c in Game.cities_of("silla"):
		c["loy"] = 20
	Game.t = (901 - Game.start_year) * 4 - 1
	# 시간을 건너뛰므로, 생애 사건이 남겼을 사실(견훤이 일어남·왕건 추대·신라 귀순 결정)을 미리 놓는다
	for n in ["gh_rise", "wg_coup", "kb_submit"]:
		Game.facts[n] = 900
	Game.stories.clear()
	Game.end_turn()
	_check(Game.facs["hubaekje"]["alive"], "후백제가 서지 않음")
	_check(Game.facs["taebong"]["alive"], "후고구려가 서지 않음")
	print("후삼국: 후백제 %s(%s), 후고구려 %s(%s)" % [Game.cities[Game.facs["hubaekje"]["cap"]]["name"] if Game.facs["hubaekje"]["alive"] else "-",
		Game.ruler_name("hubaekje"), Game.cities[Game.facs["taebong"]["cap"]]["name"] if Game.facs["taebong"]["alive"] else "-", Game.ruler_name("taebong")])
	Game.t = (918 - Game.start_year) * 4 + 1
	Game.end_turn()
	_check(Game.fname("taebong") == "고려" and Game.ruler_name("taebong") == "왕건", "918년 고려가 서지 않음: %s %s" % [Game.fname("taebong"), Game.ruler_name("taebong")])
	# 925년 거란의 발해 원정
	Game.t = (925 - Game.start_year) * 4 + 2
	Game.stories.clear()
	Game.end_turn()
	_check(not Game.phases.is_empty() or Game.outcomes.has("khitan_926"), "925년 거란 원정이 시작되지 않음")
	for i in 6:
		Game.end_turn()
	print("거란 원정 결과: %s" % Game.outcomes.get("khitan_926", "?"))
	for st in Game.stories:
		for l in st["lines"]:
			_check(not "{" in l["text"], "자리표시가 남음: " + l["text"])
	if Game.over:
		# 원정으로 발해(플레이어)가 무너졌으면 남은 사건을 보려고 자리만 옮긴다
		Game.over = false
		Game.player = "wa"
	# 935년 신라 귀순 (신라가 플레이어가 아니고 고려가 있으면)
	Game.t = (935 - Game.start_year) * 4 + 2
	var goryeo_alive: bool = Game.facs["taebong"]["alive"]
	Game.end_turn()
	if Game.fname("taebong") == "고려" and goryeo_alive and Game.facs["taebong"]["alive"]:
		_check(not Game.facs["silla"]["alive"], "935년 신라가 고려에 귀순하지 않음")
	if Game.over:
		# 발해(플레이어)가 그 사이 무너졌으면 시대 끝을 보려고 자리만 옮긴다
		Game.over = false
		Game.player = "wa"
	# 936년: 시대가 저문다
	Game.t = (936 - Game.start_year) * 4 - 1
	Game.end_turn()
	_check(Game.era_end != "", "936년에 시대가 끝나지 않음")
	_check(Game.can_advance() or not Game.facs[Game.player]["alive"], "936년에 고려 시대로 넘어갈 수 없음")

	# 4. 시대 넘기기: 고구려가 통일한 사국시대 → 남북국시대 (발해는 서지 않고 대조영은 고구려 장수)
	Game.new_game("goguryeo")
	for id in GameData.map["peninsula"]:
		Game.cities[id]["f"] = "goguryeo"
	for f in ["baekje", "silla", "gaya"]:
		Game.check_dead(f, "goguryeo")
	Game.check_unify()
	_check(Game.era_end == "unified" and Game.can_advance(), "고구려 통일 뒤 다음 시대로 넘어갈 수 없음")
	Game.t = (690 - Game.start_year) * 4
	Game.advance_era()
	_check(Game.era_id == "north_south", "시대가 넘어가지 않음")
	_check(Game.player == "goguryeo" and Game.facs["goguryeo"]["alive"], "고구려가 이어지지 않음")
	_check(not Game.facs["balhae"]["alive"], "고구려가 살아 있는데 발해가 섰음")
	_check(Game.facs["goguryeo"]["ruler"] != "", "고구려 군주가 없음")
	_check(Game.people["g15"]["f"] == "goguryeo", "대조영이 고구려를 섬기지 않음: " + Game.people["g15"]["f"])
	_check(Game.people["s102"]["f"] == "goguryeo", "신라 땅에서 태어날 성덕왕이 고구려 사람이 되지 않음")
	_check(Game.cities_of("goguryeo").size() >= 25, "고구려의 성이 너무 적음: %d" % Game.cities_of("goguryeo").size())
	_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro_carry", "이어하기 스크립트 없음")
	print("이어하기(고구려 통일): %s, 고구려 %d성, 군주 %s, 연표 %d줄" % [Game.date_str(), Game.cities_of("goguryeo").size(), Game.ruler_name("goguryeo"), Game.chron.size()])
	_play(Game, 20)
	# 저장·불러오기: 이어 온 세력(고구려)의 정의도 함께
	var before: int = Game.t
	_check(Game.save_game() and Game.load_game() and Game.t == before and Game.era_id == "north_south", "남북국 저장/불러오기 실패")
	_check(not GameData.faction_def("goguryeo").is_empty(), "불러온 뒤 고구려 세력 정의가 없음")
	_play(Game, 4)

	# 5. 시대 넘기기: 실제 역사에 가까운 판도 (신라 플레이, 고구려 멸망, 발해 건국) → 700년에 넘어감
	Game.new_game("silla")
	for c in Game.cities_of("goguryeo"):
		c["f"] = "china"
	for c in Game.cities_of("baekje") + Game.cities_of("gaya"):
		c["f"] = "silla"
	for f in ["goguryeo", "baekje", "gaya"]:
		Game.check_dead(f, "silla")
	Game.t = (699 - Game.start_year) * 4 + 3
	Game.end_turn()
	_check(Game.facs["balhae"]["alive"], "사국시대에 발해가 서지 않음")
	_check(Game.era_end != "", "700년에 사국시대가 끝나지 않음")
	Game.advance_era()
	_check(Game.facs["silla"]["alive"] and Game.facs["balhae"]["alive"], "신라·발해가 이어지지 않음")
	_check(Game.facs["khitan"]["alive"], "돌궐 자리를 거란이 잇지 않음")
	print("이어하기(신라): %s, 신라 %d성, 발해 %d성, 당 %d성" % [Game.date_str(), Game.cities_of("silla").size(), Game.cities_of("balhae").size(), Game.cities_of("china").size()])
	_play(Game, 12)

	# 6. 대물림: 사국시대 고구려로 100년. 가문 인물이 죽으면 가상 후손이 잇고, 족보가 이어지며, 고구려 고씨 왕실이 끊기지 않는다
	Game.new_game("goguryeo")
	_play(Game, 400)
	var fic: Array = Game.people.values().filter(func(g): return g.get("fic", false))
	_check(fic.size() > 20, "가상 후손이 너무 적음: %d" % fic.size())
	for g in fic:
		_check(Game.people.has(g["father"]) and Game.people[g["father"]]["clan"] == g["clan"], "후손의 아버지·가문이 맞지 않음: " + g["id"])
	var tree: Array = Game.family_tree("goguryeo_go")
	var deepest = 0
	for row in tree:
		deepest = maxi(deepest, row[1])
	print("대물림: %s, 가상 후손 %d명, 고구려 고씨 족보 %d명 %d대, 고구려 군주 %s" % [Game.date_str(), fic.size(), tree.size(), deepest + 1,
		Game.ruler_name("goguryeo") if Game.facs["goguryeo"]["alive"] else "(멸망)"])
	if Game.facs["goguryeo"]["alive"]:
		_check(Game.people[Game.facs["goguryeo"]["ruler"]]["clan"] == "goguryeo_go", "고구려 왕위가 고씨에게서 벗어남")
	_check(Game.save_game() and Game.load_game() and Game.people.has(fic[0]["id"]), "가상 후손 저장/불러오기 실패")

	# 7. 가문 모드: 주인공이 계절마다 개인 행동을 하며 오래 살아남기
	for spec in [["silla", "north_south", "silla_kim", "s102", ""], ["silla", "north_south", "", "", "merchant"],
			["balhae", "north_south", "", "", "slave"], ["goguryeo", "", "yeon", "g24", ""], ["silla", "north_south", "", "", "commoner"]]:
		Game.new_game(spec[0], spec[1])
		var hid: String = spec[3]
		var clan: String = spec[2]
		if spec[4] != "":
			hid = Game.found_clan("장", spec[4], Game.cities_of(spec[0])[0]["id"])
			clan = Game.people[hid]["clan"]
		Game.start_clan(clan, hid)
		var roles = {}
		for i in 600:
			if Game.over:
				break
			var guard = 0
			while Game.hero_ap > 0 and guard < 4:
				guard += 1
				var acts: Array = Game.hero_actions().filter(func(a): return a[3] and a[0] != "leave" and a[0] != "usurp")
				if acts.is_empty():
					break
				Game.hero_act(acts.pick_random()[0])
				Game.follow_line()
			if Game.people.has(Game.hero):
				roles[Game.role(Game.people[Game.hero])] = true
			for c in Game.controlled_cities():
				pass
			Game.auto_develop()
			Game.end_turn()
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
		_check(Game.over or Game.line_head() != "", "가문 모드: 주인공이 없음")
		print("가문 모드 %s: %s, %s, 이어 온 해 %d, 위세 %d(최고 %d), 거친 신분 %s%s" % [GameData.clans.get(clan, {}).get("name", clan), Game.date_str(), Game.mode_label(),
			Game.survived_years(), Game.prestige(clan), Game.best_prestige, ",".join(roles.keys()), " · 대가 끊김" if Game.over_reason == "line" else ""])
	_check(Game.save_game() and Game.load_game() and Game.mode == "clan" and GameData.clans.has(Game.lead), "가문 모드 저장/불러오기 실패")
	# 가문 모드로 시대 넘기기: 주인공과 가문이 남북국시대로 이어진다
	Game.new_game("silla")
	Game.start_clan("silla_kim", Game.facs["silla"]["ruler"])
	Game.t = (699 - Game.start_year) * 4 + 3
	Game.end_turn()
	var cl_before: String = Game.lead
	_check(Game.can_advance() and Game.advance_era(), "가문 모드: 시대를 넘기지 못함")
	_check(Game.mode == "clan" and Game.lead == cl_before and Game.line_head() != "", "가문 모드: 시대를 넘기며 가문·주인공이 끊김")
	print("가문 모드 시대 넘기기: %s, %s" % [Game.date_str(), Game.mode_label()])
	# 나라가 망해도 가문은 다른 나라에서 이어진다
	Game.new_game("baekje")
	Game.start_clan("buyeo", "b01")
	for c in Game.cities_of("baekje"):
		c["f"] = "silla"
	Game.check_dead("baekje", "silla")
	_check(not Game.over and Game.player != "baekje", "가문 모드: 나라가 망했는데 이어지지 않음 (%s, %s)" % [Game.player, Game.over_reason])
	# 찬탈: 영향력이 크면 왕위를 노릴 수 있고, 결과는 성공(왕) 또는 처형(뒤를 잇는 사람)
	Game.new_game("goguryeo")
	Game.start_clan("yeon", "g24")
	var yg: Dictionary = Game.pv(Game.people["g24"])
	yg["off"] = 4; yg["infl"] = 95
	_check(Game.hero_actions().any(func(a): return a[0] == "usurp" and a[3]), "찬탈 행동이 없음")
	print("찬탈: " + Game.hero_act("usurp") + " → " + Game.mode_label())

	print("ERA_TEST " + ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
