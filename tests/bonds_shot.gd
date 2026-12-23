extends SceneTree
## 성 안 사람들 화면 확인용 PNG.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/bonds_shot.gd
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(path: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	Game.met_path = ""
	root.get_node("GameData").roster = 3
	Game.new_game("silla")
	# 왕이 없는 신라 성 가운데 사람이 가장 많은 곳의 성주
	var cid := ""
	var most := 0
	for c in Game.cities_of("silla"):
		var gs: Array = Game.gens_in(c["id"], "silla")
		if gs.is_empty() or Game.people[Game.governor(c["id"])]["clan"] == null:
			continue
		if gs.size() > most and not gs.any(func(g): return g["id"] == Game.facs["silla"]["ruler"]):
			most = gs.size(); cid = c["id"]
	var lord: String = Game.governor(cid)
	Game.start_clan(str(Game.people[lord]["clan"]), lord)
	Game.people[lord]["gold"] = 400
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.selected = cid
	main._refresh()
	await _snap("user://shot_bonds_city.png")
	var who: String = Game.gens_in(cid, "silla").filter(func(g): return g["id"] != lord)[0]["id"]
	main._on_people(cid, who)
	await _snap("user://shot_bonds_1.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			for b in c.find_children("*", "Button", true, false):
				if b.text == "대화":
					b.pressed.emit()
					break
	await _snap("user://shot_bonds_2.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	# 사람이 가장 많은 경우: 조선 전체 인물의 도읍에서, 벼슬이 낮은 사람
	main.selected = ""
	Game.new_game("joseon", "joseon")
	Game.t = (1590 - Game.start_year) * 4
	Game._yearly()
	var cap: String = Game.capital("joseon")
	var low: Array = Game.gens_in(cap, "joseon").filter(func(g): return g["clan"] != null and Game.pv(g)["off"] == 1)
	Game.start_clan(str(low[0]["clan"]), low[0]["id"])
	# 전체 규모에서 가장 붐비는 때를 흉내 내어 40명을 도읍에 모은다
	for g in Game.gens_of("joseon").slice(0, 40):
		g["c"] = cap
	main._ensure_map()
	main._enter_game()
	main.selected = cap
	main._refresh()
	for i in 5:
		await process_frame
	var side: ScrollContainer = main.side_low.get_parent().get_parent()
	side.scroll_vertical = 100000
	await _snap("user://shot_bonds_capital.png")
	# 옆 패널의 카드를 실제로 눌러서 연다
	var card: Control = main.side_low.get_child(2)
	var at: Vector2 = card.get_global_rect().get_center()
	for down in [true, false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e)
	await _snap("user://shot_bonds_many.png")
	# 계파: 성주가 된 이순신이 사람을 모은 모습
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	var B = load("res://scripts/core/bonds.gd")
	var was: String = Game.hero
	var boss: String = Game.people.values().filter(func(g): return g["name"] == "이순신" and g["st"] == "act")[0]["id"]
	Game.start_clan(str(Game.people[boss]["clan"]), boss)
	Game.people[boss]["party"] = boss
	var pals: Array = Game.gens_in(cap, "joseon").filter(func(g): return g["id"] != boss and g["id"] != Game.facs["joseon"]["ruler"] and g.get("party", "") == "")
	for g in pals.slice(0, 7):
		B.add(Game, g["id"], boss, 60)
		if g != pals[0]:
			g["party"] = boss
	main.selected = ""
	main._refresh()
	main._on_people(cap, pals[0]["id"])
	await _snap("user://shot_party_person.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	main._on_party()
	await _snap("user://shot_party.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	# 계략 고르기와 상대의 계략
	var S = load("res://scripts/core/scheme.gd")
	Game.people[boss]["gold"] = 600
	var foe: String = load("res://scripts/core/party.gd").parties(Game, "joseon").filter(func(p): return p["lead"] != boss)[0]["lead"]
	Game.people[foe]["probed_t"] = Game.t
	main._on_party()
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			for b in c.find_children("*", "Button", true, false):
				if b.text == "계략을 쓴다":
					b.pressed.emit()
					break
	await _snap("user://shot_scheme_pick.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	S.start(Game, "rift", foe)
	Game.plot["known"] = true
	main._plot_dialog()
	await _snap("user://shot_scheme_plot.png")
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	for i in 5:
		await process_frame
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	Game.hero = was
	# 왕과 이야기한다
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			c.hide()
	Game.people[Game.facs["joseon"]["ruler"]]["c"] = cap
	main._on_people(cap, Game.facs["joseon"]["ruler"])
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			for b in c.find_children("*", "Button", true, false):
				if b.text == "대화" or b.text.begins_with("금 30"):
					b.pressed.emit()
					break
	await _snap("user://shot_bonds_king.png")
	quit()
