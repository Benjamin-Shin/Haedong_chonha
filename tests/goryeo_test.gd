extends SceneTree
## 고려 시대 팩 테스트: 데이터 짜임, 고정도별로 936~1392년을 흘려보내 역사의 큰 줄기가 서는지,
## 인물의 일생 시작점마다 주인공이 역사대로 / 비틀기로 살아 보는지, 남북국시대에서 고려로 넘어가는지.
## 실행: godot --headless --path . --script res://tests/goryeo_test.gd -- 2   (고정도마다 돌릴 판 수. 0이면 흘려보내기·시작점을 건너뛴다)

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
	GameData.load_era("goryeo")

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
	for ev in GameData.life_events:
		_check(ev["person"] in ids, "%s: 인물 %s 없음" % [ev["id"], ev["person"]])
		for n in ev["requires"].get("facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for ev in GameData.forced_events + GameData.forks["forks"]:
		for n in ev.get("requires_facts", []) + ev.get("blocked_by_facts", []) + ev.get("requires", {}).get("facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for sc in GameData.life_scenarios:
		_check(sc["person"] in ids and GameData.clans.has(sc["clan"]), "시작점 %s 잘못됨" % sc["title"])
	var kings = GameData.people.filter(func(p): return p["clan"] == "kaesong_wang" and p["royal"])
	_check(kings.size() >= 34, "고려 왕이 모자람: %d" % kings.size())

	# 2. 새 게임: 936년 고려와 왕건
	Game.new_game("goryeo", "goryeo")
	_check(Game.ruler_name("goryeo") == "왕건", "시작 군주가 왕건이 아님: " + Game.ruler_name("goryeo"))
	_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro", "고려 시작 스크립트 없음")
	_check(Game.unified == "", "시작하자마자 통일됨")

	# 3. 고정도별로 936~1392년을 컴퓨터끼리 흘려보낸다
	for fx in (["silrok", "yeonui"] if runs > 0 else []):
		var tally := {}
		var t0 = Time.get_ticks_msec()
		for r in runs:
			Game.new_game("goryeo", "goryeo")
			Game.fixity = fx
			var rulers := {}
			var marks := {}
			while Game.year() < 1393 and not Game.over:
				Game.skip_to(Game.year() + 1)
				var rn: String = Game.ruler_name("goryeo") if Game.facs["goryeo"]["alive"] else "-"
				rulers[rn] = true
				for y in [1020, 1130, 1240, 1300, 1360]:
					if Game.year() == y:
						marks[y] = "%s(%d성)" % [Game.fname("goryeo"), Game.cities_of("goryeo").size()] if Game.facs["goryeo"]["alive"] else "멸망"
			for ev in GameData.life_events:
				var k = "역사" if Game.facts.has("fork:%s:history" % ev["id"]) else ("비틀기" if Game.facts.has("fork:%s:alt" % ev["id"]) else "사라짐")
				if not tally.has(ev["id"]):
					tally[ev["id"]] = {"역사": 0, "비틀기": 0, "사라짐": 0}
				tally[ev["id"]][k] += 1
			var alive = GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"]).map(func(x): return Game.fname(x))
			var oc = []
			for k in ["khitan_1010", "khitan_1018", "mongol_1231", "mongol_1235", "mongol_1253"]:
				oc.append("%s=%s" % [k, Game.outcomes.get(k, "-")])
			print("[%s %d] %s · 고려→%s · 왕 %d명 · 살아남은 나라: %s" % [fx, r + 1, Game.date_str(), Game.fname("goryeo"), rulers.size(), ", ".join(alive)])
			print("    원정: ", ", ".join(oc))
			print("    판도: ", marks)
			var own := {}
			for c in Game.cities.values():
				own[Game.fname(c["f"])] = own.get(Game.fname(c["f"]), 0) + 1
			print("    끝 판도: ", own)
			_check(Game.facs["goryeo"]["alive"], "%s: 고려가 무너짐" % fx)
			_check(not Game.facs["khitan"]["alive"], "%s: 요가 살아남음" % fx)
			if fx == "silrok":
				_check(Game.fname("goryeo") == "조선", "실록인데 조선이 서지 않음: " + Game.fname("goryeo"))
				_check(not Game.facs["jurchen"]["alive"], "실록인데 금이 살아남음")
				_check(Game.facs["ming"]["alive"], "실록인데 명이 서지 않음")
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
			Game.new_game("goryeo", "goryeo")
			Game.fixity = "silrok"
			Game.skip_to(int(sc["year"]))
			Game.start_clan(sc["clan"], sc["person"])
			var alive0 = Game._lives(sc["person"])
			var asked: Array = []
			while Game.year() <= mini(last + 1, 1392) and not Game.over:
				Game.end_turn()
				for fk in Game.pending_choices.duplicate():
					if fk.has("person"):
						asked.append("%s(%d)" % [fk["id"], fk["year"]])
						Game.resolve_fork(fk, pick)
					else:
						Game.resolve_fork(fk, 0)
			var lost = Game.chron.filter(func(c): return c["k"] == "lost").map(func(c): return c["t"].substr(7, 30))
			print("%s · %s · %s · 시작 때 %s · 물어본 갈림길: %s · 고려 %d성" % [sc["title"], "역사대로" if pick == 0 else "비틀기", Game.date_str(),
				"살아 있음" if alive0 else "이미 없음", ", ".join(asked), Game.cities_of("goryeo").size()])
			if not lost.is_empty():
				print("    사라진 역사: ", " / ".join(lost.slice(-3)))
			_check(not alive0 or not asked.is_empty() or Game.chron.any(func(c): return c["k"] == "lost"), "%s: 주인공에게 갈림길이 한 번도 오지 않았다" % sc["title"])

	# 5. 남북국시대에서 고려로 넘어가기: 고려(태봉)가 고려로, 왕건이 그대로 왕
	Game.new_game("silla", "north_south")
	Game.fixity = "silrok"
	Game.skip_to(936)
	Game.end_turn()
	if not Game.facs[Game.player]["alive"]:
		Game.player = "taebong"
	_check(Game.era_end != "" and Game.can_advance(), "936년에 고려 시대로 넘어갈 수 없음 (%s, %s)" % [Game.era_end, Game.player])
	var had_goryeo: bool = Game.facs["taebong"]["alive"]
	var wg_alive: bool = Game._lives("t02")
	Game.advance_era()
	_check(Game.era_id == "goryeo", "고려 시대로 넘어가지 않음")
	if had_goryeo:
		_check(Game.facs["goryeo"]["alive"] and Game.cities_of("goryeo").size() >= 10, "고려가 이어지지 않음: %d성" % Game.cities_of("goryeo").size())
		if wg_alive:
			_check(Game.ruler_name("goryeo") == "왕건", "왕건이 고려 왕으로 이어지지 않음: " + Game.ruler_name("goryeo"))
	print("이어하기(남북국→고려): %s, 플레이어 %s, 고려 %d성(왕 %s), 살아남은 나라: %s" % [Game.date_str(), Game.fname(Game.player), Game.cities_of("goryeo").size(),
		Game.ruler_name("goryeo") if Game.facs["goryeo"]["alive"] else "-", ", ".join(GameData.faction_ids().filter(func(x): return Game.facs[x]["alive"]).map(func(x): return Game.fname(x)))])
	_check(Game.stories.size() > 0 and Game.stories[0]["id"] == "intro_carry", "이어하기 스크립트 없음")
	var hb_before: bool = Game.facs.has("hubaekje") and Game.facs["hubaekje"]["alive"]
	Game.skip_to(937)
	if hb_before and Game.player != "hubaekje":
		_check(not Game.facs["hubaekje"]["alive"], "936년 일리천 싸움 뒤에도 후백제가 남음")
	print("936년 가을 뒤: 고려 %d성, 후백제 %s" % [Game.cities_of("goryeo").size(), "남음" if Game.facs.has("hubaekje") and Game.facs["hubaekje"]["alive"] else "없음"])
	Game.skip_to(1000)
	_check(Game.save_game() and Game.load_game() and Game.era_id == "goryeo", "고려 저장/불러오기 실패")
	print("GORYEO_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)
