extends SceneTree
## 옛 시대 길잡이 시험: 처지마다 시키는 대로 하면 끝까지 넘어가는지, 처지가 바뀔 때의 귀띔, 도움말, 저장, 시대 넘기기, 위쪽 줄의 너비.
## 실행: godot --headless --path . --script res://tests/era_guide_test.gd
##       xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/era_guide_test.gd -- /tmp/shots eras   (걸음마다 PNG도 저장. 느려서 eras, people, rest로 나누어 돌린다)
## 저장 칸은 끝나고 되돌린다.

const ERAS := ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]

var bad := 0
var main
var G
var D
# 자동 로드를 쓰는 스크립트는 놀이가 뜬 뒤에 읽어야 한다
var steward
var bonds
var dir := ""
var shot := ""

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _snap(name: String) -> void:
	if dir == "":
		return
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])

func _dialogs() -> Array:
	return main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

func _shut() -> void:
	while not _dialogs().is_empty():
		_dialogs()[-1].hide()
		await _frames()

func _id() -> String:
	return main.guide.current().get("id", "")

## 새 판. who가 비면 나라로 시작한다
func _begin(f: String, era: String, who: String = "") -> void:
	main.selected = ""
	G.new_game(f, era)
	if who != "":
		G.start_clan(G.people[who]["clan"], who)
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	await _frames()

## 화면에 보이는 단추를 가리키는가
func _marked(id: String) -> void:
	await _frames(6)
	var ms: Array = main.guide.marks(id)
	_check(not ms.is_empty(), "%s: %s 걸음이 가리키는 곳이 없다" % [shot, id])
	for r in ms:
		_check(main.hud.get_global_rect().grow(1).encloses(r), "%s: %s 걸음이 화면 밖을 가리킨다 %s" % [shot, id, r])

## 끝까지 시키는 대로 한다. 밟은 걸음을 돌려준다
func _follow() -> Array:
	var g = main.guide
	var seen: Array = []
	for i in 40:
		var id := _id()
		if g.tip.begins_with("r_"):
			g.next_btn.pressed.emit()   # 하라는 대로 해서 처지가 바뀌었다 (입대, 도망)
			await _frames()
			continue
		if id == "" or g.tip != "":
			break
		seen.append(id)
		var t: String = g.fill(g.current()["text"])
		_check(t.length() > 20 and not "{" in t and not ")를" in t and not "(를)" in t, "글 %s: %s" % [id, t])
		await _snap("%s_%02d_%s" % [shot, i, id])
		_check(g.panel.size.y < 330, "%s 창이 너무 길다: %d" % [id, g.panel.size.y])
		if id in ["give", "capital", "lord_city", "cmd", "meet", "petition", "end"] or id.begins_with("act_"):
			await _marked(id)
		match id:
			"give":
				steward.give_all(G, "auto")
				main._refresh()
			"capital", "lord_city":
				main._on_city(g.home())
			"cmd":
				main.spots["cmd:comm"].pressed.emit()
			"meet":
				var who: Array = bonds.people_in(G, G.people[G.hero]["c"])
				if who.is_empty():
					g.next_btn.pressed.emit()
				else:
					bonds.talk(G, who[0]["id"])
			"end":
				G.t += 1
				G.hero_ap = G.HERO_AP
				main._refresh()
			_:
				if id.begins_with("act_"):
					if main.selected != "":
						main.spots["back"].pressed.emit()
						await _marked(id)
					var b: Button = null
					for a in g.HERO_JOBS[id]:
						if b == null and not main.spots["hero:" + a].disabled:
							b = main.spots["hero:" + a]
					_check(b != null, "%s: %s 할 수 있는 일이 없다" % [shot, id])
					b.pressed.emit()
					await _frames()
					await _shut()
				else:
					_check(g.next_btn.visible, "%s 걸음에 다음 단추가 있어야 한다" % id)
					g.next_btn.pressed.emit()
		await _frames()
		if _id() == id:
			_check(false, "%s: %s 걸음에서 넘어가지 않는다" % [shot, id])
			g.next_btn.pressed.emit()
	return seen

