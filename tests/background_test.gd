extends SceneTree
## 역사 배경 확인: 글의 사건·인물·이어지는 글이 실제로 있는지, 사건 창·갈림길·연표에서 창이 열리고 닫히는지 본다.
## 실행: godot --headless --path . --script res://tests/background_test.gd
## 폴더를 주면 화면도 저장: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/background_test.gd -- /tmp/shots

const BUTTON := "역사 배경"

var bad := 0
var main: Node
var Game: Node
var GameData: Node

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _snap(name: String) -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("background_%s.png" % name))
		RenderingServer.render_loop_enabled = false   # 저장할 때만 그린다 (소프트웨어 렌더링은 느리다)

func _top(n: Node) -> AcceptDialog:
	for c in n.get_children():
		if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
			return c
	return null

func _button(d: Node, text: String) -> Button:
	for b in d.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null

func _rich(d: Node) -> RichTextLabel:
	return d.find_children("*", "RichTextLabel", true, false)[0]

func _read_events(path: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(path))["events"]

## 모든 시대의 글: 가리키는 것이 다 있어야 한다.
func _check_data() -> void:
	for e in GameData.eras:
		if not FileAccess.file_exists("res://data/%s/backgrounds.json" % e["dir"]):
			continue
		GameData.roster = 3
		GameData.load_era(e["id"])
		var known := {"intro": true, "intro_carry": true}
		for f in GameData.factions:
			known["fall_" + f["id"]] = true
		for ev in GameData.forced_events + GameData.life_events + GameData.forks.get("forks", []):
			known[ev["id"]] = true
			if ev.has("script"):
				known[ev["script"]] = true
		# 갈림길에서 이어지는 원정은 사건 목록에 없고 이벤트 글만 있다 (예: liaodong_1388_start)
		for id in GameData.scripts:
			for suffix in ["_start", "_end"]:
				known[str(id).trim_suffix(suffix)] = true
		# 현대는 기업 가문 화면이 따로 가진 사건을 쓴다
		if FileAccess.file_exists("res://data/%s/corp_events.json" % e["dir"]):
			for ev in _read_events("res://data/%s/corp_events.json" % e["dir"]):
				known[ev["id"]] = true
		var ids: Array = GameData.people.map(func(p): return p["id"])
		var wrong: Array = []
		for b in GameData.backgrounds.values():
			for k in b.get("for", [b["id"]]):
				if not known.has(k):
					wrong.append("%s: 없는 사건 %s" % [b["id"], k])
			for p in b.get("people", []):
				if not p in ids:
					wrong.append("%s: 없는 인물 %s" % [b["id"], p])
			for s in b.get("see", []):
				if not GameData.backgrounds.has(s):
					wrong.append("%s: 없는 글 %s" % [b["id"], s])
			if b["sources"].is_empty() or not (b.has("before") and b.has("event") and b.has("after")):
				wrong.append("%s: 빠진 부분" % b["id"])
		_check(wrong.is_empty(), "%s 배경 글 %d편 %s" % [e["name"], GameData.backgrounds.size(), wrong])
	GameData.roster = 1

