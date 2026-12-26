class_name GameMenu
extends RefCounted
## ESC 메뉴: 저장, 옵션, 업적, 초기 화면으로, 바탕화면으로. 옛 시대(main.gd), 현대(corp_screen.gd), 싸움(skirmish_scene.gd)이 함께 쓴다.
## 시작 화면의 메뉴(open_title)는 칸이 다르다: 도전, 업적, 창작마당, 옵션, 게임 종료.
## 창은 host(main.gd)의 것을 빌린다. 떠 있는 창이나 하던 일의 취소가 먼저이고, 메뉴는 아무것도 없을 때만 연다.

const ModWindow = preload("res://scripts/ui/mod_window.gd")
const TIP := "저장, 옵션, 업적, 초기 화면, 바탕화면 (ESC)"
const TITLE_TIP := "도전, 업적, 창작마당, 옵션과 언어, 게임 종료 (ESC)"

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


## 시작 화면의 메뉴. 연 창을 닫으면 메뉴로 돌아오고, 도전은 판이 시작될 수 있어 돌아오지 않는다.
static func open_title(host: Node) -> void:
	while true:
		match await _pick(host, [["trials", "도전"], ["feats", "업적"], ["mods", "창작마당"], ["options", "옵션"], ["quit", "게임 종료"]], "닫기"):
			"trials":
				await TrialWindow.open(host)
				return
			"feats":
				await FeatsWindow.open(host)
			"mods":
				await ModWindow.open(host)
				host._show_title(host.title_bg)
			"options":
				await host._show_options([])
			"quit":
				quit.call()     # 놀이를 시작하기 전이라 묻지 않고 끈다
				return
			_:
				return


static func _menu(host: Node, save: Callable, saved: Array) -> String:
	var fight := not save.is_valid()
	var note := Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", UITheme.MUTE)
	note.text = "싸우는 중에는 저장할 수 없습니다" if fight else ("저장했습니다" if saved[0] else "계절을 넘길 때마다 저절로 저장됩니다")
	var on_save := func():
		saved[0] = save.call()
		note.text = "저장했습니다" if saved[0] else "저장하지 못했습니다"
		note.add_theme_color_override("font_color", UITheme.GOLD if saved[0] else Color("f0a48f"))
	return await _pick(host, [["save", "저장", on_save], ["options", "옵션"], ["feats", "업적"], ["title", "초기 화면으로"], ["quit", "바탕화면으로"]],
		"게임으로 돌아가기", note, ["save", "title"] if fight else [])


## 단추를 세로로 늘어놓은 메뉴 창. 누른 칸의 아이디, 그냥 닫으면 "". 칸은 [아이디, 글, (창을 닫지 않고 할 일)].
static func _pick(host: Node, items: Array, back: String, note: Label = null, off: Array = []) -> String:
	var picked := [""]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	for x in items:
		var b := Button.new()
		b.name = x[0]
		b.text = x[1]
		b.custom_minimum_size = Vector2(300, 46)
		b.disabled = x[0] in off
		if x.size() > 2:
			b.pressed.connect(x[2])
		else:
			b.pressed.connect(func():
				picked[0] = x[0]
				b.get_window().hide())
		box.add_child(b)
	if note != null:
		box.add_child(note)
	var d: AcceptDialog = host._dialog("메뉴", box, back)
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
