extends SceneTree
## 훈련 시험: 성마다 한 계절에 한 번만 되는지, 자동 내정과 컴퓨터도 같은지, 저장해도 횟수가 되살아나지 않는지, 단추에 까닭이 보이는지.
## 실행: godot --headless --path . --script res://tests/train_test.gd

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	Game.met_path = ""
	Game.new_game("silla")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()

	# 명령이 세 번 남은 성에서 단추를 누른다
	var c: Dictionary = Game.cities_of("silla").filter(func(x): return Game.max_act(x) == 3)[0]
	c["train"] = 30
	main.selected = c["id"]
	main._refresh()
	var btn = func() -> Button: return main.cmd_grid.get_children().filter(func(b): return not b.is_queued_for_deletion() and b.text.begins_with("훈련"))[0]
	_check(not btn.call().disabled, "처음에는 훈련 단추가 켜져 있다")
	btn.call().pressed.emit()
	var once: int = c["train"]
	_check(once > 30 and once <= 55 and c["used"] == 1, "훈련하면 한 번만큼 오르고 명령 하나를 쓴다 (훈련 %d)" % once)
	_check(btn.call().disabled and "이미 훈련함" in btn.call().text and "한 번만" in btn.call().tooltip_text, "그 뒤에는 단추가 꺼지고 까닭이 보인다")
	_check(Game.cmd_train(c) == "" and c["train"] == once and c["used"] == 1, "다시 훈련해도 오르지 않고 명령도 줄지 않는다")
	Game.facs["silla"]["gold"] = 5000
	_check(Game.cmd_dev(c, "agri") != "", "남은 명령으로 다른 일은 할 수 있다")

	# 저장했다 불러와도 이번 계절의 훈련과 외교는 이미 한 것이다
	Game.dip_used = true
	var data: String = FileAccess.get_file_as_string(Game.SAVE_PATH) if FileAccess.file_exists(Game.SAVE_PATH) else ""
	var ok: bool = Game.save_game() and Game.load_game()
	if data != "":
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(data)
	else:
		DirAccess.remove_absolute(Game.SAVE_PATH)
	c = Game.cities[c["id"]]
	_check(ok and Game.cmd_train(c) == "" and Game.dip_used, "저장하고 불러와도 훈련과 외교를 다시 할 수 없다")

	# 자동 내정과 컴퓨터 세력: 훈련이 낮아도 한 계절에 한 번만큼만 오른다 (한 번에 최대 24)
	for x in Game.cities.values():
		x["train"] = 10; x["used"] = 0; x["trained"] = false
	Game.facs["silla"]["gold"] = 0
	Game.auto_develop()
	_check(Game.cities_of("silla").all(func(x): return x["train"] <= 34), "자동 내정도 한 계절에 한 번만 훈련한다")
	var AI = load("res://scripts/core/ai.gd")
	for x in Game.cities.values():
		if x["f"] != "silla":
			for i in 3:
				AI.develop(Game, Game.facs[x["f"]], x, [])
	_check(Game.cities.values().all(func(x): return x["train"] <= 34), "컴퓨터 세력도 한 계절에 한 번만 훈련한다")

	# 다음 계절에는 다시 할 수 있다
	await Game.end_turn()
	_check(Game.cities_of("silla").all(func(x): return x["used"] > 0 or x["train"] >= 100 or Game.train_block(x).is_empty()), "다음 계절에는 다시 훈련할 수 있다")

	print("TRAIN_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
