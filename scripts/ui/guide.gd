class_name Guide
extends Control
## 게임 안내: 지도 왼쪽 위의 길잡이(첫 몇 턴을 한 걸음씩 이끈다)와 언제든 여는 도움말 창.
## 글은 시대 팩의 guide.json {steps, tips, topics}에 있다. 시대마다 다른 조건과 값은 이 클래스를 이어받아 채운다 (현대·미래 corp_guide.gd, 옛 시대 era_guide.gd).
##   steps  차례로 보여 주는 걸음. step_done()이 참이 되면 다음으로 넘어간다
##   tips   걸음을 마친 뒤, tip_ready()가 처음 참이 될 때 한 번씩 보여 준다
##   topics 도움말 창의 항목

const WIDTH := 372.0

var host: Node                    # main.gd: 창과 글자 모양을 빌려 쓴다
var steps: Array = []
var tips: Array = []
var topics: Array = []
var state: Dictionary = {}        # {step, seen, off}. 저장은 부르는 쪽이 한다
var panel: PanelContainer
var head_l: Label
var title_l: Label
var body: RichTextLabel
var next_btn: Button
var tip := ""                     # 지금 보여 주는 귀띔 id
var help_open := false


func _init(h: Node, file: String, st: Dictionary) -> void:
	host = h
	state = st
	for k in {"step": 0, "seen": {}, "off": false}:
		if not state.has(k):
			state[k] = {"step": 0, "seen": {}, "off": false}[k]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	steps = d["steps"]
	tips = d["tips"]
	topics = d["topics"]


# ── 시대마다 채우는 것 ──
## 이 걸음을 마쳤는가. "다음" 단추로 넘기는 걸음은 늘 false
func step_done(_id: String) -> bool:
	return false

## 읽고 "다음"을 누르는 걸음인가
func step_read(_id: String) -> bool:
	return true

func tip_ready(_id: String) -> bool:
	return false

## 걸음을 밟는 동안에도 먼저 보여 줄 급한 귀띔
func tip_urgent(_id: String) -> bool:
	return false

## 테두리로 가리킬 곳 (화면 좌표의 Rect2 배열)
func marks(_id: String) -> Array:
	return []

## spots에서 살아 있는 단추를 꺼낸다. 화면을 새로 그리면서 지운 단추면 null.
## 지워진 것을 타입 있는 변수에 바로 넣으면 그 자리에서 오류로 멈추므로, 먼저 확인한다.
static func alive(spots: Dictionary, k: String) -> Control:
	var w = spots.get(k)
	return w if is_instance_valid(w) else null

## 글 속의 {이름}에 넣을 값
func values() -> Dictionary:
	return {}


# ── 화면 ──
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.position = Vector2(16, 74)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	host._keep_wheel(panel)
	var sb := UITheme.box(Color(0.09, 0.07, 0.05, 0.95), UITheme.GOLD.darkened(0.25), 1, 4, 14)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 8
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	panel.add_child(v)
	head_l = Label.new()
	head_l.add_theme_font_size_override("font_size", 13)
	head_l.add_theme_color_override("font_color", UITheme.MUTE)
	v.add_child(head_l)
	title_l = Label.new()
	title_l.add_theme_font_override("font", host.serif)
	title_l.add_theme_font_size_override("font_size", 21)
	title_l.add_theme_color_override("font_color", UITheme.GOLD)
	v.add_child(title_l)
	body = host._text("")
	body.custom_minimum_size = Vector2(WIDTH - 30, 0)
	body.add_theme_font_size_override("normal_font_size", 15)
	v.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	next_btn = _button("다음", _on_next)
	UITheme.accent(next_btn)
	row.add_child(next_btn)
	row.add_child(_button("도움말", open_help))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(_button("길잡이 끄기", _on_off))
	update()


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(76, 34)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b


func _find(list: Array, id: String) -> Dictionary:
	for x in list:
		if x["id"] == id:
			return x
	return {}


## 지금 보여 줄 것 {id, title, text}. 없으면 {}
func current() -> Dictionary:
	if state["off"]:
		return {}
	if tip != "":
		return _find(tips, tip)
	return steps[state["step"]] if state["step"] < steps.size() else {}


