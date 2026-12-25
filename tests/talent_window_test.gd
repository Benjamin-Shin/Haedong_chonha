extends SceneTree
## 나라별 인재 창 시험: 남의 사람은 아는 성에 있을 때만, 이름난 사람은 이름만, 늘어세우기와 거르기, 단추와 F2, 큰 나라에서의 빠르기.
## 실행: godot --headless --path . --script res://tests/talent_window_test.gd
## 화면도 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/talent_window_test.gd -- shot [en]

var bad := 0
var main
var tag := ""

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _snap(name: String) -> void:
	await _frames(6)
	if "shot" in OS.get_cmdline_user_args():
		await create_timer(0.4).timeout
		root.get_texture().get_image().save_png("user://talent_%s%s.png" % [name, tag])

func _dialogs() -> Array:
	return main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible)

func _close() -> void:
	for d in _dialogs():
		d.hide()
	await _frames()

func _win() -> Node:
	for d in _dialogs():
		for c in d.get_children():
			if c.get_script() == load("res://scripts/ui/talent_window.gd"):
				return c
	return null

## 표에 오른 줄: [[칸, ...], ...]
func _table(w: Node) -> Array:
	var out: Array = []
	for it in w._tree.get_root().get_children():
		out.append(range(w.COLS.size()).map(func(i): return it.get_text(i)))
	return out

