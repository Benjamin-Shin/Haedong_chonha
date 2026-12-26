extends SceneTree
## 도전 모드 시험: 목록과 조건, 열 가지 시작, 메달과 실패, 기록, 저장 칸, 스스로 거는 제약, 화면 (docs/trials.md).
## 실행: godot --headless --path . --script res://tests/trials_test.gd [-- rules | starts0 | starts1 | ui]
## 폴더를 주면 화면도 저장: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/trials_test.gd -- ui /tmp/shots [en]

var bad := 0
var main: Node
var G: Node
var D: Node
var T: GDScript          # 자동 로드가 준비된 뒤에 읽는다
var Win: GDScript
var Corp: GDScript
var Feats: GDScript
var Diff: GDScript
var dir := ""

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

func _snap(name: String) -> void:
	if dir != "" and DisplayServer.get_name() != "headless":
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("trial_%s.png" % name))

func _open() -> AcceptDialog:
	var ds: Array = main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible and not d.is_queued_for_deletion())
	return ds.back() if not ds.is_empty() else null

func _texts(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l): return l.text) + n.find_children("*", "RichTextLabel", true, false).map(func(l): return l.text))

## 뜬 창에서 앞부분이 이 글인 단추를 누른다
func _press(text: String) -> bool:
	for b in _open().find_children("*", "Button", true, false):
		if b.text.begins_with(text):
			b.pressed.emit()
			await _frames(8)
			return true
	return false

func _ok() -> void:
	_open().hide()
	await _frames(8)

func _to(y: int) -> void:
	G.t = (y - G.start_year) * 4
	for x in ["short", "mid", "long"]:
		load("res://scripts/core/goals.gd").later(G, x)   # 나라의 목표를 묻는 창이 뜨지 않게


func _data() -> void:
	print("[목록]")
	_check(T.list().size() == 10 and T.data()["vows"].size() == 4, "도전 열 개와 제약 넷")
	var known := ["before", "kept", "size", "unmarked", "heads", "facts", "no_fact", "living", "dead", "line_on",
		"hero", "nation", "unify", "office", "prestige", "hold", "king", "year", "rank", "clear97", "won"]
	for d in T.list():
		var all: Array = [d["goal"], d["silver"], d["gold"], d.get("fail", {})]
		_check(d["type"] in ["hold", "reach"] and all.all(func(w): return w.keys().all(func(k): return k in known)) and ["who", "desc", "goal_t", "silver_t", "gold_t", "hint"].all(func(k): return d.get(k, "") != ""), "조건과 글: " + d["name"])


## 모두 시작해 본다. part는 둘로 나눈 것 가운데 몇째 (0, 1)
func _starts(part: int) -> void:
	print("[시작]")
	for d in T.list():
		if (d["era"] == "joseon" or d["era"] == "goryeo") != (part == 1):
			continue
		seed(3)
		var g
		if d["start"]["mode"] == "corp":
			Corp.use_world("", d["era"])
			g = T.start_corp(d["id"])
		else:
			await T.start(G, d["id"])
			g = G
		var who: bool = d["start"]["mode"] == "corp" or not d["start"].has("person") or G.hero == d["start"]["person"] and G._lives(G.hero)
		T.check(g)
		_check(who and T.live(g) and T.years_left(g) > 0 and Diff.text(g) == "보통", "%s: %d년, 남은 해 %d" % [d["name"], g.year(), T.years_left(g)])
		for k in ["goal", "silver", "gold"]:
			T.ok(g, d[k])
			T.missed(g, d[k])
		if d["id"] == "yisunsin":
			_sea()
		Corp.use_world("")


func _sea() -> void:
	G.facts["lss_hansan"] = 1592
	G.facts["lss_noryang"] = 1598
	G.facts["lss_lives"] = 1598
	_check(T.medal_now(G) == 3, "바다에서 지지 않고 살아 돌아오면 금메달")
	T.mark(G, "sea_lost")
	_check(T.medal_now(G) == 2, "바다에서 지면 은메달")


