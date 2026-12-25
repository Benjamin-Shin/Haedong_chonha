extends SceneTree
## 창작마당 시험: 본보기 꾸러미, 검사기가 막는 것, 판에 넣기와 저장, 압축 파일. 규칙은 docs/mods.md
## 실행: godot --headless --path . --script res://tests/mods_test.gd

class Errors extends Logger:
	var seen: Array = []
	func _log_error(_fn: String, file: String, line: int, code: String, why: String, _edit: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s" % [file, line, why if why != "" else code])

var errors := Errors.new()
var bad := 0
var Game: Node
var GameData: Node
var M
var C
var Win
var tmp := ""

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()

func _run() -> void:
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	M = load("res://scripts/core/mods.gd")
	C = load("res://scripts/core/mod_check.gd")
	Win = load("res://scripts/ui/mod_window.gd")
	Game.met_path = ""
	tmp = OS.get_temp_dir().path_join("haedong_mods_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	_check(M.samples("Windows", "C:/g/haedong.exe") == "C:/g/mods", "본보기는 실행 파일 옆")
	_check(M.samples("macOS", "/g/해동천하.app/Contents/MacOS/해동천하") == "/g/해동천하.app/Contents/Resources/mods", "맥의 본보기는 앱 안")
	_checker()
	_files()
	await _play()
	_start()
	_zip()
	_clean(tmp)
	_check(errors.seen.is_empty(), "스크립트 오류가 없다 %s" % [errors.seen.slice(0, 5)])
	print("MODS_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

func _clean(d: String) -> void:
	for s in DirAccess.get_directories_at(d):
		_clean(d.path_join(s))
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)

func _write(path: String, v: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if v is PackedByteArray:
		f.store_buffer(v)
	else:
		f.store_string(v if v is String else JSON.stringify(v))

var _n := 0
## 멀쩡한 꾸러미에 files를 덮어써서 검사한다
func _pack(files: Dictionary) -> Object:
	_n += 1
	var d := tmp.path_join("p%d" % _n)
	_write(d.path_join("mod.json"), {"id": "test_a", "name": "가", "author": "나", "version": "1", "eras": ["joseon"]})
	for f in files:
		_write(d.path_join(f), files[f])
	return C.run(d)

func _refused(files: Dictionary, word: String, what: String) -> void:
	var c = _pack(files)
	_check(not c.ok() and c.errors.any(func(e): return word in e), "막는다: %s %s" % [what, c.errors.slice(0, 2)])

func _ev(more: Dictionary) -> Dictionary:
	return {"events.json": {"events": [{"id": "test_a_e", "year": 1450, "season": 1, "needs": {}, "chron": "일", "effects": [{"type": "gold", "faction": "joseon", "add": 1}]}.merged(more, true)]}}

func _man(more: Dictionary) -> Dictionary:
	return {"people.json": {"people": [{"id": "test_a_p", "name": "아무개", "gender": "m", "faction": "joseon", "home": "hanseong", "stats": {"lead": 1, "war": 1, "int": 1, "pol": 1, "cha": 1}, "appear": 1400, "death": 1450}.merged(more, true)]}}

func _checker() -> void:
	for n in ["sejong10", "our_family", "gaya_river"]:
		var c = C.run(ProjectSettings.globalize_path("res://mods/" + n))
		_check(c.ok() and c.warns.is_empty() and c.has_story(), "본보기 %s %s" % [n, c.errors + c.warns])
	_check(_pack({}).ok() and _pack(_ev({})).ok() and _pack(_man({})).ok(), "멀쩡한 꾸러미는 켤 수 있다")
	_refused({"people.json": "{\"people\": [\n{"}, "번째 줄", "끊긴 JSON")
	_refused({"people.json": "[]"}, "{ }", "바깥이 목록")
	_refused({"mod.json": {"id": "Test A", "name": "가", "author": "나", "version": "1"}}, "영문", "번호")
	_refused({"mod.json": {"id": "test_a", "name": "가", "author": "나", "version": "1", "eras": ["future"]}, "events.json": {"events": []}}, "미래", "미래의 이야기")
	_refused({"mod.json": {"id": "test_a", "name": 3, "author": ["나"], "version": "1", "eras": 5}}, "글을", "엉뚱한 갈래")
	_refused(_ev({"needs": {"alvie": ["joseon"]}}), "모르는 조건", "조건의 오타")
	_refused(_ev({"needs": {"alive": "joseon"}}), "목록", "조건의 꼴")
	_refused(_ev({"effects": [{"type": "move_people", "people": ["nobody"], "to": "joseon"}]}), "없는 인물", "없는 인물")
	_refused(_ev({"effects": [{"type": "gold", "faction": "narnia", "add": 1}]}), "없는 나라", "없는 나라")
	_refused(_ev({"effects": [{"type": "gold", "faction": "joseon", "add": 1e12}]}), "까지", "너무 큰 수")
	_refused(_ev({"effects": [{"type": "gold", "faction": "joseon"}]}), "빠졌", "빠진 칸")
	var woe := {"type": "calamity", "faction": "joseon", "cities": ["hanseong"], "loyalty": -5, "at": "hanseong"}
	_refused(_ev({"effects": [woe.merged({"woe": {"k": "comet"}})]}), "가운데", "모르는 재해")
	_refused(_ev({"effects": [woe.merged({"woe": {"k": "flood", "boo": 1}})]}), "모르는 칸", "재해의 모르는 칸")
	_check(_pack(_ev({"effects": [woe.merged({"woe": {"k": "flood", "hurt": true}})]})).ok(), "자연재해로 이어지는 재난")
	_refused(_ev({"effects": [{"type": "boom"}, 3]}), "모르는 효과", "모르는 효과")
	_refused(_ev({"year": 1200}), "때가 아닙니다", "다른 시대의 해")
	_refused(_ev({"id": "sejong_1418"}), "시작해야", "게임의 번호")
	_refused(_ev({"replaces": ["none_such"]}), "없는 사건", "없는 사건 끄기")
	_refused(_ev({"requires_facts": ["none_such"]}), "없는 사실", "없는 사실")
	_refused(_ev({"chron": "[url=x]눌러[/url]"}), "대괄호", "꾸밈 표시")
	_refused(_ev({"chron": "{ruler:joseon}"}), "자리표시", "연표의 자리표시")
	_refused(_ev({"script": "test_a_none"}), "없는 글", "없는 글")
	_refused({"events.json": {"events": [], "scripts": [{"id": "test_a_s", "title": "가", "lines": [{"text": "{city:atlantis}"}]}]}}, "없는 성", "글 속의 없는 성")
	_refused({"events.json": {"events": [], "scripts": [{"id": "test_a_s", "title": "가", "lines": "줄"}]}}, "목록", "글의 꼴")
	_refused(_man({"id": "someone"}), "시작해야", "인물 번호")
	_refused(_man({"stats": {"lead": 900, "war": 1, "int": 1, "pol": 1, "cha": 1}}), "까지", "능력치")
	_refused(_man({"death": 1390}), "뒤여야", "죽은 뒤에 등장")
	_refused(_man({"ruler": true}), "모르는 칸", "모르는 칸")
	_refused({"start.json": {"name": "가", "desc": "나", "owners": {"hanseong": "narnia"}}}, "없는 나라", "판도의 없는 나라")
	# 엉뚱한 것을 아무 데나 넣어도 검사기가 멈추지 않는다
	for junk in [null, 3, "x", [], {}, [[]], {"a": 1}, true]:
		for k in ["id", "year", "needs", "effects", "chron", "script", "replaces", "era"]:
			_pack(_ev({k: junk}))
		for k in ["id", "name", "stats", "faction", "home", "appear", "father", "era"]:
			_pack(_man({k: junk}))
		for k in ["owners", "factions", "relations", "vassals", "rulers", "era"]:
			_pack({"start.json": {"name": "가", "desc": "나", k: junk}})
		_pack({"events.json": {"events": junk, "scripts": junk}, "people.json": {"people": junk, "clans": junk}})
	_check(errors.seen.is_empty(), "엉뚱한 자료에도 검사기가 멈추지 않는다 %s" % [errors.seen.slice(0, 3)])

func _png(w: int, h: int) -> PackedByteArray:
	return Image.create(w, h, false, Image.FORMAT_RGB8).save_png_to_buffer()

func _files() -> void:
	_refused({"run.gd": "extends Node"}, "쓸 수 없는 파일", "스크립트")
	_refused({"events/a.tres": "x"}, "쓸 수 없는 파일", "자원 파일")
	_refused({"data/a.png": _png(8, 8)}, "쓸 수 없는 폴더", "모르는 폴더")
	_refused({"portraits/js04.png": "그림이 아님, 서른 바이트보다 긴 글을 적어 둔다"}, "읽을 수 없", "그림이 아닌 그림")
	_refused({"portraits/js04.png": _png(4000, 10)}, "너무 큽", "큰 그림")
	_refused({"music/김_1.ogg": "not a song"}, "속이 다른", "곡이 아닌 곡")
	_check(_pack({"portraits/js04.png": _png(80, 100), "README.txt": "안내"}).pics.has("portraits/js04"), "초상화를 찾는다")
	for lossless in [true, false]:
		var b: PackedByteArray = Image.create(123, 45, false, Image.FORMAT_RGBA8).save_webp_to_buffer(not lossless, 0.8)
		_check(C.pic_size(b, "webp") == Vector2i(123, 45), "WebP의 크기를 읽는다")

func _use(ids: Array) -> void:
	M.roots = [ProjectSettings.globalize_path("res://mods")]
	M.on = ids
	M.scan()

func _play() -> void:
	_use(["sejong10", "our_family"])
	_check(M.packs.size() == 3 and M.stories_for("joseon").size() == 2 and M.stories_for("goryeo").size() == 2 and M.stories_for("modern").is_empty(), "켠 꾸러미만, 이 시대나 뒤 시대의 것만 고를 수 있다")
	GameData.mods = M.stories_for("joseon").map(func(p): return p.snapshot())
	Game.new_game("joseon", "joseon")
	_check(Game.people["our_family_1"]["st"] == "act" and GameData.clans["our_family_on"]["surname"] == "온" and Game.people["our_family_3"]["father"] == "our_family_2", "새 가문이 들어온다")
	var seen: Array = []
	while Game.year() < 1452:
		Game.stories.clear()
		await Game.end_turn()
		seen.append_array(Game.stories)
		Game.pending_choices.clear()
	var st: Array = seen.filter(func(s): return s["id"] == "sejong10_live")
	_check(st.size() == 1 and st[0]["mod"] == "세종이 10년 더 산다면" and st[0]["bg"] == "" and st[0]["lines"][1]["name"] == "서다온", "사건 창에 만든 사람이 붙는다")
	_check(Game.ruler_name("joseon") == "이도" and Game.chron.any(func(c): return c.get("mod", "") != ""), "1452년에도 세종이 왕이고 연표에 남는다")
	# 저장했다 읽으면 꾸러미가 없어도 이어진다
	_check(Game.save_game(), "저장")
	GameData.mods = []
	M.on = []
	M.packs = []
	_check(Game.load_game() and GameData.mods.size() == 2 and GameData.forced_events.any(func(e): return e["id"] == "sejong10_school"), "꾸러미를 지워도 저장에서 이어진다")
	await Game.skip_to(1458)
	_check(Game.ruler_name("joseon") == "이도" and Game.fired.get("sejo_1455") and not Game.facts.has("sy_coup") and str(Game.fired.get("sejong10_school")) == "mod", "계유정난이 없고 다음 사건이 이어진다")
	Game.close()
	GameData.mods = []
	GameData.load_era("joseon")
	_check(not GameData.clans.has("our_family_on") and GameData.mod_events.is_empty(), "판을 접으면 꾸러미도 빠진다")
	_use(["sejong10"])
	var years := [0]
	var r: Dictionary = await Win.run_trial(M.find("sejong10"), func(_e, _y): years[0] += 1; return true)
	_check(r["errors"].is_empty() and r["events"].size() == 2 and r["events"].all(func(e): return e["state"] == "yes") and years[0] > 60, "시험 판 %s" % [r])
	r = await Win.run_trial(M.find("sejong10"), func(_e, _y): return false)
	_check(r["stopped"] and r["events"][0]["state"] == "wait" and GameData.mods.is_empty(), "시험 판을 그만둔다")

func _start() -> void:
	_use(["gaya_river"])
	GameData.mods = [M.find("gaya_river").snapshot()]
	Game.new_game("gaya", "four_kingdoms")
	_check(Game.cities["geumgwan"]["f"] == "gaya" and Game.get_rel("gaya", "baekje") == 40, "시작 판도가 바뀐다")
	_check(Game.people.values().all(func(g): return g["st"] != "act" or not Game.facs[g["f"]]["alive"] or Game.cities[g["c"]]["f"] == g["f"]), "남의 성에 남은 신하가 없다")
	# 새 나라
	var c = _pack({"mod.json": {"id": "test_a", "name": "가", "author": "나", "version": "1", "eras": ["four_kingdoms"]},
		"people.json": {"people": [{"id": "test_a_king", "name": "우산왕", "gender": "m", "faction": "test_a_usan", "home": "usan", "stats": {"lead": 60, "war": 60, "int": 60, "pol": 60, "cha": 60}, "appear": 540, "death": 580}]},
		"start.json": {"name": "우산국", "desc": "섬", "owners": {"usan": "test_a_usan"}, "rulers": {"test_a_usan": "test_a_king"},
			"factions": [{"id": "test_a_usan", "name": "우산", "color": "#3366aa", "capital": "usan", "gold": 500, "food": 5000}], "vassals": [{"vassal": "test_a_usan", "to": "silla"}]}})
	_check(c.ok(), "새 나라가 있는 꾸러미 %s" % [c.errors])
	GameData.mods = [JSON.parse_string(JSON.stringify(c.snapshot()))]
	Game.new_game("silla", "four_kingdoms")
	_check(Game.ruler_name("test_a_usan") == "우산왕" and Game.lord_of("test_a_usan") == "silla", "새 나라와 군주, 속국")
	_check(Game.save_game() and Game.load_game() and Game.facs.has("test_a_usan"), "새 나라가 있는 판을 저장하고 읽는다")
	GameData.mods = []
	Game.close()

func _zip() -> void:
	_use(["sejong10"])
	var z := tmp.path_join("a.zip")
	var home := tmp.path_join("home")
	_check(M.pack_zip(M.find("sejong10"), z) and M.add_zip(z, false, home) == "", "압축했다 다시 넣는다")
	_check(C.run(home.path_join("sejong10")).ok() and M.add_zip(z, false, home) == M.EXISTS and M.add_zip(z, true, home) == "", "같은 번호는 묻고 바꾼다")
	var names := {"../../evil.txt": "나간다", "a/b/c/d.txt": "깊다"}
	for n in names:
		var p := ZIPPacker.new()
		p.open(z)
		for f in ["mod.json", n]:
			p.start_file(f)
			p.write_file("{}".to_utf8_buffer())
			p.close_file()
		p.close()
		_check("이름" in M.add_zip(z, false, home) and not FileAccess.file_exists(tmp.path_join("evil.txt")), "압축 파일 밖으로 쓰지 않는다: " + names[n])
	_write(z, "압축 파일이 아닌 글. 스물두 바이트보다 길다")
	_check(M.add_zip(z, false, home) != "" and not DirAccess.dir_exists_absolute(home.path_join(".new")), "압축 파일이 아니면 알린다")
	var fresh: String = M.make_new(home)
	_check(fresh != "" and C.run(fresh).ok(), "새 꾸러미는 처음부터 멀쩡하다 %s" % [C.run(fresh).errors])
