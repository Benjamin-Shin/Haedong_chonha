extends SceneTree
## 계략 테스트: 네 가지 계략의 성공과 실패, 상대의 계략에 답하기, 저장, 잦기.
## 실행: godot --headless --path . --script res://tests/scheme_test.gd
var failed = false
var Game
var S
var B
var P
var me := ""
var foe := ""
var pals: Array = []
var foes: Array = []

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	_run.call_deferred()

## 신라 도읍에 세 명짜리 두 계파를 만든다.
func _setup() -> void:
	Game.new_game("silla")
	var king: String = Game.facs["silla"]["ruler"]
	var cap: String = Game.capital("silla")
	var men: Array = Game.gens_of("silla").filter(func(g): return g["id"] != king and g["gender"] != "f")
	var clan: Dictionary = men.filter(func(g): return g["clan"] != null)[0]
	men.erase(clan)
	men.push_front(clan)
	me = clan["id"]
	Game.start_clan(str(clan["clan"]), me)
	for g in Game.gens_of("silla"):
		g.erase("party")
	men = men.slice(0, 6)
	for g in men:
		Game.pv(g)["off"] = 2
		g["c"] = cap; g["father"] = null; g["loy"] = 80; g["s"][2] = 70; g["infl"] = 50; g["fame"] = 50; g["gold"] = 5000
		g["d"] = Game.year() + 40
	foe = men[3]["id"]
	pals = men.slice(1, 3)
	foes = men.slice(4, 6)
	for g in [men[0]] + pals:
		g["party"] = me
		g["bond"] = {me: 60}
	for g in [men[3]] + foes:
		g["party"] = foe
		g["bond"] = {foe: 60}

## 원하는 결과가 나올 때까지 같은 처지에서 다시 해 본다.
func _until(kind: String, who: String, test: Callable) -> bool:
	for i in 200:
		_setup()
		if who == "foe0":
			S.act(Game, kind, foe, foes[0]["id"])
		else:
			S.act(Game, kind, foe)
		if test.call():
			return true
	return false

func _run() -> void:
	Game = root.get_node("Game")
	S = load("res://scripts/core/scheme.gd")
	B = load("res://scripts/core/bonds.gd")
	P = load("res://scripts/core/party.gd")
	Game.met_path = ""
	seed(5)

	# 조건
	_setup()
	_check(S.eligible(Game) and S.rival(Game, foe) and not S.rival(Game, me), "계략을 쓸 수 없다")
	_check(S.act(Game, "rift", foe, pals[0]["id"]) == "", "우리 사람을 이간질했다")
	Game.people[me]["gold"] = 10
	_check(S.act(Game, "probe", foe) == "", "돈 없이 계략을 썼다")
	Game.people[me]["gold"] = 1000
	var base: int = S.chance(Game, "rumor", foe)
	Game.people[foe]["probed_t"] = Game.t
	_check(S.chance(Game, "rumor", foe) == mini(90, base + 15), "뒷조사 효과가 없다")
	_check(S.act(Game, "probe", foe) != "" and Game.people[me]["gold"] == 940 and S.act(Game, "probe", foe) == "", "값이 다르거나 한 계절에 두 번 썼다")
	print("확률: ", S.KINDS.keys().map(func(k): return "%s %d%%" % [S.KINDS[k][0], S.chance(Game, k, foe, foes[0]["id"])]))

	# 성공
	_check(_until("rift", "foe0", func(): return P.leader_of(Game, foes[0]["id"]) == ""), "이간질로 떠나지 않는다")
	for i in 8:
		P._npc(Game, "silla", me, true)
	_check(P.leader_of(Game, foes[0]["id"]) != foe, "떠난 사람이 바로 돌아갔다")
	_check(_until("rumor", "", func(): return Game.people[foe]["infl"] == 38 and Game.people[foe]["fame"] == 40), "소문 효과가 다르다")
	_check(_until("slander", "", func(): return Game.people[foe]["off"] == 1), "모함 효과가 없다")

	# 성주를 모함하면 우리 사람이 그 성을 맡는다
	var took := false
	for i in 200:
		_setup()
		var city: String = Game.cities_of("silla").filter(func(c): return c["id"] != Game.capital("silla"))[0]["id"]
		Game.people[foe]["c"] = city
		Game.cities[city]["lord"] = foe
		S.act(Game, "slander", foe)
		if Game.people[foe]["off"] == 1:
			took = P.leader_of(Game, Game.governor(city)) == me and Game.people[foe]["c"] == Game.capital("silla")
			break
	_check(took, "모함한 성을 우리 사람이 맡지 못했다")

	# 들키면
	_check(_until("rumor", "", func(): return S.grudge(Game, foe)) and Game.people[me]["infl"] == 46 and B.bond(Game, foe, me) < 0, "들킨 대가가 다르다")
	_check(_until("slander", "", func(): return S.grudge(Game, foe)) and Game.people[me]["off"] == 1 and Game.people[me]["loy"] == 70, "모함을 들킨 대가가 다르다")

	# 상대의 계략: 모든 답
	for kind in ["rift", "rumor"]:
		for id in ["face", "pay", "counter", "ignore"]:
			for i in 6:
				_setup()
				S.start(Game, kind, foe)
				Game.plot["known"] = true
				var l: Array = S.letter(Game)
				var opts: Array = S.options(Game).map(func(o): return o[0])
				_check(l.size() == 2 and id in opts and not l[1].contains("("), "조짐 글이 다르다 %s" % [l])
				var msg: String = S.answer(Game, id)
				_check(msg != "" and Game.plot.is_empty() and not msg.contains("(이)") and not msg.contains("(를)"), "답이 처리되지 않았다 %s %s" % [kind, msg])
				if i == 0:
					print("%s/%s: %s" % [kind, id, msg])
				if id == "ignore" and kind == "rumor":
					_check(Game.people[me]["infl"] == 42 and Game.people[me]["loy"] == 76, "내버려 둔 대가가 다르다")
				if id == "pay":
					_check(Game.people[me]["gold"] == 5000 - (100 if kind == "rift" else 120), "달랜 값이 다르다")
	_setup()
	S.start(Game, "rift", foe)
	Game.people[foe]["st"] = "dead"
	_check(S.letter(Game).is_empty() and Game.plot.is_empty(), "꾸민 사람이 죽었는데 계략이 남았다")

	# 저장과 불러오기
	_setup()
	S.start(Game, "rift", foe)
	Game.scheme_t = Game.t
	Game.people[foe]["grudge_t"] = Game.t
	var kept: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	Game.save_game()
	Game.new_game("silla")
	_check(Game.plot.is_empty(), "새 판에 계략이 남았다")
	Game.load_game()
	_check(Game.plot.get("by", "") == foe and not S.ready(Game) and S.grudge(Game, foe), "저장한 계략이 다르다")
	if kept == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	else:
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(kept)

	# 잦기: 100년치 계절에서 몇 번 당하는가 (계파는 그대로 둔다)
	for angry in [false, true]:
		_setup()
		var n := 0
		for i in 400:
			Game.t += 1
			for g in pals + foes:
				g["party"] = me if g in pals else foe
			Game.recall = {}
			if angry:
				Game.people[foe]["grudge_t"] = Game.t
			S.season(Game)
			if not Game.plot.is_empty():
				n += 1
				Game.plot = {}
		print("100년 동안 당한 계략 (원한 %s): %d번" % [angry, n])
		_check(n >= 2 and n <= 60, "계략이 너무 잦거나 드물다")

	print("SCHEME_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
