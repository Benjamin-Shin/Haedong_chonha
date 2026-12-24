extends SceneTree
## 출전 건의 화면을 처음부터 끝까지 눌러 보고 PNG로 남긴다: 성 고르기, 떠날 성, 왕의 대답, 싸움, 빼앗은 성.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/campaign_shot.gd
var main
var bad := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 8:
		await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://shot_campaign_%s.png" % name)
	print("saved ", ProjectSettings.globalize_path("user://shot_campaign_%s.png" % name))

func _dialog() -> AcceptDialog:
	for i in 60:
		for c in main.ui.get_children():
			if c is AcceptDialog and c.visible and not c.is_queued_for_deletion():
				return c
		await process_frame
	return null

## 창의 제목이 맞는지 보고 찍은 뒤 고른다 (-1이면 확인)
func _step(title: String, name: String, pick: int) -> void:
	var d := await _dialog()
	if d == null or not title in d.title:
		bad += 1
		print("  실패: 「%s」 창이 아님: %s" % [title, d.title if d != null else "없음"])
		return
	await _snap(name)
	if pick < 0:
		d.hide()
	else:
		d.custom_action.emit(str(pick))
	for i in 4:
		await process_frame

func _run() -> void:
	for i in 10:
		await process_frame
	main = current_scene
	var G = root.get_node("Game")
	G.met_path = ""
	seed(3)
	G.new_game("silla")
	G.start_clan("silla_kim", "s02")
	var g: Dictionary = G.pv(G.people["s02"])
	g["st"] = "act"; g["f"] = "silla"; g["off"] = 3; g["merit"] = 50; g["infl"] = 60; g["d"] = 700; g["c"] = G.capital("silla")
	G.sync_fief()
	Bonds.add(G, G.facs["silla"]["ruler"], "s02", 100)
	G.stories.clear()
	Posting.seen(G)
	main._ensure_map()
	main._enter_game()
	main.selected = ""
	main._refresh()
	await _snap("0_panel")
	main._on_campaign()
	await _step("출전을 건의한다", "1_target", 0)
	var d := await _dialog()
	if "어디에서" in d.title:
		await _step("어디에서", "2_from", 0)
	d = await _dialog()
	# 가망대로 거절될 수 있다. 거절이면 창에 고를 것이 없다
	print(d.title)
	await _step("왕의 대답", "3_answer", 1)
	await _step("공방전", "4_battle", 1)
	await _step("공방전", "5_result", -1)
	await _step("출전", "6_note", -1)
	d = await _dialog()
	if d != null and "빼앗은 성" in d.title:
		await _step("빼앗은 성", "7_settle", 0)
		await _snap("8_posting")
	print("CAMPAIGN_SHOT ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
