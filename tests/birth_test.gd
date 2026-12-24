extends SceneTree
## 가문에 아이가 태어나면 창으로 알리고, 가상 인물의 이름만 짓게 하는지 본다. 옛 시대와 현대 모두.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/birth_test.gd -- /tmp/shots   (--headless도 됨. 폴더를 주면 PNG도 저장)
var bad := 0
var G

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _open() -> AcceptDialog:
	for c in current_scene.ui.get_children():
		if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
			return c
	return null

func _edits() -> Array:
	return _open().find_children("*", "LineEdit", true, false)

func _labels() -> String:
	return " ".join(_open().find_children("*", "Label", true, false).map(func(l): return l.text))

func _type(e: LineEdit, text: String) -> void:
	e.text = text
	e.text_changed.emit(text)

func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
	await _frames()

func _snap(name: String) -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("birth_%s.png" % name))

func _rules() -> void:
	var kr := Naming.parts("김문량", "김")
	for x in [["유신", "김유신"], ["김유신", "김유신"], [" 유 신 ", "김유신"], ["", ""], ["   ", ""], ["ㅎㅏ", ""], ["[b]길동", "김b길동"], ["가나다라마바", "김가나다라"], ["김", "김김"], ["庾信", "김庾信"]]:
		_check(Naming.full(x[0], kr) == x[1], "'%s' → %s" % [x[0], Naming.full(x[0], kr)])
	var ng := Naming.parts("남궁민", "남궁")
	_check(Naming.full("남궁길동", ng) == "남궁길동", "두 글자 성씨")
	var jp := Naming.parts("요시히토 황녀", "", "jp_royal")
	_check(jp["given"] == "요시히토" and Naming.full("아키코", jp) == "아키코 황녀", "황녀")
	var fj := Naming.parts("후지와라노 모토쓰네", "후지와라노 ", "jp")
	_check(fj["given"] == "모토쓰네" and Naming.full("미치나가", fj) == "후지와라노 미치나가", "일본 성씨")

## 주인공에게 가상 아이 하나를 낳게 한다
func _bear() -> Dictionary:
	var g: Dictionary = G.people[G.hero]
	var k: Dictionary = G._make_child(g, G.year() + 20)
	k["born"] = true
	G._note_birth(k, g)
	return k

