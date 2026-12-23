extends SceneTree
## 인물 규모(핵심·표준·전체)와 가족 관계 테스트.
## 실행: godot --headless --path . --script res://tests/roster_test.gd
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")

	# 1. 규모가 클수록 인물이 많고, 어느 규모로도 10년을 돌릴 수 있다
	for pair in [["four_kingdoms", "silla"], ["north_south", "silla"], ["goryeo", "goryeo"], ["joseon", "joseon"]]:
		var era: String = pair[0]
		var fac: String = pair[1]
		var before := 0
		for k in GameData.ROSTER:
			GameData.roster = k
			Game.new_game(fac, era)
			var n: int = GameData.people.size()
			_check(n == GameData.roster_counts()[k], "%s 규모 %d: 인물 수 %d가 안내와 다르다" % [era, k, n])
			_check(n > before, "%s 규모 %d: 인물이 늘지 않았다 (%d)" % [era, k, n])
			before = n
			var t0 := Time.get_ticks_msec()
			for i in 40:
				Game.end_turn()
			print("%s %s %d명, 40계절 %d ms, 10년 뒤 신하 %d명" % [era, GameData.ROSTER[k][0], n, Time.get_ticks_msec() - t0, Game.gens_of(fac).size()])

	# 1-2. 사서에서 모은 인물은 백과에서 한자와 출처를 찾을 수 있다
	for era in ["four_kingdoms", "north_south"]:
		GameData.roster = 3
		GameData.load_era(era)
		for p in GameData.people:
			if p.get("tier", 1) > 1:
				_check(GameData.name_entry_for(era, p["id"]).get("hanja", "") != "", "%s %s: 인명 목록에 없다" % [era, p["name"]])

	# 2. 저장한 규모로 다시 열린다 (사용자의 저장 칸은 끝나고 되돌린다)
	var kept: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	GameData.roster = 3
	Game.new_game("joseon", "joseon")
	var size3: int = Game.people.size()
	Game.save_game()
	GameData.roster = 1
	Game.new_game("joseon", "joseon")
	Game.load_game()
	_check(GameData.roster == 3 and Game.people.size() == size3 and GameData.people.size() >= size3, "불러온 규모가 다르다")
	if kept == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	else:
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(kept)

	# 3. 가족 관계: 아버지와 자녀 목록이 서로 맞는다
	for pid in GameData.people.map(func(p): return p["id"]):
		var id: String = GameData.kin_id("joseon", pid)
		if id == "":
			continue
		for c in GameData.kin_children(id):
			_check(GameData.kin_node(c)["f"] == id, "%s의 자녀가 어긋난다" % pid)
	var sejong: String = GameData.kin_id("joseon", GameData.people.filter(func(p): return p["name"] == "이도")[0]["id"])
	_check(sejong != "" and GameData.kin_node(GameData.kin_node(sejong)["f"])["n"] == "이방원", "이도의 아버지가 이방원이 아니다")

	# 4. 족보 화면: 만난 사람은 누를 수 있고, 만나지 못한 사람은 이름만 보인다
	var main = load("res://scripts/ui/main.gd").new()
	Game.met.clear()
	var tree: String = main._enc_tree(sejong)
	_check(tree.contains("이방원") and not tree.contains("[url=met:"), "만나지 않은 사람을 누를 수 있다")
	Game.new_game("joseon", "joseon")
	Game.meet(Game.facs["joseon"]["ruler"], "시험")
	_check(main._enc_tree(sejong).contains("[url=met:"), "만난 사람을 누를 수 없다")
	main.free()

	print("ROSTER_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
