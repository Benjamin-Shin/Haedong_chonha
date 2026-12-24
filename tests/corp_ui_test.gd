extends SceneTree
## 현대 화면 시험: 창업 창부터 결산까지, 뜨는 창마다 아무 단추나 누르며 끝까지 간다. 단추마다 여는 창도 한 번씩 연다.
## 실행: godot --headless --path . --script res://tests/corp_ui_test.gd [-- 0]     (한 판만: 0 현대에서 미래까지, 1 가상 역사, 2 미래에서 시작. 둘째 값은 난수의 씨)

var bad := 0
var pressed := {}   # 앞날 창에서 누른 단추

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _dialogs() -> Array:
	return current_scene.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

## 맨 위 창에서 고를 것이 있으면 아무거나 누르고, 없으면 확인을 누른다.
func _press() -> void:
	var d: AcceptDialog = _dialogs()[-1]
	var bs: Array = d.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not b is OptionButton and b.text != "역사 배경")
	_check(not bs.is_empty(), "누를 단추가 없는 창: " + d.title)
	if bs.is_empty():
		d.hide()
		return
	bs.pick_random().pressed.emit()

## 앞날 창에서 결재 단추 하나를 누르고, 창이 그대로 있으면 닫는다.
func _act_in_window() -> void:
	await process_frame
	var ds := _dialogs().filter(func(d): return d.title.begins_with("앞날"))
	if ds.is_empty():
		return
	var bs: Array = ds[0].find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not b.toggle_mode and b.text != "닫기")
	if not bs.is_empty():
		var b: Button = bs.pick_random()
		pressed[b.text.split(" ")[0]] = pressed.get(b.text.split(" ")[0], 0) + 1
		b.pressed.emit()
		await process_frame
	if ds[0].visible:
		ds[0].hide()

func _settle(limit: int = 400) -> void:
	var idle := 0
	while idle < 3 and limit > 0:
		limit -= 1
		await process_frame
		if _dialogs().is_empty():
			idle += 1
		else:
			idle = 0
			_press()
	_check(limit > 0, "창이 끝없이 뜬다: " + str(_dialogs().map(func(d): return d.title)))

