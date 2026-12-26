class_name GameMenu
extends RefCounted
## ESC 메뉴: 저장, 옵션, 업적, 초기 화면으로, 바탕화면으로. 옛 시대(main.gd), 현대(corp_screen.gd), 싸움(skirmish_scene.gd)이 함께 쓴다.
## 창은 host(main.gd)의 것을 빌린다. 떠 있는 창이나 하던 일의 취소가 먼저이고, 메뉴는 아무것도 없을 때만 연다.

const TIP := "저장, 옵션, 업적, 초기 화면, 바탕화면 (ESC)"

## 게임을 끈다. 시험에서 바꿔 끼운다
static var quit: Callable = func(): Engine.get_main_loop().quit()


## 다른 창이 떠 있지 않은가
static func can_open(host: Node) -> bool:
	return not host.ui.get_children().any(func(w): return w is Window and w.visible)


## 메뉴를 열고 닫힐 때까지 기다린다. 초기 화면으로 나가야 하면 true.
## save는 저장하고 성공했는지 돌려준다. 비어 있으면(싸우는 중) 저장과 초기 화면을 막는다.
## rows는 옵션 창에 소리와 함께 넣을 설정 칸들을 만들어 돌려준다.
static func open(host: Node, save: Callable, rows: Callable) -> bool:
	var saved := [false]     # 창이 떠 있는 동안은 놀이가 멈추므로, 한 번 저장했으면 나갈 때 다시 묻지 않는다
	while true:
		match await _menu(host, save, saved):
			"options":
				await host._show_options(rows.call())
			"feats":
				await FeatsWindow.open(host)
			"title":
				if saved[0] or await _leave_ok(host, "초기 화면으로", save):
					return true
			"quit":
				if saved[0] or await _leave_ok(host, "바탕화면으로", save):
					quit.call()
					return false
			_:
				return false
	return false


static func _menu(host: Node, save: Callable, saved: Array) -> String:
	var fight := not save.is_valid()
	var picked := [""]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var note := Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", UITheme.MUTE)
	note.text = "싸우는 중에는 저장할 수 없습니다" if fight else ("저장했습니다" if saved[0] else "계절을 넘길 때마다 저절로 저장됩니다")
	for x in [["save", "저장"], ["options", "옵션"], ["feats", "업적"], ["title", "초기 화면으로"], ["quit", "바탕화면으로"]]:
		var id: String = x[0]
		if Taster.on() and id in ["feats", "quit"]:
			continue     # 브라우저에는 바탕화면이 없고, 업적은 본편의 것이다
		var b := Button.new()
		b.name = id
		b.text = x[1]
		b.custom_minimum_size = Vector2(300, 46)
		b.disabled = fight and id in ["save", "title"]
		b.pressed.connect(func():
			if id == "save":
				saved[0] = save.call()
				note.text = "저장했습니다" if saved[0] else "저장하지 못했습니다"
				note.add_theme_color_override("font_color", UITheme.GOLD if saved[0] else Color("f0a48f"))
				return
			picked[0] = id
			b.get_window().hide())
		box.add_child(b)
	box.add_child(note)
	var d: AcceptDialog = host._dialog("메뉴", box, "게임으로 돌아가기")
	d.min_size = Vector2i(360, 0)
	d.reset_size()
	d.move_to_center()
	await host._wait(d)
	return picked[0]


## 저장하지 않은 채 나가려 할 때 묻는다. 나가도 되면 true.
static func _leave_ok(host: Node, title: String, save: Callable) -> bool:
	if not save.is_valid():
		return await host._choose(title, "싸우는 중에는 저장할 수 없습니다. 지금 끄면 마지막으로 저장한 뒤의 일은 사라집니다.", ["저장하지 않고 나간다", "취소"]) == 0
	match await host._choose(title, "지금까지 한 일을 저장할까요?", ["저장하고 나간다", "저장하지 않고 나간다", "취소"]):
		0:
			if save.call():
				return true
			await host._message(title, "저장하지 못해서 나가지 않았습니다.")
		1:
			return true
	return false
