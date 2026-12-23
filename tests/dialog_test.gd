extends SceneTree
## 확인 창 시험: 징병·이동·출진·외교·시작 설정의 확인 단추를 실제로 누르면 일이 되고, 취소하면 되지 않는지 본다.
## confirmed 신호를 직접 내지 않고 단추를 누른다 (창이 닫힌 뒤에야 confirmed가 나오는 순서까지 시험한다).
## 실행: godot --headless --path . --script res://tests/dialog_test.gd

var bad := 0
var main: Node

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

func _open() -> AcceptDialog:
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			return d
	return null

## 떠 있는 창의 확인(또는 취소) 단추를 누른다. 창이 없으면 false.
func _press(ok: bool = true) -> bool:
	await _frames()
	var d := _open()
	if d == null:
		return false
	(d.get_ok_button() if ok else (d as ConfirmationDialog).get_cancel_button()).pressed.emit()
	await _frames()
	return true

func _run() -> void:
	await _frames(10)
	main = current_scene
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	Game.met_path = ""

	# 조선, 주인공이 개성의 성주
	Game.new_game("joseon", "joseon")
	var cid := ""
	for c in Game.cities_of("joseon"):
		if c["name"] == "개성":
			cid = c["id"]
	var king: String = Game.facs["joseon"]["ruler"]
	var g: Dictionary = Game.gens_of("joseon").filter(func(x): return x["clan"] != null and x["id"] != king)[0]
	Game.start_clan(str(g["clan"]), g["id"])
	Game.stories.clear()
	g["c"] = cid
	Game.cities[cid]["lord"] = g["id"]
	if Game.people[king]["c"] == cid:
		Game.people[king]["c"] = Game.cities_of("joseon").filter(func(x): return x["id"] != cid)[0]["id"]
	Game.sync_fief()
	main._ensure_map()
	main._enter_game()
	main.selected = cid
	var c: Dictionary = Game.cities[cid]
	c["pop"] = 92000; c["tr"] = 3223; c["store"]["gold"] = 403; c["used"] = 0
	main._refresh()
	var btn = func() -> Button: return main.cmd_grid.get_children().filter(func(b): return not b.is_queued_for_deletion() and b.text.begins_with("징병"))[0]
	_check(not btn.call().disabled, "금 403, 인구 9.2만이면 징병 단추가 켜져 있다")
	btn.call().pressed.emit()
	await _press(false)
	_check(c["tr"] == 3223 and c["store"]["gold"] == 403, "징병을 취소하면 그대로다")
	btn.call().pressed.emit()
	await _press()
	_check(c["tr"] == 6223 and c["store"]["gold"] == 103 and c["used"] == 1, "징병을 확인하면 3000명이 는다 (병력 %d)" % c["tr"])

	# 이동, 출진, 외교: 나라 전체를 명령하는 경우
	Game.new_game("silla")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	var src := ""; var dst := ""; var foe := ""
	for x in Game.cities_of("silla"):
		for id in GameData.adj[x["id"]]:
			if src == "" and Game.cities[id]["f"] == "silla":
				src = x["id"]; dst = id
	Game.cities[src]["tr"] = 8000
	var before: int = Game.cities[dst]["tr"]
	main._move_dialog(src, dst)
	await _press()
	_check(Game.cities[dst]["tr"] == before + 4000, "이동을 확인하면 병력이 옮겨 간다")

	Game.dip_used = false
	main._on_diplomacy()
	await _press()
	_check(Game.dip_used, "외교를 실행하면 사신이 간다")
	await _press()

	Game.ally.clear()
	for x in Game.cities_of("silla"):
		for id in GameData.adj[x["id"]]:
			if foe == "" and Game.cities[id]["f"] != "silla":
				src = x["id"]; foe = id
	Game.cities[src]["tr"] = 8000
	main._attack_dialog(src, foe)
	await _press()
	_check(main.busy, "출진을 확인하면 싸움이 벌어진다")

	# 시작 설정이 있는 시대에서 시작을 누르기
	main.busy = false
	for d in main.ui.get_children():
		if d is AcceptDialog:
			d.queue_free()
	await _frames()
	GameData.load_era(GameData.DEFAULT_ERA)
	var got := [null]
	var ask = func(): got[0] = await main._pick_options()
	ask.call()
	_check(await _press() and got[0] == true, "시작 설정에서 시작을 누르면 시작한다")

	print("DIALOG_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
