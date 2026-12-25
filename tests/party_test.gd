extends SceneTree
## 계파 테스트: 들이기, 떠나기, 이어받기, 세력, 찬탈, 컴퓨터 계파, 저장.
## 실행: godot --headless --path . --script res://tests/party_test.gd
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var Game = root.get_node("Game")
	var P = load("res://scripts/core/party.gd")
	var B = load("res://scripts/core/bonds.gd")
	Game.met_path = ""
	seed(11)

	# 컴퓨터 계파: 시대마다 시작할 때와 10년 뒤
	for e in [["silla", "four_kingdoms"], ["goryeo", "goryeo"], ["joseon", "joseon"]]:
		seed(11)   # 앞 시대에서 난수를 몇 번 썼는지에 흔들리지 않게
		Game.new_game(e[0], "" if e[1] == "four_kingdoms" else e[1])
		var ps: Array = P.parties(Game, e[0])
		print(e[0], " 시작: ", ps.map(func(p): return "%s %d명 %d%%" % [Game.people[p["lead"]]["name"], p["men"].size(), roundi(p["share"] * 100)]))
		for i in 40:
			await Game.end_turn()
		ps = P.parties(Game, e[0])
		print("  10년 뒤 (신하 %d명): " % Game.gens_of(e[0]).size(), ps.map(func(p): return "%s %d명 %d%%" % [Game.people[p["lead"]]["name"], p["men"].size(), roundi(p["share"] * 100)]))
		_check(ps.size() <= 3 and ps.size() >= 1, "%s 계파 수 %d" % [e[0], ps.size()])
		for p in ps:
			_check(p["lead"] != Game.facs[e[0]]["ruler"] and p["share"] <= 1.0, "군주가 계파를 이끈다")

	# 주인공이 계파를 이룬다
	Game.new_game("silla")
	var king: String = Game.facs["silla"]["ruler"]
	var cap: String = Game.capital("silla")
	var men: Array = Game.gens_of("silla").filter(func(g): return g["id"] != king and g["clan"] != null and not g["royal"])
	var hero: Dictionary = men[0]
	Game.start_clan(str(hero["clan"]), hero["id"])
	for g in Game.gens_of("silla"):
		g["party"] = ""
	var pals: Array = men.slice(1, 5)
	for g in [hero] + pals:
		g["c"] = cap
		Game.pv(g)["off"] = 2
	var a: Dictionary = pals[0]
	B.add(Game, a["id"], hero["id"], -100)
	_check(P.invite(Game, a["id"]) == "", "친하지 않은데 권했다")
	_check(not P.target(Game, king), "왕을 계파에 들이려 한다")
	B.add(Game, a["id"], hero["id"], 200)
	_check(P.invite_chance(Game, a["id"]) > 80, "아주 친한데 확률이 낮다")
	hero["off"] = 1
	_check(not P.can_invite(Game, a["id"]), "하급 관리가 계파를 이룬다")
	hero["off"] = 2
	for g in pals:
		B.add(Game, g["id"], hero["id"], 200)
		for i in 60:
			if P.leader_of(Game, g["id"]) == hero["id"]:
				break
			g["met_t"] = -1
			Game.meet_ap = 4
			B.add(Game, g["id"], hero["id"], 200)
			P.invite(Game, g["id"])
	_check(P.members(Game, hero["id"]).size() == 5, "계파 사람 수가 다르다: %d" % P.members(Game, hero["id"]).size())
	_check(P.my_share(Game, hero["id"]) > 0.0, "세력이 없다")
	# 남의 나라로 가거나 재야가 되면 빠진다
	pals[3]["st"] = "free"
	_check(P.members(Game, hero["id"]).size() == 4, "재야가 계파에 남았다")

	# 저장과 불러오기
	var kept: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	Game.save_game()
	Game.load_game()
	_check(P.members(Game, hero["id"]).size() == 4, "저장한 계파가 다르다")
	if kept == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	else:
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(kept)
	hero = Game.people[hero["id"]]
	pals = pals.map(func(g): return Game.people[g["id"]])

	# 마음이 멀어지면 떠난다
	pals[2]["bond"][hero["id"]] = -50
	for i in 12:
		P.yearly(Game, true)
	_check(P.leader_of(Game, pals[2]["id"]) != hero["id"], "멀어졌는데 떠나지 않는다")

	# 뒤를 이은 주인공은 친한 사람만 이어받는다
	var heir: String = pals[0]["id"]
	pals[1]["bond"][hero["id"]] = 100
	pals[1]["bond"][heir] = 90
	pals[1]["party"] = hero["id"]
	P.inherit(Game, hero["id"], heir)
	_check(P.leader_of(Game, pals[1]["id"]) == heir and P.leader_of(Game, heir) == heir, "후계자가 계파를 잇지 못했다")
	Game.hero = heir

	# 계파를 해산하면 모두 나온다
	P.leave(Game)
	_check(P.members(Game, heir).is_empty(), "해산한 계파에 사람이 남았다")

	# 우두머리가 왕이 되면 계파 사람은 공신이 된다
	pals[1]["party"] = heir
	Game.people[heir]["party"] = heir
	Game.people[heir]["infl"] = 100
	Game.people[heir]["s"][4] = 99
	Game.cities[cap]["tr"] = 1000
	var merit: int = Game.pv(pals[1])["merit"]
	for i in 40:
		if Game.facs["silla"]["ruler"] == heir:
			break
		seed(i)
		if randf() < 0.5:
			seed(i)
			Game._usurp(Game.people[heir])
	_check(Game.facs["silla"]["ruler"] == heir and pals[1]["merit"] == merit + 30 and P.leader_of(Game, heir) == "", "왕이 된 뒤의 처리가 다르다")

	print("PARTY_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