func _run() -> void:
	for i in 5:
		await process_frame
	seed(int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 11)
	var main = current_scene
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_corp_test.save"
	var args := OS.get_cmdline_user_args()
	for run in (range(3) if args.is_empty() else [int(args[0])]):
		main.sel_era = "future" if run == 2 else "contemporary"
		main._show_title()
		await process_frame
		load("res://scripts/ui/corp_screen.gd").found(main, load("res://scripts/core/future.gd").data()["origins"][3] if run == 2 else Corp.origins()[run])
		await process_frame
		# 시작 설정: 둘째 판은 가상 역사를 켜고 시작한다
		if run == 1:
			_dialogs()[-1].find_children("*", "CheckBox", true, false)[0].button_pressed = true
		_dialogs()[-1].get_ok_button().pressed.emit()
		for i in 4:
			await process_frame
		_dialogs()[-1].get_ok_button().pressed.emit()
		for i in 4:
			await process_frame
		var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[-1]
		await _settle()
		_check(s.c.variant == ("goguryeo" if run == 1 else ""), "가상 역사 설정")
		_check(("pyeongyang" in s.c.open_cities()) == (run == 1), "평양이 열리는 것은 가상 역사뿐이다")
		if run == 1:
			# 저장하고 나갔다가 이어 해도 같은 세상이어야 한다
			s.c.save_game()
			s.close()
			for i in 3:
				await process_frame
			_check(root.get_node("GameData").variant == "", "나가면 가상 역사가 꺼진다")
			main.title_screen.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("저장된 기업 이어하기"))[0].pressed.emit()
			for i in 4:
				await process_frame
			s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[-1]
			_check(s.c.variant == "goguryeo" and "pyeongyang" in s.c.open_cities() and s.c.city_def("seoul")["name"] == "한성", "이어 하기")
			await _settle()
		var bot = load("res://tests/corp_test.gd").new()
		var ends := 0
		while is_instance_valid(s) and not s.is_queued_for_deletion() and ends < 620:
			ends += 1
			if run != 1:
				s.c.firm()["cash"] = maxf(s.c.firm()["cash"], s.c.scale() * 3)   # 아무 단추나 누르다 부도가 나면 뒤를 볼 수 없다
				bot._play_turn(s.c, true)   # 끝까지 살아남게 자동으로 두고, 창만 누른다
			var fns: Array = [s._on_rivals, s._on_market, s._on_money, s._on_family, s._on_gov, s._on_chronicle, s._on_build.bind("busan"), s._on_business.bind(s.c.businesses(s.c.firm())[0])]
			if s.c.stage == "future":
				_check(s.spots["future"].visible and s.guide.steps.size() == 5, "미래의 앞날 단추와 길잡이")
				s.c.firm()["cash"] = maxf(s.c.firm()["cash"], s.c.scale() * 60)   # 앞날의 단추를 모두 눌러 보게 돈과 결재를 넉넉히 준다
				var tabs := ["crisis", "tech", "moon", "mars", "union", "score"]
				load("res://scripts/ui/future_window.gd").last = tabs[ends % 6]
				for k in 3:
					if is_instance_valid(s) and not s.is_queued_for_deletion() and s.c.over == "" and not s.busy:
						s.c.ap = maxi(s.c.ap, 1)
						s._on_future()
						await _act_in_window()
						await _settle()
				if not is_instance_valid(s) or s.is_queued_for_deletion():
					break
			if run == 1 or ends % 10 == 0:
				fns[ends % fns.size()].call()
				await _settle()
			if not is_instance_valid(s) or s.is_queued_for_deletion():
				break
			s._on_city(["seoul", "pyeongyang", "busan", "jeju"][ends % 4])
			s._select("")
			s._on_end(1)
			await _settle()
			if not is_instance_valid(s) or s.is_queued_for_deletion():
				# 현대를 마치고 미래로 넘어가면 새 화면이 열린다
				var next: Array = main.ui.get_children().filter(func(x): return x.has_method("_side_firm") and not x.is_queued_for_deletion())
				if next.is_empty() and run == 0 and ends < 400:
					# "오늘은 여기까지"를 골랐다: 시작 화면에서 이어하면 미래의 첫 계절이다
					main.title_screen.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("저장된 기업 이어하기") and not b.is_queued_for_deletion())[-1].pressed.emit()
					for i in 4:
						await process_frame
					next = main.ui.get_children().filter(func(x): return x.has_method("_side_firm") and not x.is_queued_for_deletion())
					await _settle()
					print("저장해 두었다가 미래를 이어 간다")
				if next.is_empty():
					break
				s = next[-1]
				_check(s.c.stage == "future" and root.get_node("GameData").era_id == "future", "미래로 넘어간 화면")
		print("판 ", run + 1, ": ", ends, "계절, 끝 ", s.c.over if is_instance_valid(s) else "닫힘", " ", pressed)
		if run != 1:
			for k in ["낮추기", "연구", "힘을"]:
				_check(pressed.has(k), "앞날 창에서 누르지 못한 단추 " + k)
		var last = Corp.new()
		if run != 1:
			_check(last.load_game() and last.stage == "future" and last.year() > 2030, "미래까지 이어졌다")
		bot.free()
		for i in 3:
			await process_frame
		_check(main.title_screen.visible, "끝나고 시작 화면으로 돌아가지 않았다")
	# 다른 시대로 돌아가도 지도가 멀쩡한지
	main.sel_era = "four_kingdoms"
	main._show_title()
	await process_frame
	_check(main.map_view.visible, "다른 시대의 지도가 숨어 있다")
	print("CORP_UI_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