func _run() -> void:
	await _frames(10)
	main = current_scene
	G = root.get_node("Game")
	D = root.get_node("GameData")
	steward = load("res://scripts/core/steward.gd")
	bonds = load("res://scripts/core/bonds.gd")
	G.met_path = ""
	seed(5)
	var args := OS.get_cmdline_user_args()
	dir = args[0] if not args.is_empty() else ""
	var keep := FileAccess.get_file_as_string(G.SAVE_PATH) if FileAccess.file_exists(G.SAVE_PATH) else ""
	# 중간에 멈추면 끝없이 기다리지 않고 실패로 끝낸다
	create_timer(300.0).timeout.connect(func():
		print("ERA_GUIDE_TEST FAIL 끝나지 않는다")
		quit(1))

	var part: String = args[1] if args.size() > 1 else ""
	if part in ["", "eras"]:
		await _eras()
	if part in ["", "people"]:
		await _people()
	if part in ["", "rest"]:
		await _changes()
		await _help()
		await _save_and_era()
	if keep != "":
		FileAccess.open(G.SAVE_PATH, FileAccess.WRITE).store_string(keep)
	elif FileAccess.file_exists(G.SAVE_PATH):
		DirAccess.remove_absolute(G.SAVE_PATH)
	print("ERA_GUIDE_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

## 1600×900에서 턴 종료까지 모두 화면 안에 있어야 한다
func _top_fits() -> void:
	_check(main.end_btn.get_global_rect().end.x <= main.hud.size.x, "%s: 턴 종료가 화면 밖에 있다 %s" % [shot, main.end_btn.get_global_rect()])

## 처지가 바뀌면 걸음 중이라도 알린다. 급한 귀띔과 한 번 읽은 귀띔
func _changes() -> void:
	shot = "change"
	await _begin("silla", "four_kingdoms")
	var id: String = G.found_clan("김", "commoner", G.capital("silla"))
	G.start_clan(G.people[id]["clan"], id)
	G.guide = {}
	G.stories.clear()
	main._enter_game()
	await _frames()
	var g = main.guide
	_check(_id() == "goal_clan", "평민의 첫 걸음")
	G.people[id]["s"][1] = 60
	G.hero_act("enlist")
	await _frames()
	_check(_id() == "r_officer", "입대하면 벼슬아치 귀띔: " + _id())
	await _snap("change_officer")
	g.next_btn.pressed.emit()
	_check(_id() != "r_officer", "읽은 귀띔은 다시 나오지 않는다")
	G.people[id]["c"] = "sabeol" if G.cities["sabeol"]["f"] == "silla" else G.cities_of("silla")[-1]["id"]
	G.cities[G.people[id]["c"]]["lord"] = id
	G.sync_fief()
	main._refresh()
	_check(_id() == "r_lord", "성을 맡으면 성주 귀띔: " + _id())
	g.next_btn.pressed.emit()
	G.fief()["store"]["food"] = 0
	main._refresh()
	_check(_id() == "food", "군량이 없으면 걸음보다 먼저 알린다: " + _id())
	await _snap("change_food")

func _help() -> void:
	shot = "help"
	for e in ERAS:
		D.load_era(e)
		await _begin(D.factions.filter(func(x): return x["playable"])[0]["id"], e)
		var g = main.guide
		for x in g.topics + g.steps + g.tips:
			var t: String = g.fill(x["text"])
			_check(t.length() > 20 and not "{" in t and not "(를)" in t and not "(와)" in t, "%s 글 %s" % [e, x["id"]])
		for x in g.topics:
			_check(x["title"] != "", "%s 제목 %s" % [e, x["id"]])
	var ev := InputEventKey.new()
	ev.keycode = KEY_F1
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames()
	_check(_dialogs().size() == 1 and _dialogs()[0].title == "도움말", "F1로 도움말이 열린다")
	if not _dialogs().is_empty():
		_check(_dialogs()[0].size.y <= 860, "도움말 창이 화면에 들어간다: %d" % _dialogs()[0].size.y)
	await _snap("help")
	await _shut()
	for x in main.guide.topics if dir != "" else []:
		main.guide.open_help(x["id"])
		await _snap("help_" + x["id"])
		await _shut()
	main.guide._on_off()
	_check(not main.guide.panel.visible, "길잡이 끄기")
	var row: CheckBox = main._option_rows()[0]
	row.button_pressed = true
	_check(main.guide.panel.visible, "옵션에서 다시 켜기")
	row.free()

func _save_and_era() -> void:
	shot = "save"
	await _begin("silla", "four_kingdoms")
	main.guide.next_btn.pressed.emit()
	main.guide.next_btn.pressed.emit()
	_check(_id() == "give", "저장 전 걸음: " + _id())
	G.save_game()
	G.new_game("baekje", "four_kingdoms")
	_check(G.guide.is_empty(), "새 판은 처음부터")
	G.load_game()
	main._enter_game()
	await _frames()
	_check(_id() == "give", "저장한 걸음에서 이어진다: " + _id())
	# 길잡이가 없던 때의 저장
	G.guide = {}
	main._enter_game()
	_check(_id() == "goal_nation", "옛 저장도 열린다")
	# 시대를 넘기면 걸음은 그대로, 새 시대 이야기만 알린다
	await _follow()
	G.facs["silla"]["gold"] = 1000
	G.era_end = "year"
	_check(G.advance_era(), "다음 시대로")
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	await _frames()
	_check(_id() == "era_north_south", "새 시대 귀띔: " + _id())
	await _snap("carry")

## 시대마다: 나라로, 왕으로. 그림을 남길 때는 느려서 시대마다 첫 나라만
func _eras() -> void:
	for e in ERAS:
		D.load_era(e)
		for f in D.factions.filter(func(x): return x["playable"]).slice(0, 1 if dir != "" else 9):
			shot = "%s_%s" % [e, f["id"]]
			await _begin(f["id"], e)
			_top_fits()
			var s: Array = await _follow()
			_check(s[0] == "goal_nation" and "era" in s and "give" in s and s[-1] == "free", "%s 나라의 걸음 %s" % [shot, s])
			G.new_game(f["id"], e)
			var king: String = G.facs[f["id"]]["ruler"]
			if G.people[king]["clan"] == null:
				continue
			shot += "_king"
			await _begin(f["id"], e, king)
			_top_fits()
			s = await _follow()
			_check(s[0] == "goal_king" and "give" in s and "wed" in s and s[-1] == "free", "%s 왕의 걸음 %s" % [shot, s])

## 벼슬아치와 성주, 새 가문의 신분마다
func _people() -> void:
	for want in ["officer", "lord"]:
		G.new_game("silla", "four_kingdoms")
		var who := ""
		for p in G.people.values():
			if p["f"] == "silla" and p["st"] == "act" and p["clan"] != null and G.facs["silla"]["ruler"] != p["id"] and (G.governor(p["c"]) == p["id"]) == (want == "lord"):
				who = p["id"]
		shot = want
		await _begin("silla", "four_kingdoms", who)
		_check(main.guide.state["kind"] == want, "처지 %s: %s" % [want, main.guide.state["kind"]])
		var s: Array = await _follow()
		_check(("act_" + want) in s and ("rise_" + want) in s and s[-1] == "free", "%s의 걸음 %s" % [want, s])

	# 새 가문: 신분마다
	for cls in ["noble", "commoner", "merchant", "artisan", "servant", "slave"]:
		G.new_game("silla", "four_kingdoms")
		var id: String = G.found_clan("김", cls, G.capital("silla"))
		main.selected = ""
		G.start_clan(G.people[id]["clan"], id)
		G.stories.clear()
		main._enter_game()
		await _frames()
		shot = "new_" + cls
		var s: Array = await _follow()
		_check(s[0] == "goal_clan" and s.any(func(x): return x.begins_with("act_")) and s[-1] == "free", "%s의 걸음 %s" % [cls, s])
