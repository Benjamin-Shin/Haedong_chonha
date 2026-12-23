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
		if Game.cities.size() != GameData.map["cities"].size():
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
	# 사건 스크립트: 화자 id가 실제 인물인지, 원정마다 시작·없음·끝 스크립트가 있는지
	for id in GameData.scripts:
		for v in GameData.scripts[id]:
			for l in v["lines"]:
				var who: String = l.get("who", "narr")
				if who != "narr" and not who.begins_with("ruler:") and not Game.people.has(who):
					print("스크립트 화자 없음: ", id, " ", who)
					failed = true
	for ev in GameData.forced_events:
		var sc: String = ev.get("script", "")
		if sc != "" and ev["type"] == "special_phase":
			for suf in ["_start", "_none", "_end"]:
				if not GameData.scripts.has(sc + suf):
					print("원정 스크립트 없음: ", sc + suf)
					failed = true
		elif sc != "" and not GameData.scripts.has(sc):
			print("사건 스크립트 없음: ", sc)
			failed = true
	Game.new_game("goguryeo")
	if Game.stories.is_empty() or Game.stories[0]["id"] != "intro":
		print("시작 스크립트가 없음")
		failed = true
	# 612년 수 원정: 시작 → 계절마다 공격 → 결과와 설명 스크립트
	Game.t = (612 - Game.start_year) * 4 - 1
	Game.stories.clear()
	Game.end_turn()
	if Game.phases.is_empty():
		print("612년 원정이 시작되지 않음 (결과 %s)" % Game.outcomes.get("sui_campaign_612", "?"))
		failed = true
	else:
		print("원정 시작: %s, 원정군 %d" % [Game.phases[0]["name"], Game.phases[0]["army"]])
	for i in 6:
		Game.end_turn()
	var oc = Game.outcomes.get("sui_campaign_612", "")
	var ids = Game.stories.map(func(x): return x["id"])
	print("612 결과: %s, 스크립트 %s" % [oc, ",".join(ids)])
	if oc == "" or not "sui_612_start" in ids or not "sui_612_end" in ids:
		failed = true
	for st in Game.stories:
		for l in st["lines"]:
			if "{" in l["text"]:
				print("자리표시가 남음: ", l["text"])
				failed = true
	# 저장·불러오기 왕복
	var before: int = Game.t
	if not Game.save_game() or not Game.load_game() or Game.t != before:
		print("저장/불러오기 실패")
		failed = true
	print("SMOKE_TEST " + ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
