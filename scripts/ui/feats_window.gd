class_name FeatsWindow
extends RefCounted
## 업적 창과, 업적을 얻었을 때 화면 아래에 뜨는 한 줄. 목록과 판정은 scripts/core/feats.gd, 설명은 docs/achievements.md.

const MANY := 4      # 한꺼번에 띄우는 줄 수. 넘치면 몇 개인지만 적는다
const STAY := 6.0    # 한 줄이 떠 있는 시간(초). 창이 떠 있는 동안은 세지 않는다


## 업적 창. 시작 화면과 ESC 메뉴에서 연다. host는 main.gd.
static func open(host: Node) -> void:
	var got := Feats.got()
	var pages: Array = [[Feats.COMMON, "모든 시대"]]
	for e in GameData.eras:
		if not Feats.of_era(e["id"]).is_empty():
			pages.append([e["id"], e["name"]])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(230, 500)
	row.add_child(list)
	for p in pages:
		var ds := Feats.of_era(p[0])
		list.add_item("%s  %d/%d" % [p[1], ds.filter(func(d): return got.has(d["id"])).size(), ds.size()])
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var sum := Label.new()
	sum.text = "얻은 업적 %d / %d" % [Feats.list().filter(func(d): return got.has(d["id"])).size(), Feats.list().size()]
	sum.add_theme_color_override("font_color", UITheme.GOLD)
	right.add_child(sum)
	var body: RichTextLabel = host._text("")
	body.fit_content = false
	body.custom_minimum_size = Vector2(600, 430)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("line_separation", 4)
	right.add_child(body)
	var hint: Label = host._hint("기록으로만 남고 놀이를 유리하게 하지 않습니다. 창작마당의 이야기를 켠 판에서는 얻지 못합니다.")
	hint.custom_minimum_size = Vector2(600, 0)   # 폭이 없으면 한 글자씩 꺾여 창이 길어진다
	right.add_child(hint)
	var show := func(i: int):
		body.text = page(pages[i][0])
		body.scroll_to_line(0)
	list.item_selected.connect(show)
	# 지금 시대를 먼저 펼친다
	var at := 0
	for i in pages.size():
		if pages[i][0] == GameData.era_id:
			at = i
	list.select(at)
	show.call(at)
	Sfx.play("page")
	await host._wait(host._dialog("업적", row, "닫기"))


## 시대 하나의 업적을 BBCode로 적는다.
static func page(era: String) -> String:
	var got := Feats.got()
	var t := ""
	# 이름과 설명은 여기서 하나씩 옮긴다. 줄째로 맡기면 "한강의 백제"를 "%s의 %s"로 잘못 읽는다
	for d in Feats.of_era(era):
		var g: Dictionary = got.get(d["id"], {})
		if not g.is_empty():
			t += "[color=#e8b64a]◆[/color] [color=#e8b64a]%s[/color]\n[color=#f1e8d8]%s[/color]\n[color=#9fd08a]%s[/color]\n\n" % [I18n.t(d["name"]), I18n.t(d["desc"]), I18n.t(when(g))]
		else:
			var hide: bool = d.get("hidden", false)
			t += "[color=#b9aa92]◇[/color] [color=#b9aa92]%s[/color]\n[color=#8f8370]%s[/color]\n\n" % [I18n.t("숨은 업적" if hide else d["name"]), I18n.t("이루면 내용이 보입니다." if hide else d["desc"])]
	return t.strip_edges(false, true)


## 얻은 해, 그때의 주인공, 난이도
static func when(g: Dictionary) -> String:
	var lv := int(g["lv"])
	if lv < 0:
		return "%d년 · %s" % [int(g["y"]), g["who"]]
	return "%d년 · %s · 난이도 %s" % [int(g["y"]), g["who"], Difficulty.levels()[lv]["name"]]


## 새로 얻은 업적을 화면 아래에 한 줄씩 띄운다. 놀이를 멈추지 않는다.
static func tell(host: Node) -> void:
	if Feats.news.is_empty():
		return
	var fresh: Array = Feats.news.duplicate()
	Feats.news.clear()
	var old: Node = host.ui.get_node_or_null("FeatNotes")
	if old != null:
		old.free()
	var box := Notes.new(host)
	host.ui.add_child(box)
	for n in fresh.slice(0, MANY):
		var d := Feats.def(n["id"])
		box.line(I18n.t(("더 어려운 난이도로 다시 얻은 업적 「%s」" if n["up"] else "업적 「%s」") % d["name"]), d["desc"])
	if fresh.size() > MANY:
		box.line("그 밖의 업적 %d개" % (fresh.size() - MANY), "")
	Sfx.play("stamp")


class Notes extends VBoxContainer:
	var host: Node
	var left := STAY

	func _init(h: Node) -> void:
		host = h
		name = "FeatNotes"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		alignment = BoxContainer.ALIGNMENT_END
		set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		grow_horizontal = Control.GROW_DIRECTION_BOTH
		grow_vertical = Control.GROW_DIRECTION_BEGIN
		offset_left = -260      # 오른쪽 아래의 작은 지도를 피해 왼쪽으로 비킨다
		offset_right = -260
		offset_bottom = -24
		add_theme_constant_override("separation", 4)

	func line(title: String, desc: String) -> void:
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.LACQUER, 0.94), UITheme.GOLD, 1, 4, 8))
		add_child(p)
		var r := HBoxContainer.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_theme_constant_override("separation", 12)
		p.add_child(r)
		for x in [[title, UITheme.GOLD, 17], [desc, UITheme.INK, 14]]:
			if x[0] == "":
				continue
			var l := Label.new()
			l.text = x[0]
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.add_theme_color_override("font_color", x[1])
			l.add_theme_font_size_override("font_size", x[2])
			r.add_child(l)

	func _process(dt: float) -> void:
		if not GameMenu.can_open(host):
			return
		left -= dt
		modulate.a = clampf(left, 0.0, 1.0)
		if left <= 0.0:
			queue_free()
