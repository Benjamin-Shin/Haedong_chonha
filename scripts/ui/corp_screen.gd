class_name CorpScreen
extends Control
## 현대와 미래 기업 가문의 화면. 규칙은 scripts/core/corp.gd, 창과 글자 모양은 main.gd(host)의 것을 빌려 쓴다.

const PANEL_W := 420
const HistoryWindow := preload("res://scripts/ui/history_window.gd")
const EndingWindow := preload("res://scripts/ui/ending_window.gd")
const MapScript := preload("res://scripts/ui/corp_map.gd")

var host: Node                   # main.gd
var c: Corp
var map: Node2D
var selected := ""
var busy := false
var name_l: Label
var date_l: Label
var chips: HBoxContainer
var side: VBoxContainer
var notice: Label
var log_box: RichTextLabel
var end_btn: Button
var year_btn: Button
var guide: CorpGuide
var strip: TrialWindow.Strip     # 도전 모드의 진행 줄
var spots: Dictionary = {}       # 길잡이가 가리킬 단추와 칸 {이름: Control}

const LOAD_HIGH := 0.9           # 가동이 이 위면 물건이 모자란다
const LOAD_LOW := 0.7            # 이 아래면 설비가 논다
const STAT_TIP := "경영: 맡은 사업의 이익률\n추진: 공장 짓는 값을 깎는다\n안목: 품질과 외국 기술\n협상: 인수, 뒷길 인가, 영향력\n인망: 노사와 광고 효과"


# ───────────── 시작 화면에서 부르는 것 ─────────────
## 고른 시대가 현대인지 미래인지 (Corp.stage 값). 시대 팩의 이름과 같다
static func era_of(h: Node) -> String:
	return "future" if h.sel_era == "future" else "contemporary"

## 창업주 출신 카드 네 장과 이어하기 단추
static func title_cards(h: Node, grid: GridContainer) -> void:
	for o in (Future.data()["origins"] if era_of(h) == "future" else Corp.origins()):
		var b := Button.new()
		b.text = "%s\n%s" % [o["name"], o["desc"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(520, 66)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): CorpScreen.found(h, o))
		grid.add_child(b)
	var info := Corp.saved_info()
	if not info.is_empty():
		var lb := Button.new()
		lb.text = ("끝난 기업의 결말 보기 · %s, %s" if info["over"] else "저장된 기업 이어하기 · %s, %s") % [info["name"], info["when"]]
		Art.set_icon(lb, "save")
		lb.custom_minimum_size = Vector2(0, 44)
		lb.pressed.connect(func():
			Corp.use_world(info["variant"], info["stage"])
			var g := Corp.new()
			if g.load_game():
				CorpScreen.open(h, g)
			else:
				Corp.use_world("", era_of(h))
				h._message("이어하기", "저장된 기업을 읽지 못했습니다."))
		grid.add_child(lb)


## 근대에서 현대로 넘어가기: 세계와 가문을 안고 출신을 고른 뒤 창업한다. 그만두면 false (근대의 판은 저장에서 되살린다)
static func inherit(h: Node) -> bool:
	var past := Legacy.of(Game)
	var orgs := Corp.origins()
	var i: int = await h._choose("현대로 · 1953년", Legacy.describe(past) + "\n\n창업주는 어떤 일을 하던 사람입니까?", orgs.map(func(o): return "%s · %s" % [o["name"], o["desc"]]) + ["그만둔다"])
	if i < 0 or i >= orgs.size():
		return false
	Game.save_game()
	var kept: String = Game.save_path()
	h.sel_era = "contemporary"
	if await found(h, orgs[i], past):
		return true
	h.sel_era = Game.era_id
	Game.load_game(kept)
	return false


## 창업하기: 회사 이름, 창업주, 도시. past는 근대에서 이어 온 유산(Legacy.of). 문을 열었으면 true
static func found(h: Node, o: Dictionary, past: Dictionary = {}) -> bool:
	if not past.is_empty():
		GameData.variant = past["variant"]
	elif not await h._pick_options():
		return false
	var era := era_of(h)
	var future := era == "future"
	Corp.use_world(GameData.variant, era)
	var g := Corp.new()
	if future:
		g.stage = "future"
		g.start_year = Corp.FUTURE_YEAR
	var box := GridContainer.new()
	box.columns = 2
	box.add_theme_constant_override("h_separation", 16)
	box.add_theme_constant_override("v_separation", 10)
	var row := func(label: String, w: Control):
		var l := Label.new()
		l.text = label
		l.add_theme_color_override("font_color", UITheme.MUTE)
		box.add_child(l)
		w.custom_minimum_size = Vector2(340, 40)
		box.add_child(w)
	var nm := LineEdit.new()
	nm.text = I18n.t("새벽상회")
	nm.max_length = 10 if I18n.lang == "ko" else 20
	row.call("회사 이름", nm)
	var sur := OptionButton.new()
	for s in Corp.SURNAMES:
		sur.add_item(s + "씨")
	var surs: Array = Corp.SURNAMES.duplicate()
	var kin: String = past.get("surname", "")
	if kin != "" and not kin in surs:
		surs.append(kin)
		sur.add_item(kin + "씨")
	sur.select(surs.find(kin if kin != "" else "한"))
	row.call("성씨", sur)
	var given := LineEdit.new()
	given.text = I18n.given("길수")
	given.max_length = 4 if I18n.lang == "ko" else 10
	row.call("창업주 이름", given)
	var sex := OptionButton.new()
	sex.add_item("남자")
	sex.add_item("여자")
	row.call("성별", sex)
	var first: String = o["inds"][0] if future else o["ind"]
	var cash: float = float(o["cash"]) * (g.scale() if future else 1.0)
	var need_port: bool = g.ind(first).get("port", false)
	var cs := g.open_cities().filter(func(x): return not need_port or g.city_def(x)["port"])
	var city := OptionButton.new()
	for x in cs:
		var e := g.estate(x, first)
		city.add_item(g.city_def(x)["name"] + (" · " + e if e != "" else ""))
	city.select(maxi(0, cs.find(o["city"])))
	row.call("창업할 도시", city)
	var lv := OptionButton.new()
	for x in Difficulty.levels():
		lv.add_item(x["name"])
	lv.select(1)
	row.call("난이도", lv)
	var about: Label = h._wide_hint("")
	var tell := func(i: int): about.text = Difficulty.data()["corp_levels"][Difficulty.levels()[i]["id"]]
	tell.call(1)
	lv.item_selected.connect(tell)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(h._text("[color=#e8b64a]%s[/color] 출신. %s 공장 %s, 돈 %s(으)로 시작합니다.\n[color=#b9aa92]나오는 기업과 총수는 모두 가상입니다. 돈의 단위는 물가를 지운 게임용 값입니다.[/color]" % [o["name"], "·".join((o["inds"] if future else [first]).map(func(x): return g.iname(x))), "둘" if future else "하나", Corp.money(cash)]))
	v.add_child(box)
	v.add_child(about)
	if not await h._wait(h._dialog("%d년, 창업" % g.start_year, v, "문을 연다", "취소")):
		Corp.use_world("", era)
		return false
	var who := {"name": nm.text.strip_edges() if nm.text.strip_edges() != "" else "새벽상회", "surname": surs[sur.selected],
		"given": given.text.strip_edges() if given.text.strip_edges() != "" else "길수", "sex": "f" if sex.selected == 1 else "m", "origin": o["id"], "city": cs[city.selected]}
	if not past.is_empty():
		who["legacy"] = past
	if future:
		g = Corp.new()
	for k in Difficulty.knobs(g):
		Difficulty.put(g, k["id"], Difficulty.levels()[lv.selected]["id"])
	if future:
		g.new_future(who)
	else:
		g.new_game(who)
	CorpScreen.open(h, g)
	return true


