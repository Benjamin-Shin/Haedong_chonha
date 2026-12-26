extends SceneTree
## ESC 메뉴 시험: 진짜 ESC 키로 열고 닫기, 떠 있는 창과 대상 고르기의 취소가 먼저인지, 저장, 옵션, 나가기. 옛 시대, 현대, 싸움.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/game_menu_test.gd -- /tmp/shots   (--headless도 됨. 폴더를 주면 PNG도 저장)
## 저장 칸은 끝나고 되돌린다.

var bad := 0
var main
var G
var quits := 0
# 자동 로드를 쓰는 스크립트는 놀이가 뜬 뒤에 읽어야 한다
var menu_script
var corp_script

## 스크립트 오류는 놀이를 멈추지 않고 지나가므로 따로 센다 (편집기에서는 여기서 멈춘다)
class Errors extends Logger:
	var seen: Array = []
	func _log_error(_fn: String, file: String, line: int, code: String, why: String, _edit: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s" % [file, line, why if why != "" else code])

var errors := Errors.new()

func _initialize() -> void:
	OS.add_logger(errors)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _open() -> AcceptDialog:
	var ds: Array = main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible and not d.is_queued_for_deletion())
	return ds.back() if not ds.is_empty() else null

func _title() -> String:
	return _open().title if _open() != null else ""

func _esc() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		Input.parse_input_event(e)
		await _frames()

## 떠 있는 창에서 이 글의 단추를 누른다
func _press(text: String) -> void:
	var d := _open()
	if d != null:
		for b in d.find_children("*", "Button", true, false):
			if b.text == text:
				if b.disabled:
					_check(false, "막힌 단추: " + text)
				b.pressed.emit()
				await _frames()
				return
	_check(false, "단추가 없음: %s (창 %s)" % [text, _title()])

func _button(text: String) -> Button:
	return _open().find_children("*", "Button", true, false).filter(func(b): return b.text == text)[0]

func _shut() -> void:
	while _open() != null:
		_open().hide()
		await _frames(3)

func _bar_texts(n: Node) -> Array:
	return n.find_children("*", "Button", true, false).map(func(b): return b.text)

func _snap(name: String) -> void:
	var a = OS.get_cmdline_user_args()
	if a.size() > 0 and DisplayServer.get_name() != "headless":
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0].path_join("menu_%s.png" % name))

func _old_eras() -> void:
	await _title_menu()
	G.new_game("silla", "north_south")
	G.stories.clear()
	main.sel_era = "north_south"
	main._ensure_map()
	main._enter_game()
	await _frames()
	_check(not "저장" in _bar_texts(main.hud) and "메뉴" in _bar_texts(main.hud), "위쪽에 저장이 없고 메뉴가 있다")
	await _esc()
	_check(_title() == "메뉴", "ESC로 연다")
	await _snap("old")
	await _esc()
	_check(_open() == null, "ESC로 닫는다")
	# 떠 있는 창이 먼저
	main._on_chronicle()
	await _frames()
	await _esc()
	_check(_open() == null, "연표가 떠 있으면 연표만 닫는다")
	# 대상 고르기의 취소가 먼저
	main.selected = G.capital("silla")
	main._set_mode("attack")
	await _esc()
	_check(main.mode == "" and _open() == null, "공격할 도시 고르기를 먼저 취소한다")
	main.busy = true
	await _esc()
	_check(_open() == null, "턴이 도는 중에는 열지 않는다")
	main.busy = false
	# 저장
	DirAccess.remove_absolute(G.SAVE_PATH)
	await _esc()
	await _press("저장")
	_check(FileAccess.file_exists(G.SAVE_PATH) and _title() == "메뉴", "저장하고 메뉴에 남는다")
	await _snap("saved")
	# 옵션
	await _press("옵션")
	_check(_title() == "옵션", "옵션 창")
	_check(_bar_texts(_open()).any(func(t): return t.begins_with("전체 화면")), "옵션에 전체 화면 칸")
	await _snap("options")
	var cb: CheckBox = _open().find_children("*", "CheckBox", true, false).filter(func(b): return "왕 교체" in b.text)[0]
	var was: bool = main.crown_log_only
	cb.button_pressed = not was
	_check(main.crown_log_only != was and main._load_crown_log_only() != was and main.crown_cb.button_pressed != was, "왕 교체 설정이 저장되고 기록 위의 체크도 따라온다")
	cb.button_pressed = was
	var Sfx = root.get_node("Sfx")
	var vol: float = Sfx.volume
	var s: HSlider = _open().find_children("*", "HSlider", true, false)[0]
	s.value = 35
	await _esc()
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	_check(is_equal_approx(cf.get_value("sound", "effects"), 0.35), "음량이 설정 파일에 남는다")
	Sfx.set_volume(vol)
	Sfx.save_settings()
	_check(_title() == "메뉴", "옵션을 닫으면 메뉴로 돌아온다")
	# 저장했으면 묻지 않고 나간다
	await _press("초기 화면으로")
	_check(main.title_screen.visible and not main.hud.visible and _open() == null, "저장한 뒤에는 바로 초기 화면으로")
	await _snap("title")
	await _press_title("저장된 게임 이어하기")
	_check(main.hud.visible and G.player == "silla", "이어하기")
	# 저장하지 않았으면 묻는다
	await _esc()
	await _press("바탕화면으로")
	_check(_title() == "바탕화면으로" and quits == 0, "저장하지 않았으면 묻는다")
	await _snap("ask")
	await _press("취소")
	_check(_title() == "메뉴" and quits == 0, "취소하면 메뉴로")
	DirAccess.remove_absolute(G.SAVE_PATH)
	await _press("바탕화면으로")
	await _press("저장하지 않고 나간다")
	_check(quits == 1 and not FileAccess.file_exists(G.SAVE_PATH), "저장하지 않고 끈다")
	await _esc()
	await _press("바탕화면으로")
	await _press("저장하고 나간다")
	_check(quits == 2 and FileAccess.file_exists(G.SAVE_PATH), "저장하고 끈다")