func _medals() -> void:
	print("[메달과 기록]")
	T._got = {}
	await T.start(G, "gaya")
	_to(599)
	T.check(G)
	_check(T.live(G), "기한 전에는 끝나지 않는다")
	_to(600)
	T.check(G)
	_check(not T.live(G) and G.trial["medal"] == 3 and T.rec("gaya")["medal"] == 3, "성을 모두 지키면 금메달")
	await T.start(G, "gaya")
	var c: String = G.trial["base"][0]
	T.taken(G, c, "gaya")
	_to(600)
	T.check(G)
	_check(G.trial["medal"] == 2 and T.rec("gaya")["medal"] == 3, "빼앗겼다 되찾으면 은메달, 가장 좋은 기록은 금으로 남는다")
	await T.start(G, "gaya")
	G.cities[c]["f"] = "silla"
	T.check(G)
	_check(T.missed(G, T.def("gaya")["gold"]) and not T.missed(G, T.def("gaya")["goal"]), "놓친 금메달을 알려 준다")
	_to(600)
	T.check(G)
	_check(G.trial["medal"] == 1, "성이 줄면 동메달")
	for i in 2:
		await T.start(G, "goguryeo")
		_to(700)
		T.check(G)
	_check(G.trial["medal"] == 0 and T.rec("goguryeo")["fails"] == 2 and T.hint_open("goguryeo") and not T.hint_open("gaya"), "기한이 지나면 실패, 두 번이면 도움말")
	await T.start(G, "goguryeo")
	G.unified = "goguryeo"
	G.era_end = "unified"
	_to(660)
	T.check(G)
	_check(G.trial["medal"] == 2 and T.rec("goguryeo")["y"] == 660, "660년에 통일하면 은메달")
	await T.start(G, "seohui")
	G.kill_gen("gr45", "시험")
	T.check(G)
	_check(not T.live(G) and G.trial["medal"] == 0, "주인공이 죽으면 바로 끝난다")
	await T.start(G, "nobi")
	var h: Dictionary = G.people[G.hero]
	h["st"] = "act"
	h["off"] = 3
	T.check(G)
	_check(G.trial["medal"] == 3 and T.rec("nobi")["who"] == h["name"], "노비가 직접 대신이 되면 금메달")
	Corp.use_world("", "contemporary")
	var co = T.start_corp("nodebt")
	co.t = (1998 - co.start_year) * 4
	T.check(co)
	_check(co.trial["medal"] >= 1 and T.missed(co, T.def("nodebt")["gold"]), "1998년에 회사가 있으면 이룬다")
	co = T.start_corp("nodebt")
	co.over = "bankrupt"
	T.check(co)
	_check(co.trial["medal"] == 0 and not T.live(co), "부도가 나면 실패")
	Corp.use_world("")


func _saves() -> void:
	print("[저장 칸]")
	for p in [G.SAVE_PATH, T.SAVE, T.CORP_SAVE]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	G.new_game("silla", "four_kingdoms")
	G.save_game()
	await T.start(G, "gaya")
	T.mark(G, "lost")
	G.save_game()
	_check(G.load_game() and G.player == "silla" and G.trial.is_empty(), "보통 판의 저장은 그대로다")
	_check(G.load_game(T.SAVE) and G.player == "gaya" and T.live(G) and G.trial["marks"].has("lost"), "도전을 이어 한다")
	_check(Win.saved()["id"] == "gaya" and Win.saved()["y"] == G.year(), "이어하기에 보이는 것")
	_to(600)
	T.check(G)
	_check(G.trial["medal"] == 2, "읽어 온 도전도 판정한다")
	Corp.use_world("", "future")
	var co = T.start_corp("mars")
	co.save_game()
	var c2 = Corp.new()
	_check(c2.load_game(T.CORP_SAVE) and T.live(c2) and Win.saved()["corp"], "기업의 도전도 따로 저장한다")
	Corp.use_world("")
	DirAccess.remove_absolute(T.CORP_SAVE)