static func open(h: Node, g: Corp) -> CorpScreen:
	var s := CorpScreen.new()
	s.host = h
	s.c = g
	h.ui.add_child(s)
	return s


# ───────────── 화면 구성 ─────────────
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.title_screen.visible = false
	host.hud.visible = false
	host.map_view.visible = false
	host.map_view.set_process_unhandled_input(false)
	Bgm.scene("game", c)
	map = MapScript.new()
	host.add_child(map)
	host.move_child(map, 0)
	map.corp = c
	I18n.corp = c
	map.setup(host.camera)
	map.cover_right = PANEL_W
	map.city_clicked.connect(_on_city)
	map.empty_clicked.connect(func(): _select(""))
	_center()
	_build()
	guide = CorpGuide.new(self)
	add_child(guide)
	refresh()
	_after()


func _center() -> void:
	map.set_zoom(map.home_zoom())
	map.focus(c.firm()["home"])


func _build() -> void:
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 58
	host._keep_wheel(top)
	var tb := UITheme.box(Color("15100c"), UITheme.LINE, 0, 0, 8)
	tb.border_width_bottom = 2
	tb.border_color = UITheme.GOLD.darkened(0.45)
	top.add_theme_stylebox_override("panel", tb)
	add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	top.add_child(bar)
	name_l = _label("", 24, Color("f6e7c4"), true)
	bar.add_child(name_l)
	date_l = _label("", 15, UITheme.GOLD)
	bar.add_child(date_l)
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(chips)
	for b in [["앞날", _on_future, "future", "위기, 기술, 달, 화성, %s" % (Future.union_def(c)["name"] if c.stage == "future" else "")], ["재계", _on_rivals, "rivals", "경쟁 기업의 순위를 보고, 사업이나 매물을 사들인다"], ["시장", _on_market, "market", "업종마다 시장 크기와 기업들의 몫을 본다"],
			["재무", _on_money, "money", "빚, 연구비, 임금, 주식을 정한다"], ["가문", _on_family, "house", "후계자, 혼인, 경영 수업, 물려주기"],
			["정·관계", _on_gov, "gov", "인가, 정책금융, 영향력, 유착을 다룬다"], ["연표", _on_chronicle, "chronicle", "지금까지 있었던 일"],
			["도움말", _on_help, "book", "게임 방법과 숫자의 뜻 (F1)"], ["메뉴", _on_menu, "", GameMenu.TIP]]:
		var tb2 := _button(b[0], b[1], Vector2(66, 42), b[2])
		tb2.tooltip_text = b[3]
		if b[2] != "":
			spots[{"house": "family", "book": "help"}.get(b[2], b[2])] = tb2
		bar.add_child(tb2)
		if b[2] == "future":
			UITheme.accent(tb2)
	spots["future"].visible = c.stage == "future"
	year_btn = _button("한 해", _on_end.bind(4), Vector2(66, 42), "year")
	year_btn.tooltip_text = "네 계절을 이어서 넘깁니다. 답할 일이나 사건이 생기면 멈춥니다."
	bar.add_child(year_btn)
	end_btn = _button("다음 계절", _on_end.bind(1), Vector2(110, 42), "end_turn")
	spots["end"] = end_btn
	UITheme.accent(end_btn)
	bar.add_child(end_btn)

	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	p.offset_left = -PANEL_W
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # 글이 길어 넓어져도 화면 밖으로 나가지 않게
	host._keep_wheel(p)
	p.offset_top = 58
	var sb := UITheme.box(Color(0.09, 0.07, 0.05, 0.96), UITheme.GOLD.darkened(0.5), 0, 0, 14)
	sb.border_width_left = 2
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	p.add_child(col)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 스크롤 막대의 자리를 늘 비워 둔다. 막대가 생길 때 패널이 넓어지면 아래 notice가 두 줄에서 한 줄로 줄고, 그러면 막대가 사라져
	# 다시 두 줄이 되는 일이 끝없이 되풀이되어 게임이 멈춘다
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	col.add_child(sc)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	sc.add_child(side)
	notice = _label("", 15, UITheme.GOLD)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(notice)
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", UITheme.box(Color("100c09"), Color("3a2f22"), 1, 3, 8))
	col.add_child(lp)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.custom_minimum_size = Vector2(0, 110)
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 14)
	lp.add_child(log_box)

	var zb := HBoxContainer.new()
	zb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	zb.mouse_filter = Control.MOUSE_FILTER_STOP
	host._keep_wheel(zb)
	zb.offset_left = 156   # 나침반 오른쪽
	zb.offset_top = -66
	zb.offset_bottom = -18
	for z in [["+", func(): map.zoom_by(1.3)], ["−", func(): map.zoom_by(1 / 1.3)], ["⌂", _center], ["♪", host._on_sound]]:
		var b := _button(z[0], z[1], Vector2(48, 46))
		if z[0] == "♪" and Art.icon("sound") != null:
			b.text = ""
			Art.set_icon(b, "sound", 28)
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		zb.add_child(b)
	add_child(zb)
	add_child(Minimap.new(map))
	strip = TrialWindow.Strip.new(host, c, PANEL_W)
	add_child(strip)


func _label(t: String, fs: int, col: Color, big: bool = false) -> Label:
	var l := Label.new()
	l.text = Josa.fix(t)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if big:
		l.add_theme_font_override("font", host.serif)
	return l

func _button(t: String, cb: Callable, sz: Vector2 = Vector2(0, 40), icon_name: String = "") -> Button:
	var b := Button.new()
	b.text = t
	Art.set_icon(b, icon_name)
	b.custom_minimum_size = sz
	b.pressed.connect(cb)
	return b

func _rich(t: String) -> RichTextLabel:
	var r: RichTextLabel = host._text(t)
	r.custom_minimum_size = Vector2(PANEL_W - 50, 0)
	r.add_theme_font_size_override("normal_font_size", 15)
	return r

static func _hex(col: Variant) -> String:
	return Color(col).lightened(0.25).to_html(false)

static func _bar(part: float, col: String, n: int = 20) -> String:
	var k := clampi(roundi(part * n), 1 if part > 0.004 else 0, n)
	return "[color=#%s]%s[/color][color=#3a2f22]%s[/color]" % [col, "█".repeat(k), "█".repeat(n - k)]

static func _pct(v: float) -> String:
	return "%d%%" % roundi(v * 100)

