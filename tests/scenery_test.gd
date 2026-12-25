extends SceneTree
## 지도의 명산과 명소 확인: 그림이 모두 있고, 세워진 해부터만 보이고, 성을 가리지 않고, 강 건너기 규칙의 나루가 그 강 위에 있다.
## 실행: godot --headless --path . --script res://tests/scenery_test.gd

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

func _scenery(map: Node) -> Node2D:
	return map.get_children().filter(func(c): return c.has_method("_build_rivers") and not c.is_queued_for_deletion())[0]

func _run() -> void:
	await _frames(5)
	main = current_scene
	var data = root.get_node("GameData")
	var game = root.get_node("Game")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/landmarks.json"))
	var arts: Array = (d["mountains"] + d["sites"]).map(func(x): return x["id"])
	for k in d["range_art"]:
		arts.append_array(d["range_art"][k])
	var missing: Array = arts.filter(func(a): return Art.tex("scenery/" + a) == null)
	_check("그림이 모두 있다", missing.is_empty(), str(missing))
	var ranges: Array = data.map["ranges"].map(func(r): return r["name"])
	_check("range_art의 산맥 이름이 지형 자료와 맞다", d["range_art"].keys().all(func(k): return k in ranges))

	game.new_game("silla", "four_kingdoms")
	game.stories.clear()
	main._ensure_map()
	main._enter_game()
	var map = main.map_view
	map.move_to(data.city_pos["seorabeol"])
	for y in [[551, false, false], [650, true, false], [700, true, true]]:
		game.t = (y[0] - 551) * 4
		if y[0] >= 645:
			game.goals["sites"]["hwangnyongsa"] = 645   # 신라가 목표로 세워야 선다 (docs/goals.md)
		await _frames(3)
		var s := _scenery(map)
		_check("%d년의 황룡사와 문무대왕릉" % y[0], ("황룡사 구층목탑" in s.shown) == y[1] and ("문무대왕릉" in s.shown) == y[2])
	_check("고려 뒤의 명소는 없다", not "수원 화성" in _scenery(map).shown and "백두산" in _scenery(map).shown)
	var worst := 0
	for z in [0.6, 1.3, 2.6, 4.0, 10.4, 20.0]:
		map.set_zoom(z)
		var t0 := Time.get_ticks_usec()
		_scenery(map).queue_redraw()
		await process_frame
		worst = maxi(worst, Time.get_ticks_usec() - t0)
	print("     다시 그리는 데 가장 오래 걸린 프레임 %.1fms" % (worst / 1000.0))

	var off := []
	for e in data.eras:
		if e["status"] != "ready":
			continue
		data.load_era(e["id"])
		for k in data.edge_terrain:
			var t: Dictionary = data.edge_terrain[k]
			if t["river"] == "":
				continue
			var near := INF
			for r in data.map["river_art"]:
				for i in r["pts"].size() - 1:
					var p: Vector2 = data.project(r["pts"][i][0], r["pts"][i][1])
					var q: Vector2 = data.project(r["pts"][i + 1][0], r["pts"][i + 1][1])
					near = minf(near, t["at"].distance_to(Geometry2D.get_closest_point_to_segment(t["at"], p, q)))
			if near > 2.0:
				off.append("%s %s %s %.1f" % [e["id"], k, t["river"], near])
	_check("나루가 강 위에 있다", off.is_empty(), str(off))
	print("SCENERY_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
