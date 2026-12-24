extends SceneTree
## 계파·계략·성 안 사람들 화면의 단추를 실제로 눌러 본다. 스크립트 오류가 하나라도 나면 실패다.
## 실행: godot --headless --path . --script res://tests/party_ui_test.gd

class Errors extends Logger:
	var list: Array = []
	func _log_error(_f: String, file: String, line: int, code: String, why: String, _n: bool, type: int, _bt: Array) -> void:
		if type == ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s" % [file, line, code, why])

var bad := 0
var errs := Errors.new()
var main
var Game
var P
var B
var S
var me := ""
var foe := ""
var cap := ""

func _initialize() -> void:
	OS.add_logger(errs)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		bad += 1

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame

func _top() -> AcceptDialog:
	var d: AcceptDialog = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
			d = c
	return d

func _buttons(d: AcceptDialog) -> Array:
	return d.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)

## 맨 위 창에서 글이 이렇게 시작하는 단추를 누른다.
func _press(text: String) -> bool:
	var d := _top()
	if d == null:
		return false
	for b in _buttons(d):
		if b.text.begins_with(text):
			b.pressed.emit()
			await _frames()
			return true
	return false

## 남은 창을 모두 닫는다.
func _close() -> void:
	for i in 12:
		var d := _top()
		if d == null:
			return
		d.hide()
		await _frames()
	_check(false, "창이 닫히지 않는다")

## 신라 도읍에 세 명짜리 두 계파. 주인공은 lead가 참이면 우두머리, 아니면 남의 계파 사람.
func _setup(lead: bool) -> void:
	await _close()
	main.selected = ""
	Game.new_game("silla")
	var king: String = Game.facs["silla"]["ruler"]
	cap = Game.capital("silla")
	var men: Array = Game.gens_of("silla").filter(func(g): return g["id"] != king and g["gender"] != "f")
	var hero: Dictionary = men.filter(func(g): return g["clan"] != null)[0]
	men.erase(hero)
	men.push_front(hero)
	me = hero["id"]
	Game.start_clan(str(hero["clan"]), me)
	Game.stories.clear()
	for g in Game.gens_of("silla"):
		g.erase("party")
	for i in 6:
		var g: Dictionary = Game.pv(men[i])
		g["off"] = 2; g["c"] = cap; g["father"] = null; g["loy"] = 80; g["gold"] = 5000
		g["party"] = men[0 if i < 3 else 3]["id"]
	foe = men[3]["id"]
	if not lead:
		men[0]["party"] = foe; men[1]["party"] = ""; men[2]["party"] = ""
	for i in range(1, 6):
		B.add(Game, men[i]["id"], me, 60)
		if i > 3:
			B.add(Game, men[i]["id"], foe, 60)
	main._ensure_map()
	main._enter_game()
	main._refresh()
	await _frames()
	await _close()

func _run() -> void:
	await _frames()
	main = current_scene
	Game = root.get_node("Game")
	P = load("res://scripts/core/party.gd"); B = load("res://scripts/core/bonds.gd"); S = load("res://scripts/core/scheme.gd")

	# 줄 높이가 달라도 사진의 비율은 같다
	await _setup(true)
	main._on_party()
	await _frames()
	var pics: Array = _top().find_children("*", "Control", true, false).filter(func(c): return c is PortraitFrame)
	_check(pics.size() == 2, "계파 화면의 사진이 %d장" % pics.size())
	for p in pics:
		_check(p.size.is_equal_approx(p.custom_minimum_size), "사진이 늘어났다: %s (원래 %s)" % [p.size, p.custom_minimum_size])

	# 해산: 그만두면 그대로, 하겠다고 하면 해산된다
	_check(await _press("계파를 해산한다"), "「계파를 해산한다」 단추가 없다")
	_check(await _press("그만둔다"), "해산하기 전에 묻지 않는다")
	_check(P.leader_of(Game, me) == me, "그만두었는데 해산되었다")
	await _close()
	main._on_party()
	await _frames()
	await _press("계파를 해산한다")
	await _press("그렇게 한다")
	_check(P.leader_of(Game, me) == "", "계파가 해산되지 않았다")

	# 나오기
	await _setup(false)
	_check(P.leader_of(Game, me) == foe, "남의 계파에 들지 않았다")
	main._on_party()
	await _frames()
	_check(await _press("계파에서 나온다"), "「계파에서 나온다」 단추가 없다")
	await _press("그렇게 한다")
	_check(P.leader_of(Game, me) == "", "계파에서 나오지 못했다")

	# 네 가지 계략
	for k in S.KINDS:
		await _setup(true)
		main._on_party()
		await _frames()
		_check(await _press("계략을 쓴다"), "「계략을 쓴다」 단추가 없다")
		_check(await _press(S.KINDS[k][0]), "%s 단추가 없다" % S.KINDS[k][0])
		if k == "rift":
			_buttons(_top()).filter(func(b): return "%" in b.text)[0].pressed.emit()
			await _frames()
		_check(Game.scheme_t == Game.t, "%s을(를) 쓰지 못했다" % S.KINDS[k][0])

	# 상대의 계략에 답하기
	for k in ["rift", "rumor"]:
		for i in 4:
			await _setup(true)
			S.start(Game, k, foe)
			if Game.plot.is_empty():
				_check(false, "상대의 %s이(가) 시작되지 않았다" % k)
				break
			main._plot_dialog()
			await _frames()
			var bs: Array = _buttons(_top()).filter(func(b): return b.text != "")
			if i >= bs.size():
				break
			bs[i].pressed.emit()
			await _frames()

	# 성 안 사람들: 남의 우두머리와 그를 따르는 사람을 만나서, 또 성주로서 부하에게 할 수 있는 일을 하나씩 모두
	for who in ["우두머리", "따르는 사람", "성주의 부하"]:
		var seen := {}
		for i in 40:
			await _setup(true)
			var at := cap
			var g: Dictionary = P.members(Game, foe).filter(func(m): return (m["id"] == foe) == (who == "우두머리"))[0]
			if who == "성주의 부하":
				g["party"] = ""
				at = Game.cities.values().filter(func(c): return c["f"] == "silla" and c["id"] != cap)[0]["id"]
				for m in Game.gens_in(at, "silla"):
					m["c"] = cap
				Game.people[me]["c"] = at
				Game.cities[at]["lord"] = me
				g["c"] = at
			main._on_people(at, g["id"])
			await _frames()
			var bs: Array = _buttons(_top()).filter(func(b): return b.text != "" and not seen.has(b.text))
			if bs.is_empty():
				break
			seen[bs[0].text] = true
			bs[0].pressed.emit()
			await _frames()
			if _top() != null and _top().find_children("*", "PortraitFrame", true, false).is_empty():
				for t in _buttons(_top()).filter(func(b): return b.text != "").slice(-1):
					t.pressed.emit()
					await _frames()
		await _close()
		print("%s: 눌러 본 단추 %d개 (%s)" % [who, seen.size(), " / ".join(seen.keys()).replace("\n", " ")])
	for e in errs.list:
		print("스크립트 오류: ", e)
	bad += errs.list.size()
	print("PARTY_UI_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