## 그 사람의 얼굴에서 지금 나이에 맞는 그림
func portrait(p: Dictionary) -> String:
	var age := c.age(p)
	var band := "child" if age < 16 else ("young" if age < 34 else ("mid" if age < 50 else ("senior" if age < 65 else "old")))
	return "res://assets/portraits/corp/%s_%s.webp" % [c.face(p), band]


## 이 사업의 가동(0~1). 아직 짓는 중이면 -1
static func load_of(g: Corp, id: String) -> float:
	var cp := g.cap(g.firm(), id)
	return g.firm()["sales"].get(id, 0.0) / cp if cp > 0 else -1.0

static func load_word(v: float) -> String:
	return " (물건 모자람)" if v >= LOAD_HIGH else (" (설비가 놂)" if v < LOAD_LOW else "")


# ───────────── 새로 그리기 ─────────────
func refresh() -> void:
	var f := c.firm()
	name_l.text = f["name"]
	name_l.add_theme_font_size_override("font_size", 24 if name_l.text.length() <= 6 else 17)   # 긴 이름이 위쪽 단추를 밀어내지 않게
	if c.stage == "future" and name_l.text.length() > 6:   # 미래는 단추가 하나 더 있어 긴 이름을 두 줄로 적는다
		name_l.add_theme_font_size_override("font_size", 15)
		name_l.add_theme_constant_override("line_spacing", -5)   # 두 줄이 줄의 높이를 넘지 않게
		name_l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		name_l.custom_minimum_size.x = 84
	name_l.add_theme_color_override("font_color", Color(f["color"]).lightened(0.5))
	date_l.text = "%s · 재계 %d위" % [c.date_str(), c.rank(c.me)]
	for ch in chips.get_children():
		ch.queue_free()
	var over: bool = c.debt(f) > c.limit(f)
	for x in [["자금", Corp.money(f["cash"]), UITheme.GOLD, "지금 가진 돈. 모자라면 은행에서 저절로 빌린다"],
			["빚", Corp.money(c.debt(f)), Color("f0a48f") if over else UITheme.INK, "은행 한도 %s. 한도를 넘은 채 %d계절이 지나면 부도" % [Corp.money(c.limit(f)), Corp.FAIL_AT]],
			["이익", Corp.money(f["profit"]), Color("9fd08a") if f["profit"] >= 0 else Color("f0a48f"), "지난 계절 세금과 이자를 뺀 이익"],
			["결재", "%d/%d" % [c.ap, Corp.AP], UITheme.INK, "이번 계절에 회장이 결정할 수 있는 남은 횟수. 남겨도 쌓이지 않는다"]]:
		var chip: Control = host._chip("", x[0], x[1], x[2])
		chip.tooltip_text = x[3]
		spots[{"빚": "debt", "이익": "profit"}.get(x[0], "")] = chip
		chips.add_child(chip)
	_fit_top()
	end_btn.disabled = busy or c.over != ""
	year_btn.disabled = end_btn.disabled
	var t := ""
	for l in c.log_lines.slice(-14):
		t += "[color=#7d7262]%s[/color] [color=#%s]%s[/color]\n" % [l["d"], {"good": "9fd08a", "bad": "f0a48f"}.get(l["k"], "d8cab0"), l["t"]]
	log_box.text = t
	for ch in side.get_children():
		side.remove_child(ch)
		ch.queue_free()
	if selected == "":
		_side_firm(f)
	else:
		_side_city(selected)
	if I18n.lang != "ko":      # 다른 말은 단추의 글이 옆 패널보다 길 수 있어 줄을 바꾼다
		for b in side.find_children("*", "Button", true, false):
			if b.size_flags_horizontal == Control.SIZE_FILL and b.get_parent() == side:
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map.selected = selected
	map.queue_redraw()
	strip.update()
	guide.update()


## 위쪽 줄이 화면보다 길면 한 단계씩 좁혀 다음 계절 단추가 밀려나지 않게 한다. 아이콘은 어느 단계에서도 떼지 않는다.
## 마지막 단계에서는 아이콘이 있는 단추의 글을 떼고 풍선말로 알린다.
func _fit_top() -> void:
	var bar: HBoxContainer = chips.get_parent()
	if I18n.lang != "ko" and I18n.t(name_l.text).length() > 10:
		name_l.add_theme_font_size_override("font_size", 15)
	for level in 5:
		for b in bar.get_children():
			if b is Button:
				if not b.has_meta("name"):
					b.set_meta("name", b.text)
					b.set_meta("tip", b.tooltip_text)
				var bare: bool = level == 4 and b.icon != null and b != end_btn
				b.text = "" if bare else b.get_meta("name")
				b.tooltip_text = b.get_meta("name") + "\n" + b.get_meta("tip") if bare else b.get_meta("tip")
				b.custom_minimum_size.x = 0
				b.add_theme_constant_override("h_separation", 4)
				b.add_theme_constant_override("icon_max_width", [24, 22, 20, 18, 24][level])
				b.add_theme_font_size_override("font_size", [16, 14, 13, 12, 13][level])
		bar.add_theme_constant_override("separation", [8, 5, 4, 3, 4][level])
		chips.add_theme_constant_override("separation", [6, 4, 3, 2, 3][level])
		if host._wide(bar) + 16.0 <= get_viewport_rect().size.x:
			return


