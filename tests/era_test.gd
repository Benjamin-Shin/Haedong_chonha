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
	# 935년 신라 귀순 (신라가 플레이어가 아니고 고려가 있으면)
	Game.t = (935 - Game.start_year) * 4 + 2
	Game.end_turn()
	if Game.fname("taebong") == "고려":
		_check(not Game.facs["silla"]["alive"], "935년 신라가 고려에 귀순하지 않음")
	# 936년: 시대가 저문다
	Game.t = (936 - Game.start_year) * 4 - 1
	Game.end_turn()
	_check(Game.era_end != "", "936년에 시대가 끝나지 않음")
	_check(not Game.can_advance(), "고려 시대는 아직 준비 전인데 넘어갈 수 있다고 함")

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

	print("ERA_TEST " + ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