func _run() -> void:
	seed(5)
	await _frames(3)
	main = current_scene
	var Game = root.get_node("Game")
	var S = load("res://scripts/core/spy.gd")
	var R = load("res://scripts/core/renown.gd")
	Game.met_path = ""
	var lang := "en" if "en" in OS.get_cmdline_user_args() else ""
	if lang != "":
		load("res://scripts/core/i18n.gd").set_lang(lang)
		tag = "_" + lang
	Game.new_game("baekje", "four_kingdoms")
	Game.stories.clear()
	main.sel_era = "four_kingdoms"
	main._ensure_map()
	main._enter_game()
	var me := "baekje"
	var foe := "goguryeo"          # 551년의 신라는 백제의 동맹이라 다 보인다
	await _snap("side")

	# 1. 누구를 아는가
	var fs: Array = R.nations(Game)
	_check(fs[0] == me and foe in fs and fs.all(func(f): return Game.facs[f]["alive"]), "우리나라가 먼저이고 살아 있는 나라만 나온다")
	var b: Dictionary = R.book(Game, fs)
	_check(Game.gens_of(me).all(func(g): return g in b[me]["known"]) and b[me]["named"].is_empty(), "우리 사람은 모두 안다")
	var leak := false
	for f in fs:
		for g in b[f]["known"]:
			leak = leak or (f != me and not S.sees(Game, g["c"]))
	_check(not leak, "사정을 모르는 성의 사람은 나오지 않는다")
	_check(b[foe]["known"].is_empty() and b[foe]["named"].size() <= R.FAMED + 1 and b[foe]["named"][0]["id"] == Game.facs[foe]["ruler"], "모르는 나라는 왕과 이름난 셋까지 이름만 안다")
	var names: Array = b[foe]["named"].slice(1).map(func(g): return g["name"])
	var sorted: Array = names.duplicate()
	sorted.sort()
	_check(names == sorted, "이름만 아는 사람의 차례로 능력을 짐작할 수 없다")

	# 2. 창: 모르는 나라
	main._on_talents(foe)
	await _snap("unknown")
	var w = _win()
	var t := _table(w)
	_check(w != null and t.size() == b[foe]["named"].size() and t.all(func(r): return r.slice(3).all(func(x): return x == "?")), "이름만 아는 사람은 능력과 있는 곳이 물음표다")
	_check(w._best.get_children().all(func(x): return x.disabled), "모르는 나라의 으뜸은 나오지 않는다")
	w._tree.get_root().get_child(0).select(0)
	await _frames()
	_check(w._foot.find_children("*", "Button", true, false).is_empty(), "이름만 아는 사람에게는 갈 수 없다")
	await _close()

	# 3. 첩보로 알아낸 성
	var cid: String = Game.gens_of(foe).filter(func(g): return g["id"] != Game.facs[foe]["ruler"])[0]["c"]
	S.reveal(Game, cid, S.LAST)
	main._on_talents(foe)
	await _snap("spied")
	w = _win()
	var here: Array = Game.people.values().filter(func(g): return g["c"] == cid and (g["st"] == "act" and g["f"] == foe or g["st"] == "free"))
	_check(_table(w).filter(func(r): return r[3] != "?").size() == here.size() and not here.is_empty(), "알아낸 성의 사람은 모두 나온다")
	_check(not w._best.get_child(0).disabled, "알아낸 사람 가운데 으뜸이 나온다")
	var pick: String = here.filter(func(g): return g["id"] != w.st["id"])[0]["id"]
	w.leave.emit("people", pick)
	await _frames(8)
	_check(_win() == null and _dialogs().size() == 1, "사람을 보러 가면 그 창만 뜬다")
	await _snap("person")
	await _close()
	_check(_win() != null and _win().st["f"] == foe, "닫으면 보던 나라로 돌아온다")
	_win().leave.emit("map", pick)
	await _frames(8)
	_check(_dialogs().is_empty() and main.selected == cid, "지도에서 그 성을 고른다")
	Game.t += S.LAST
	_check(R.book(Game, [foe])[foe]["known"].is_empty(), "기한이 지나면 다시 가려진다")
	Game.t -= S.LAST

	# 4. 늘어세우기와 거르기
	main._on_talents(me)
	await _frames()
	w = _win()
	w._tree.column_title_clicked.emit(6, MOUSE_BUTTON_LEFT)
	await _snap("ours")
	t = _table(w)
	var down := true
	for i in range(1, t.size()):
		down = down and int(t[i - 1][6]) >= int(t[i][6])
	_check(Game.gens_of(me).all(func(g): return w._post(g) == load("res://scripts/core/offices.gd").post(Game, g)), "표의 관직은 규칙의 관직과 같다")
	_check(down and t.size() > 3, "제목을 누르면 지력이 높은 순으로 선다")
	w._kind.item_selected.emit(3)
	t = _table(w)
	_check(not t.is_empty() and t.size() < Game.gens_of(me).size() and t.size() <= Game.cities_of(me).size(), "성주만 거른다")
	w._kind.item_selected.emit(0)
	var one: Dictionary = Game.gens_of(me)[2]
	w._search.text = one["name"]
	w._search.text_changed.emit(one["name"])
	t = _table(w)
	_check(not t.is_empty() and w._rows.all(func(g): return one["name"] in g["name"]), "이름으로 찾는다")
	w._best.get_child(1).pressed.emit()
	await _frames()
	_check(w.st["sort"] == 5 and w._search.text == "" and w._tree.get_selected() == w._tree.get_root().get_child(0), "으뜸을 누르면 그 능력으로 서고 그 사람이 골라진다")
	w._nations.item_selected.emit(0)
	await _snap("all")
	_check(w._rows.size() > Game.gens_of(me).size(), "아는 사람 모두에는 다른 나라도 든다")
	var box: Vector2 = w.get_parent().size
	_check(box.x <= 1600 and box.y <= 880, "창이 화면에 들어간다 (%d×%d)" % [box.x, box.y])
	await _close()

	# 5. 단추와 F2
	main.selected = ""
	main._refresh()
	await _frames()
	var key := InputEventKey.new()
	key.keycode = KEY_F2
	key.pressed = true
	main._unhandled_input(key)
	await _frames()
	_check(_win() != null and _win().st["f"] == me, "F2로 우리나라가 열린다")
	await _close()
	main.selected = Game.capital(foe)
	main._refresh()
	await _frames()
	var bs: Array = main.side_box.find_children("*", "Button", true, false).filter(func(x): return x.text == "%s의 인재 보기" % Game.fname(foe))
	_check(bs.size() == 1, "남의 성 화면에 그 나라 인재 단추가 있다")
	bs[0].pressed.emit()
	await _frames()
	_check(_win() != null and _win().st["f"] == foe, "누르면 그 나라가 열린다")
	await _close()

	# 6. 가장 큰 판: 조선의 모든 인물
	var Data = root.get_node("GameData")
	Data.roster = 3
	Game.new_game("joseon", "joseon")
	Game.stories.clear()
	main.sel_era = "joseon"
	main._ensure_map()
	main._enter_game()
	var t0 := Time.get_ticks_msec()
	main._on_talents("joseon")
	var ms := Time.get_ticks_msec() - t0
	await _snap("joseon")
	w = _win()
	_check(w._rows.size() <= w.MAX_ROWS and ms < 1500, "조선 %d명: 표는 %d줄, 여는 데 %d ms" % [Game.gens_of("joseon").size(), w._rows.size(), ms])
	await _close()
	print("모두 통과" if bad == 0 else "실패 %d개" % bad)
	quit(1 if bad > 0 else 0)