## 시작 화면의 ESC 메뉴: 도전, 업적, 창작마당, 옵션(언어), 게임 종료
func _title_menu() -> void:
	var bare := _bar_texts(main.title_screen)
	_check(not ["도전", "업적", "창작마당", "옵션", "게임 종료", "English"].any(func(t): return t in bare), "시작 화면에 흩어진 단추가 없다")
	await _snap("title_bare")
	await _esc()
	_check(_title() == "메뉴", "시작 화면에서도 ESC로 연다")
	await _snap("title_menu")
	await _esc()
	_check(_open() == null, "시작 화면의 메뉴를 ESC로 닫는다")
	await _press_title("메뉴 (ESC)")
	_check(_title() == "메뉴", "단추로도 연다")
	for x in ["업적", "창작마당"]:
		await _press(x)
		_check(_title() == x, "시작 화면의 " + x)
		await _esc()
		_check(_title() == "메뉴" and main.title_screen.visible, x + "을 닫으면 메뉴로")
	await _press("도전")
	_check(_title() == "도전", "시작 화면의 도전")
	await _esc()
	_check(_open() == null, "도전을 닫으면 시작 화면으로")
	await _esc()
	await _press("옵션")
	var Sfx = root.get_node("Sfx")
	var was = FileAccess.get_file_as_bytes(Sfx.SETTINGS) if FileAccess.file_exists(Sfx.SETTINGS) else null
	var bg: String = main.title_bg
	await _press("English")
	_check(I18n.lang == "en" and main.title_bg == bg and _title() == "옵션", "옵션에서 언어를 바꾸고, 배경 그림은 그대로다")
	await _snap("title_options_en")
	await _press("한국어")
	_check(I18n.lang == "ko", "한국어로 돌아온다")
	await _esc()
	if was != null:
		FileAccess.open(Sfx.SETTINGS, FileAccess.WRITE).store_buffer(was)
	else:
		DirAccess.remove_absolute(Sfx.SETTINGS)
	await _press("게임 종료")
	_check(quits == 1 and _open() == null, "시작 화면의 게임 종료")
	quits = 0

func _press_title(text: String) -> void:
	main.title_screen.find_children("*", "Button", true, false).filter(func(b): return b.text == text and not b.is_queued_for_deletion())[0].pressed.emit()
	await _frames()

