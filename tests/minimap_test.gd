extends SceneTree
## 미니맵 확인: 누르거나 끌면 큰 지도가 그 자리로 옮겨 가고, 네모는 패널에 가리지 않은 부분과 맞고,
## 지도 밖으로는 나가지 않으며, 시대가 바뀌면 미니맵도 바뀐다.
## 실행: godot --headless --path . --script res://tests/minimap_test.gd

var bad := 0
var main

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _check(name: String, ok: bool, more: String = "") -> void:
	print("OK   " if ok else "FAIL ", name, " ", more)
	if not ok:
		bad += 1

func _mouse(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = p
	e.global_position = p
	root.push_input(e, true)

func _drag(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = p
	e.global_position = p
	root.push_input(e, true)

## world를 가리키는 미니맵 위의 화면 좌표
func _spot(mini: Minimap, world: Vector2) -> Vector2:
	return mini.global_position + mini._over.position + mini.to_mini(world)

func _start(era: String, faction: String) -> void:
	root.get_node("Game").new_game(faction, era)
	root.get_node("Game").stories.clear()
	main._ensure_map()
	main._enter_game()
	await _frames(5)
	for k in 5:
		for d in main.ui.get_children():
			if d is AcceptDialog and d.visible:
				d.hide()
		await _frames(3)

func _run() -> void:
	root.size = Vector2i(1600, 900)
	await _frames(10)
	main = current_scene
	var data = root.get_node("GameData")
	var map = main.map_view
	var clicked := []
	map.city_clicked.connect(func(id): clicked.append(id))
	await _start("four_kingdoms", "goguryeo")
	var mini: Minimap = main.hud.get_children().filter(func(c): return c is Minimap)[0]
	var near := func(a: Vector2, b: Vector2) -> bool: return a.distance_to(b) < 0.1

	_check("시작하면 평양이 보이는 부분의 한가운데", near.call(map.view_rect().get_center(), data.city_pos["pyeongyang"]))
	_check("시작 배율", is_equal_approx(main.camera.zoom.x, 10.4), str(main.camera.zoom.x))
	var r: Rect2 = map.view_rect()
	var on_screen: Vector2 = map.get_viewport().get_canvas_transform().affine_inverse() * Vector2(1600 - main.PANEL_W, 900)
	await _frames(2)
	_check("네모의 오른쪽 아래가 패널 모서리와 맞는다", on_screen.distance_to(r.end) < 0.5, "%s %s" % [on_screen, r.end])

	var a: Vector2 = data.city_pos["geumseong"] if data.city_pos.has("geumseong") else data.city_pos.values()[-1]
	_mouse(_spot(mini, a), true)
	_check("누른 자리로 옮겨 간다", map.view_rect().get_center().distance_to(a) < 1.0)
	var b: Vector2 = map.bounds().get_center()
	_drag(_spot(mini, b))
	_check("끌면 따라간다", map.view_rect().get_center().distance_to(b) < 1.0)
	_drag(mini.global_position + Vector2(-400, -400))
	_check("미니맵 밖까지 끌어도 지도 안에 머문다", near.call(map.view_rect().get_center(), map.bounds().position))
	_mouse(mini.global_position + Vector2(-400, -400), false)
	_check("미니맵을 눌러도 뒤의 성이 눌리지 않는다", clicked.is_empty() and not map._drag)

	map.move_to(b)
	map.zoom_by(1.35)
	_check("확대해도 한가운데는 그대로", near.call(map.view_rect().get_center(), b))
	for i in 40:
		map.zoom_by(1.35)
	_check("가장 크게", is_equal_approx(main.camera.zoom.x, map.ZOOM_MAX))
	for i in 40:
		map.zoom_by(1 / 1.35)
	_check("가장 작게", is_equal_approx(main.camera.zoom.x, map.ZOOM_MIN))

	var before: Rect2 = mini._bounds
	await _start("modern", "joseon")
	_check("시대가 바뀌면 미니맵도 그 시대 지도", data.era_id == "modern" and mini._bounds == map.bounds() and mini._bounds != before and mini._base.texture == map.land_texture())
	print("MINIMAP_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