func _vows() -> void:
	print("[제약]")
	_check(T.vows_for(false).size() == 2 and T.vows_for(true).size() == 4, "나라로 시작하면 가문의 제약은 없다")
	var start := func():
		G.new_game("joseon", "joseon")
		var me: String = G.found_clan("진", "noble", G.capital("joseon"))
		G.start_clan(G.people[me]["clan"], me)
		G.vows = {"one_city": true, "blood": true, "no_wed": true, "no_load": true}
		return me
	var me: String = start.call()
	var far: String = G.found_clan("진", "noble", G.capital("joseon"))
	G.people[far]["clan"] = G.people[me]["clan"]
	_check(not T.descends(G, far, me), "먼 친척은 자손이 아니다")
	var kid: Dictionary = G._make_child(G.people[me], G.year())
	_check(T.descends(G, kid["id"], me), "자녀는 자손이다")
	G._wed(G.people[me])
	_check(G.vows["no_wed"], "이름 없는 집안과의 혼인은 괜찮다")
	G.people[me].erase("spouse")
	G._wed(G.people[me], load("res://scripts/core/houses.gd").list(G, "joseon").filter(func(r): return r["id"] != G.lead)[0]["id"])
	_check(not G.vows["no_wed"], "다른 가문과 사돈을 맺으면 어긴다")
	G.save_game(true)
	_check(G.load_game() and G.vows["no_load"], "메뉴에서 저장하고 이어 하면 괜찮다")
	_check(G.load_game() and not G.vows["no_load"], "같은 저장을 다시 불러오면 어긴다")
	me = start.call()
	G.people.erase(kid["id"])
	G.people[me]["st"] = "dead"
	for x in G.people.values():
		if x["clan"] == G.lead and x["id"] != me:
			x["st"] = "gone"
	far = G.found_clan("진", "noble", G.capital("joseon"))
	G.people[far]["clan"] = G.lead
	G.follow_line()
	_check(G.hero == far and not G.vows["blood"], "먼 친척이 이으면 한 핏줄을 어긴다")
	var e: Dictionary = load("res://scripts/core/epilogue.gd").build(G, "year")
	_check(e["facts"].any(func(f): return f[0] == "스스로 건 제약" and f[1].contains("성 하나로 (지킴)") and f[1].contains("한 핏줄 (어김)")), "결산 창에 남는다")
	G.new_game("goguryeo", "four_kingdoms")
	G.vows = {"one_city": true}
	var mine: Dictionary
	var foe: Dictionary
	for x in G.cities_of("goguryeo"):
		for y in G.neighbors(x["id"]):
			if y["f"] != "goguryeo":
				mine = x
				foe = y
	mine["tr"] = 90000
	foe["tr"] = 10
	foe["def"] = 1
	G.battle_ui = Callable()      # 묻지 않고 자동으로 싸운다
	await G.attack(mine, foe, "", 80000)
	_check(foe["f"] == "goguryeo" and not G.vows["one_city"], "성을 빼앗으면 성 하나로를 어긴다")
	G.new_game("gaya", "four_kingdoms")
	_check(G.vows.is_empty() and G.trial.is_empty(), "새 판에는 남지 않는다")


func _screens() -> void:
	print("[화면]")
	T._got = {"gaya": {"medal": 2, "y": 600, "who": "가야", "fails": 0}, "goguryeo": {"medal": 0, "fails": 2}}
	for p in [T.SAVE, T.CORP_SAVE]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	main._show_title()
	await _frames(10)
	await _snap("title")
	main._on_title_menu()
	await _frames()
	var b: Array = _open().find_children("*", "Button", true, false).filter(func(x): return x.text == "도전")
	_check(b.size() == 1, "시작 화면의 도전 단추")
	b[0].pressed.emit()
	await _frames()
	_check(_open().title == "도전" and _texts(_open()).contains("가장 좋은 기록"), "목록과 기록")
	await _snap("list")
	_check(Win.page(T.def("goguryeo")).contains("612년") and not Win.page(T.def("gaya")).contains("맞닿은"), "두 번 실패하면 도움말이 열린다")
	await _press("이 도전을 시작한다")
	await _frames(20)
	_check(_open() != null and _open().title.contains("가야의 봄") and G.player == "gaya" and not main.title_screen.visible, "바로 시작한다")
	await _snap("begin")
	await _ok()
	while _open() != null:
		await _ok()
	_check(main.trial_strip.visible and main.trial_strip.text.contains("49년 남음"), "진행 줄: " + main.trial_strip.text)
	await _snap("strip")
	main.trial_strip.pressed.emit()
	await _frames()
	_check(_texts(_open()).contains("성을 한 번도 빼앗기지 않는다"), "조건을 보여 준다")
	await _snap("board")
	await _ok()
	main._save()
	main._show_options(main._option_rows())
	await _frames()
	_check(_texts(_open()).contains("난이도를 바꿀 수 없습니다") and _open().find_children("*", "OptionButton", true, false).filter(func(o): return o.item_count == Diff.levels().size() and o.get_item_text(0) == Diff.levels()[0]["name"]).is_empty(), "도전 중에는 난이도를 바꾸지 못한다")
	await _ok()
	_to(600)
	main._after_events()
	await _frames(10)
	_check(_open() != null and _texts(_open()).contains("금메달을 얻었습니다"), "결과 창")
	await _snap("result")
	await _press("보통 판으로")
	while _open() != null:
		await _ok()
	_check(not main.trial_strip.visible and not main.title_screen.visible, "이어서 하면 진행 줄이 사라진다")
	main._show_title()
	await _frames()
	Win.open(main)
	await _frames()
	_check(_open().find_child("resume", true, false) != null, "하던 도전을 이어 할 수 있다")
	await _press("하던 도전")
	await _frames(10)
	while _open() != null:
		await _ok()
	_check(G.player == "gaya" and T.live(G) and main.trial_strip.visible, "이어하기")
	# 실패한 뒤 다시 도전
	_to(600)
	for c in G.cities_of("gaya"):
		c["f"] = "silla"
	G.cities[G.trial["base"][0]]["f"] = "gaya"

	G.trial["marks"]["lost"] = true
	T.check(G)
	main._after_events()
	await _frames(10)
	_check(_texts(_open()).contains("동메달"), "동메달의 결과 창")
	await _press("처음부터 다시")
	await _frames(20)
	_check(G.year() == 551 and T.live(G) and _open() != null, "처음부터 다시 도전한다")
	while _open() != null:
		await _ok()
	# 다른 시대의 도전
	main._show_title()
	await _frames()
	Win.start(main, "seohui")
	while main.map_era != "goryeo" or _open() == null or not _open().title.contains("세 치 혀"):
		await process_frame
	_check(G.hero == "gr45" and main.map_era == "goryeo", "다른 시대의 도전도 바로 시작한다")
	while _open() != null:
		await _ok()
	# 기업의 도전
	main._show_title()
	await _frames()
	Win.start(main, "nodebt")
	await _frames(20)
	while _open() != null:
		await _ok()
	var s: Array = main.ui.get_children().filter(func(n): return n.get_script() == CorpScreenType)
	_check(s.size() == 1 and s[0].strip.visible, "현대의 도전")
	await _snap("corp")
	var c = s[0].c
	c.t = (1998 - c.start_year) * 4
	c.stories.clear()
	c.prompts.clear()
	s[0]._after()
	await _frames(10)
	_check(_texts(_open()).contains("이루었습니다"), "현대의 결과 창")
	await _press("시작 화면으로")
	await _frames(10)
	_check(main.title_screen.visible and Win.saved()["corp"], "시작 화면으로 나가도 저장이 남는다")
	Win.open(main)
	await _frames()
	await _press("하던 도전")
	await _frames(20)
	while _open() != null:
		await _ok()
	s = main.ui.get_children().filter(func(n): return n.get_script() == CorpScreenType and not n.is_queued_for_deletion())
	_check(s.size() == 1 and not s[0].strip.visible and s[0].c.trial["medal"] >= 1, "끝난 도전을 보통 판으로 이어 한다")
	s[0].close()
	await _frames()
	# 제약 고르기
	main._pick_difficulty(true)
	await _frames(8)
	await _snap("difficulty")
	await _press("제약 걸기")
	_check(_open().title == "제약 걸기" and _open().find_children("*", "CheckBox", true, false).size() == 4, "제약 네 가지")
	for cb in _open().find_children("*", "CheckBox", true, false).slice(0, 2):
		cb.button_pressed = true
	await _snap("vows")
	_open().get_ok_button().pressed.emit()
	await _frames(10)
	_check(main.vow_picks == ["one_city", "blood"] and _open().title == "난이도", "고르고 난이도로 돌아온다")
	await _ok()


