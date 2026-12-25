extends RefCounted
## 엔딩 창: 결말의 그림과 글, 이 판의 기록, 판도(순위)의 흐름, 시대마다 지나온 길.
## 보여 줄 것은 Epilogue.build()가 만든다. 나라, 가문, 기업의 엔딩이 모두 이 창을 쓴다.

const HistoryWindow = preload("res://scripts/ui/history_window.gd")
const W := 860.0
const COLORS := {"fork": "f0a48f", "fiction": "f0a48f", "turn": "e8b64a", "lost": "a9b8c8"}


## host는 main.gd. 닫을 때까지 기다린다.
static func show(host: Node, e: Dictionary, ok_text: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	for k in e["art"]:
		var tex: Texture2D = Art.event(k)
		if tex != null:
			var pic := TextureRect.new()
			pic.texture = tex
			pic.custom_minimum_size = Vector2(W, 330)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			box.add_child(pic)
			break
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(W, 370)
	box.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	scroll.add_child(v)

	var title := Label.new()
	title.text = e["title"]
	title.add_theme_font_override("font", host.serif)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", UITheme.GOLD if e["win"] else UITheme.INK)
	v.add_child(title)
	var head := _rich(host, e["text"] + ("\n[color=#b9aa92]%s[/color]" % e["real"] if e["real"] != "" else ""))
	head.add_theme_font_size_override("normal_font_size", 18)
	v.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	for f in e["facts"]:
		var l := Label.new()
		l.text = f[0]
		l.add_theme_color_override("font_color", UITheme.MUTE)
		l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		grid.add_child(l)
		var r := Label.new()
		r.text = f[1]
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(r)
	v.add_child(grid)

	if not e.get("feats", []).is_empty():
		v.add_child(host._section("이 판에서 얻은 업적"))
		v.add_child(_rich(host, "\n".join(e["feats"].map(func(n): return "[color=#e8b64a]◆[/color] %s" % I18n.t(n)))))
	if not e["chart"].is_empty():
		v.add_child(host._section(e["chart"]["title"]))
		v.add_child(Chart.new(e["chart"]))

	var d: AcceptDialog = host._dialog("엔딩" if e["kind"] in ["fall", "line", "bankrupt", "mars", "union"] else "결산", box, ok_text)
	if not e["chapters"].is_empty():
		var top := HBoxContainer.new()
		var sec: Control = host._section("지나온 길")
		sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(sec)
		v.add_child(top)
		var road := _rich(host, _road(e, false))
		v.add_child(road)
		road.meta_clicked.connect(func(meta): HistoryWindow.open(host, d, str(meta).get_slice("|", 0), str(meta).get_slice("|", 1)))
		# 큰일만 골라 보여 주었으면 연표 전체로 바꿔 볼 수 있다
		if e["chapters"].any(func(ch): return ch["best"].size() < ch["all"].size()):
			var b := Button.new()
			b.toggle_mode = true
			b.text = "연표 모두 보기"
			b.add_theme_font_size_override("font_size", 14)
			b.toggled.connect(func(on):
				b.text = "큰일만 보기" if on else "연표 모두 보기"
				road.text = _road(e, on))
			top.add_child(b)
	await host._wait(d)


static func _rich(host: Node, t: String) -> RichTextLabel:
	var r: RichTextLabel = host._text(t)
	r.custom_minimum_size = Vector2(W - 34, 0)
	r.add_theme_constant_override("line_separation", 4)
	r.mouse_filter = Control.MOUSE_FILTER_PASS   # 글 위에서도 바퀴로 창을 굴린다
	return r


static func _road(e: Dictionary, all: bool) -> String:
	var t := "[color=#b9aa92]%s[/color]\n" % e["note"]
	for ch in e["chapters"]:
		if e["chapters"].size() > 1:
			t += "\n[color=#f6e7c4][b]%s[/b][/color]  [color=#b9aa92]%s[/color]\n" % [ch["name"], ch["years"]]
		var rows: Array = ch["all"] if all else ch["best"]
		for i in rows.size():
			var c: Dictionary = rows[i]
			var link := ""
			var bg: String = c.get("bg", "")
			if GameData.backgrounds.has(bg) and (i == rows.size() - 1 or rows[i + 1].get("bg", "") != bg):
				link = "  [url=%s|%s][color=#9fc5d8]역사 배경[/color][/url]" % [bg, "none" if Epilogue.differs(c) else ""]
			t += "[color=#b9aa92]%s[/color]  %s[color=#%s]%s[/color]%s\n" % [c["d"], "[color=#e8b64a]◆[/color] " if c.get("pick", false) else "",
				COLORS.get(c.get("k", ""), "f1e8d8"), Offices.josa(c["t"]), link]
	return t.strip_edges(false, true)


## 해마다의 값을 선으로 그린다. 우리 것은 밝은 색으로 굵게 칠하고, 이름은 위쪽에 적는다.
class Chart extends Control:
	const L := 48.0
	const TOP := 30.0
	const BOTTOM := 24.0
	var c: Dictionary
	var lo := 0.0
	var hi := 1.0

	func _init(chart: Dictionary) -> void:
		c = chart
		custom_minimum_size = Vector2(W - 34, 210)
		mouse_filter = Control.MOUSE_FILTER_PASS
		for l in c["lines"]:
			for p in l["pts"]:
				hi = maxf(hi, p[1])
		if c.get("flip", false):
			lo = 1.0
			hi = maxf(hi, 3.0)
		else:
			hi = minf(100.0, ceilf(hi / 20.0) * 20.0)

	func _at(y: float, v: float) -> Vector2:
		var k := (v - lo) / (hi - lo)
		if not c.get("flip", false):
			k = 1.0 - k
		return Vector2(L + (size.x - L - 12.0) * (y - c["from"]) / maxf(1.0, c["to"] - c["from"]), TOP + (size.y - TOP - BOTTOM) * k)

	func _draw() -> void:
		var font := get_theme_font("font", "Label")
		var x := L
		for l in c["lines"]:
			var col := Color(l["color"]) if l.get("me", false) else Color(l["color"]).lightened(0.2)
			draw_rect(Rect2(x, 8, 12, 12), col)
			draw_string(font, Vector2(x + 17, 19), I18n.t(l["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UITheme.INK)
			x += 40.0 + font.get_string_size(I18n.t(l["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(x, 19), I18n.t(c["note"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.MUTE)
		for v in ([lo, roundf((lo + hi) / 2.0), hi]):
			var p := _at(c["from"], v)
			draw_line(p, Vector2(size.x - 12.0, p.y), Color(UITheme.LINE, 0.5), 1.0)
			draw_string(font, Vector2(0, p.y + 5), I18n.t("%d%s" % [v, c["unit"]]), HORIZONTAL_ALIGNMENT_RIGHT, L - 8, 13, UITheme.MUTE)
		var span: int = c["to"] - c["from"]
		var step := 10
		for s in [5, 10, 20, 50, 100, 200, 500]:
			step = s
			if span / s <= 8:
				break
		for y in range(ceili(float(c["from"]) / step) * step, c["to"] + 1, step):
			var p := _at(y, lo if not c.get("flip", false) else hi)
			draw_string(font, Vector2(p.x - 24, size.y - 6), str(y), HORIZONTAL_ALIGNMENT_CENTER, 48, 13, UITheme.MUTE)
		for l in c["lines"]:
			_line(l)

	func _line(l: Dictionary) -> void:
		var pts := PackedVector2Array()
		var prev := 0.0
		for i in l["pts"].size():
			var p: Array = l["pts"][i]
			if i > 0:
				pts.append(_at(p[0], prev))   # 바뀐 해까지는 그대로였다
			pts.append(_at(p[0], p[1]))
			prev = p[1]
		pts.append(_at(c["to"], prev))
		var col := Color(l["color"])
		if not l.get("me", false):
			draw_polyline(pts, Color(col.lightened(0.2), 0.8), 1.5, true)
			return
		var base := _at(c["from"], lo).y if not c.get("flip", false) else _at(c["from"], hi).y
		for i in pts.size() - 1:
			if pts[i + 1].x > pts[i].x:
				draw_rect(Rect2(pts[i].x, pts[i].y, pts[i + 1].x - pts[i].x, base - pts[i].y), Color(col, 0.2))
		draw_polyline(pts, col, 3.0, true)
