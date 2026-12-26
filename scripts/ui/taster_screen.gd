class_name TasterScreen
extends RefCounted
## 웹 맛보기판의 시작 화면과 끝난 뒤의 창 (docs/taster.md). host는 main.gd. 판의 진행은 도전 모드(trial_window.gd)를 그대로 쓴다.


## 제목 아래에 놓는 칸들: 소개, 시작, 이어하기, 옵션
static func menu(host: Node, box: VBoxContainer) -> void:
	var d := Taster.trial()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.06, 0.045, 0.86), UITheme.LINE, 1, 4, 18))
	var text: RichTextLabel = host._text("[font_size=22][color=#f6e7c4]%s[/color][/font_size]\n[color=#b9aa92]%s · 웹 맛보기판[/color]\n\n%s\n\n[color=#e8b64a]목표[/color]  %s\n\n[color=#b9aa92]컴퓨터의 크롬이나 엣지에서 마우스로 하는 것이 좋습니다. %s[/color]" % [d["name"], d["who"], d["desc"], d["goal_t"], _save_note()])
	text.custom_minimum_size = Vector2(520, 0)
	card.add_child(text)
	box.add_child(card)
	var kept := TrialWindow.saved()
	if kept.get("id", "") == Taster.ID and kept["on"]:
		var go := _button("이어하기 · %d년" % kept["y"], "save")
		go.name = "resume"
		go.pressed.connect(func(): TrialWindow.resume(host, kept))
		UITheme.accent(go)
		box.add_child(go)
	var b := _button("처음부터 시작" if box.has_node("resume") else "시작하기", "attack")
	b.name = "start"
	if not box.has_node("resume"):
		UITheme.accent(b)
	b.pressed.connect(func():
		b.disabled = true
		TrialWindow.start(host, Taster.ID))
	box.add_child(b)
	var opt := _button("옵션 · 전체 화면과 소리", "sound")
	opt.pressed.connect(func(): host._show_options([]))
	box.add_child(opt)


static func _button(text: String, icon: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	Art.set_icon(b, icon)
	return b


## 판이 끝난 뒤. 다시 하려면 판의 id, 아니면 "title"을 돌려준다
static func ask(host: Node, title: String, text: String) -> String:
	text += "\n\n[color=#b9aa92]맛보기는 여기까지입니다. 본편은 551년의 사국시대에서 2100년의 미래까지 이어지고, 나라 말고도 가문이나 실존 인물 한 사람으로 시작할 수 있습니다.[/color]"
	while true:
		match await host._choose(title, text, ["처음부터 다시 한다", "시작 화면으로", "해동천하 소개 페이지 열기"]):
			0:
				return Taster.ID
			2:
				OS.shell_open(Taster.HOME)
			_:
				return "title"
	return "title"


## 게임을 가두어 띄우는 사이트에서는 브라우저가 저장소를 막는다. 그때는 저장된다고 말하지 않는다
static func _save_note() -> String:
	if OS.is_userfs_persistent():
		return "하던 판은 이 브라우저에 저절로 저장됩니다."
	return "여기서는 저장되지 않아, 새로 고치거나 창을 닫으면 하던 판이 사라집니다."
