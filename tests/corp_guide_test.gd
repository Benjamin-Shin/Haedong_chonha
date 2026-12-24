extends SceneTree
## 현대 길잡이 시험: 새 놀이에서 시키는 대로 누르면 끝까지 넘어가는지, 귀띔과 도움말, 저장.
## 실행: godot --headless --path . --script res://tests/corp_guide_test.gd

var bad := 0
var errors := Errors.new()

## 스크립트 오류는 편집기에서 놀이를 멈추지만, 시험은 그냥 지나가므로 따로 센다
class Errors extends Logger:
	var list: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _initialize() -> void:
	OS.add_logger(errors)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame

func _dialogs() -> Array:
	return current_scene.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

func _shut() -> void:
	while not _dialogs().is_empty():
		_dialogs()[-1].hide()
		await _frames()

func _at(g, id: String) -> void:
	_check(g.current().get("id", "") == id, "걸음이 %s이어야 하는데 %s" % [id, g.current().get("id", "없음")])

func _run() -> void:
	await _frames(5)
	var main = current_scene
	var Corp = load("res://scripts/core/corp.gd")
	var Screen = load("res://scripts/ui/corp_screen.gd")
	Corp.save_path = "user://save_corp_guide_test.save"
	# 중간에 멈추면 끝없이 기다리지 않고 실패로 끝낸다
	create_timer(60.0).timeout.connect(func():
		print("CORP_GUIDE_TEST FAIL 끝나지 않는다")
		quit(1))
	main.sel_era = "contemporary"
	for org in Corp.origins():
		Corp.use_world("")
		var c = Corp.new()
		c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": org["id"], "city": org["city"]}, 7)
		c.stories.clear()
		c.prompts.clear()
		var s = Screen.open(main, c)
		await _frames()
		var g = s.guide
		_at(g, "goal")
		# 도시를 보다가 넘기면 사업 단추는 이미 지워졌다. 가리킬 곳이 없을 뿐 멈추지 않아야 한다
		s._on_city(org["city"])
		await _frames()
		g.next_btn.pressed.emit()
		_at(g, "business")
		_check(g.marks("business") is Array and g.marks("business").is_empty(), "지워진 단추는 가리키지 않는다")
		await _frames()
		s._select("")
		await _frames()
		_check(g.marks("business").size() == 1, "그룹 화면으로 돌아오면 사업을 가리킨다")
		g.next_btn.pressed.emit()
		_at(g, "city")
		_check(not g.next_btn.visible, "누를 것이 있는 걸음에는 다음 단추가 없다")
		_check(g.marks("city").size() == 1, "도시를 가리킨다")
		s._on_city(org["city"])
		_at(g, "build")
		_check(g.marks("build").size() == 1, "짓기 단추를 가리킨다")
		var r: Dictionary = c.act_build(org["city"], org["ind"], 1)
		_check(r["ok"], "시킨 대로 지을 수 있어야 한다: " + r["msg"])
		s._select("")
		_at(g, "end")
		while c.t < 2:
			c.end_turn()
			c.stories.clear()
			c.prompts.clear()
			s.refresh()
			if c.t == 1:
				_at(g, "wait")
		_check(c.firm()["distress"] == 0, "길잡이를 따르면 자금난에 빠지지 않는다")
		_at(g, "judge")
		g.next_btn.pressed.emit()
		_at(g, "family")
		s._on_family()
		await _frames()
		_at(g, "second")
		await _shut()
		# 저장하고 이어 해도 그 걸음에서 시작한다
		c.save_game()
		var c2 = Corp.new()
		c2.load_game()
		_check(c2.guide["step"] == c.guide["step"], "길잡이가 저장된다")
		c.firm()["plants"].append({"city": org["city"], "ind": "food" if org["ind"] != "food" else "textile", "cap": 1.0, "at": 99})
		s.refresh()
		_at(g, "free")
		g.next_btn.pressed.emit()
		# 귀띔: 급한 것이 먼저, 한 번 읽으면 다시 나오지 않는다
		c.firm()["labor"] = 30.0
		c.firm()["distress"] = 1
		s.refresh()
		_at(g, "debt")
		g.next_btn.pressed.emit()
		_check(g.current().get("id", "") != "debt", "읽은 귀띔은 다시 나오지 않는다")
		c.firm()["distress"] = 0
		g._on_off()
		_check(not g.panel.visible, "길잡이 끄기")
		# 도움말: 항목마다 글이 있고, 채우지 못한 자리가 없다
		s._on_help()
		await _frames()
		_check(_dialogs().size() == 1, "도움말 창이 열린다")
		for x in g.topics + g.steps + g.tips:
			var t: String = g.fill(x["text"])
			_check(t.length() > 20 and not "{" in t and not "(를)" in t, "글 " + x["id"])
		await _shut()
		g.restart()
		_check(g.panel.visible and g.current()["id"] == "goal", "길잡이 다시 보기")
		s.close()
		await _frames()
	# 길잡이가 생기기 전에 저장한 판
	Corp.use_world("")
	var old = Corp.new()
	old.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	old.t = 60
	old.stories.clear()
	old.prompts.clear()
	old.guide = {}
	var s2 = Screen.open(main, old)
	await _frames()
	s2.guide.next_btn.pressed.emit()
	s2.guide.next_btn.pressed.emit()
	_at(s2.guide, "judge")
	_check(errors.list.is_empty(), "스크립트 오류 %d번: %s" % [errors.list.size(), errors.list.slice(0, 2)])
	OS.remove_logger(errors)
	print("CORP_GUIDE_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