func _run() -> void:
	await _frames(10)
	main = current_scene
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	Game.met_path = ""
	Game.met.clear()
	_check_data()

	Game.new_game("silla")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	_check(GameData.background_of("naje_alliance_intro") == "naje_alliance" and GameData.background_of("없는 사건") == "", "사건 id로 배경 글을 찾는다")

	# 사건 창: 단추로 열고, 사람과 다른 글로 갔다가 돌아오고, 닫으면 사건 창이 그대로 남는다
	Game.story("naje_alliance_intro")
	main._show_stories()
	await _frames()
	var d := _top(main.ui)
	await _snap("story")
	_button(d, BUTTON).pressed.emit()
	await _frames()
	var h := _top(d)
	_check(h != null and d.visible, "사건 창 위에 역사 배경 창이 뜬다")
	var r := _rich(h)
	_check(r.get_parsed_text().contains("게임 속 전개와 다를 수 있습니다"), "결말 전에는 다를 수 있다고만 알린다")
	await _snap("window")
	var bar := r.get_v_scroll_bar()
	_check(bar.visible and bar.size.x >= 8, "글이 길면 스크롤 막대가 보인다")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = r.get_global_rect().get_center()
	h.push_input(wheel)
	await _frames()
	_check(bar.value > 0, "마우스 휠로 글이 내려간다")
	r.scroll_to_line(r.get_line_count() - 1)
	await _frames()
	await _snap("window_end")
	r.meta_clicked.emit("who:s04")
	_check(r.get_parsed_text().contains("김무력") and r.get_parsed_text().contains("돌아가기") and not r.text.contains("url=tree"), "사람을 누르면 백과 글로 바뀐다")
	await _frames()
	await _snap("person")
	r.meta_clicked.emit("back:")
	r.meta_clicked.emit("see:gwansan_554")
	_check(r.get_parsed_text().contains("관산성 싸움과 성왕의 죽음"), "이어지는 이야기로 간다")
	h.get_ok_button().pressed.emit()
	await _frames()
	_check(_top(d) == null and d.visible, "닫으면 사건 창으로 돌아온다")
	d.hide()
	await _frames()

	# 갈림길: 배경을 보고 나서도 고를 수 있다. 고른 결말에 따라 알림이 바뀐다
	var fk: Dictionary = GameData.forks["forks"].filter(func(f): return f["id"] == "naje_alliance")[0]
	Game.pending_choices.append(fk)
	main._after_events()
	await _frames()
	d = _top(main.ui)
	await _snap("fork")
	_button(d, BUTTON).pressed.emit()
	await _frames()
	_top(d).get_ok_button().pressed.emit()
	await _frames()
	_check(d.visible and not Game.pending_choices.is_empty(), "배경 창을 닫아도 갈림길은 그대로 기다린다")
	_button(d, fk["alts"][0]["label"]).pressed.emit()
	await _frames()
	d = _top(main.ui)
	_button(d, BUTTON).pressed.emit()
	await _frames()
	_check(_rich(_top(d)).get_parsed_text().contains("실제와 다르게 흘렀습니다"), "역사와 다른 길이면 그렇다고 알린다")
	await _snap("alt")
	d.hide()
	await _frames()
	_check(Game.now_event == "" and Game.chron[-1].get("bg", "") == "naje_alliance", "연표 줄에 배경이 붙는다")

	# 연표에서도 열린다
	main._on_chronicle()
	await _frames()
	d = _top(main.ui)
	await _snap("chronicle")
	_check(_rich(d).text.contains("url=naje_alliance|none"), "연표에 역사 배경 단추가 보인다")
	_rich(d).meta_clicked.emit("naje_alliance|none")
	await _frames()
	_check(_top(d) != null, "연표에서 배경 창이 열린다")
	d.hide()
	await _frames()

	# 글이 없는 사건에는 단추가 없다
	main._story_dialog({"id": "x", "title": "시험", "date": "", "lines": [{"who": "", "name": "", "text": "글"}]})
	await _frames()
	d = _top(main.ui)
	_check(_button(d, BUTTON) == null, "글이 없는 사건에는 단추가 없다")
	d.hide()
	await _frames()

	await _check_corp()

	print("BACKGROUND_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

## 현대 기업 가문: 사건 창, 선택 창, 연표에 같은 단추가 있고, 가상 역사에는 없다.
func _check_corp() -> void:
	main.sel_era = "contemporary"
	main._show_title()
	await _frames()
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_background_test.save"
	load("res://scripts/ui/corp_screen.gd").found(main, Corp.origins()[0])
	await _frames()
	for i in 2:   # 시작 설정, 창업 창
		_top(main.ui).get_ok_button().pressed.emit()
		await _frames()
	var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm"))[-1]
	var limit := 30
	while (s.busy or _top(main.ui) != null) and limit > 0:
		limit -= 1
		if _top(main.ui) != null:
			_top(main.ui).hide()
		await _frames()
	_check(limit > 0, "현대 첫 이야기 창이 닫힌다")
	s.c.stories.clear()
	s.c.prompts.clear()
	s.c.t = 0
	while not (s.c.year() == 1973 and s.c.season() == 0):
		s.c.t += 1
	s.c.fired.erase("hci")
	while s.c.prompts.is_empty() and s.c.year() == 1973:
		s.c._run_events()
		if s.c.prompts.is_empty():
			s.c.t += 1
	s.c.stories = s.c.stories.filter(func(st): return st["id"] == "corp_hci")
	s._after()
	await _frames()
	var d: AcceptDialog = _top(main.ui)
	_button(d, BUTTON).pressed.emit()
	await _frames()
	_check(_rich(_top(d)).get_parsed_text().contains("1973년 중화학공업화"), "현대 사건 창에서 배경 창이 열린다")
	await _snap("corp_background")
	_top(d).hide()
	await _frames()
	d.hide()
	await _frames()
	d = _top(main.ui)
	_check(d != null and _button(d, BUTTON) != null, "현대 선택 창에도 단추가 있다")
	await _snap("corp_choice")
	s.c.prompts.clear()
	_check(s.c.chron.any(func(e): return e.get("bg", "") == "hci"), "현대 연표 줄에 배경이 붙는다")
	_check(s._bg_link("hci").contains("url=hci") and s._bg_link("") == "", "현대 연표에 역사 배경 단추가 보인다")
	s.c.variant = "goguryeo"
	_check(s.c.background_of("imf") == "", "가상 역사에는 배경 글이 없다")
