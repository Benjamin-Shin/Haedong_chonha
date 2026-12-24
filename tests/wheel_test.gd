extends SceneTree
## 마우스 휠 확인: 지도 위에서만 지도가 확대·축소되고, 메뉴·창·시작 화면·싸움 화면 위에서는 지도가 움직이지 않는다.
## 화면 전체를 촘촘히 훑으며 진짜 휠 입력을 넣는다.
## 실행: godot --headless --path . --script res://tests/wheel_test.gd

const STEP := 25

var bad := 0
var main

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _wheel(p: Vector2, btn: MouseButton) -> void:
	var m = InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m, true)
	for down in [true, false]:
		var e = InputEventMouseButton.new()
		e.button_index = btn
		e.pressed = down
		e.factor = 1.0
		e.position = p
		e.global_position = p
		root.push_input(e, true)

## p에서 휠을 굴렸을 때 지도가 확대·축소되는가
func _zooms(p: Vector2, btn: MouseButton) -> bool:
	main.camera.zoom = Vector2(2, 2)
	_wheel(p, btn)
	return main.camera.zoom != Vector2(2, 2)

func _report(name: String, wrong: Array, n: int) -> void:
	print("%s %s: %d곳 가운데 잘못된 곳 %d %s" % ["OK  " if wrong.is_empty() else "FAIL", name, n, wrong.size(), wrong.slice(0, 4)])
	if not wrong.is_empty():
		bad += 1

## 화면 전체를 훑는다. panels 안이면 지도가 그대로여야 하고, 밖이면 확대·축소되어야 한다.
func _sweep(name: String, panels: Array) -> void:
	var view: Vector2 = main.ui.get_viewport_rect().size
	for btn in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var wrong := []
		var n := 0
		for y in range(5, int(view.y), STEP):
			for x in range(5, int(view.x), STEP):
				var p := Vector2(x, y)
				var over: bool = panels.any(func(r): return r.has_point(p))
				n += 1
				if _zooms(p, btn) == over:
					wrong.append(p)
		_report("%s, 휠 %s" % [name, "위로" if btn == MOUSE_BUTTON_WHEEL_UP else "아래로"], wrong, n)

func _close_dialogs() -> void:
	for k in 5:
		for d in main.ui.get_children():
			if d is AcceptDialog and d.visible:
				d.hide()
		await _frames(3)

func _run() -> void:
	root.size = Vector2i(1600, 900)
	await _frames(10)
	main = current_scene
	var Game = root.get_node("Game")
	var all := [main.ui.get_viewport_rect()]
	await _sweep("시작 화면", all)

	Game.new_game("goguryeo")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	await _frames(5)
	await _close_dialogs()
	# 화면을 직접 덮는 것: 위쪽 바, 확대 단추, 오른쪽 메뉴, 길잡이 창 (길잡이 자체는 테두리를 그리려고 화면 전체를 덮지만 마우스는 받지 않는다)
	var panels: Array = main.hud.get_children().filter(func(c): return c.visible and c != main.guide).map(func(c): return c.get_global_rect())
	panels.append(main.guide.panel.get_global_rect())
	var scroll: ScrollContainer = main.side_box.get_parent().get_parent()
	var bar := scroll.get_v_scroll_bar()

	main.selected = ""
	main._refresh()
	await _frames(5)
	print("도시를 고르지 않음: 목록 %d / 보이는 높이 %d" % [bar.max_value, bar.page])
	await _sweep("도시를 고르지 않은 메뉴", panels)
	main.selected = "pyeongyang"
	main._refresh()
	await _frames(5)
	print("평양: 목록 %d / 보이는 높이 %d" % [bar.max_value, bar.page])
	scroll.scroll_vertical = 0
	await _sweep("평양 메뉴", panels)
	# 굴릴 것이 없는 짧은 목록
	main.side_low.visible = false
	await _frames(5)
	print("짧은 목록: 목록 %d / 보이는 높이 %d" % [bar.max_value, bar.page])
	await _sweep("짧은 목록", panels)
	main.side_low.visible = true
	# 긴 목록은 휠로 끝까지 내려가고, 끝에서 더 굴려도 지도는 그대로다
	var filler = Control.new()
	filler.custom_minimum_size = Vector2(0, 2000)
	main.side_low.add_child(filler)
	await _frames(5)
	var mid: Vector2 = scroll.get_global_rect().get_center()
	for t in [["아래", MOUSE_BUTTON_WHEEL_DOWN, bar.max_value - bar.page], ["위", MOUSE_BUTTON_WHEEL_UP, 0.0]]:
		main.camera.zoom = Vector2(2, 2)
		for i in 200:
			_wheel(mid, t[1])
		await _frames(2)
		var ok: bool = absf(bar.value - t[2]) < 1.0 and main.camera.zoom == Vector2(2, 2)
		print("%s 긴 목록을 %s 끝까지: 위치 %d / %d, 지도 배율 %s" % ["OK  " if ok else "FAIL", t[0], bar.value, t[2], main.camera.zoom.x])
		if not ok:
			bad += 1

	main._on_diplomacy()
	await _frames(5)
	await _sweep("외교 창", all)
	await _close_dialogs()
	main._on_encyclopedia()
	await _frames(5)
	await _sweep("백과 창", all)
	await _close_dialogs()

	var foe: Dictionary = Game.neighbors("pyeongyang").filter(func(o): return not root.get_node("GameData").terrain(o["id"], "pyeongyang").is_empty())[0]
	foe["f"] = "baekje"
	foe["tr"] = 9000
	Game.gens_of("baekje")[0]["c"] = foe["id"]
	Game.cities["pyeongyang"]["tr"] = 26000
	main.busy = true
	Game.attack(Game.cities["pyeongyang"], foe, Game.best_gen("pyeongyang", "goguryeo"), 20000, "front")
	await _frames(10)
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.custom_action.emit("0")
	await _frames(10)
	if main.ui.get_children().any(func(c): return c.has_signal("_said")):
		await _sweep("싸움 화면", all)
	else:
		print("FAIL 싸움 화면이 열리지 않음")
		bad += 1
	print("WHEEL_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
