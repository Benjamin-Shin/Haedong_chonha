extends SceneTree
## 웹 맛보기판 시험: 시작 형편, 컴퓨터가 대신 둔 판의 메달, 시작 화면과 끝난 뒤의 창, 본편에 새지 않는지 (docs/taster.md).
## 실행: godot --headless --path . --script res://tests/taster_test.gd [-- <몇 판>]

var bad := 0
var G: Node
var main: Node
var T: GDScript
var Taster: GDScript

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _frames(n: int = 8) -> void:
	for i in n:
		await process_frame

func _open() -> AcceptDialog:
	var ds: Array = main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible and not d.is_queued_for_deletion())
	return ds.back() if not ds.is_empty() else null

func _button(from: Node, text: String) -> Button:
	for b in from.find_children("*", "Button", true, false):
		if b.text.begins_with(text):
			return b
	return null


## 한 판을 끝까지 둔다. how: easy(처음 하는 사람처럼 한성과 국원성을 한 번씩 치고 내정만 맡긴다) | ai(컴퓨터가 다스린다) | idle(아무것도 하지 않는다)
func _play(how: String) -> int:
	G.battle_ui = Callable()      # 싸움은 모두 자동 판정
	await T.start(G, "taster")
	var taken := {}
	var AI = load("res://scripts/core/ai.gd")
	while T.live(G):
		if how == "ai":
			AI.run(G, G.player)
		elif how == "easy":
			await _march("sabi", "hanseong")
			await _march("dosal", "gugwon")
			G.auto_develop()
		await G.end_turn()
		for c in ["hanseong", "gugwon"]:
			if G.cities[c]["f"] != "goguryeo" and not taken.has(c):
				taken[c] = "%s %s" % [G.cities[c]["f"], G.date_str()]
		G.reports.clear()
		while not G.pending_choices.is_empty():
			G.resolve_fork(G.pending_choices[0], 0)
		await G.run_sea()
		G.stories.clear()
		T.check(G)
	print("  %s: 메달 %d · %d년 · 성 %d · 한성 %s 국원성 %s · %s · %s" % [how, G.trial["medal"], G.year(), G.cities_of("baekje").size(), G.cities["hanseong"]["f"], G.cities["gugwon"]["f"], G.trial["marks"], taken])
	G.battle_ui = main._on_battle
	return G.trial["medal"]


## 그 성이 아직 고구려의 것이면 가장 나은 장수에게 군사 넷 가운데 셋을 주어 친다. 진 뒤에는 군사가 다시 찰 때까지 쉰다
func _march(from: String, to: String) -> void:
	var c: Dictionary = G.cities[from]
	if G.cities[to]["f"] == "goguryeo" and c["f"] == G.player and c["tr"] >= 10000 and c["used"] == 0:
		await G.attack(c, G.cities[to], G.best_gen(from, G.player), roundi(c["tr"] * 0.75))


func _run() -> void:
	await _frames()
	main = current_scene
	G = root.get_node("Game")
	T = load("res://scripts/core/trials.gd")
	Taster = load("res://scripts/core/taster.gd")
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if not args.is_empty() else 3
	print("[본편]")
	_check(not Taster.on() and T.def("taster").is_empty() and T.list().size() == 10, "본편에는 맛보기 판이 없다")
	_check(main.title_screen.find_child("start", true, false) == null, "본편의 시작 화면은 그대로다")
	Taster.forced = true
	print("[시작 형편]")
	await T.start(G, "taster")
	var s: Dictionary = Taster.data()["setup"]
	_check(G.player == "baekje" and G.year() == 551 and s["cities"].keys().all(func(c): return G.cities[c]["tr"] == int(s["cities"][c]["tr"])), "성왕의 백제, 551년, 고친 병력")
	_check(load("res://scripts/core/difficulty.gd").level(G, "purse") == "story" and load("res://scripts/core/difficulty.gd").level(G, "fight") == "normal", "난이도는 이야기, 싸움만 보통")
	_check(load("res://scripts/core/spy.gd").sees(G, "hanseong"), "한성의 사정이 보인다")
	print("[끝까지]")
	var won := 0
	for i in n:
		seed(i + 1)
		won += int(await _play("easy") > 0)
	_check(won * 10 >= n * 8, "단순하게 두어도 열에 여덟은 이룬다 (%d/%d)" % [won, n])
	seed(1)
	await _play("ai")
	seed(1)
	_check(await _play("idle") == 0 and not G.over, "아무것도 하지 않으면 이루지 못하지만 망하지도 않는다")
	print("[화면]")
	main._show_title()
	await _frames()
	_check(_button(main.title_screen, "시작하기") != null or _button(main.title_screen, "처음부터 시작") != null, "맛보기 시작 화면")
	_check(_button(main.title_screen, "게임 종료") == null and _button(main.title_screen, "창작마당") == null, "본편의 단추는 없다")
	main.title_screen.find_child("start", true, false).pressed.emit()
	for i in 200:
		await process_frame
		if _open() != null and main.hud.visible:
			break
	_check(main.hud.visible and _open() != null, "누르면 판이 시작되고 소개가 뜬다")
	while _open() != null:
		_open().hide()
		await _frames()
	_check(main.guide.current()["id"] == "t_goal" and main.guide.steps.size() == 6, "맛보기 길잡이")
	_check(main.trial_strip.visible and "한강을 되찾아라" in main.trial_strip.text, "목표 줄이 보인다")
	main._on_menu()
	await _frames()
	_check(_open().find_child("quit", true, false) == null and _open().find_child("save", true, false) != null, "메뉴에 바탕화면으로가 없다")
	_open().hide()
	await _frames()
	G.cities["hanseong"]["f"] = "baekje"
	G.t = 16
	main._after_events()
	for i in 60:
		await process_frame
		if _open() != null and _button(_open(), "처음부터 다시 한다") != null:
			break
		if _open() != null:
			_open().hide()
	_check(G.trial["medal"] >= 1 and _button(_open(), "해동천하 소개") != null, "555년이 되면 결과와 다음 할 일이 뜬다")
	_button(_open(), "시작 화면으로").pressed.emit()
	await _frames()
	_check(main.title_screen.visible, "시작 화면으로 돌아간다")
	print("실패 %d" % bad)
	quit(mini(bad, 1))