func _side_firm(f: Dictionary) -> void:
	var p := c.person(f["chair"])
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(PortraitFrame.new(portrait(p), Vector2(100, 125), Color(f["color"])))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_label(p["name"], 26, Color("f6e7c4"), true))
	v.add_child(_label("%d대 회장 · %d세%s" % [c.gen, c.age(p), " (대리 경영)" if c.age(p) < Corp.ADULT else ""], 14, UITheme.MUTE))
	var st := _label(Corp.stat_line(p), 13, Color("e9dcc0"))
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.mouse_filter = Control.MOUSE_FILTER_STOP   # 글자 위에서도 설명이 뜨게
	st.tooltip_text = STAT_TIP
	v.add_child(st)
	h.add_child(v)
	side.add_child(h)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	for x in [["평판", f["rep"], Color("e8b64a"), "물건이 얼마나 끌리는지, 공정한 인가 심사에 쓰인다"], ["영향력", f["infl"], Color("8fb7d8"), "인가·정책금융·대출 한도에 쓰인다"],
			["노사", f["labor"], Color("9fd08a"), "낮으면 파업이 일어난다"], ["유착", f["dirt"], Color("f0a48f"), "높을수록 검찰 수사를 받기 쉽다"]]:
		var s: Control = host._stat("", x[0], str(roundi(x[1])), x[1] / 100.0, x[2])
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.tooltip_text = x[3]
		g.add_child(s)
	side.add_child(g)
	side.add_child(host._section("우리 사업 (눌러서 다스리기)", "공장을 지으려면 지도에서 도시를 누르십시오. 땅의 색은 그 도시에서 가장 많이 파는 기업입니다."))
	for id in c.businesses(f):
		var cp := c.cap(f, id)
		var sold: float = f["sales"].get(id, 0.0)
		var hd := c.person(f["head"].get(id, ""))
		var b := _button("%s   시장 몫 %s · 가동 %s · 이익 %s\n품질 %d · 값 %s · 사장 %s" % [c.iname(id), _pct(c.market.get(id, {}).get("share", {}).get(c.me, 0.0)),
			_pct(sold / cp) + load_word(sold / cp) if cp > 0 else "짓는 중", Corp.money(f["gain"].get(id, 0.0)), roundi(c.rel(f, id) * 100), Corp.PRICE[int(f["price"].get(id, 0))], hd.get("name", "없음")],
			_on_business.bind(id), Vector2(0, 58))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 14)
		b.tooltip_text = "가동은 만들 수 있는 양 가운데 팔린 몫\n90% 이상: 물건이 모자란다. 공장을 더 지을 때\n70% 아래: 손님이 모자란다. 값, 품질, 평판을 볼 때"
		if not spots.has("business") or not is_instance_valid(spots["business"]) or spots["business"].is_queued_for_deletion():
			spots["business"] = b
		side.add_child(b)
	if c.businesses(f).size() > Corp.SPRAWL_FROM:
		side.add_child(host._hint("업종이 %d개를 넘어 모든 사업의 이익률이 %.1f%%p 깎입니다." % [Corp.SPRAWL_FROM, (c.businesses(f).size() - Corp.SPRAWL_FROM) * Corp.SPRAWL * 100]))
	var br := 0.0
	for x in c.network_targets(f):
		br += c.branch_cost(x)
	var nb := _button("큰 도시 다섯 곳에 지점 내기 (%s)" % Corp.money(br) if br > 0 else "모든 도시에 지점이 있다", func(): _done(c.act_network()), Vector2(0, 40), "branch")
	nb.disabled = br <= 0
	nb.tooltip_text = "지점이 있는 도시에서 더 잘 팔리지만 계절마다 유지비가 든다.\n가동이 높을 때는 팔 물건이 없으니 공장이 먼저다. (결재 1)"
	side.add_child(nb)
	spots["export"] = _button("수출과 해외 지사", _on_export, Vector2(0, 40), "market")
	spots["export"].tooltip_text = "미국, 일본, 중국, 그 밖의 네 시장이 우리 물건을 얼마나 사는지 보고 지사를 키운다"
	side.add_child(spots["export"])
	side.add_child(_button("광고와 사회 공헌 (%s)" % Corp.money(c.scale() * 0.5), func(): _done(c.act_ad()), Vector2(0, 40), "ad"))


