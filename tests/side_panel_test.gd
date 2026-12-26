extends SceneTree
## 현대·미래의 옆 패널 시험: 알림이 한 줄과 두 줄의 경계에 있을 때도 패널의 너비가 흔들리지 않아야 한다.
## 스크롤 막대가 생기면 패널이 넓어지던 때에는 배치가 끝없이 되풀이되어 게임이 멈췄다 (고도가 메시지 큐가 넘쳐 꺼진다).
## 실행: godot --headless --path . --script res://tests/side_panel_test.gd

const NEED := 396.0   # 글이 긴 사업 단추처럼, 막대가 생기면 패널을 밀어내는 내용의 너비

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 900)
	for i in 5:
		await process_frame
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_side_panel_test.save"
	Corp.use_world("", "contemporary")
	var c = Corp.new()
	c.new_game({"name": "시험", "surname": "신", "given": "시험", "origin": Corp.origins()[0]["id"], "city": "seoul"}, 1)
	c.stories.clear()
	c.prompts.clear()
	var s = load("res://scripts/ui/corp_screen.gd").open(current_scene, c)
	for i in 5:
		await process_frame
	var sc: ScrollContainer = s.side.get_parent()
	for ch in s.side.get_children():
		ch.hide()
	var box := Control.new()
	s.side.add_child(box)
	var font: Font = s.notice.get_theme_font("font")
	var fs: int = s.notice.get_theme_font_size("font_size")
	var bad := 0
	var n := 0
	var wide := {}
	# 알림의 너비를 경계 앞뒤로 조금씩 늘리며, 내용의 높이는 두 줄일 때만 넘치는 값과 그 앞뒤로 둔다
	for px in range(int(NEED) - 12, int(NEED) + 24, 3):
		var t := "가나 다라"
		while font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x < px:
			t += "." if t.length() % 9 else " "
		s.notice.text = ""
		box.custom_minimum_size = Vector2(NEED, 10)
		for i in 3:
			await process_frame
		var room: float = sc.size.y
		for less in [-10, 2, 12, 20, 40]:
			box.custom_minimum_size = Vector2(NEED, room - less)
			s.notice.text = t
			for i in 3:
				await process_frame
			n += 1
			wide[sc.size.x] = true
			s.notice.text = ""
			await process_frame
	if wide.size() != 1:
		bad += 1
		print("FAIL 옆 패널의 너비가 흔들린다: ", wide.keys())
	print("옆 패널 %d가지, 실패 %d" % [n, bad])
	quit(1 if bad else 0)
