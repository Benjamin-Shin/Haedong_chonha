extends SceneTree
## 다른 언어로 본 화면을 PNG로 저장하고, 아직 한국어로 남은 글을 적는다.
## 실행: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/i18n_shot.gd -- en /tmp/shots
var main
var lang := "en"
var dir := "/tmp/shots"

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		lang = a[0]
	if a.size() > 1:
		dir = a[1]
	DirAccess.make_dir_recursive_absolute(dir)
	create_timer(50).timeout.connect(quit)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(n: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [n, lang]))

func _shut() -> void:
	for k in 6:
		for c in main.ui.get_children():
			if c is AcceptDialog and c.visible:
				c.hide()
		await process_frame

func _press(text: String) -> bool:
	for b in main.ui.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and text in b.text:
			b.pressed.emit()
			for i in 3:
				await process_frame
			return true
	print("단추가 없다: ", text)
	return false

func _run() -> void:
	for i in 4:
		await process_frame
	main = current_scene
	var G = root.get_node("Game")
	I18n.set_lang(lang)
	main._show_title()
	await _snap("1_title")
	main._show_options([])
	await _snap("2_options")
	await _shut()
	G.met_path = ""
	seed(3)
	G.new_game("silla")
	G.start_clan("silla_kim", "s02")
	main._ensure_map()
	main._enter_game()
	main._show_stories()
	await _snap("3_story")
	G.stories.clear()
	await _shut()
	main._refresh()
	await _snap("4_family")
	for i in 3:
		G.end_turn()
	G.stories.clear()
	await _shut()
	G.new_game("goguryeo")
	G.stories.clear()
	main._enter_game()
	main.selected = "pyeongyang"
	main._refresh()
	await _snap("5_city")
	await _press("연표")
	await _snap("6_log")
	await _shut()
	await _press("백과")
	await _snap("7_people")
	await _shut()
	await _press("외교")
	await _snap("8_diplomacy")
	await _shut()
	var t := Time.get_ticks_usec()
	main._refresh()
	print("다시 그리기 %.1f ms, 틀 %d개" % [(Time.get_ticks_usec() - t) / 1000.0, I18n.it.tpls.size() if I18n.it != null else 0])
	if I18n.it != null:
		for k in I18n.it.cache:
			if not k[0] in ["\u0002", "\u0003"] and I18n.has_hangul(I18n.it.cache[k]):
				print("남음 ", k.c_escape(), "  =>  ", I18n.it.cache[k].c_escape())
	quit()
