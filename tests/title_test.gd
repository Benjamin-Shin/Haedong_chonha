extends SceneTree
## 시작 화면 확인: 모든 시대와 시작 방식에서 나라 소개가 카드 안에 다 들어가고, 맨 아래 단추까지 화면 안에 있는지, 단추끼리 겹치지 않는지 본다.
## 실행: godot --headless --path . --script res://tests/title_test.gd   (xvfb-run으로 띄우고 -- /tmp/shots 를 주면 PNG도 저장)

var bad := 0

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _look(name: String, scrolls: bool) -> void:
	var main = current_scene
	for i in 6:
		await process_frame
	var view: float = main.ui.get_viewport_rect().size.y
	var bottom := 0.0
	var spill: Array = []
	for b in main.title_screen.find_children("*", "Button", true, false):
		var r: Rect2 = b.get_global_rect()
		bottom = maxf(bottom, r.end.y)
		for l in b.find_children("*", "Label", true, false):
			if l.get_global_rect().end.y > r.end.y - 4.0:
				spill.append(l.text)
		if b.get_child_count() == 0 and b.get_minimum_size().y > r.size.y + 0.5:
			spill.append(b.text)
	# 단추끼리 겹치지 않는가 (구석에 따로 놓은 단추와 가운데 줄)
	var bs: Array = main.title_screen.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
	for i in bs.size():
		for j in range(i + 1, bs.size()):
			if bs[i].get_global_rect().intersects(bs[j].get_global_rect()):
				spill.append("겹침: %s / %s" % [bs[i].text, bs[j].text])
	var ok: bool = spill.is_empty() and (scrolls or bottom <= view)
	print("%s %s: 맨 아래 %d / 화면 %d, 넘친 글 %s" % ["OK  " if ok else "FAIL", name, bottom, view, spill])
	if not ok:
		bad += 1
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("title_%s.png" % name))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1600, 900)
	for i in 5:
		await process_frame
	var main = current_scene
	var data = root.get_node("GameData")
	for lang in ["ko", "en"]:   # 영어는 제목 아래에 부제가 한 줄 더 있다
		I18n.set_lang(lang)
		for era in data.eras:
			if era["status"] != "ready":
				continue
			for m in ["clan", "life", "nation"]:
				main.sel_era = era["id"]
				main.sel_mode = m
				main._show_title()
				await process_frame   # 앞 화면이 지워진 뒤에 센다
				# 인물 규모 줄이 아직 없는 시대도, 인물이 늘어 줄이 생겼을 때처럼 한 줄을 더해 잰다
				var has_row: bool = main.title_screen.find_children("*", "Button", true, false).any(func(b): return b.text.begins_with("인물 핵심"))
				if not has_row:
					var extra = Button.new()
					extra.text = "인물 핵심 (시험용 줄)"
					extra.add_theme_font_size_override("font_size", 14)
					var box: Node = main.title_screen.find_children("*", "GridContainer", true, false)[-1].get_parent()
					box.add_child(extra)
					box.move_child(extra, 5)
				await _look("%s_%s_%s" % [lang, era["id"], m], m == "life")   # 일생 목록은 길어서 굴려 본다
	I18n.set_lang("ko")
	print("TITLE_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
