extends SceneTree
## 근대에서 현대로 잇기: 시대 결산 창에서 넘어가 창업하고, 세계·가문·앞 시대의 선택이 남는지 본다 (docs/worlds.md).
## 실행: godot --headless --path . --script res://tests/legacy_test.gd
## 폴더를 주면 화면도 저장: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/legacy_test.gd -- /tmp/shots

var bad := 0
var main: Node
var Game: Node
var GameData: Node
var Corp: GDScript          # 자동 로드가 준비된 뒤에 읽는다
var Screen: GDScript

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _frames(n: int = 6) -> void:
	for i in n:
		await process_frame

func _snap(name: String) -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await _frames(4)
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("legacy_%s.png" % name))
		RenderingServer.render_loop_enabled = false

func _top() -> AcceptDialog:
	var out: AcceptDialog = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
			out = c
	return out

func _press(part: String) -> bool:
	var d := _top()
	if d == null:
		return false
	for b in d.find_children("*", "Button", true, false):
		if b.visible and b.text.contains(part):
			b.pressed.emit()
			await _frames()
			return true
	return false

func _text(d: Node) -> String:
	var t := ""
	for r in d.find_children("*", "RichTextLabel", true, false):
		t += r.get_parsed_text()
	for l in d.find_children("*", "Label", true, false):
		t += l.text
	return t

## 근대의 마지막 계절까지 온 판
func _modern(goguryeo: bool) -> void:
	Game.new_game("joseon", "modern", "nation")
	Game.stories.clear()
	if goguryeo:
		Game.advance_era()
		GameData.add_faction({"id": "goguryeo", "name": "고구려", "color": "#b03a2e", "capital": "pyeongyang", "gold": 2000, "food": 20000, "playable": true, "external": false, "difficulty": "보통", "desc": ""})
		Game._add_fac(GameData.faction_def("goguryeo"))
		for c in Game.cities_of("joseon"):
			c["f"] = "goguryeo"
		for g in Game.gens_of("joseon"):
			g["f"] = "goguryeo"
			g["royal"] = false
		Game.facs["joseon"]["alive"] = false
		Game.player = "goguryeo"
		Game.succeed("goguryeo")
		for n in ["gg_parliament", "gg_school"]:
			Game.facts[n] = 1900
		Game.mode = "clan"
		Game.lead = Game.found_clan("을지", "noble", "pyeongyang")
		Game.hero = Game.lead
		Game.lead = Game.people[Game.hero]["clan"]
		Game.start_t = 1897
		Game.best_prestige = 2000
	main._ensure_map()
	main._enter_game()
	Game.t = (1945 - Game.start_year) * 4
	Game.era_end = "year"
	main._after_events()
	await _frames()
	await _press("다음에 정한다")   # 나라로 하는 판은 결산에 앞서 나라의 단기 목표를 묻는다
	await _press("다음")   # 엔딩 창

## 지어낸 갈림길과 이야기는 가상 역사라고 적히고, 역사대로라는 말이나 역사 배경 단추가 없다
func _fiction() -> void:
	_top().hide()   # 결산 창은 잠시 접어 둔다
	await _frames()
	main.busy = false
	var fk: Dictionary = GameData.forks["forks"].filter(func(f): return f["id"] == "gg_parliament_1898")[0]
	Game.pending_choices.append(fk)
	main._after_events()
	await _frames()
	var d := _top()
	_check(d.title.begins_with("가상 역사의 갈림길") and not d.find_children("*", "Button", true, false).any(func(b): return b.text.contains("역사대로") or b.text == "역사 배경"), "갈림길 창에 가상 역사라고 적힌다")
	await _snap("fork")
	await _press("의회를 연다")
	d = _top()
	_check(d.title.begins_with("가상 역사 · ") and not d.find_children("*", "Button", true, false).any(func(b): return b.text == "역사 배경"), "이야기 창에 가상 역사라고 적히고 역사 배경 단추가 없다")
	_check(Game.chron[-1]["k"] == "fiction" and not Game.chron[-1].has("bg"), "연표에 가상 역사로 남는다")
	await _snap("story")
	d.hide()
	await _frames()
	Game.fired.erase("_era_prompt_year")
	main._after_events()
	await _frames()
	await _press("다음")   # 엔딩 창

func _run() -> void:
	await _frames(10)
	main = current_scene
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	Game.met_path = ""
	Corp = load("res://scripts/core/corp.gd")
	Screen = load("res://scripts/ui/corp_screen.gd")
	Corp.save_path = "user://save_legacy_test.save"

	# 1. 고구려가 이끈 세계
	await _modern(true)
	await _fiction()
	_check(Game.people[Game.facs["goguryeo"]["ruler"]]["name"].begins_with("고"), "왕족이 없어도 고씨가 왕위를 잇는다: %s" % Game.ruler_name("goguryeo"))
	_check(_top() != null and _text(_top()).contains("고구려가 이끈 세계"), "결산 창이 이어질 세계를 알린다")
	await _snap("end")
	_check(await _press("현대로 넘어간다"), "현대로 넘어간다를 고른다")
	await _snap("origin")
	_check(await _press("방직 기술자"), "출신을 고른다")
	await _snap("found")
	# 그만두면 근대의 판이 그대로 돌아온다
	_check(await _press("취소"), "창업을 그만둔다")
	_check(GameData.era_id == "modern" and Game.fname("goguryeo") == "고구려" and Game.leads("goguryeo"), "그만두면 근대의 판으로 돌아온다")
	Game.fired.erase("_era_prompt_year")
	main._after_events()
	await _frames()
	await _press("다음")
	await _press("현대로 넘어간다")
	await _press("방직 기술자")
	await _press("문을 연다")
	var s: Node = null
	for c in main.ui.get_children():
		if c.get_script() == Screen:
			s = c
	_check(s != null, "기업 화면이 열린다")
	if s != null:
		_check(s.c.variant == "goguryeo" and s.c.firm()["surname"] == "을지", "고구려의 현대에서 가문의 성씨로 시작한다 (%s, %s)" % [s.c.variant, s.c.firm()["surname"]])
		_check(s.c.firm()["rep"] > 37.9 and s.c.firm()["infl"] > 6.9, "이름값과 의회가 평판과 영향력이 된다 (%.1f, %.1f)" % [s.c.firm()["rep"], s.c.firm()["infl"]])
		_check(s.c.chron.filter(func(x): return str(x["t"]).begins_with("앞 시대의 유산")).size() == 2, "앞 시대의 선택 둘이 연표에 남는다")
		var pages := ""
		for i in 14:
			var d := _top()
			if d == null:
				break
			pages += _text(d)
			if _text(d).contains("을지씨의 후손"):
				await _snap("past")
			d.get_ok_button().pressed.emit()
			await _frames()
		_check(pages.contains("의회") and pages.contains("후손"), "첫 이야기에 유산이 나온다")
		_check(main.gone_modern(), "나라 화면은 물러난다")
		s.close()
		await _frames()

	# 2. 실제 역사의 근대에서는 실제 역사의 현대로 간다
	await _modern(false)
	_check(_text(_top()).contains("실제 역사의 1953년"), "실제 역사의 현대로 이어진다고 알린다")
	await _press("현대로 넘어간다")
	await _press("정미소 주인")
	await _press("문을 연다")
	s = null
	for c in main.ui.get_children():
		if c.get_script() == Screen and not c.is_queued_for_deletion():
			s = c
	_check(s != null and s.c.variant == "" and not s.c.stories.any(func(x): return x["id"] == "corp_legacy"), "가문 없이 나라로 한 판은 유산 없이 시작한다")
	print("LEGACY_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
