extends SceneTree
## 성 안 인물과의 관계(대화·금일봉·명령·부탁, 이어받기, 저장) 테스트.
## 실행: godot --headless --path . --script res://tests/bonds_test.gd
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	var B = load("res://scripts/core/bonds.gd")
	seed(7)
	Game.met_path = ""
	Game.new_game("silla")

	# 신라의 성 가운데 사람이 둘 이상이고 왕이 없는 곳: 가장 높은 사람(성주)과 그 아랫사람
	var cid := ""
	for c in Game.cities_of("silla"):
		var gs: Array = Game.gens_in(c["id"], "silla")
		if gs.size() >= 2 and not gs.any(func(g): return g["id"] == Game.facs["silla"]["ruler"]):
			cid = c["id"]
			break
	_check(cid != "", "시험할 성이 없다")
	var lord: String = Game.governor(cid)
	var sub: String = Game.gens_in(cid, "silla").filter(func(g): return g["id"] != lord)[0]["id"]
	Game.start_clan(str(Game.people[lord]["clan"]), lord)
	Game.hero = lord
	_check(B.commands(Game, sub), "성주가 아랫사람에게 명령할 수 없다")

	# 대화: 친밀도가 오르고 한 계절에 한 번
	var b0: int = B.bond(Game, sub, lord)
	B.talk(Game, sub)
	_check(B.bond(Game, sub, lord) > b0 and Game.meet_ap == B.MEET_AP - 1, "대화 효과가 없다")
	_check(B.talk(Game, sub) == "" and B.order(Game, sub, "agri") == "", "같은 계절에 두 번 만났다")

	# 금일봉: 내 재산에서 나가 그 사람 재산이 되고, 나라 창고는 그대로다
	Game.people[lord]["gold"] = 500
	var nation: int = Game.facs["silla"]["gold"]
	var had: int = Game.pv(Game.people[sub])["gold"]
	var b1: int = B.bond(Game, sub, lord)
	var gain: int = B.gift_gain(Game, sub, 100)
	B.gift(Game, sub, 100)
	_check(Game.people[lord]["gold"] == 400 and Game.people[sub]["gold"] == had + 100, "금일봉 금액이 맞지 않다")
	_check(Game.facs["silla"]["gold"] == nation, "금일봉이 나라 창고에서 나갔다")
	_check(B.bond(Game, sub, lord) == mini(100, b1 + gain), "안내한 만큼 친밀도가 오르지 않았다")
	_check(B.gift(Game, sub, 30) == "", "한 계절에 두 번 주었다")
	Game.people[lord]["gold"] = 0
	Game.people[sub]["gift_t"] = -1
	_check(B.gift(Game, sub, 30) == "" and B.gift_all(Game, cid) == "", "재산 없이 주었다")

	# 명령: 친할수록 잘 따르고, 성의 명령 횟수와 금은 쓰지 않는다
	Game.t += 1
	Game.meet_ap = B.MEET_AP
	Game.people[sub]["bond"][lord] = -50
	var low: int = B.obey_chance(Game, sub)
	Game.people[sub]["bond"][lord] = 100
	_check(B.obey_chance(Game, sub) > low, "친밀도가 명령에 영향이 없다")
	var used: int = Game.cities[cid]["used"]
	var tries := 0
	var agri: int = Game.cities[cid]["agri"]
	while Game.cities[cid]["agri"] == agri and tries < 20:
		tries += 1
		Game.people[sub]["met_t"] = -1
		Game.meet_ap = B.MEET_AP
		_check(B.order(Game, sub, "agri") != "", "명령이 나가지 않았다")
	_check(Game.cities[cid]["agri"] > agri and Game.cities[cid]["used"] == used, "명령 효과가 맞지 않다")

	# 아랫사람이 주인공이면 성주에게 명령할 수 없고, 가까워지면 추천을 부탁할 수 있다
	Game.hero = sub
	Game.meet_ap = B.MEET_AP
	Game.people[lord]["met_t"] = -1
	Game.pv(Game.people[sub])["off"] = 1
	Game.pv(Game.people[lord])["off"] = 3
	_check(not B.commands(Game, lord) and B.near(Game, lord), "아랫사람이 성주에게 명령한다")
	_check(B.order(Game, lord, "agri") == "", "권한 없는 명령이 나갔다")
	B.add(Game, lord, sub, -200)
	_check(B.recommend(Game, lord) == "", "친하지 않은데 추천했다")
	B.add(Game, lord, sub, 160)
	var merit: int = Game.people[sub]["merit"]
	B.recommend(Game, lord)
	_check(Game.people[sub]["merit"] > merit, "추천으로 공적이 오르지 않았다")

	# 저장과 불러오기 (사용자의 저장 칸은 끝나고 되돌린다)
	var kept: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	var v: int = B.bond(Game, lord, sub)
	var ap: int = Game.meet_ap
	Game.save_game()
	Game.new_game("silla")
	Game.load_game()
	_check(B.bond(Game, lord, sub) == v and typeof(Game.people[lord]["bond"][sub]) == TYPE_INT and Game.meet_ap == ap, "저장한 친밀도가 다르다")
	if kept == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	else:
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(kept)

	# 뒤를 이으면 절반을 이어받는다
	var third: String = Game.people.values().filter(func(g): return g["st"] == "act" and g["f"] == "silla" and not g["id"] in [lord, sub])[0]["id"]
	Game.people[third]["bond"] = {sub: 90}
	Game.people[third].erase("father")
	Game.people[third]["father"] = null
	Game.people[third]["clan"] = null
	B.inherit(Game, sub, lord)
	_check(B.bond(Game, third, lord) >= 45 or Game.facs["silla"]["ruler"] == lord, "친밀도를 이어받지 못했다")

	# 해가 지나면 기본값으로 천천히 돌아간다. 계절마다 만남 횟수가 다시 찬다
	Game.people[third]["bond"] = {lord: 100}
	B.yearly(Game)
	_check(B.bond(Game, third, lord) == 98, "해마다 줄어드는 값이 다르다")
	Game.meet_ap = 0
	Game.end_turn()
	_check(Game.meet_ap == B.MEET_AP, "만남 횟수가 차지 않았다")
	for i in 80:
		Game.end_turn()

	# 나라로 시작하면 군주로서 만난다. 금일봉은 나라 창고에서
	Game.new_game("silla")
	var king: String = Game.facs["silla"]["ruler"]
	_check(B.me(Game) == king, "군주가 아니다")
	var man: String = Game.gens_of("silla").filter(func(g): return g["id"] != king)[0]["id"]
	nation = Game.facs["silla"]["gold"]
	B.gift(Game, man, 100)
	_check(Game.facs["silla"]["gold"] == nation - 100, "군주의 금일봉이 나라 창고에서 나가지 않았다")

	print("BONDS_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