func _side_city(id: String) -> void:
	var f := c.firm()
	side.add_child(_label(c.city_def(id)["name"], 28, Color("f6e7c4"), true))
	var tags: Array = ["항구 도시"] if c.city_def(id)["port"] else []
	for e in c.estates:
		if e["city"] == id and c.year() >= int(e["from"]):
			tags.append("%s: %s 설비가 15%% 싸다" % [e["name"], "·".join(e["inds"].map(func(i): return c.iname(i)))])
	if not tags.is_empty():
		side.add_child(host._hint("\n".join(tags)))
	side.add_child(host._section("이 도시의 시장"))
	var sh: Dictionary = c.city_share.get(id, {"_all": 1.0})
	var rows: Array = sh.keys().filter(func(k): return k != "_all")
	rows.sort_custom(func(a, b): return sh[a] > sh[b])
	var t := "[color=#b9aa92]한 계절 %s[/color]\n" % Corp.money(sh["_all"])
	for k in rows.slice(0, 6):
		var s: float = sh[k] / maxf(0.001, sh["_all"])
		t += "%s %s %s\n" % [_bar(s, _hex(c.firm(k)["color"]), 16), c.firm(k)["name"], _pct(s)]
	side.add_child(_rich(t))
	side.add_child(host._section("우리 설비"))
	var mine := {}
	for p in f["plants"]:
		if p["city"] == id:
			mine[p["ind"]] = mine.get(p["ind"], 0.0) + p["cap"]
	if mine.is_empty():
		side.add_child(host._hint("아직 공장이 없습니다."))
	for i in mine:
		var h := HBoxContainer.new()
		var wait: bool = f["plants"].any(func(p): return p["city"] == id and p["ind"] == i and p["at"] > c.t)
		var l := _label("%s · 계절 %s%s" % [c.iname(i), Corp.money(mine[i]), " (짓는 중)" if wait else ""], 15, UITheme.INK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(_button("팔기", _on_sell.bind(id, i), Vector2(64, 34), "sell"))
		side.add_child(h)
	if not mine.is_empty():
		if c.guarded(f, id):
			side.add_child(host._hint("공장 둘레에 둑을 쌓았습니다. 태풍과 큰물의 피해가 절반입니다."))
		else:
			var gb := _button("둑과 배수로 쌓기 (%s)" % Corp.money(c.guard_cost(f, id)), func(): _done(c.act_guard(id)), Vector2(0, 40), "plant")
			gb.tooltip_text = "이 도시의 우리 공장이 태풍과 큰물에 다치는 정도가 절반이 된다. 태풍은 항구 도시와 그 이웃에 온다. (결재 1)"
			side.add_child(gb)
	var lv: int = f["branch"].get(id, 0)
	spots["build"] = _button("공장 짓기·늘리기", _on_build.bind(id), Vector2(0, 46), "plant")
	side.add_child(spots["build"])
	if lv < 3:
		side.add_child(_button("지점 %s (%s)" % ["내기" if lv == 0 else "%d → %d단계" % [lv, lv + 1], Corp.money(c.branch_cost(id) * (lv + 1))], func(): _done(c.act_branch(id)), Vector2(0, 40), "branch"))
	else:
		side.add_child(host._hint("지점이 가장 큽니다."))
	side.add_child(_button("그룹으로 돌아가기", func(): _select("")))


func _on_future() -> void:
	if busy:
		return
	c.guide["future"] = true
	guide.update()
	await FutureWindow.open(self)
	await _after()   # 통일을 이루었을 때처럼 창 안에서 생긴 이야기와 물음

func _select(id: String) -> void:
	selected = id
	refresh()

func _on_city(id: String) -> void:
	if busy or not id in c.open_cities():
		return
	Sfx.play("city")
	_select(id)

## 결재 결과를 알리고 새로 그린다.
func _done(r: Dictionary, sfx: String = "stamp") -> void:
	notice.text = Corp.josa(r["msg"])
	notice.add_theme_color_override("font_color", UITheme.GOLD if r["ok"] else Color("f0a48f"))
	Sfx.play(sfx if r["ok"] else "deny")
	if r["ok"]:
		c._log(r["msg"], "good")
	refresh()
	if not c.prompts.is_empty():
		await _after()


# ───────────── 공장과 사업 ─────────────
func _on_build(city: String) -> void:
	var f := c.firm()
	var ids: Array = []
	var labels: Array = []
	for d in c.open_inds():
		var id: String = d["id"]
		var why := c.build_block(f, city, id)
		var full := ""
		if c.cap(f, id) > 0:
			full = " · 지금 가동 %s" % _pct(f["sales"].get(id, 0.0) / c.cap(f, id))
		var e := c.estate(city, id)
		ids.append(id)
		labels.append("%s · 한 단위 %s%s%s\n%s" % [c.iname(id), Corp.money(c.unit_cost(id, city, f)), " · " + e if e != "" else "", full, d["desc"] if why == "" else "[%s 열 수 있음]" % why])
	var i: int = await host._pick_list("%s에 짓기" % c.city_def(city)["name"], "쓸 수 있는 돈 %s (자금 %s + 대출). 한 단위는 전국 시장의 %d%%를 만들 수 있습니다.%s" % [Corp.money(c.means(f)), Corp.money(f["cash"]), roundi(Corp.UNIT * 100), " 회장의 추진으로 %.1f%% 싸게 짓습니다." % (c.drive_cut(f) * 100) if c.drive_cut(f) > 0 else ""], labels)
	if i < 0:
		return
	var id: String = ids[i]
	if c.build_block(f, city, id) != "":
		_done(c.act_build(city, id, 1))
		return
	var cost := c.unit_cost(id, city, f)
	var most := clampi(int(c.means(f) / cost), 1, 6)
	var s: Array = host._slider(1, most, 1, 1, func(v): return "%d단위 · %s%s" % [v, Corp.money(cost * v), "" if cost * v <= f["cash"] else " (빚 %s)" % Corp.money(cost * v - f["cash"])])
	if await host._wait(host._dialog("%s · %s" % [c.city_def(city)["name"], c.iname(id)], s[0], "짓는다", "취소")):
		_done(c.act_build(city, id, int(s[1].value)))

func _on_sell(city: String, id: String) -> void:
	if await host._choose("설비 팔기", "%s의 %s 설비를 %s에 팝니다. 지은 값보다 쌉니다." % [c.city_def(city)["name"], c.iname(id), Corp.money(c.sell_price(c.firm(), city, id))], ["판다", "그만둔다"]) == 0:
		_done(c.act_sell(city, id))

func _on_business(id: String) -> void:
	var f := c.firm()
	var m: Dictionary = c.market.get(id, {"size": 0.0, "share": {}})
	var t := "%s\n전국 시장 한 계절 %s · 매출 이익률 %.1f%% · 설비 유지비는 능력의 %d%%\n%s" % [c.ind(id)["desc"], Corp.money(m["size"]), c.margin(f, id) * 100, roundi(Corp.FIXED * 100), _shares(id)]
	var i: int = await host._pick_list(c.iname(id), t, ["값 정하기 · 지금 %s" % Corp.PRICE[int(f["price"].get(id, 0))], "사장 세우기 · 지금 %s" % c.person(f["head"].get(id, "")).get("name", "없음"),
		"외국 기술 들여오기 · %s" % Corp.money(c.tech_cost(id)), "출혈 경쟁 걸기 · 4계절 동안 이익을 깎아 상대의 손님을 빼앗는다"])
	match i:
		0:
			var j: int = await host._choose("값 정하기", "싸게 팔면 손님이 늘고 이익률이 6%p 줄어듭니다. 비싸게 팔면 그 반대입니다.", ["싸게", "보통", "비싸게"])
			if j >= 0:
				f["price"][id] = j - 1
				c._market()
				_done({"ok": true, "msg": "%s 값을 %s 매겼다." % [c.iname(id), Corp.PRICE[j - 1]]}, "market")
		1:
			await _pick_head(id)
		2:
			_done(c.act_tech(id))
		3:
			var rs := c.rivals().filter(func(r): return r["sales"].get(id, 0.0) > 0)
			if rs.is_empty():
				_done({"ok": false, "msg": "이 시장에는 겨룰 상대가 없다."})
				return
			var j: int = await host._pick_list("출혈 경쟁", "누구를 겨냥할까요? 상대가 맞불을 놓으면 둘 다 다칩니다.", rs.map(func(r): return "%s · 몫 %s%s" % [r["name"], _pct(m["share"].get(r["id"], 0.0)), " · 사돈" if c.in_laws(c.me, r["id"]) else ""]))
			if j >= 0:
				_done(c.act_war(rs[j]["id"], id), "horn")

func _pick_head(id: String) -> void:
	var f := c.firm()
	var ps := c.staff(c.me).filter(func(p): return p["id"] != f["chair"])
	ps.sort_custom(func(a, b): return a["s"][0] > b["s"][0])
	var labels: Array = ps.map(func(p): return "%s (%d세, %s)%s\n%s" % [p["name"], c.age(p), "전문경영인" if p["pro"] else "가족", " · 지금 %s 사장" % c.iname(c.job(p)) if c.job(p) != "" else "", Corp.stat_line(p)])
	labels.append("새 전문경영인을 모셔 온다 · 결재 1, %s" % Corp.money(c.hire_cost()))
	labels.append("자리를 비운다")
	var i: int = await host._pick_list("%s 사장" % c.iname(id), "사장의 경영은 이익률을, 안목은 기술을 올립니다. 사장이 없는 사업은 회장이 둘까지 직접 챙기고, 그보다 많으면 이익률이 5%p 깎입니다.", labels, ps.map(portrait))
	if i < 0:
		return
	if i < ps.size():
		_done(c.act_head(id, ps[i]["id"]))
	elif i == ps.size():
		var r := c.act_hire()
		_done(r)
		if r["ok"]:
			await _pick_head(id)
	else:
		_done(c.act_head(id, ""))

func _shares(id: String) -> String:
	var sh: Dictionary = c.market.get(id, {}).get("share", {})
	var ks: Array = sh.keys()
	ks.sort_custom(func(a, b): return sh[a] > sh[b])
	var t := ""
	var sum := 0.0
	for k in ks:
		sum += sh[k]
		if c.firms[k]["alive"]:
			t += "%s %s %s\n" % [_bar(sh[k], _hex(c.firm(k)["color"])), c.firm(k)["name"], _pct(sh[k])]
	return t + "%s 중소기업과 외국 제품 %s" % [_bar(1.0 - sum, "8a8070"), _pct(1.0 - sum)]


# ───────────── 위쪽 단추 ─────────────
func _on_rivals() -> void:
	if busy:
		return
	var rk := c.ranking()
	var labels: Array = []
	for i in rk.size():
		var r: Dictionary = rk[i]
		labels.append("%d위 %s%s · 기업 가치 %s · 빚 %s%s\n회장 %s · %s" % [i + 1, r["name"], " (우리)" if r["id"] == c.me else (" (사돈)" if c.in_laws(c.me, r["id"]) else "") + (" · 사이 %+d" % CorpKin.tie(c, r["id"]) if CorpKin.tie(c, r["id"]) != 0 else ""), Corp.money(c.value(r)), Corp.money(c.debt(r)),
			" · 자금난!" if r["distress"] > 0 else "", c.person(r["chair"])["name"], ", ".join(c.businesses(r).map(func(x): return c.iname(x)))])
	var n := rk.size()
	for s in c.sale:
		labels.append("[매물] 무너진 %s의 %s 공장 · %s" % [s["from"], c.iname(s["ind"]), Corp.money(c.sale_price(s))])
	var i: int = await host._pick_list("재계 순위", "기업을 누르면 그 사업을 사들이는 인수전을 걸 수 있습니다.", labels, rk.map(func(r): return portrait(c.person(r["chair"]))))
	if i < 0:
		return
	if i >= n:
		_done(c.act_buy_sale(i - n))
		return
	var r: Dictionary = rk[i]
	if r["id"] == c.me:
		_select("")
		return
	var bs := c.businesses(r)
	var j: int = await host._pick_list(r["name"], "%s\n%s어느 사업을 노릴까요?" % [r["desc"], CorpKin.about(c, r["id"]) + "\n" if c.ties.has(r["id"]) else ""], bs.map(func(x): return "%s · 시장 몫 %s · 장부가 %s · 지난 계절 이익 %s" % [c.iname(x), _pct(c.market.get(x, {}).get("share", {}).get(r["id"], 0.0)), Corp.money(c.book_of(r, x)), Corp.money(r["gain"].get(x, 0.0))]))
	if j < 0:
		return
	var why := c.bid_block(r["id"], bs[j])
	if why != "":
		_done({"ok": false, "msg": why})
		return
	var k: int = await host._pick_list("인수전 · %s %s" % [r["name"], c.iname(bs[j])], "쓸 수 있는 돈 %s. 거절당하면 6계절 동안 다시 묻지 못합니다." % Corp.money(c.means(c.firm())),
		range(3).map(func(lv): return "%s · %s · 성공 %s" % [Corp.BID[lv][1], Corp.money(c.bid_price(r["id"], bs[j], lv)), _pct(c.bid_chance(r["id"], bs[j], lv))]))
	if k >= 0:
		_done(c.act_bid(r["id"], bs[j], k), "horn")

func _on_market() -> void:
	if busy:
		return
	var t := "[color=#b9aa92]시장 크기는 한 계절, 품질 100이 그 시대의 표준입니다.[/color]\n"
	for d in c.open_inds():
		var id: String = d["id"]
		var tag := " · 항구" if d.get("port", false) else ""
		if d.get("license", false):
			tag += " · 인가 받음" if c.firm()["lic"].get(id, false) else " · 인가 필요"
		var trend := c.demand(id) / maxf(0.01, Corp.at(d["demand"], c.now() - 1.0)) - 1.0
		var to := c.outside(id)
		var tos: Array = c.exports.filter(func(m): return to[m["id"]] > 0.0).map(func(m): return "%s %s" % [m["name"], Corp.money(to[m["id"]])])
		t += "\n[font_size=18][color=#e8b64a]%s[/color][/font_size]  %s (한 해 %+d%%)%s%s\n" % [d["name"], Corp.money(c.size_of(id)), roundi(trend * 100), tag,
			" · 품질 %d" % roundi(c.rel(c.firm(), id) * 100) if c.cap(c.firm(), id, false) > 0 else ""]
		if d["dom"] < 1.0:
			t += "[color=#b9aa92]수출: %s[/color]\n" % " · ".join(tos)
		t += _shares(id) + "\n"
	for d in c.inds:
		if c.year() < int(d["from"]) and int(d["from"]) - c.year() <= 5:
			t += "\n[color=#b9aa92]%d년에 열릴 시장: %s. %s[/color]" % [int(d["from"]), d["name"], d["desc"]]
	var r: RichTextLabel = host._text(t)
	r.fit_content = false
	r.custom_minimum_size = Vector2(640, 540)
	await host._wait(host._dialog("시장", r, "닫기"))

## 네 수출 시장: 크기, 지금 부는 바람, 우리 수출, 지사
func _on_export() -> void:
	if busy:
		return
	var f := c.firm()
	var ids: Array = c.open_inds().map(func(d): return d["id"])
	var labels: Array = []
	for m in c.exports:
		var size := 0.0
		var calm := 0.0
		for i in ids:
			var q: float = c.outside(i)[m["id"]]
			size += q
			calm += q / c.export_mod(m["id"], i)
		var wind := size / calm - 1.0 if calm > 0.0 else 0.0
		var lv := c.office(f, m["id"])
		var act := "지사가 가장 크다"
		if c.year() < int(m["from"]):
			act = "%d년부터 지사를 낼 수 있다" % int(m["from"])
		elif lv < Corp.REACH.size() - 1:
			act = "지사 키우기 %s" % Corp.money(c.office_cost(f, m["id"]))
		var ours := Corp.money(f.get("out", {}).get(m["id"], 0.0))
		var head := "%s · 한 계절 %s · 우리 수출 %s" % [m["name"], Corp.money(size), ours]
		if absf(wind) >= 0.01:
			head = "%s · 한 계절 %s (지금 %+d%%) · 우리 수출 %s" % [m["name"], Corp.money(size), roundi(wind * 100), ours]
		labels.append(head + "\n지사 %d단계 · %s · %s" % [lv, act, m["desc"]])
	var i: int = await host._pick_list("수출과 해외 지사", "나라를 누르면 지사를 한 단계 키웁니다 (결재 1). 지사가 크면 그 나라 손님이 더 찾아오지만 계절마다 유지비가 듭니다. 가동이 이미 90%를 넘으면 공장이 먼저입니다.", labels)
	if i >= 0:
		_done(c.act_office(c.exports[i]["id"]))

func _on_money() -> void:
	if busy:
		return
	var f := c.firm()
	var t := "자금 %s · 일반 빚 %s (이자 연 %.1f%%) · 정책금융 %s (연 %.1f%%)\n은행 한도 %s · 설비 장부가 %s · 자기 자본 %s\n기업 가치 %s · 가문 지분 %d%%\n최근 한 해 매출 %s, 이익 %s" % [Corp.money(f["cash"]), Corp.money(f["debt"]), c.rate() * 100, Corp.money(f["policy"]), minf(0.08, c.rate()) * 100,
		Corp.money(c.limit(f)), Corp.money(c.book(f)), Corp.money(c.equity(f)), Corp.money(c.value(f)), roundi(f["stake"]), Corp.money(c.year_sales(f)), Corp.money(c.year_profit(f))]
	var i: int = await host._pick_list("재무", t, ["빚을 갚는다", "돈을 빌린다", "연구비 · 지금 %s (매출의 %.1f%%)" % [Corp.RD[f["rd"]], Corp.RD_COST[f["rd"]] * 100], "임금 · 지금 %s" % Corp.WAGE[f["wage"]],
		"주식을 판다 · 가문 지분 -12%%p, 약 %s (결재 1)" % Corp.money(c.value(f) * 0.15), "주식을 되산다 · 가문 지분 +5%%p, %s (결재 1)" % Corp.money(c.value(f) * 0.08)])
	match i:
		0, 1:
			var most: float = minf(f["cash"], c.debt(f)) if i == 0 else c.limit(f) - c.debt(f)
			if most <= 0.05:
				_done({"ok": false, "msg": "갚을 빚이나 자금이 없다." if i == 0 else "은행이 더 빌려주지 않는다."})
				return
			var s: Array = host._slider(5, 100, 50, 5, func(v): return "%s" % Corp.money(most * v / 100.0))
			if await host._wait(host._dialog("빚 갚기" if i == 0 else "돈 빌리기", s[0], "갚는다" if i == 0 else "빌린다", "취소")):
				var v: float = most * s[1].value / 100.0
				_done(c.act_repay(v) if i == 0 else c.act_borrow(v), "market")
		2:
			var j: int = await host._pick_list("연구비", "연구비는 모든 사업의 품질이 다가갈 자리를 정합니다. 아끼면 해마다 뒤처집니다.", range(4).map(func(k): return "%s · 매출의 %.1f%% · 품질이 %d 쪽으로 간다" % [Corp.RD[k], Corp.RD_COST[k] * 100, roundi(Corp.RD_GOAL[k] * 100)]))
			if j >= 0:
				f["rd"] = j
				_done({"ok": true, "msg": "연구비를 '%s'(으)로 정했다." % Corp.RD[j]})
		3:
			var j: int = await host._choose("임금", "후하면 노사가 좋아지고 이익률이 2%p 줄어듭니다. 짜면 그 반대이고 파업이 일어나기 쉽습니다.", Corp.WAGE)
			if j >= 0:
				f["wage"] = j
				_done({"ok": true, "msg": "임금을 '%s'(으)로 정했다." % Corp.WAGE[j]})
		4:
			_done(c.act_ipo(), "market")
		5:
			_done(c.act_buyback(), "market")

func _on_gov() -> void:
	if busy:
		return
	var f := c.firm()
	var labels: Array = ["아는 얼굴 늘리기 · %s · 영향력이 오르고 유착이 4 쌓인다" % Corp.money(c.scale() * 0.4),
		"정책금융 부탁하기 · %s · 성공 %s · 유착 6" % [Corp.money(c.policy_amount(f)), _pct(clampf(0.15 + f["infl"] / 100.0, 0, 0.9))], "장부 바로잡기 · 유착 -14, 영향력 -4"]
	var acts: Array = [func(): return c.act_network_gov(), func(): return c.act_policy_loan(), func(): return c.act_clean()]
	for d in c.open_inds():
		if d.get("license", false) and not f["lic"].get(d["id"], false):
			for lobby in [false, true]:
				labels.append("%s 인가 · %s · %s · 성공 %s%s" % [d["name"], "뒷길로 부탁" if lobby else "공개 심사", Corp.money(c.license_cost(lobby)), _pct(c.license_chance(d["id"], lobby)), " · 유착 10" if lobby else ""])
				acts.append(func(): return c.act_license(d["id"], lobby))
	var i: int = await host._pick_list("정·관계", "영향력 %d · 유착 %d · 평판 %d\n유착이 25를 넘으면 해마다 검찰 수사를 받을 수 있고, 정권이 바뀌는 사건에서 크게 다칩니다." % [roundi(f["infl"]), roundi(f["dirt"]), roundi(f["rep"])], labels)
	if i >= 0:
		_done(acts[i].call())

func _on_chronicle() -> void:
	var t := ""
	for i in range(c.chron.size() - 1, -1, -1):
		var e: Dictionary = c.chron[i]
		t += "[color=#b9aa92]%s[/color]  [color=#%s]%s[/color]\n" % [e["d"], {"fork": "f0a48f", "turn": "e8b64a"}.get(e["k"], "f1e8d8"), e["t"] + _bg_link(e.get("bg", ""))]
	var r: RichTextLabel = host._text(t)
	r.fit_content = false
	r.custom_minimum_size = Vector2(620, 480)
	var d: AcceptDialog = host._dialog("연표 · %s" % c.firm()["name"], r, "닫기")
	r.meta_clicked.connect(func(meta): HistoryWindow.open(host, d, str(meta)))
	await host._wait(d)

func _bg_link(id: String) -> String:
	return "  [url=%s][color=#9fc5d8]역사 배경[/color][/url]" % id if GameData.backgrounds.has(id) else ""

func _on_help() -> void:
	if not busy:
		guide.open_help()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		_on_help()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_menu()

func _on_menu() -> void:
	if busy or not GameMenu.can_open(host):
		return
	if await GameMenu.open(host, _save, _option_rows):
		close()

func _save() -> bool:
	var ok := c.save_game()
	_done({"ok": ok, "msg": "저장했다." if ok else "저장하지 못했다."})
	return ok

func _option_rows() -> Array:
	if Trials.live(c):
		return [guide.option_row(), host._wide_hint("도전을 하는 동안에는 난이도를 바꿀 수 없습니다.")]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	for k in Difficulty.knobs(c):
		grid.add_child(host._difficulty_row(k, Difficulty.level(c, k["id"]), func(l): Difficulty.put(c, k["id"], l), false))
	return [guide.option_row(), host._section("난이도"), grid]

func close() -> void:
	map.queue_free()
	Corp.use_world("", c.stage)
	host.map_view.set_process_unhandled_input(true)
	host._show_title()
	queue_free()


# ───────────── 가문 ─────────────
func _on_family() -> void:
	if busy:
		return
	c.guide["family"] = true
	guide.update()
	var f := c.firm()
	var ps: Array = []
	var roots := c.people.values().filter(func(p): return p["firm"] == c.me and not p["pro"] and (p["parent"] == "" or c.person(p["parent"])["firm"] != c.me))
	var walk := func(self_fn: Callable, p: Dictionary, depth: int) -> void:
		ps.append([p, depth])
		for k in c.kids(p["id"]):
			if k["firm"] == c.me:
				self_fn.call(self_fn, k, depth + 1)
	for r in roots:
		walk.call(walk, r, 0)
	var labels: Array = []
	var ls := CorpKin.rivals(c)
	for x in ps:
		var p: Dictionary = x[0]
		var score: Array = ls.filter(func(r): return r["id"] == p["id"])
		var tag: Array = []
		if p["id"] == f["chair"]:
			tag.append("회장")
		if p["id"] == f["heir"]:
			tag.append("후계자")
		if c.job(p) != "":
			tag.append(c.iname(c.job(p)) + " 사장")
		if p["spouse"] != "":
			tag.append("배우자 " + p["spouse"] + (" (%s 가문)" % c.firm(p["kin_firm"])["name"] if p["kin_firm"] != "" else ""))
		labels.append("%s%s %s %s%s%s" % ["　".repeat(x[1]), "└" if x[1] > 0 else "", p["name"], ("%d세" % c.age(p)) if p["alive"] else "† %d–%d" % [int(p["born"]), int(p["died"])],
			" · " + ", ".join(tag) if not tag.is_empty() else "", "\n%s%s" % ["　".repeat(x[1] + 1) + Corp.stat_line(p), ("   우애 %d" % p["bond"] if p["id"] != f["chair"] else "") + ("\n" + "　".repeat(x[1] + 1) + CorpKin.line(score[0]) if not score.is_empty() else "")] if p["alive"] and c.age(p) >= 15 else ""])
	# 어린이 그림은 열 살 남짓이라 여섯 살이 안 된 아이는 글만 둔다
	labels.append("회장 자리를 물려준다 · 후계자가 30살을 넘어야 한다 (결재 1)")
	if c.year() >= 2000:
		labels.append("아이를 입양한다 · %s, 4살에서 11살 (결재 1)" % Corp.money(c.adopt_cost()))
	var i: int = await host._pick_list("%s씨 가문" % f["surname"], "사람을 누르면 혼인, 경영 수업, 후계를 정할 수 있습니다. 네 점수가 비슷하고 우애가 낮은 형제는 회장이 세상을 떠났을 때 지분을 다투거나 사업을 들고 갈라설 수 있습니다.", labels, ps.map(func(x): return portrait(x[0]) if c.age(x[0]) >= 6 else ""))
	if i < 0:
		return
	if i == ps.size():
		_done(c.act_retire())
		return
	if i == ps.size() + 1:
		_done(c.act_adopt(), "birth")
		return
	var p: Dictionary = ps[i][0]
	if not p["alive"] or p["id"] == f["chair"]:
		return
	var opts: Array = ["후계자로 정한다", "경영 수업을 한다 · 능력과 우애가 오른다 (결재 1)", "사장 자리를 맡긴다"]
	if p in c.singles(c.me):
		opts.append("혼처를 찾는다 (결재 1)")
	var calm_at := opts.size()
	if CorpKin.can_soothe(c, p["id"]):
		opts.append("주식을 나누어 달랜다 · 우애 +%d, 가문 지분 -%d%%p (결재 1)" % [CorpKin.SOOTHE_BOND, CorpKin.SOOTHE_STAKE])
	if c.age(p) < 12:
		_done({"ok": false, "msg": "%s은(는) 아직 어리다." % p["name"]})
		return
	var pick: int = await host._pick_list(p["name"], "%d세 · %s" % [c.age(p), Corp.stat_line(p)], opts)
	if pick == calm_at:
		_done(CorpKin.soothe(c, p["id"]))
		return
	match pick:
		0:
			if f["heir"] != "" and CorpKin.heir_block(c, p["id"]) == "" and await host._choose("후계자", Josa.fix("후계자를 %s(으)로 바꿉니다. 평판이 %d 내리고, 밀려난 사람의 우애가 크게 내립니다." % [p["name"], CorpKin.CHANGE_REP]), ["그만둔다", "바꾼다"]) != 1:
				return
			_done(c.act_heir(p["id"]))
		1:
			_done(c.act_mentor(p["id"]))
		2:
			if c.age(p) < Corp.ADULT:
				_done({"ok": false, "msg": "20살이 되어야 일을 맡길 수 있다."})
				return
			var bs := c.businesses(f)
			var j: int = await host._pick_list("어느 사업을 맡길까요?", Corp.stat_line(p), bs.map(func(b): return "%s · 지금 사장 %s" % [c.iname(b), c.person(f["head"].get(b, "")).get("name", "없음")]))
			if j >= 0:
				_done(c.act_head(bs[j], p["id"]))
		3:
			var ms := c.matches(p["id"])
			var j: int = await host._pick_list("%s의 혼처" % p["name"], "사랑으로 맺으면 우애가 오르고, 집안을 보고 맺으면 회사에 힘이 됩니다.", ms.map(func(m): return "%s · %s" % [m["label"], m["desc"]]))
			if j >= 0:
				_done(c.act_marry(p["id"], ms[j]), "birth")


# ───────────── 계절 넘기기와 일어난 일 ─────────────
func _on_end(n: int) -> void:
	if busy or c.over != "":
		return
	busy = true
	notice.text = ""
	Sfx.play("turn")
	for i in n:
		c.end_turn()
		if c.over != "" or not c.prompts.is_empty() or not c.stories.is_empty() or not c.births.is_empty() or c.firm()["distress"] > 0:
			break
	refresh()
	busy = false
	await _after()
	if is_queued_for_deletion():
		return
	if c.over == "":
		c.save_game()

func _after() -> void:
	if busy:
		return
	busy = true
	FeatsWindow.tell(host)
	while not c.stories.is_empty() or not c.births.is_empty() or not c.prompts.is_empty():
		if not c.stories.is_empty():
			var st: Dictionary = c.stories.pop_front()
			await host._story_dialog({"id": st["id"], "title": st["title"], "date": st["date"], "lines": st["lines"].map(func(l): return {"who": "narr", "name": "", "text": Corp.josa(l)}), "bg": st.get("bg", "")})
			continue
		if not c.births.is_empty():
			await _show_births()
			continue
		var p: Dictionary = c.prompts[0]
		Sfx.play("fork")
		var i := -1
		while i < 0:   # 답해야 하는 일이라 닫아도 다시 묻는다
			i = await host._choose(p["title"], Corp.josa(p["text"]), p["options"].map(func(o): return Corp.josa(o)), p.get("bg", ""))
		var msg := Corp.josa(c.resolve(i))
		c._market()
		if msg != "":
			c._log(msg)
			await host._message(p["title"], msg)
		refresh()
	busy = false
	Trials.check(c)
	refresh()
	var after := await TrialWindow.result(host, c)
	if after != "":
		var h := host
		close()
		if after != "title":
			TrialWindow.start(h, after)      # 이 화면은 사라지는 중이라 기다리지 않는다
		return
	if c.over != "":
		await _finish()

## 우리 가문에 아이가 태어났다. 현대의 사람은 모두 가상이라 늘 이름을 짓는다.
func _show_births() -> void:
	var bs: Array = c.births.duplicate()
	c.births.clear()
	var sur: String = c.firm()["surname"]
	var taken := func(n: String): return c.people.values().any(func(x): return x["name"] == n and not bs.any(func(b): return b["id"] == x["id"]))
	var rows: Array = bs.map(func(b):
		var k := c.person(b["id"])
		var p := c.person(b["parent"])
		return {"who": p["name"], "portrait": portrait(p), "name": k["name"], "note": "커서 가문의 일을 맡습니다.", "taken": taken,
			"line": "%s, %s 부부가 %s을(를) 얻었습니다." % [p["name"], p["spouse"], "딸" if k["sex"] == "f" else "아들"],
			"parts": Naming.parts(k["name"], sur), "suggest": func(): return sur + c._given(k["sex"])})
	var names: Array = await BirthDialog.ask(host, c.date_str(), rows, "corp_birth")
	for i in bs.size():
		c.name_child(bs[i], names[i])
	refresh()

func _finish() -> void:
	Feats.check_corp(c)
	FeatsWindow.tell(host)
	var on: bool = c.over == "end" and c.stage == "contemporary"
	await EndingWindow.show(host, Epilogue.build_corp(c), "다음" if on else "시작 화면으로")
	if on:
		var i: int = await host._choose("현대 결산", "지금의 회사와 가족을 그대로 안고 미래(2030~2100)로 넘어갈 수 있습니다.",
			["미래로 넘어간다", "오늘은 여기까지 · 저장해 두고 나중에 미래를 잇는다"])
		c.enter_future()
		c.save_game()
		if i == 0:
			_open_future()
			return
	elif c.stage == "future" and not c.over in ["bankrupt", "line"]:
		c.save_game()   # 끝난 판이라는 것을 남겨, 이어하기가 승리 전으로 돌아가지 않게 한다
	close()

## 같은 회사로 미래의 화면을 다시 연다 (길잡이와 위쪽 단추가 달라진다).
func _open_future() -> void:
	map.queue_free()
	Corp.use_world(c.variant, "future")
	Future.reopen(c)
	queue_free()
	CorpScreen.open(host, c)