var CorpScreenType: GDScript

func _run() -> void:
	await _frames(10)
	main = current_scene
	G = root.get_node("Game")
	D = root.get_node("GameData")
	T = load("res://scripts/core/trials.gd")
	Win = load("res://scripts/ui/trial_window.gd")
	Corp = load("res://scripts/core/corp.gd")
	CorpScreenType = load("res://scripts/ui/corp_screen.gd")
	Feats = load("res://scripts/core/feats.gd")
	Diff = load("res://scripts/core/difficulty.gd")
	G.met_path = ""
	T.path = ""
	Feats.path = ""
	Corp.save_path = "user://save_trials_test.save"
	var a := OS.get_cmdline_user_args()
	if a.size() > 1:
		dir = a[1]
		DirAccess.make_dir_recursive_absolute(dir)
	if a.size() > 2:
		load("res://scripts/core/i18n.gd").set_lang(a[2])
	# 저장 칸은 끝나고 되돌린다
	var keep := {}
	for p in [G.SAVE_PATH, T.SAVE, T.CORP_SAVE]:
		keep[p] = FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else null
	main.map_view.visible = false     # 화면 없이 시대만 바꾸면 지도가 앞 시대의 성을 찾는다
	for i in 2:
		if a.is_empty() or a[0] == "starts%d" % i:
			await _starts(i)
	if a.is_empty() or a[0] == "rules":
		_data()
		await _medals()
		await _saves()
		await _vows()
	if a.is_empty() or a[0] == "ui":
		G.close()
		main.map_view.visible = true
		await _screens()
	for p in keep:
		if keep[p] != null:
			FileAccess.open(p, FileAccess.WRITE).store_buffer(keep[p])
		elif FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for e in errors.seen:
		print("오류 ", e)
	_check(errors.seen.is_empty(), "스크립트 오류 없음")
	print("TRIALS_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad > 0 else 0)
