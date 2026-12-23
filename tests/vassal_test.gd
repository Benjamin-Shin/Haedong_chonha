extends SceneTree
## 속국·조공 시험: 외교로 속국 만들기, 조공, 원군, 독립, 저장, 시대 넘기기, 가상 시작 판도.
## 실행: godot --headless --path . --script res://tests/vassal_test.gd

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	var Ai = load("res://scripts/core/ai.gd")

	# 1. 기본 시작에는 속국이 없다
	GameData.variant = ""
	Game.new_game("silla")
	_check(Game.lords.is_empty() and not Game.facs.has("tsukushi_k"), "기본 시작에는 속국이 없다")
	_check(Game.vassal_block("china") != "", "본국이 지도 밖인 나라는 속국이 되지 않는다")

	# 2. 외교: 요구, 두 번 요구, 해방
	for c in Game.cities_of("silla"):
		c["tr"] = 60000
	var said := ""
	for i in 60:
		Game.dip_used = false
		said = Game.diplomacy("gaya", "vassal")
		if Game.lord_of("gaya") == "silla":
			break
	_check(Game.lord_of("gaya") == "silla", "가야가 신라의 속국이 된다: " + said)
	_check(Game.vassal_chance("silla", "gaya") < 0, "이미 속국인 나라에는 다시 요구하지 못한다")

	# 3. 조공: 속국에서 빠진 만큼 종주국에 들어온다
	var tb: Dictionary = Game.tribute_of("gaya")
	var g0 = [Game.facs["gaya"]["gold"], Game.facs["silla"]["gold"]]
	Game._vassals()
	_check(tb["gold"] > 0 and Game.facs["gaya"]["gold"] == g0[0] - tb["gold"] and Game.facs["silla"]["gold"] == g0[1] + tb["gold"], "조공 금 %d, 군량 %d" % [tb["gold"], tb["food"]])

	# 4. 원군: 백제가 가야를 치면 이웃한 신라 성이 돕고, 손실을 나눈다
	var tgt: Dictionary = Game.cities["daegaya"]
	var src: Dictionary = Game.cities["goryong"]
	Game.ally.clear()
	src["tr"] = 9000
	var aid: Array = Game.aid_for(tgt, "baekje")
	_check(aid.size() > 0 and aid.all(func(a): return a["f"] == "silla"), "신라 원군 %d명" % Game.aid_total(aid))
	var before = Game.total_troops("silla")
	var own: int = tgt["tr"]
	var res: Dictionary = Game.attack(src, tgt, "", 8000)
	_check(not res["win"] and tgt["tr"] <= own and Game.total_troops("silla") <= before and Game.total_troops("silla") >= before - Game.aid_total(aid), "원군과 함께 막고 손실을 나눈다")

	# 5. 저장과 불러오기
	Game.save_game()
	Game.lords.clear()
	Game.load_game()
	_check(Game.lord_of("gaya") == "silla", "저장해도 속국 관계가 남는다")

	# 6. 공격하면 끊긴다, 종주국이 약하면 독립한다
	Game.attack(Game.cities["sabeol"], tgt, "", 1000)
	_check(Game.lord_of("gaya") == "", "종주국이 치면 속국 관계가 끊긴다")
	Game.make_vassal("gaya", "silla")
	Game.lords["gaya"]["since"] = 540
	for c in Game.cities_of("silla"):
		c["tr"] = 100
	for i in 60:
		Game._vassals()
	_check(Game.lord_of("gaya") == "", "종주국이 약해지면 독립한다")

	# 7. 우리가 속국이 되었다가 독립
	Game.new_game("gaya")
	for i in 60:
		Game.dip_used = false
		Game.diplomacy("silla", "submit")
		if Game.lord_of("gaya") == "silla":
			break
	_check(Game.lord_of("gaya") == "silla", "가야를 맡아 신라를 섬긴다")
	Game.dip_used = false
	Game.diplomacy("silla", "independence")
	_check(Game.lord_of("gaya") == "", "독립을 선언한다")

	# 8. 시작 설정: 삼국이 일본을 조공국으로 삼다
	GameData.variant = "japan_tributary"
	Game.new_game("silla")
	_check(Game.lord_of("tsukushi_k") == "silla" and Game.lord_of("wa") == "baekje" and Game.lord_of("izumo_k") == "goguryeo", "일본의 세 세력이 삼국에 조공한다")
	var japan: Array = Game.cities.keys().filter(func(id): return Game.cities[id]["f"] in ["wa", "tsukushi_k", "izumo_k"])
	print("  신라 쪽 %d, 백제 쪽 %d, 고구려 쪽 %d" % ["tsukushi_k", "wa", "izumo_k"].map(func(f): return Game.cities_of(f).size()))
	_check(japan.all(func(id): return GameData.is_village(id)), "일본은 모두 군락이다")
	_check(Game.cities["emishi"]["f"] == "emishi" and Game.lord_of("emishi") == "", "에미시는 독립이다")
	_check(["wa", "tsukushi_k", "izumo_k"].all(func(f): return Game.facs[f]["ruler"] != ""), "세 세력 모두 우두머리가 있다")
	_check(Game.people.values().all(func(g): return g["st"] != "act" or Game.cities[g["c"]]["f"] == g["f"]), "남의 땅에 있는 사람이 없다")
	var v: Dictionary = Game.cities["tsukushi"]
	for i in 60:
		Game.facs["tsukushi_k"]["gold"] = 1000
		Game.cmd_dev(v, "def")
	_check(v["def"] == Game.VILLAGE_MAX["def"], "군락의 울타리는 %d까지" % v["def"])
	Game.save_game()
	GameData.variant = ""
	Game.new_game("silla")
	_check(Game.lords.is_empty() and Game.fname("wa") == "왜", "끄고 시작하면 조공국이 없다")
	Game.load_game()
	_check(GameData.variant == "japan_tributary" and Game.lord_of("wa") == "baekje", "켜고 시작한 판을 이어 한다")

	# 옛 "가상: 일본의 속국" 판도: 시작 설정에는 없지만 저장은 읽는다
	_check(GameData.era["variants"].filter(func(x): return x.has("option")).size() == 1, "시작 설정에는 하나만 나온다")
	GameData.variant = "japan_vassals"
	Game.new_game("silla")
	Game.save_game()
	GameData.variant = ""
	Game.load_game()
	_check(Game.fname("kibi_k") == "기비" and Game.lord_of("kibi_k") == "baekje", "옛 가상 시작의 저장을 읽는다")
	for i in 8:
		Game.end_turn()

	# 9. 켜고 시작한 판을 끝까지 돌리고 다음 시대로 넘긴다
	var kept := 0
	var yr := {}
	var runs := 3
	for r in runs:
		GameData.variant = "japan_tributary"
		Game.new_game("silla")
		for i in 596:
			if Game.facs["silla"]["alive"]:
				Ai.run(Game, "silla")
			Game.end_turn()
			Game.over = false
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
			Game.stories.clear()
			if Game.season() == 0 and Game.year() in [561, 581, 601, 651]:
				yr[Game.year()] = yr.get(Game.year(), 0) + Game.lords.keys().filter(func(v): return Game.lord_of(v) != "").size()
		kept += Game.lords.size()
	print("가상 시작 %d판: 해마다 남은 속국 수 합계 %s, 700년 %d" % [runs, yr, kept])
	Game.over = false
	Game.unified = ""
	if Game.facs["silla"]["alive"] and Game.can_advance():
		_check(Game.advance_era() and GameData.variant == "", "다음 시대로 넘어가면 판도 설정이 풀린다")
		for i in 40:
			Game.end_turn()
	GameData.variant = ""
	print("VASSAL_TEST %s" % ("OK" if bad == 0 else "실패 %d" % bad))
	quit(0 if bad == 0 else 1)
