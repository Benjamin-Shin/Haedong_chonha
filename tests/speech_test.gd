extends SceneTree
## 말투 테스트: 왕은 누구에게도 높이지 않고, 아랫사람은 높이며, 빈 글이나 채우지 못한 자리가 없다.
## 실행: godot --headless --path . --script res://tests/speech_test.gd
const WHAT := ["cold", "new", "known", "close", "devoted", "sour", "gift", "order_ok", "order_bad", "learn", "recommend", "hire_yes", "hire_no", "party_yes", "party_no", "party_take", "swayed", "caught"]
const POLITE := ["니다", "니까", "십시오", "세요", "지요", "신지요", "니다만", "습니다요", "니까!", "겠습"]
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _polite(line: String) -> bool:
	return POLITE.any(func(p): return line.contains(p))

func _initialize() -> void:
	var Game = root.get_node("Game")
	var S = load("res://scripts/core/speech.gd")
	Game.met_path = ""

	# 글 자체: 말높이에 맞는 끝맺음
	for k in S.lines():
		if k == "note":
			continue
		for reg in S.lines()[k]:
			for w in S.lines()[k][reg]:
				for line in S.lines()[k][reg][w]:
					var where := "%s.%s.%s: %s" % [k, reg, w, line]
					if reg == "up":
						_check(_polite(line), "높임이 아니다 " + where)
					elif k != "woman" or reg == "down":
						_check(not _polite(line), "높임말이 섞였다 " + where)

	Game.new_game("silla")
	var king: String = Game.facs["silla"]["ruler"]
	var queen: String = Game.people.values().filter(func(g): return g["name"] == "사도부인")[0]["id"]
	var men: Array = Game.gens_of("silla").filter(func(g): return g["id"] != king and g["gender"] != "f" and g["father"] != king)
	var low: Dictionary = men[0]
	var top: Dictionary = men[1]
	var c: String = Game.capital("silla")
	for g in [low, top]:
		g["c"] = c; g["hon"] = 0; g["father"] = null; g["royal"] = false
	Game.pv(low)["off"] = 1
	Game.pv(top)["off"] = 4
	var reg = func(a, b): return S.register(Game, Game.people[a], Game.people[b])
	_check(reg.call(king, low["id"]) == "down" and reg.call(low["id"], king) == "up", "왕과 신하의 말높이가 다르다")
	_check(reg.call(top["id"], low["id"]) == "down" and reg.call(low["id"], top["id"]) == "up", "재상과 하급 관리의 말높이가 다르다")
	_check(reg.call(queen, top["id"]) == "down" and reg.call(queen, king) == "up", "왕비의 말높이가 다르다")
	_check(S.address(Game, low, Game.people[king]) == "전하", "왕을 전하라고 부르지 않는다")
	_check(S.address(Game, low, Game.people[queen]) == "마마", "왕비를 마마라고 부르지 않는다")
	top["father"] = low["id"]
	_check(reg.call(low["id"], top["id"]) == "down" and reg.call(top["id"], low["id"]) == "up", "부모와 자녀의 말높이가 다르다")
	top["father"] = null
	low["hon"] = 4
	_check(reg.call(low["id"], top["id"]) in ["even", "up"] and S.rank(Game, low) >= 40, "명예 관등을 치지 않는다")
	low["hon"] = 0

	# 모든 짝과 모든 때: 빈 글이 없고, 왕은 높이지 않고, 신하는 왕에게 높인다
	var folk: Dictionary = men[2]
	folk["st"] = "civ"; folk["cls"] = "commoner"; folk["father"] = null; folk["royal"] = false
	var hermit: Dictionary = men[3]
	hermit["st"] = "free"; hermit["father"] = null; hermit["royal"] = false
	var all: Array = [king, queen, low["id"], top["id"], folk["id"], hermit["id"]]
	for a in all:
		for b in all:
			if a == b:
				continue
			for w in WHAT:
				if a == king and w in ["sour", "order_ok", "order_bad", "hire_yes", "hire_no", "party_yes", "party_no", "party_take", "swayed", "caught"]:
					continue   # 왕에게는 생기지 않는 때
				for i in 4:
					var line: String = S.say(Game, a, b, w)
					var tag := "%s → %s %s: %s" % [Game.people[a]["name"], Game.people[b]["name"], w, line]
					_check(line != "" and not line.contains("{") and not line.contains("("), "글이 비었거나 덜 채워졌다 " + tag)
					if a == king:
						_check(not _polite(line), "왕이 높임말을 쓴다 " + tag)
					if b == king:
						_check(_polite(line), "왕에게 높이지 않는다 " + tag)
	for p in [[king, low["id"]], [queen, low["id"]], [low["id"], king], [top["id"], low["id"]], [low["id"], top["id"]], [hermit["id"], low["id"]], [folk["id"], low["id"]]]:
		print("%s → %s: %s / %s" % [Game.people[p[0]]["name"], Game.people[p[1]]["name"], S.say(Game, p[0], p[1], "new"), S.say(Game, p[0], p[1], "close")])
	print("SPEECH_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
