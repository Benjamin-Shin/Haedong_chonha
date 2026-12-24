class_name BirthDialog
extends RefCounted
## 우리 가문의 출생을 알리는 창. 실제 인물은 역사의 이름을 알리기만 하고, 가상 인물은 이름을 짓게 한다.
## 옛 시대(main.gd)와 현대(corp_screen.gd)가 함께 쓴다.

const ROW_H := 150.0


## rows: {who 부모 이름, line 한 줄 설명, portrait 그림 길, name 지금 이름, note 덧붙일 말,
##   parts 가상 인물이면 Naming.parts, suggest 다른 이름을 내는 Callable, taken 이미 있는 이름인지 보는 Callable}
## 아이마다 온전한 이름을 돌려준다. 어떻게 닫든 칸에 적힌 이름을 쓰고, 비었으면 추천한 이름을 쓴다.
static func ask(host: Node, date: String, rows: Array, art: String = "birth") -> Array:
	var out: Array = rows.map(func(r): return r["name"])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var pic := Art.event(art)
	if pic != null:
		var ban := TextureRect.new()
		ban.texture = pic
		ban.custom_minimum_size = Vector2(700, 280)
		ban.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ban.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		box.add_child(ban)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	var edits: Array = []
	for i in rows.size():
		list.add_child(_row(rows[i], out, i, edits))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(700, mini(rows.size(), 2 if pic != null else 3) * (ROW_H + 10.0) - 10.0)
	scroll.add_child(list)
	box.add_child(scroll)
	Sfx.play("birth")
	var title: String = "%s의 %s" % [rows[0]["who"], "새 아이"] if rows.size() == 1 else "가문에 태어난 아이 %d명" % rows.size()
	var d: AcceptDialog = host._dialog("%s · %s" % [date, title], box, "이 이름으로 한다" if not edits.is_empty() else "닫기")
	for j in edits.size():
		# Enter: 다음 아이의 칸으로, 마지막이면 창을 닫는다
		if j < edits.size() - 1:
			edits[j].text_submitted.connect(func(_t): _focus(edits[j + 1]))
		else:
			d.register_text_enter(edits[j])
	if not edits.is_empty():
		_focus(edits[0])
	await d.visibility_changed
	for e in edits:
		e.apply_ime()   # 아직 조합 중인 한글
	await host.get_tree().process_frame
	d.queue_free()
	await host.get_tree().process_frame   # 닫힌 창이 자리를 비운 뒤에 다음 창을 띄운다
	return out


static func _focus(e: LineEdit) -> void:
	e.grab_focus()
	e.edit()
	e.select_all()


static func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = Josa.fix(t)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func _row(r: Dictionary, out: Array, i: int, edits: Array) -> Control:
	var pp := PanelContainer.new()
	pp.custom_minimum_size = Vector2(0, ROW_H)
	pp.add_theme_stylebox_override("panel", UITheme.box(UITheme.LACQUER_HI, UITheme.LINE, 1, 4, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	pp.add_child(row)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var pic := PortraitFrame.new(r["portrait"], Vector2(76, 95), UITheme.LINE)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pic)
	var nm := _label(r["who"], 14, UITheme.MUTE)
	nm.custom_minimum_size = Vector2(104, 0)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(nm)
	row.add_child(col)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	row.add_child(v)
	v.add_child(_label(r["line"], 17, Color("f1e8d8")))
	if not r.has("parts"):
		v.add_child(_label(r["name"], 24, UITheme.GOLD))
		v.add_child(_label(r["note"], 14, UITheme.MUTE))
		return pp
	var p: Dictionary = r["parts"]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	if p["pre"] != "":
		h.add_child(_fixed(p["pre"]))
	var e := LineEdit.new()
	e.text = p["given"]
	e.max_length = p["max"] + p["pre"].strip_edges().length()   # 성씨까지 쳐도 이름이 잘리지 않게. 성씨는 clean이 뗀다
	e.custom_minimum_size = Vector2(170, 40)
	e.add_theme_font_size_override("font_size", 20)
	h.add_child(e)
	edits.append(e)
	if p["post"] != "":
		h.add_child(_fixed(p["post"]))
	var again := Button.new()
	again.text = "다른 이름"
	again.tooltip_text = "이름을 새로 추천받는다"
	h.add_child(again)
	var hint := _label("", 14, UITheme.MUTE)
	v.add_child(hint)
	var spare := [r["name"]]   # 칸이 비었을 때 쓸, 마지막으로 추천한 이름
	var upd := func(_t = ""):
		var full := Naming.full(e.text, p)
		out[i] = full if full != "" else spare[0]
		if full == "":
			hint.text = "비워 두면 추천한 이름 %s(으)로 합니다." % spare[0]
		elif r["taken"].call(full) or out.count(full) > 1:
			hint.text = "%s · 같은 이름을 가진 사람이 이미 있습니다. 그래도 쓸 수 있습니다." % full
		else:
			hint.text = "%s · %s" % [full, r["note"]]
		hint.text = Offices.josa(hint.text)
	e.text_changed.connect(upd)
	again.pressed.connect(func():
		spare[0] = r["suggest"].call()
		e.text = Naming.parts(spare[0], p["pre"], p["style"])["given"]
		upd.call())
	upd.call()
	return pp


static func _fixed(t: String) -> Label:
	var l := _label(t.strip_edges(), 22, UITheme.GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l
