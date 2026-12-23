extends SceneTree
## 근대 팩 테스트: 데이터 짜임, 고정도별로 1897~1945년을 흘려보내 역사의 큰 줄기가 서는지,
## 인물의 일생 시작점마다 주인공이 역사대로 / 비틀기로 살아 보는지, 조선에서 근대로 넘어가는지.
## 실행: godot --headless --path . --script res://tests/modern_test.gd -- 2   (고정도마다 돌릴 판 수. 0이면 흘려보내기·시작점을 건너뛴다)

var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var runs = 2
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era("modern")

	# 1. 데이터: 사건의 인물·사실 이름, 시작 군주, 왕의 계보
	var ids = GameData.people.map(func(p): return p["id"])
	var made: Array = []
	for ev in GameData.life_events:
		for o in [ev["history"]] + ev["alts"]:
			made.append_array(o.get("facts", []))
			for e in o["effects"]:
				if e["type"] == "fact":
					made.append(e["name"])
	for fk in GameData.forks["forks"]:
		for o in [fk["history"]] + fk["alts"]:
			for e in o["effects"]:
				if e["type"] == "fact":
					made.append(e["name"])
	for ev in GameData.forced_events:
		for e in ev.get("effects", []):
			if e["type"] == "fact":
				made.append(e["name"])
	for ev in GameData.life_events:
		_check(ev["person"] in ids, "%s: 인물 %s 없음" % [ev["id"], ev["person"]])
		for n in ev["requires"].get("facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for ev in GameData.forced_events + GameData.forks["forks"]:
		for n in ev.get("requires_facts", []) + ev.get("blocked_by_facts", []) + ev.get("requires", {}).get("facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for sc in GameData.life_scenarios:
		_check(sc["person"] in ids and GameData.clans.has(sc["clan"]), "시작점 %s 잘못됨" % sc["title"])
	_check(GameData.people.size() >= 100, "인물이 모자람: %d" % GameData.people.size())

	# 2. 새 게임: 1897년 대한제국과 고종
	Game.new_game("joseon", "modern")
	_check(Game.ruler_name("joseon") == "이명복", "시작 군주가 고종이 아님: " + Game.ruler_name("joseon"))
	_check(Game.fname("joseon") == "대한제국", "시작 나라 이름이 대한제국이 아님")
	_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro", "근대 시작 스크립트 없음")
	_check(Game.unified == "", "시작하자마자 통일됨")

	# 3. 고정도별로 1897~1945년을 컴퓨터끼리 흘려보낸다
	for fx in (["silrok", "yeonui"] if runs > 0 else []):
		var tally := {}
		var t0 = Time.get_ticks_msec()
		for r in runs:
			Game.new_game("joseon", "modern")
			Game.fixity = fx
			var rulers := {}
			var marks := {}
			while Game.year() < 1946 and not Game.over:
				Game.skip_to(Game.year() + 1)
				var rn: String = Game.ruler_name("joseon") if Game.facs["joseon"]["alive"] else "-"
				rulers[rn] = true
				for y in [1904, 1910, 1920, 1932, 1940, 1945]:
					if Game.year() == y:
						marks[y] = "%s(%d성)" % [Game.fname("joseon"), Game.cities_of("joseon").size()] if Game.facs["joseon"]["alive"] else "멸망"
			for ev in GameData.life_events:
				var k = "역사" if Game.facts.has("fork:%s:history" % ev["id"]) else ("비틀기" if Game.facts.has("fork:%s:alt" % ev["id"]) else "사라짐")
				if not tally.has(ev["id"]):
					tally[ev["id"]] = {"역사": 0, "비틀기": 0, "사라짐": 0}
				tally[ev["id"]][k] += 1
			var alive = GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"]).map(func(x): return Game.fname(x))
			var oc = []
			for k in ["soviet_manchuria_1945"]:
				oc.append("%s=%s" % [k, Game.outcomes.get(k, "-")])
			print("[%s %d] %s · 조선→%s · 왕 %d명 · 살아남은 나라: %s" % [fx, r + 1, Game.date_str(), Game.fname("joseon"), rulers.size(), ", ".join(alive)])
			print("    원정: ", ", ".join(oc))
			print("    판도: ", marks)
			var own := {}
			for c in Game.cities.values():
				own[Game.fname(c["f"])] = own.get(Game.fname(c["f"]), 0) + 1
			print("    끝 판도: ", own)
			print("    사실: 병합 %s · 3·1 %s · 광복 %s · 나라 이름 %s · 중국 %s · 러시아 %s" % [Game.facts.has("annexed"), Game.facts.has("march_first"), Game.facts.has("liberation"),
				Game.fname("joseon"), Game.fname("jurchen"), Game.fname("russia")])
			if fx == "silrok":
				_check(Game.facs["joseon"]["alive"], "실록인데 독립군이 무너짐")
				_check(Game.facts.has("annexed") and Game.facts.has("liberation"), "실록인데 병합이나 광복이 없음")
				_check(Game.fname("joseon") == "대한민국 임시정부", "실록인데 임시정부가 서지 않음: " + Game.fname("joseon"))
				_check(Game.fname("jurchen") == "중화민국" and Game.fname("russia") == "소련", "실록인데 중화민국이나 소련이 서지 않음")
				_check(Game.cities_of("joseon").size() >= 30, "실록인데 광복 뒤 한반도가 돌아오지 않음: %d성" % Game.cities_of("joseon").size())
		print("── 고정도 %s: %d판, %.1f초/판" % [fx, runs, (Time.get_ticks_msec() - t0) / 1000.0 / runs])
		for id in tally:
			print("  %-10s 역사 %d · 비틀기 %d · 사라짐 %d" % [id, tally[id]["역사"], tally[id]["비틀기"], tally[id]["사라짐"]])

	# 4. 시작점마다 주인공으로 살아 본다: 늘 역사대로(0) / 늘 첫 비틀기(1). 주인공의 마지막 갈림길 이듬해까지.
	for sc in (GameData.life_scenarios if runs > 0 else []):
		var last = 0
		for ev in GameData.life_events:
			if ev["person"] == sc["person"]:
				last = maxi(last, int(ev["year"]))
		for pick in [0, 1]:
			Game.new_game("joseon", "modern")
			Game.fixity = "silrok"
			Game.skip_to(int(sc["year"]))
			Game.start_clan(sc["clan"], sc["person"])
			var alive0 = Game._lives(sc["person"])
			var asked: Array = []
			while Game.year() <= mini(last + 1, 1945) and not Game.over:
				Game.end_turn()
				for fk in Game.pending_choices.duplicate():
					if fk.has("person"):
						asked.append("%s(%d)" % [fk["id"], fk["year"]])
						Game.resolve_fork(fk, pick)
					else:
						Game.resolve_fork(fk, 0)
			var lost = Game.chron.filter(func(c): return c["k"] == "lost").map(func(c): return c["t"].substr(7, 30))
			print("%s · %s · %s · 시작 때 %s · 물어본 갈림길: %s · 대한 %d성" % [sc["title"], "역사대로" if pick == 0 else "비틀기", Game.date_str(),
				"살아 있음" if alive0 else "이미 없음", ", ".join(asked), Game.cities_of("joseon").size()])
			if not lost.is_empty():
				print("    사라진 역사: ", " / ".join(lost.slice(-3)))
			_check(not alive0 or not asked.is_empty() or Game.chron.any(func(c): return c["k"] == "lost"), "%s: 주인공에게 갈림길이 한 번도 오지 않았다" % sc["title"])

	# 5. 조선에서 근대로 넘어가기: 대한제국이 된 조선이 그대로 이어지고 고종이 황제
	Game.new_game("joseon", "joseon")
	Game.fixity = "silrok"
	Game.skip_to(1897)
	Game.end_turn()
	Game.player = "joseon"
	_check(Game.era_end != "" and Game.can_advance(), "1897년에 근대로 넘어갈 수 없음 (%s)" % Game.era_end)
	var had: bool = Game.facs["joseon"]["alive"]
	Game.advance_era()
	_check(Game.era_id == "modern", "근대로 넘어가지 않음")
	if had:
		_check(Game.facs["joseon"]["alive"] and Game.cities_of("joseon").size() >= 30, "대한제국이 이어지지 않음: %d성" % Game.cities_of("joseon").size())
	print("이어하기(조선→근대): %s, 플레이어 %s, 대한 %d성(군주 %s), 살아남은 나라: %s" % [Game.date_str(), Game.fname(Game.player), Game.cities_of("joseon").size(),
		Game.ruler_name("joseon") if Game.facs["joseon"]["alive"] else "-", ", ".join(GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"]).map(func(x): return Game.fname(x)))])
	_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro_carry", "이어하기 스크립트 없음")
	Game.skip_to(1906)
	print("1906년: 대한 %d성, 군주 %s" % [Game.cities_of("joseon").size(), Game.ruler_name("joseon") if Game.facs["joseon"]["alive"] else "-"])
	_check(Game.save_game() and Game.load_game() and Game.era_id == "modern", "근대 저장/불러오기 실패")
	print("MODERN_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)
