extends SceneTree
## 인물 백과 테스트: 만난 인물만 실리는지, 저장·불러오기가 되는지 본다.
## 실행: godot --headless --path . --script res://tests/encyclopedia_test.gd
const TMP := "user://encyclopedia_test.json"
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	_check(Game.met_path == "", "헤드리스에서는 사용자 기록을 쓰지 않아야 한다")
	Game.met_path = TMP
	Game.met.clear()

	# 1. 군주 모드: 우리 나라 신하만, 다른 나라 사람은 아직
	Game.new_game("silla", "four_kingdoms")
	_check(Game.met.is_empty(), "새 게임을 만들기만 해도 실린다")
	Game.note_circle()
	var n0: int = Game.met.size()
	_check(n0 > 0 and n0 < GameData.people.size() / 2, "처음 실린 수가 이상하다: %d" % n0)
	for m in Game.met.values():
		_check(Game.people[m["id"]]["f"] == "silla", "%s은(는) 신라 사람이 아니다" % m["name"])
	var ruler: String = Game.facs["baekje"]["ruler"]
	var key: String = ruler + "|" + Game.people[ruler]["name"]
	_check(not Game.met.has(key), "백제 왕이 처음부터 실렸다")
	Game.diplomacy("baekje", "gift")
	_check(Game.met.has(key), "외교를 했는데 백제 왕이 실리지 않았다")

	# 2. 가상 인물은 싣지 않는다
	var pid: String = Game.gens_of("goguryeo")[0]["id"]
	Game.people[pid]["fic"] = true
	Game.meet(pid, "시험")
	_check(not Game.met.has(pid + "|" + Game.people[pid]["name"]), "가상 인물이 실렸다")

	# 3. 역사를 빨리 흘려보내는 동안은 싣지 않는다
	Game.people[pid].erase("fic")
	Game.skipping = true
	Game.meet(pid, "시험")
	Game.skipping = false
	_check(not Game.met.has(pid + "|" + Game.people[pid]["name"]), "건너뛰는 동안 실렸다")

	# 4. 파일로 남고, 다른 판에서도 쌓인다
	Game.save_met()
	var n1: int = Game.met.size()
	Game.met.clear()
	Game.load_met()
	_check(Game.met.size() == n1, "불러온 수가 다르다: %d / %d" % [Game.met.size(), n1])
	Game.new_game("goryeo", "goryeo")
	Game.note_circle()
	_check(Game.met.size() > n1, "고려 인물이 쌓이지 않았다")

	# 5. 가문 모드: 주인공 곁의 사람만
	Game.met.clear()
	Game.new_game("silla", "north_south")
	var hero := ""
	for g in Game.gens_of("silla"):
		if g["clan"] != null and Game.facs["silla"]["ruler"] != g["id"]:
			hero = g["id"]
			break
	Game.start_clan(Game.people[hero]["clan"], hero)
	Game.note_circle()
	_check(Game.met.has(hero + "|" + Game.people[hero]["name"]), "주인공이 실리지 않았다")
	for g in Game.gens_of("silla"):
		if g["c"] != Game.people[hero]["c"] and g["clan"] != Game.lead and g["id"] != Game.facs["silla"]["ruler"] and g["id"] != Game.people[hero].get("father") and g.get("father") != hero:
			_check(not Game.met.has(g["id"] + "|" + g["name"]), "멀리 있는 %s이(가) 실렸다" % g["name"])
	print("가문 모드 첫 계절 ", Game.met.size(), "명")
	for i in 12:
		Game.end_turn()
	print("3년 뒤 ", Game.met.size(), "명")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	print("ENCYCLOPEDIA_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
