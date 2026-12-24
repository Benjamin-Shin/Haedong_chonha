extends SceneTree
## 왕이 바뀌면 나라 이름, 죽은 왕, 새 왕을 한 번만 알리는지, "로그로만 보기"가 창을 막고 다시 끌 수 있는지 본다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/crown_test.gd -- /tmp/shots   (--headless도 됨. 폴더를 주면 PNG도 저장)
var bad := 0
var G

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame

func _open() -> AcceptDialog:
	for c in current_scene.ui.get_children():
		if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
			return c
	return null

func _snap(name: String) -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("crown_%s.png" % name))

func _logged(text: String) -> bool:
	return G.log_lines.any(func(l): return text in l["t"])

func _rules() -> void:
	G.new_game("silla")
	_check(Crown.take(G).is_empty(), "시작하자마자 알림")
	var old: String = G.facs["baekje"]["ruler"]
	G.kill_gen(old, "세상을 떠났다")
	var now: String = G.facs["baekje"]["ruler"]
	var rows := Crown.take(G)
	_check(rows.size() == 1 and rows[0]["f"] == "baekje" and rows[0]["old"] == old and rows[0]["new"] == now, "백제 왕의 죽음")
	print(rows[0]["text"])
	_check("세상을 떠났다" in rows[0]["text"] and G.people[now]["name"] in rows[0]["text"] and not "(가)" in rows[0]["text"], "글")
	_check(_logged("새 군주가 되었다"), "기록에 없음")
	_check(Crown.take(G).is_empty(), "두 번 알림")
	# 한 계절에 두 번 바뀌면 한 줄에, 우리 나라가 맨 앞
	G.kill_gen(G.facs["goguryeo"]["ruler"], "세상을 떠났다")
	var mid: String = G.facs["silla"]["ruler"]
	G.kill_gen(mid, "세상을 떠났다")
	var mid2: String = G.facs["silla"]["ruler"]
	G.kill_gen(mid2, "처형되었다")
	rows = Crown.take(G)
	_check(rows.size() == 2 and rows[0]["f"] == "silla" and G.people[mid2]["name"] in rows[0]["text"], "겹친 교체")
	print(rows[0]["text"])
	# 왕이 아닌 사람의 죽음, 망한 나라는 알리지 않는다
	for g in G.gens_of("silla"):
		if g["id"] != G.facs["silla"]["ruler"]:
			G.kill_gen(g["id"], "세상을 떠났다")
			break
	G.facs["baekje"]["alive"] = false
	G.facs["baekje"]["ruler"] = ""
	_check(Crown.take(G).is_empty(), "왕이 아닌데 알림")
	# 이을 사람이 나중에 나타나면 그때 알린다
	var k: String = G.facs["goguryeo"]["ruler"]
	var heir: String = G.gens_of("goguryeo").filter(func(g): return g["id"] != k)[0]["id"]
	G.people[k]["st"] = "dead"
	G.facs["goguryeo"]["ruler"] = ""
	_check(Crown.take(G).is_empty(), "새 왕이 없는데 알림")
	G.facs["goguryeo"]["ruler"] = heir
	_check(Crown.take(G).size() == 1, "늦은 즉위")
	# 주인공의 찬탈
	G.new_game("silla")
	var h: String = G.gens_of("silla").filter(func(g): return g["clan"] != null and g["id"] != G.facs["silla"]["ruler"])[0]["id"]
	G.start_clan(G.people[h]["clan"], h)
	old = G.facs["silla"]["ruler"]
	for i in 200:
		G.people[h]["infl"] = 100
		seed(i)
		if randf() < 0.05:
			seed(i)
			break
	G._usurp(G.people[h])
	rows = Crown.take(G)
	_check(rows.size() == 1 and rows[0]["old"] == old and rows[0]["new"] == h and "쫓겨나" in rows[0]["text"], "찬탈")
	_check(_logged(Offices.josa("%s이(가) 신라의 새 군주가 되었다" % G.people[h]["name"])), "찬탈이 기록에 없음")
	# 저장하고 불러오면 이미 알린 것으로 친다
	G.save_game()
	_check(G.load_game() and Crown.take(G).is_empty(), "불러온 뒤 다시 알림")

func _screen() -> void:
	var main = current_scene
	main._set_crown_log_only(false)
	G.new_game("silla")
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	var kill = func(fs: Array):
		for f in fs:
			G.kill_gen(G.facs[f]["ruler"], "세상을 떠났다")
		main._after_events()
	kill.call(["baekje"])
	await _frames()
	var d := _open()
	_check(d != null and "백제의 새 군주" in d.title, "창이 뜨지 않음")
	await _snap("one")
	d.hide()
	await _frames()
	_check(_open() == null, "창이 하나 더 뜸")
	kill.call(G.facs.keys().filter(func(f): return G.facs[f]["alive"]))
	await _frames()
	d = _open()
	_check(d != null and "새 군주가 선 나라" in d.title, "여러 나라를 한 창에 모으지 않음")
	await _snap("many")
	# 창에서 체크하면 그 뒤로는 기록에만
	var cb: CheckBox = d.find_children("*", "CheckBox", true, false)[0]
	cb.button_pressed = true
	d.hide()
	await _frames()
	_check(main.crown_log_only and main.crown_cb.button_pressed, "체크가 설정에 남지 않음")
	_check(main._load_crown_log_only(), "설정 파일에 남지 않음")
	root.get_node("Sfx").save_settings()
	_check(main._load_crown_log_only(), "소리 설정을 저장하면 사라짐")
	var n: int = G.log_lines.size()
	kill.call(["silla"])
	await _frames()
	_check(_open() == null, "로그로만 보기인데 창이 뜸")
	_check(G.log_lines.size() >= n + 2, "기록에 남지 않음")
	await _snap("log_only")
	# 기록 위의 체크로 다시 켠다. 꺼 둔 동안의 일은 뒤늦게 뜨지 않는다
	main.crown_cb.button_pressed = false
	main._after_events()
	await _frames()
	_check(_open() == null and not main._load_crown_log_only(), "지난 일이 다시 뜸")
	kill.call(["silla"])
	await _frames()
	_check(_open() != null, "다시 켰는데 뜨지 않음")
	_open().hide()
	await _frames()

func _years() -> void:
	current_scene.auto_battles = true   # 싸움마다 묻는 창에서 멈추지 않게
	for era in [["silla", "four_kingdoms"], ["goryeo", "goryeo"], ["joseon", "joseon"]]:
		G.new_game(era[0], era[1])
		current_scene._ensure_map()
		var n := 0
		var turns := 0
		for i in 200:
			await G.end_turn()
			while not G.pending_choices.is_empty():
				G.resolve_fork(G.pending_choices[0], 0)
			G.stories.clear()
			var rows := Crown.take(G)
			for r in rows:
				_check(r["text"].length() < 130, "글이 너무 김: " + r["text"])
				if n % 6 == 0:
					print("   ", r["fname"], ": ", r["text"])
				n += 1
			turns += 1 if not rows.is_empty() else 0
			if G.over:
				break
		print("  %s: %d년에 창 %d번, 왕 교체 %d번" % [era[1], G.year() - G.start_year, turns, n])
		_check(n > 0, "왕이 한 번도 바뀌지 않음")

func _run() -> void:
	await _frames(5)
	G = root.get_node("Game")
	G.met_path = ""
	seed(7)
	_rules()
	await _screen()
	await _years()
	print("CROWN_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
