extends SceneTree
## 생애 사건(갈림길) 테스트: 고정도별로 역사를 흘려보내 사건이 어떻게 갈리는지 세고,
## 인물의 일생 시작점마다 주인공이 역사대로 / 비틀기로 살아 본다.
## 실행: godot --headless --path . --script res://tests/life_test.gd -- 4   (고정도마다 돌릴 판 수)

var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var runs = 4
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era("north_south")

	# 1. 데이터: 사건의 인물·사실 이름이 맞아야 한다
	var ids = GameData.people.map(func(p): return p["id"])
	var made: Array = []
	for ev in GameData.life_events:
		for o in [ev["history"]] + ev["alts"]:
			made.append_array(o.get("facts", []))
	for ev in GameData.life_events:
		_check(ev["person"].begins_with("ruler:") or ev["person"] in ids, "%s: 인물 %s 없음" % [ev["id"], ev["person"]])
		for n in ev["requires"].get("facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for ev in GameData.forced_events:
		for n in ev.get("requires_facts", []):
			_check(n in made or n.begins_with("fork:"), "%s: 아무도 만들지 않는 사실 %s" % [ev["id"], n])
	for sc in GameData.life_scenarios:
		_check(sc["person"] in ids and GameData.clans.has(sc["clan"]), "시작점 %s 잘못됨" % sc["title"])

	# 2. 고정도별로 698~936년을 컴퓨터끼리 흘려보낸다
	for fx in ["silrok", "yeonui", "cheonha"]:
		var tally := {}
		var goryeo = 0
		var t0 = Time.get_ticks_msec()
		for r in runs:
			Game.new_game("silla", "north_south")
			Game.fixity = fx
			Game.skip_to(936)
			for ev in GameData.life_events:
				var k = "역사" if Game.facts.has("fork:%s:history" % ev["id"]) else ("비틀기" if Game.facts.has("fork:%s:alt" % ev["id"]) else "사라짐")
				if not tally.has(ev["id"]):
					tally[ev["id"]] = {"역사": 0, "비틀기": 0, "사라짐": 0}
				tally[ev["id"]][k] += 1
			if Game.facs["taebong"]["name"] == "고려":
				goryeo += 1
		print("── 고정도 %s: %d판, 고려 건국 %d판, %.1f초/판" % [fx, runs, goryeo, (Time.get_ticks_msec() - t0) / 1000.0 / runs])
		for id in tally:
			print("  %-10s 역사 %d · 비틀기 %d · 사라짐 %d" % [id, tally[id]["역사"], tally[id]["비틀기"], tally[id]["사라짐"]])
		if fx == "silrok":
			for id in tally:
				_check(tally[id]["비틀기"] == 0, "실록인데 %s가 비틀렸다" % id)

	# 3. 시작점마다 주인공으로 살아 본다: 늘 역사대로(0) / 늘 첫 비틀기(1)
	for sc in GameData.life_scenarios:
		for pick in [0, 1]:
			Game.new_game("silla", "north_south")
			Game.fixity = "silrok"
			Game.skip_to(int(sc["year"]))
			Game.start_clan(sc["clan"], sc["person"])
			var alive0 = Game._lives(sc["person"])
			var asked: Array = []
			var turns = 0
			while Game.year() < 936 and not Game.over and turns < 600:
				Game.end_turn()
				turns += 1
				for fk in Game.pending_choices.duplicate():
					if fk.has("person"):
						asked.append("%s(%d)" % [fk["id"], fk["year"]])
						Game.resolve_fork(fk, pick)
					else:
						Game.resolve_fork(fk, 0)
			var lost = Game.chron.filter(func(c): return c["k"] == "lost").map(func(c): return c["t"].substr(7, 26))
			print("%s · %s · %d년까지 · 시작 때 %s · 물어본 갈림길: %s" % [sc["title"], "역사대로" if pick == 0 else "비틀기", Game.year(),
				"살아 있음" if alive0 else "이미 없음", ", ".join(asked)])
			if not lost.is_empty():
				print("    사라진 역사: ", " / ".join(lost))
			# 주인공의 첫 갈림길이 전쟁 등으로 '사라진 역사'가 되었으면 실패가 아니다
			var first = ""
			for ev in GameData.life_events:
				if ev["person"] == sc["person"] and int(ev["year"]) >= int(sc["year"]):
					first = ev["id"]
					break
			if alive0 and asked.is_empty() and Game.facts.has("lost:" + first):
				print("    (첫 갈림길 %s이 사라진 역사가 됨)" % first)
			else:
				_check(not alive0 or not asked.is_empty(), "%s: 주인공에게 갈림길이 한 번도 오지 않았다" % sc["title"])
	# 4. 다물: 거란 원정을 막아 낸 발해는 남쪽이 아니라 옛 고구려 땅으로 간다
	var south = ["seorabeol", "hanseong", "songak", "cheorwon", "bugwon", "haseulla", "biyeol", "gugwon", "ungju", "sabeol"]
	var tg = GameData.rule("dammul")["targets"]
	for r in 2:
		Game.new_game("silla", "north_south")
		Game.fixity = "silrok"
		Game.skip_to(925)
		var ph = {"id": "khitan_926", "attacker": "khitan", "target": "balhae", "took": [], "name": "거란의 발해 원정", "script": "khitan_926"}
		Game.phases.clear()
		Game.fired["khitan_926"] = true
		Game.phases.append(ph)
		Game._end_phase(ph)
		_check(Game.dammul_on("balhae"), "거란을 막았는데 다물이 켜지지 않음")
		var before = tg.filter(func(id): return Game.cities[id]["f"] == "balhae").size()
		Game.skip_to(936)
		var after = tg.filter(func(id): return Game.cities[id]["f"] == "balhae").size()
		var went_south = south.filter(func(id): return Game.cities[id]["f"] == "balhae")
		print("다물: 옛 고구려 땅 %d → %d성, 남쪽으로 간 성 %s" % [before, after, str(went_south)])
		_check(went_south.is_empty(), "다물인데 발해가 남쪽 성을 차지함")

	# 5. 저장·불러오기에 사실과 고정도가 남는다
	Game.new_game("silla", "north_south")
	Game.fixity = "cheonha"
	Game.skip_to(830)
	var nf = Game.facts.size()
	Game.save_game()
	Game.new_game("silla", "north_south")
	Game.load_game()
	_check(Game.facts.size() == nf and Game.fixity == "cheonha", "저장·불러오기에서 사실/고정도가 사라졌다")
	print("LIFE_TEST ", "실패" if failed else "OK")
	quit(1 if failed else 0)