## 놀이의 상태가 바뀔 때마다 부른다.
func update() -> void:
	while state["step"] < steps.size() and step_done(steps[state["step"]]["id"]):
		state["step"] += 1
	if tip != "" and not tip_ready(tip):
		tip = ""   # 까닭이 사라진 귀띔은 거둔다
	if tip == "" or not tip_urgent(tip):
		for x in tips:
			var id: String = x["id"]
			if not state["seen"].has(id) and (tip_urgent(id) or tip == "" and state["step"] >= steps.size()) and tip_ready(id):
				tip = id
				break
	var cur := current()
	panel.visible = not cur.is_empty()
	if not cur.is_empty():
		head_l.text = "귀띔" if tip != "" else "길잡이 %d / %d" % [state["step"] + 1, steps.size()]
		title_l.text = cur["title"]
		body.text = fill(cur["text"])
		next_btn.visible = tip != "" or step_read(cur["id"])
		next_btn.text = "알겠습니다" if tip != "" or state["step"] == steps.size() - 1 else "다음"
		panel.reset_size()


func fill(t: String) -> String:
	# 다른 말은 태그를 바꾸기 전의 글로 찾는다 (번역 목록의 원문이 guide.json과 같도록)
	var raw := t.format(values())
	var other := I18n.t(raw)
	if other != raw:
		return other.replace("[b]", "[color=#e8b64a]").replace("[/b]", "[/color]")
	# 굵은 글꼴(고운바탕)은 본문 사이에서 오히려 옅어 보여서 [b]를 금빛으로 바꾼다
	return Corp.josa(raw.replace("[/b]을(를)", "을(를)[/b]")).replace("[b]", "[color=#e8b64a]").replace("[/b]", "[/color]")


func _on_next() -> void:
	if tip != "":
		state["seen"][tip] = true
		tip = ""
	else:
		state["step"] += 1
	Sfx.play("city")
	update()


func _on_off() -> void:
	state["off"] = true
	update()


## 옵션 창에 넣을 "길잡이 보기" 칸
func option_row() -> CheckBox:
	var cb := CheckBox.new()
	var write := func(on: bool): cb.text = "길잡이 보기" + (" · 켬" if on else " · 끔")
	cb.button_pressed = not state["off"]
	write.call(cb.button_pressed)
	cb.tooltip_text = "할 일을 알려 주는 지도 왼쪽 위의 창"
	cb.toggled.connect(func(on):
		write.call(on)
		state["off"] = not on
		update())
	return cb


func restart() -> void:
	state["step"] = 0
	state["seen"].clear()
	state["off"] = false
	tip = ""
	update()


func _process(_delta: float) -> void:
	queue_redraw()


## 지금 눌러야 할 곳에 금빛 테두리를 두른다.
func _draw() -> void:
	var cur := current()
	if cur.is_empty():
		return
	var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
	for r in marks(cur["id"]):
		draw_rect(r.grow(3.0 + k * 3.0), Color(UITheme.GOLD, 0.55 + 0.45 * k), false, 3.0)


# ── 도움말 창 ──
func open_help(topic: String = "") -> void:
	if help_open:
		return
	help_open = true
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	# 항목이 늘어 화면보다 길어지면 목록만 굴린다
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	h.add_child(scroll)
	var text: RichTextLabel = host._text("")
	text.fit_content = false
	text.custom_minimum_size = Vector2(620, 500)
	h.add_child(text)
	var group := ButtonGroup.new()
	for x in topics:
		var b := _button(x["title"], func(): _show_topic(text, x))
		b.custom_minimum_size = Vector2(160, 36)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = x["id"] == topic or topic == "" and x == topics[0]
		if b.button_pressed:
			_show_topic(text, x)
		list.add_child(b)
	scroll.custom_minimum_size.y = minf(700, list.get_combined_minimum_size().y)
	var d: AcceptDialog = host._dialog("도움말", h, "닫기")
	d.add_button("길잡이 처음부터 다시 보기", false, "restart")
	d.custom_action.connect(func(_a):
		restart()
		d.hide())
	await host._wait(d)
	help_open = false


func _show_topic(text: RichTextLabel, x: Dictionary) -> void:
	text.text = "[font_size=22][color=#e8b64a]%s[/color][/font_size]\n\n%s" % [x["title"], fill(x["text"])]
	text.scroll_to_line(0)