## 시작 화면으로 나간 뒤 지도가 끝난 판을 그리다 멈추지 않는지: 이어 온 세력이 있는 판, 다른 시대 고르기, 멸망
func _back_to_title() -> void:
	G.new_game("goguryeo", "four_kingdoms")
	G.t = 600
	G.era_end = "end"
	G.advance_era()
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	await _frames()
	_check(G.era_id == "north_south" and not root.get_node("GameData").extra_factions.is_empty(), "이어 온 세력이 있는 판")
	await _esc()
	await _press("초기 화면으로")
	await _press("저장하고 나간다")
	await _frames(10)
	for era in ["조선", "현대", "사국시대"]:
		await _press_title(era)
		await _frames(10)
	_check(main.title_screen.visible and G.cities.is_empty(), "시작 화면에는 끝난 판이 남지 않는다")
	await _press_title("저장된 게임 이어하기")
	await _frames(10)
	_check(main.hud.visible and G.player == "goguryeo" and G.era_id == "north_south", "다른 시대를 보다가도 이어하기")
	# 멸망하면 저장 칸에 끝난 판이 남는다
	G.over = true
	main._after_events()
	await _frames()
	await _shut()
	await _frames(10)
	_check(main.title_screen.visible and G.cities.is_empty() and "goguryeo" in FileAccess.get_file_as_string(G.SAVE_PATH), "멸망 뒤에도 저장 칸은 비지 않는다")
	await _press_title("끝난 게임의 결말 보기")
	await _frames(10)
	_check(_title() == "엔딩", "끝난 판은 결말을 다시 보여 준다")
	await _shut()
	await _frames(10)
	_check(main.title_screen.visible, "결말을 닫으면 시작 화면으로")

## 2130년에 끝난 기업의 저장(t는 2131년 봄), 2100년에 끝나던 예전 저장, 2029년 결산 뒤의 저장이 시작 화면에 어떻게 보이는지
func _corp_ended() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	var was: String = Corp.save_path
	Corp.save_path = "user://save_menu_test.save"
	Corp.use_world("", "future")
	var c = Corp.new()
	c.new_future({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "orbit", "city": "daejeon"}, 7)
	c.stories.clear()
	c.prompts.clear()
	c.t = (2131 - 2030) * 4
	c.over = "end"
	c.save_game()
	await _press_title("사국시대")
	await _press_title("미래")
	await _frames(10)
	await _snap("title_corp_ended")
	await _press_title("끝난 기업의 결말 보기 · 새벽상회, 2130년 겨울")
	await _frames(10)
	_check(_title() == "결산", "끝난 기업은 결산을 다시 보여 준다")
	await _snap("corp_ended")
	await _shut()
	await _frames(10)
	_check(main.title_screen.visible and Corp.saved_info()["over"], "결산을 닫아도 끝난 판으로 남는다")
	# 2100년에 끝나던 예전 저장은 2101년 봄부터 이어진다
	c.t = (2101 - 2030) * 4
	c.end_year = 2100
	c.save_game()
	await _press_title("사국시대")
	await _press_title("미래")
	await _frames(10)
	await _press_title("저장된 기업 이어하기 · 새벽상회, 2101년 봄")
	await _frames(10)
	_check("세기를 넘어" in _title(), "예전 저장은 중간 결산부터 이어진다")
	for s in main.ui.get_children().filter(func(x): return x.has_method("_side_firm")):
		s.close()
	await _shut()
	await _frames(10)
	# 2029년 결산을 마친 판은 미래의 첫 계절로 남아 이어진다
	Corp.use_world("", "contemporary")
	c = Corp.new()
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, 7)
	c.t = (2030 - 1953) * 4
	c.over = "end"
	_check(c.date_str() == "2029년 겨울", "현대 결산의 날짜")
	c.enter_future()
	c.save_game()
	var info: Dictionary = Corp.saved_info()
	_check(info["when"] == "2030년 봄" and not info["over"], "미래로 이어지는 저장")
	DirAccess.remove_absolute(Corp.save_path)
	Corp.save_path = was

