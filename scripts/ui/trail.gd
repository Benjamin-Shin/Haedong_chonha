extends Node
## 발자취 (자동 로드 `Trail`): 누른 단추와 뜬 창을 로그에 남긴다. 게임이 멈추거나 꺼졌을 때 마지막에 무엇을 했는지 알기 위한 것이다.
## 로그는 user://logs/godot.log. 한 줄마다 바로 파일에 쓰도록 project.godot의 flush_stdout_on_print를 켜 두었다 (docs/windows.md).

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		get_tree().node_added.connect(_on_node)


func _on_node(n: Node) -> void:
	# pressed는 단추가 할 일을 먼저 부르므로, 그 일을 하다 멈춰도 남도록 그보다 앞서는 button_down을 듣는다
	if n is BaseButton:
		n.button_down.connect(func(): _note("단추", n.text if n is Button and n.text != "" else n.tooltip_text))
	elif n is AcceptDialog:
		n.about_to_popup.connect(func(): _note("창", n.title))


func _note(kind: String, what: String) -> void:
	print("%s [%s] %s" % [Time.get_time_string_from_system(), kind, what.replace("\n", " / ")])
