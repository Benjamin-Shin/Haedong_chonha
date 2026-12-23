extends SceneTree
## 족보 테스트: 성씨·본관 묶음이 빠짐없고 맞는지, 족보와 백과가 id로 서로 오가는지 본다.
## 실행: godot --headless --path . --script res://tests/genealogy_test.gd
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _dialogs() -> Array:
	return current_scene.ui.get_children().filter(func(c): return c is AcceptDialog and c.visible)

func _find(n: Node, ok: Callable) -> Node:
	if ok.call(n):
		return n
	for c in n.get_children():
		var r = _find(c, ok)
		if r != null:
			return r
	return null

func _run() -> void:
	for i in 5:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	Game.met_path = ""
	Game.met.clear()
	Game.new_game("joseon", "joseon")
	var t := Time.get_ticks_msec()
	var book = GameData.genealogy()
	print("족보 만들기 %d ms, %d명, 성씨 %d개" % [Time.get_ticks_msec() - t, book.people.size(), book.surnames().size()])

	# 1. 모두가 한 자리에만 있다. 아버지와 자녀는 서로 맞고 같은 가문이다
	var n := 0
	for s in book.clans:
		n += book.size_of(s)
	_check(n == book.people.size(), "묶음에서 빠진 사람이 있다: %d / %d" % [n, book.people.size()])
	for id in book.sons:
		for c in book.sons[id]:
			_check(book.people[c]["f"] == id and book.people[c]["s"] == book.people[id]["s"] and book.people[c]["b"] == book.people[id]["b"], "%s의 자녀가 어긋난다" % id)

	# 2. 아는 가문
	var who = func(name: String) -> String:
		return book.place("joseon", GameData.people.filter(func(p): return p["name"] == name)[0]["id"])
	var sejong: String = who.call("이도")
	_check(book.clan_name(sejong) == "전주 이씨", "이도: " + book.clan_name(sejong))
	_check(book.people[book.people[sejong]["f"]]["n"] == "이방원", "이도의 아버지가 이방원이 아니다")
	_check(book.clan_name(who.call("신립")) == "평산 신씨", "신립: " + book.clan_name(who.call("신립")))
	_check(book.clan_name(book.place("four_kingdoms", "s120")) != "양씨", "신라 이름의 첫 글자를 성으로 읽었다")
	_check(book.surnames()[-1] == book.NO_SURNAME, "성씨 없는 사람의 자리가 없다")

	# 3. 이름이 같은 두 사람은 id로 나뉜다
	var same: Array = book.find("이순신", 10)
	_check(same.size() >= 2 and book.clan_name(same[0]) != book.clan_name(same[1]), "두 이순신이 나뉘지 않는다")

	# 4. 모든 성씨·본관을 열어 본다
	var view = main.GenealogyView.new(book, [], func(_id): return false)
	main.ui.add_child(view)
	var worst := 0
	for i in view._s_keys.size():
		for b in book.bons(view._s_keys[i]).size():
			t = Time.get_ticks_msec()
			view._surnames.select(i)
			view._pick_surname(i, b)
			worst = maxi(worst, Time.get_ticks_msec() - t)
			_check(view._items.size() == book.clans[view._s_keys[i]][view._b_keys[b]]["count"], "가계도에서 빠진 사람이 있다: " + view._s_keys[i])
	print("가장 오래 걸린 본관 %d ms" % worst)
	_check(worst < 1000, "본관을 여는 데 너무 오래 걸린다")
	# 찾기: 결과를 누르면 그 사람의 자리로 간다
	view._search.text = "이순신"
	view._find("이순신")
	view._press(view._items[same[1]])
	_check(view._items.has(same[1]) and view._tree.get_selected() == view._items[same[1]], "찾은 사람의 자리로 가지 않는다")
	view.queue_free()

	# 5. 족보 → 백과 → 족보. 만나지 못한 사람의 행적은 보이지 않는다
	main._ensure_map()
	main._enter_game()
	Game.met.clear()
	main._on_family(sejong)
	for step in [false, true]:
		await process_frame
		var gv = _find(_dialogs()[-1], func(x): return x is Tree).get_parent().get_parent()
		_check(gv._tree.get_selected().get_metadata(0) == sejong, "족보가 이도의 자리를 열지 않는다")
		if step:
			Game.met.clear()
			Game.meet(Game.people.values().filter(func(g): return g["name"] == "이도")[0]["id"], "시험")
		gv._press(gv._tree.get_selected())
		for i in 4:
			await process_frame
		_check(_dialogs().size() == 1 and _dialogs()[0].title == "인물 백과", "이름을 눌러도 백과가 열리지 않는다")
		var detail: RichTextLabel = _find(_dialogs()[-1], func(x): return x is RichTextLabel)
		_check(detail.text.contains("아직 만나지 못한") != step and detail.text.contains("사료[/color]\n") == step, "만남에 따라 보이는 것이 다르지 않다")
		_check(detail.text.contains("이방원"), "백과에 아버지가 없다")
		detail.meta_clicked.emit("tree:" + sejong)
		for i in 4:
			await process_frame
		_check(_dialogs().size() == 1 and _dialogs()[0].title == "족보", "백과에서 족보로 돌아가지 않는다")
	print("GENEALOGY_TEST ", "FAIL" if failed else "OK")
	quit(1 if failed else 0)
