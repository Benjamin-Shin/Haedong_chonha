extends SceneTree
## 헤드리스 스모크 테스트: 세력마다 새 게임을 시작해 N턴을 자동 진행한다.
## 실행: godot --headless --path . --script res://tests/smoke_test.gd -- 40

func _initialize() -> void:
	var turns = 40
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		turns = int(args[0])
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era()
	var failed = false
	for f in GameData.factions:
		if not f["playable"]:
			continue
		Game.new_game(f["id"])
		for i in turns:
			if Game.over:
				break
			Game.auto_develop()
			Game.end_turn()
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
		var alive = GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"])
		print("%s: %s, 도시 %d, 생존 세력 %s, 연표 %d줄" % [f["name"], Game.date_str(), Game.cities_of(f["id"]).size(), ",".join(alive), Game.chron.size()])
		if Game.cities.size() != 38:
			failed = true
	# 초상화: 등록된 그림은 파일·출처·라이선스가 모두 있어야 한다
	for e in GameData.portraits["entries"]:
		for k in ["person", "file", "source_url", "license"]:
			if str(e.get(k, "")) == "":
				print("초상화 출처 누락: ", e)
				failed = true
		if not ResourceLoader.exists(e.get("file", "")):
			print("초상화 파일 없음: ", e)
			failed = true
	# 발해 강제 생성: 고구려가 망하면 다음 봄에 발해가 선다
	Game.new_game("silla")
	for c in Game.cities_of("goguryeo"):
		c["f"] = "china"
	Game.check_dead("goguryeo")
	Game.t = (668 - Game.start_year) * 4 + 3
	Game.end_turn()
	if not Game.facs["balhae"]["alive"]:
		print("발해가 생성되지 않음")
		failed = true
	else:
		print("발해: %s, 군주 %s" % [Game.cities[Game.facs["balhae"]["cap"]]["name"], Game.ruler_name("balhae")])
	# 저장·불러오기 왕복
	var before: int = Game.t
	if not Game.save_game() or not Game.load_game() or Game.t != before:
		print("저장/불러오기 실패")
		failed = true
	print("SMOKE_TEST " + ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