func _fight() -> void:
	G.new_game("silla", "four_kingdoms")
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.auto_battles = false
	var src := ""
	var tgt := ""
	for c in G.cities_of("silla"):
		for n in root.get_node("GameData").adj[c["id"]]:
			if G.cities[n]["f"] != "silla" and not G.gens_in(c["id"], "silla").is_empty():
				src = c["id"]
				tgt = n
	_check(src != "", "싸울 곳")
	G.cities[src]["tr"] = 9000
	G.attack(G.cities[src], G.cities[tgt], G.gens_in(src, "silla")[0]["id"], 8000, "front")
	await _frames(10)
	await _press("직접 싸운다")
	var sc = main.ui.get_children().filter(func(x): return x.has_signal("_said"))[0]
	await _esc()
	_check(_title() == "메뉴", "싸움에서 취소할 것이 없으면 메뉴")
	_check(_button("저장").disabled and _button("초기 화면으로").disabled, "싸우는 중에는 저장과 초기 화면을 막는다")
	await _snap("fight")
	await _press("바탕화면으로")
	await _press("취소")
	await _esc()
	_check(_open() == null and is_instance_valid(sc) and quits == 2, "싸움으로 돌아온다")
	sc.board.chosen = sc.sk.units.filter(func(u): return u["side"] == sc.sk.me)[0]
	await _esc()
	_check(sc.board.chosen == null and _open() == null, "부대를 골랐으면 그것부터 취소한다")
	sc.board.cancelled.emit()
	await _frames()
	_check(_open() == null, "오른쪽 단추는 메뉴를 열지 않는다")
	# 싸움 시작 뒤 우리 차례
	sc._said.emit("start", null)
	while sc._btn["end"].disabled:
		await process_frame
	await _esc()
	_check(_title() == "메뉴", "우리 차례에서도 메뉴")
	await _esc()
	sc.queue_free()
	await _frames()
	main.map_view.visible = true

func _corp() -> void:
	main.sel_era = "contemporary"
	main._show_title()
	var c = corp_script.new()
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "sex": "m", "origin": corp_script.origins()[0]["id"], "city": corp_script.origins()[0]["city"]})
	var s = load("res://scripts/ui/corp_screen.gd").open(main, c)
	await _frames()
	await _shut()
	var texts := _bar_texts(s)
	_check(not "저장" in texts and not "처음으로" in texts and "메뉴" in texts, "현대: 저장과 처음으로가 없고 메뉴가 있다")
	await _esc()
	_check(_title() == "메뉴", "현대: ESC로 연다")
	await _snap("corp")
	await _press("옵션")
	var cb: CheckBox = _open().find_children("*", "CheckBox", true, false).filter(func(b): return "길잡이" in b.text)[0]
	await _snap("corp_options")
	cb.button_pressed = false
	_check(not s.guide.panel.visible, "현대: 길잡이 끄기")
	cb.button_pressed = true
	_check(s.guide.panel.visible, "현대: 길잡이 켜기")
	await _esc()
	await _esc()
	_check(_open() == null, "현대: ESC로 닫는다")
	s._on_help()
	await _frames()
	await _esc()
	_check(_open() == null, "현대: 도움말이 떠 있으면 도움말만 닫는다")
	await _esc()
	await _press("초기 화면으로")
	await _press("저장하고 나간다")
	await _frames()
	_check(FileAccess.file_exists(corp_script.save_path) and main.title_screen.visible and not is_instance_valid(s), "현대: 저장하고 초기 화면으로")

func _run() -> void:
	await _frames(10)
	main = current_scene
	G = root.get_node("Game")
	G.met_path = ""
	seed(7)
	menu_script = load("res://scripts/ui/game_menu.gd")
	corp_script = load("res://scripts/core/corp.gd")
	menu_script.quit = func(): quits += 1
	corp_script.save_path = "user://save_menu_test.save"
	var old = FileAccess.get_file_as_bytes(G.SAVE_PATH) if FileAccess.file_exists(G.SAVE_PATH) else null
	await _old_eras()
	await _back_to_title()
	await _corp_ended()
	await _fight()
	await _corp()
	DirAccess.remove_absolute(corp_script.save_path)
	DirAccess.remove_absolute(G.SAVE_PATH)
	if old != null:
		FileAccess.open(G.SAVE_PATH, FileAccess.WRITE).store_buffer(old)
	_check(errors.seen.is_empty(), "스크립트 오류 없음")
	for e in errors.seen.slice(0, 10):
		print("  ", e)
	print("GAME_MENU_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