func _old_eras() -> void:
	var main = current_scene
	G.new_game("silla")
	var h: String = G.gens_of("silla").filter(func(g): return g["clan"] != null and GameData_surname(g["clan"]) != "")[0]["id"]
	G.start_clan(G.people[h]["clan"], h)
	G._wed(G.people[h])
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	var sur := GameData_surname(G.people[h]["clan"])
	# 이름을 지으면 사람, 기록, 연표에 모두 남는다
	var k := _bear()
	var was: String = k["name"]
	main._after_events()
	await _frames()
	_check(_open() != null and "새 아이" in _open().title and _edits().size() == 1, "창이 뜨지 않음")
	_check(_edits()[0].text == was.trim_prefix(sur) and _edits()[0].has_focus(), "추천 이름과 초점")
	await _snap("one")
	_type(_edits()[0], "가온누리")
	await _snap("typed")
	await _key(KEY_ENTER)
	_check(_open() == null, "Enter로 닫히지 않음")
	_check(k["name"] == sur + "가온누리", "이름: " + k["name"])
	_check(G.log_lines.any(func(l): return k["name"] in l["t"]) and G.chron.any(func(l): return k["name"] in l["t"]), "기록에 새 이름이 없음")
	_check(not G.log_lines.any(func(l): return was in l["t"]) and not G.chron.any(func(l): return was in l["t"]), "기록에 옛 이름이 남음")
	G.save_game()
	_check(G.load_game() and G.people[k["id"]]["name"] == sur + "가온누리" and G.births.is_empty(), "저장")
	# 비워 두면 추천한 이름, 다른 이름을 누르면 그 이름
	k = _bear()
	was = k["name"]
	main._after_events()
	await _frames()
	_type(_edits()[0], "")
	_check(was in _labels(), "비웠을 때 안내")
	_open().hide()
	await _frames()
	_check(k["name"] == was, "빈칸")
	k = _bear()
	main._after_events()
	await _frames()
	_open().find_children("*", "Button", true, false).filter(func(b): return b.text == "다른 이름")[0].pressed.emit()
	var again: String = _edits()[0].text
	await _key(KEY_ESCAPE)
	_check(_open() == null and k["name"] == sur + again, "다른 이름, ESC")
	# 실제 인물은 알리기만 한다. 여럿이면 한 창에
	k = _bear()
	var real: Dictionary = {}
	for o in G.people.values():
		if o["father"] != null and G.people.has(o["father"]) and not o.get("fic", false) and o["st"] == "wait":
			real = o
			break
	var dad: Dictionary = G.people[real["father"]]
	if not dad.has("spouse"):
		G._wed(dad)
	G._note_birth(real, dad)
	var rn: String = real["name"]
	main._after_events()
	await _frames()
	_check("2명" in _open().title and _edits().size() == 1 and rn in _labels() and "역사에 이름이 남은" in _labels(), "실제 인물과 가상 인물")
	await _snap("two")
	_open().hide()
	await _frames()
	_check(_open() == null and real["name"] == rn, "실제 인물의 이름이 바뀜")
	G.name_child({"id": real["id"], "parent": dad["id"], "notes": []}, "김아무개")
	_check(real["name"] == rn, "실제 인물은 바꿀 수 없어야 함")
	# 놀이가 흐르는 동안: 태어난 아이마다 알림이 하나씩, 컴퓨터가 역사를 흘려보낼 때는 없다
	main.auto_battles = true
	for era in [["silla", "four_kingdoms"], ["silla", "north_south"], ["goryeo", "goryeo"], ["joseon", "joseon"]]:
		G.new_game(era[0], era[1])
		var c: Array = G.gens_of(era[0]).filter(func(g): return g["clan"] != null)
		G.start_clan(c[0]["clan"], c[0]["id"])
		main._ensure_map()
		G._wed(G.people[G.hero])
		var n := 0
		var most := 0
		var turns := 0
		for i in 160:
			await G.end_turn()
			while not G.pending_choices.is_empty():
				G.resolve_fork(G.pending_choices[0], 0)
			G.stories.clear()
			most = maxi(most, G.births.size())
			n += G.births.size()
			turns += 1 if not G.births.is_empty() else 0
			for b in G.births:
				var x: Dictionary = G.people[b["id"]]
				# 실제 인물은 부모와 가문이 다를 수 있다 (외가 쪽 왕자)
				_check(G.people[b["parent"]]["clan"] == G.lead and (x["clan"] == G.lead or not x.get("fic", false)), "남의 가문 %s" % x["name"])
				_check(G.people[b["parent"]].has("spouse"), "배우자 없는 출생 %s" % x["name"])
			if G.over:
				break
		print("  %s: %d년에 창 %d번, 아이 %d명, 한 번에 많아야 %d명" % [era[1], G.year() - G.start_year, turns, n, most])

func GameData_surname(clan: String) -> String:
	return root.get_node("GameData").clans.get(clan, {}).get("surname", "")

func _modern() -> void:
	var main = current_scene
	main.sel_era = "contemporary"
	main._show_title()
	await _frames()
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_birth_test.save"
	Corp.use_world("")
	var c = Corp.new()
	var o: Dictionary = Corp.origins()[0]
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "sex": "m", "origin": o["id"], "city": o["city"]}, 5)
	c.stories.clear()
	c.prompts.clear()
	var s = load("res://scripts/ui/corp_screen.gd").open(main, c)
	await _frames()
	while c.births.is_empty() and c.year() < 1975 and c.over == "":
		c.end_turn()
		c.stories.clear()
		while not c.prompts.is_empty():
			c.resolve(0)
	_check(c.births.size() == 1, "현대에서 아이가 태어나지 않음")
	var k: Dictionary = c.person(c.births[0]["id"])
	s._after()
	await _frames()
	_check(_open() != null and _edits().size() == 1, "현대의 창")
	_type(_edits()[0], "한새벽")
	await _snap("modern")
	await _key(KEY_ENTER)
	_check(k["name"] == "한새벽" and c.births.is_empty(), "현대의 이름: " + k["name"])
	_check("한새벽이 태어났다" in c.log_lines.filter(func(l): return "태어났다" in l["t"])[-1]["t"] and c.chron.any(func(l): return "한새벽 태어나다" in l["t"]), "현대의 기록")
	c.save_game()
	var c2 = Corp.new()
	_check(c2.load_game() and c2.person(k["id"])["name"] == "한새벽", "현대의 저장")
	s.close()

func _run() -> void:
	await _frames()
	G = root.get_node("Game")
	G.met_path = ""
	seed(7)
	_rules()
	await _old_eras()
	await _modern()
	print("BIRTH_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
