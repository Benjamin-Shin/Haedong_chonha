extends Node2D
## 메인 화면: 시작 화면(세력 선택), 상단 바, 오른쪽 도시 패널, 기록, 각종 대화 상자.
## 화면 요소는 코드로 만든다. 디자인을 확정하면 .tscn 씬으로 옮겨도 된다.

const PANEL_W := 380
const SIDE_CARDS := 8                 # 옆 패널에 바로 보이는 인물 카드 수
const INK := Color("f1e8d8")
const MUTE := Color("b9aa92")
const ACC := Color("e0573a")
const GOLD := Color("e8b64a")

@onready var map_view: Node2D = $MapView
@onready var camera: Camera2D = $Camera2D

var ui: Control
var title_screen: Control
var hud: Control
var top_info: Label
var top_res: HBoxContainer
var top_emblem: Emblem
var top_name: Label
var info: RichTextLabel
var side_box: VBoxContainer
var side_low: VBoxContainer
var cmd_grid: GridContainer
var log_box: RichTextLabel
var crown_cb: CheckBox           # 기록 위의 "왕 교체는 로그로만 보기"
var crown_log_only = false       # 켜면 왕이 바뀐 것을 창으로 띄우지 않는다 (모든 판에 이어지는 설정)
var end_btn: Button
var dip_btn: Button
var trade_btn: Button
var tech_btn: Button
var auto_btn: Button
var top_btns: Array = []         # [아이콘이 있는 단추, 이름]. 자리가 아주 모자라면 글을 떼고 아이콘만 남긴다
var side_scroll: ScrollContainer
var trial_strip: TrialWindow.Strip   # 도전 모드의 진행 줄
var vow_picks: Array = []            # 난이도 창에서 고른 스스로 거는 제약 (trials.gd)
var guide: EraGuide              # 길잡이와 도움말. 놀이에 들어갈 때 만든다
var spots: Dictionary = {}       # 길잡이가 가리킬 단추 {이름: Control}
var selected = ""
var mode = ""           # "" | "attack" | "move"
var mode_src = ""
var busy = false
var auto_battles = false  # 이번 계절의 싸움은 묻지 않고 자동으로 처리한다
var sel_era = GameData.DEFAULT_ERA   # 시작 화면에서 고른 시대
var sel_mode = "clan"                 # 시작 방식: clan(가문과 주인공) | nation(나라를 맡는 자유 모드)
var map_era = ""                      # 지도가 그려진 시대 (시대가 바뀌면 다시 그린다)
var screen_mode := ScreenMode.new()
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")


func _ready() -> void:
	add_child(screen_mode)
	GameData.roster = 2   # 새 판의 기본 인물 규모는 표준
	GameData.load_era()
	_ensure_map()
	map_view.city_clicked.connect(_on_city)
	map_view.empty_clicked.connect(func():
		if mode == "":
			selected = ""
			_refresh())
	Game.changed.connect(_refresh)
	Lang.changed.connect(func():
		map_view.queue_redraw()
		if title_screen.visible:
			_show_title()
		elif not gone_modern():
			_refresh())
	Game.battle_ui = _on_battle
	_build_ui()
	camera.position = GameData.project(127.2, 39.0)
	camera.zoom = Vector2(1.2, 1.2)
	_show_title()


## 지금 시대의 지도를 그린다. 시대가 바뀌어 도시가 달라졌을 때만 다시 만든다.
func _ensure_map() -> void:
	if map_era == GameData.era_id:
		return
	map_era = GameData.era_id
	map_view.setup(camera)


# ───────────── 화면 구성 ─────────────
func _build_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UITheme.build()
	layer.add_child(ui)

	# 지도 위 분위기: 가장자리 어둡게, 종이 낟알
	var vig = ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm = ShaderMaterial.new()
	vm.shader = load("res://assets/shaders/vignette.gdshader")
	vig.material = vm
	ui.add_child(vig)

	# 지도 왼쪽 아래 나침반 장식 (assets/art/ui/compass 그림이 있을 때만)
	var ct = Art.tex("ui/compass")
	if ct != null:
		var comp = TextureRect.new()
		comp.texture = ct
		comp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		comp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		comp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		comp.modulate = Color(1, 1, 1, 0.92)
		comp.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		comp.offset_left = 20
		comp.offset_right = 140
		comp.offset_top = -140
		comp.offset_bottom = -20
		ui.add_child(comp)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	# 지도 확대·축소 단추 (휠·핀치가 없는 화면에서도). 나침반 오른쪽 아래
	var zb = VBoxContainer.new()
	zb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	zb.offset_left = 150
	zb.offset_right = 206
	zb.offset_top = -254
	zb.offset_bottom = -20
	zb.add_theme_constant_override("separation", 6)
	zb.mouse_filter = Control.MOUSE_FILTER_STOP
	_keep_wheel(zb)
	for z in [["+", "확대", 1.35], ["−", "축소", 1 / 1.35], ["⌂", "도읍으로", 0.0]]:
		var b = Button.new()
		b.text = z[0]
		b.tooltip_text = z[1]
		b.custom_minimum_size = Vector2(56, 52)
		b.add_theme_font_size_override("font_size", 26)
		var f: float = z[2]
		b.pressed.connect(func():
			if f > 0.0:
				map_view.zoom_by(f)
			else:
				_go_home())
		if f <= 0.0:
			spots["home"] = b
		zb.add_child(b)
	var snd = Button.new()
	snd.text = "" if Art.icon("sound") != null else "♪"
	Art.set_icon(snd, "sound", 30)
	snd.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	snd.tooltip_text = "소리 설정"
	snd.custom_minimum_size = Vector2(56, 52)
	snd.add_theme_font_size_override("font_size", 24)
	snd.pressed.connect(_on_sound)
	zb.add_child(snd)
	hud.add_child(zb)
	map_view.cover_right = PANEL_W
	hud.add_child(Minimap.new(map_view))

	# 상단 바: 문장, 나라 이름, 자원, 버튼
	var top = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 58
	_keep_wheel(top)
	var tb = UITheme.box(Color("15100c"), UITheme.LINE, 0, 0, 8)
	tb.border_width_bottom = 2
	tb.border_color = UITheme.GOLD.darkened(0.45)
	tb.shadow_color = Color(0, 0, 0, 0.5)
	tb.shadow_size = 12
	top.add_theme_stylebox_override("panel", tb)
	hud.add_child(top)
	hud.resized.connect(func():
		if hud.visible and not Game.facs.is_empty():
			_fit_top())
	var bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	top_emblem = Emblem.new("", 40)
	bar.add_child(top_emblem)
	top_name = Label.new()
	top_name.add_theme_font_override("font", serif)
	top_name.add_theme_font_size_override("font_size", 24)
	top_name.add_theme_color_override("font_color", Color("f6e7c4"))
	bar.add_child(top_name)
	top_info = Label.new()
	top_info.add_theme_color_override("font_color", GOLD)
	top_info.add_theme_font_size_override("font_size", 15)
	bar.add_child(top_info)
	top_res = HBoxContainer.new()
	top_res.add_theme_constant_override("separation", 6)
	top_res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(top_res)
	for b in [["자동 내정", _on_auto, "auto"], ["외교", _on_diplomacy, "diplomacy"], ["무역", _on_trade, "market"], ["기술", _on_tech, "learn"], ["연표", _on_chronicle, "chronicle"], ["족보", _on_family, "family"], ["백과", _on_encyclopedia, "book"], ["도움말", _on_help, ""], ["메뉴", _on_menu, ""], ["턴 종료", _on_end_turn, "end_turn"]]:
		var btn = Button.new()
		btn.text = b[0]
		btn.icon = Art.icon(b[2]) if b[2] != "" else null
		btn.add_theme_constant_override("icon_max_width", 26)
		btn.custom_minimum_size = Vector2(92, 42)
		btn.pressed.connect(b[1])
		bar.add_child(btn)
		if btn.icon != null and b[0] != "턴 종료":
			top_btns.append([btn, b[0]])
		if b[0] == "턴 종료":
			end_btn = btn
			spots["end"] = btn
			btn.custom_minimum_size = Vector2(120, 42)
			btn.add_theme_font_override("font", serif)
			btn.add_theme_font_size_override("font_size", 18)
			UITheme.accent(btn)
		if b[0] == "메뉴":
			btn.custom_minimum_size = Vector2(64, 42)
			btn.tooltip_text = GameMenu.TIP
		if b[0] == "도움말":
			btn.custom_minimum_size = Vector2(72, 42)
			btn.tooltip_text = "게임 방법과 화면 설명 (F1)"
			spots["help"] = btn
		if b[0] == "외교":
			dip_btn = btn
			spots["dip"] = btn
		if b[0] == "무역":
			trade_btn = btn
			spots["trade"] = btn
		if b[0] == "기술":
			tech_btn = btn
			spots["tech"] = btn
		if b[0] == "자동 내정":
			auto_btn = btn
		btn.set_meta("wide", btn.custom_minimum_size.x)

	# 오른쪽 패널
	var side = PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_W
	side.offset_top = 58
	_keep_wheel(side)
	var sb = UITheme.box(Color(0.09, 0.07, 0.05, 0.96), UITheme.LINE, 0, 0, 14)
	sb.border_width_left = 2
	sb.border_color = UITheme.GOLD.darkened(0.5)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 16
	side.add_theme_stylebox_override("panel", sb)
	hud.add_child(side)
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	side.add_child(col)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	side_scroll = scroll
	var inner = VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 10)
	scroll.add_child(inner)
	side_box = VBoxContainer.new()
	side_box.add_theme_constant_override("separation", 8)
	inner.add_child(side_box)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.visible = false
	inner.add_child(info)
	cmd_grid = GridContainer.new()
	cmd_grid.columns = 3
	cmd_grid.add_theme_constant_override("h_separation", 6)
	cmd_grid.add_theme_constant_override("v_separation", 6)
	inner.add_child(cmd_grid)
	side_low = VBoxContainer.new()
	side_low.add_theme_constant_override("separation", 8)
	inner.add_child(side_low)
	var log_panel = PanelContainer.new()
	log_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	log_panel.add_theme_stylebox_override("panel", UITheme.box(Color("100c09"), Color("3a2f22"), 1, 3, 8))
	col.add_child(log_panel)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.custom_minimum_size = Vector2(0, 104)
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 14)
	var log_col = VBoxContainer.new()
	log_col.add_theme_constant_override("separation", 4)
	log_panel.add_child(log_col)
	crown_log_only = _load_crown_log_only() or Taster.on()     # 짧은 맛보기에서는 먼 나라 왕의 소식으로 흐름을 끊지 않는다
	crown_cb = _crown_check("왕 교체는 로그로만 보기")
	crown_cb.add_theme_font_size_override("font_size", 13)
	log_col.add_child(crown_cb)
	log_col.add_child(log_box)

	trial_strip = TrialWindow.Strip.new(self, Game, PANEL_W)
	hud.add_child(trial_strip)

	title_screen = Control.new()
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_keep_wheel(title_screen)
	ui.add_child(title_screen)


## 이 화면 위에서 굴린 휠이 뒤의 지도까지 가지 않게 한다. 휠은 MOUSE_FILTER_STOP이어도 기본으로 뒤로 넘어가므로,
## 지도를 덮는 패널을 새로 만들면 맨 바깥 것에 불러 준다 (안쪽 목록은 그대로 굴러간다).
func _keep_wheel(c: Control) -> void:
	c.mouse_force_pass_scroll_events = false


func _box(c: Color, radius: int = 0) -> StyleBoxFlat:
	return UITheme.box(c, Color(0, 0, 0, 0), 0, radius, 10)


## 자원 칩: 아이콘(있으면)과 값.
func _chip(icon_name: String, label: String, value: String, col: Color = UITheme.INK) -> Control:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("0f0b08"), Color("3a2f22"), 1, 10, 4))
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	p.add_child(h)
	var t = Art.icon(icon_name)
	if t != null:
		var tr = TextureRect.new()
		tr.texture = t
		tr.custom_minimum_size = Vector2(30, 30)
		p.tooltip_text = label
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	else:
		var l0 = Label.new()
		l0.text = label
		l0.add_theme_color_override("font_color", MUTE)
		l0.add_theme_font_size_override("font_size", 13)
		h.add_child(l0)
	var l = Label.new()
	l.text = value
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", 15)
	h.add_child(l)
	return p


func _show_title(force_bg: String = "") -> void:
	Bgm.scene("title")
	Game.close()
	if not GameData.mods.is_empty():
		_drop_options()
	I18n.corp = null
	hud.visible = false
	title_screen.visible = true
	for ch in title_screen.get_children():
		ch.queue_free()
	camera.position = GameData.project(127.2, 38.7)
	camera.zoom = Vector2(1.05, 1.05)
	# 시작 화면 배경: assets/art/ui/title_bg* 중 하나를 무작위로 (파일을 넣으면 자동으로 늘어난다)
	# 근대·현대처럼 그 시대의 그림(ui/title_<시대>*)이 있으면 그것을 쓴다
	var bgs: Array = Art.pool("ui", "title_" + sel_era)
	if bgs.is_empty():
		bgs = Art.pool("ui", "title_bg")
	elif not force_bg in bgs:
		force_bg = ""
	var bg_path: String = (force_bg if force_bg != "" else bgs.pick_random()) if not bgs.is_empty() else ""
	var bg_tex: Texture2D = Art.tex(bg_path) if bg_path != "" else null
	if bg_tex != null:
		var bg = TextureRect.new()
		bg.texture = bg_tex
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		title_screen.add_child(bg)
	var shade = ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm = ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/title_mist.gdshader")
	sm.set_shader_parameter("art_mode", bg_tex != null)
	shade.material = sm
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_screen.add_child(shade)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	if bg_tex != null:
		# 그림이 있으면 위쪽 가운데의 빈 하늘에 제목을, 그 아래 가운데에 메뉴를 놓는다
		var col = MarginContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.add_theme_constant_override("margin_top", 28)
		title_screen.add_child(col)
		var hc = HBoxContainer.new()
		hc.alignment = BoxContainer.ALIGNMENT_CENTER
		hc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 줄이 늘어 화면보다 길어지면 아래 단추까지 굴려서 볼 수 있게
		var ts = ScrollContainer.new()
		ts.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		ts.add_child(hc)
		col.add_child(ts)
		v.custom_minimum_size = Vector2(520, 0)
		hc.add_child(v)
	else:
		var center = CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		title_screen.add_child(center)
		v.custom_minimum_size = Vector2(820, 0)
		center.add_child(v)
	var narrow: bool = bg_tex != null
	# 제목 자리(위쪽 가운데)가 밝으면 먹색 글씨, 어두우면 밝은 글씨
	var ink_title: bool = narrow and Art.brightness(bg_tex, Rect2(0.33, 0.05, 0.34, 0.3)) > 0.55
	var hanja = Label.new()
	hanja.text = "海 東 天 下"
	hanja.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hanja.add_theme_font_override("font", serif)
	hanja.add_theme_font_size_override("font_size", 20)
	hanja.add_theme_color_override("font_color", Color("a33a26") if ink_title else Color(GOLD, 0.9))
	# 영어 이름은 "Haedong Chonha: Realm East of the Sea"다. 뒤쪽을 제목 아래에 두고, 줄이 늘지 않게 한자 줄은 뺀다
	var en: bool = I18n.lang == "en"
	if en:
		hanja.free()
	else:
		v.add_child(hanja)
	# 언어 단추는 메뉴를 밀어 내리지 않게 오른쪽 위 구석에 따로 놓는다
	var langs := Lang.row(true)
	langs.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	langs.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	langs.offset_top = 16
	langs.offset_right = -18
	langs.offset_left = -18
	langs.visible = not Taster.on()
	title_screen.add_child(langs)
	var t = Label.new()
	t.text = "해동천하"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", serif)
	t.add_theme_font_size_override("font_size", 84 if narrow else 104)
	t.add_theme_color_override("font_color", Color("2a1d12") if ink_title else Color("f6e7c4"))
	t.add_theme_color_override("font_shadow_color", Color(0.95, 0.88, 0.72, 0.5) if ink_title else Color(0, 0, 0, 0.8))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 6)
	t.add_theme_constant_override("shadow_outline_size", 18)
	v.add_child(t)
	if en:
		t.add_theme_font_size_override("font_size", 74 if narrow else 92)
		var sub = Label.new()
		sub.text = "Realm East of the Sea"
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_override("font", serif)
		sub.add_theme_font_size_override("font_size", 24)
		sub.add_theme_color_override("font_color", Color("2a1d12") if ink_title else Color("f6e7c4"))
		sub.add_theme_color_override("font_shadow_color", Color(0.95, 0.88, 0.72, 0.6) if ink_title else Color(0, 0, 0, 0.8))
		sub.add_theme_constant_override("shadow_offset_x", 0)
		sub.add_theme_constant_override("shadow_offset_y", 1)
		sub.add_theme_constant_override("shadow_outline_size", 10)
		v.add_child(sub)
	var rule = ColorRect.new()
	rule.color = Color("8a6a3a", 0.8) if ink_title else Color(GOLD, 0.6)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	if Taster.on():
		TasterScreen.menu(self, v)     # 맛보기판은 고를 것이 없다 (docs/taster.md)
		return
	# 현대는 나라가 아니라 기업이 주인공이라 규칙과 화면이 따로 있다 (corp_screen.gd)
	var corp: bool = GameData.era_def(sel_era).get("kind", "") == "corp"
	if GameData.era_id != sel_era:
		GameData.load_era(sel_era)
		if not corp:
			_ensure_map()
	map_view.visible = not corp
	# 시대 고르기: 준비된 시대만 누를 수 있다
	var era_row = HBoxContainer.new()
	era_row.alignment = BoxContainer.ALIGNMENT_CENTER
	era_row.add_theme_constant_override("separation", 6)
	for e in GameData.eras:
		var eb = Button.new()
		var ready: bool = e["status"] == "ready"
		eb.text = e["name"] if ready else e["name"] + " · 준비 중"
		eb.tooltip_text = "%s (%s)\n%s" % [e["name"], e["years"], e["tagline"]]
		eb.disabled = not ready
		eb.toggle_mode = true
		eb.button_pressed = e["id"] == sel_era
		eb.add_theme_font_size_override("font_size", 14)
		eb.pressed.connect(func():
			if e["id"] != sel_era:
				sel_era = e["id"]
				_show_title(bg_path if bg_path.begins_with("ui/title_bg") else ""))
		era_row.add_child(eb)
	v.add_child(era_row)
	# 시작 방식: 국가 / 가문 / 인물
	var mode_row = HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 6)
	var modes = [["clan", "가문으로 시작", "가문을 고르고 그 가문의 한 사람을 주인공으로 움직입니다. 왕·대신·장수·성주·상인·기술자·하인·노예 무엇이든 될 수 있습니다. 가문을 일으켜 오래 살아남는 것이 목표입니다."],
			["nation", "나라로 시작 (자유)", "나라 하나를 통째로 맡습니다. 나라가 망하면 끝납니다."]]
	if not GameData.life_scenarios.is_empty():
		modes.insert(1, ["life", "인물의 일생 (시험판)", "실존 인물 한 사람이 되어 그의 일생을 삽니다. 역사대로 살지, 역사를 비틀지는 고르기 나름입니다."])
	elif sel_mode == "life":
		sel_mode = "clan"
	for m in modes:
		var mb = Button.new()
		mb.text = m[1]
		mb.tooltip_text = m[2]
		mb.toggle_mode = true
		mb.button_pressed = m[0] == sel_mode
		mb.add_theme_font_size_override("font_size", 14)
		mb.pressed.connect(func():
			if m[0] != sel_mode:
				sel_mode = m[0]
				_show_title(force_bg if force_bg != "" else bg_path))
		mode_row.add_child(mb)
	mode_row.visible = not corp
	v.add_child(mode_row)
	# 인물 규모: 핵심 / 표준 / 전체. 이 시대에 더 넣을 인물이 있을 때만 보인다
	var counts: Dictionary = GameData.roster_counts()
	if counts[3] > counts[1]:
		var roster_row = HBoxContainer.new()
		roster_row.alignment = BoxContainer.ALIGNMENT_CENTER
		roster_row.add_theme_constant_override("separation", 6)
		for k in GameData.ROSTER:
			var rb = Button.new()
			rb.text = "인물 %s %d명" % [GameData.ROSTER[k][0], counts[k]]
			rb.tooltip_text = GameData.ROSTER[k][1]
			rb.toggle_mode = true
			rb.button_pressed = k == GameData.roster
			rb.add_theme_font_size_override("font_size", 14)
			rb.pressed.connect(func():
				if k != GameData.roster:
					GameData.roster = k
					GameData.load_era(sel_era)
				_show_title(force_bg if force_bg != "" else bg_path))
			roster_row.add_child(rb)
		v.add_child(roster_row)
	var sub = Label.new()
	sub.text = GameData.era_def(sel_era).get("tagline", "")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color("f1e6cc"))
	sub.add_theme_font_size_override("font_size", 18)
	if narrow:
		# 그림 위에서도 읽히도록 부제는 어두운 띠 위에
		var sp = PanelContainer.new()
		sp.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.06, 0.045, 0.78), Color(0, 0, 0, 0), 0, 4, 6))
		sp.add_child(sub)
		v.add_child(sp)
	else:
		v.add_child(sub)
	var gap = Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	v.add_child(gap)
	var grid = GridContainer.new()
	grid.columns = 1 if narrow else 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for f in (GameData.factions if sel_mode != "life" else []):
		if not f["playable"]:
			continue
		grid.add_child(_faction_card(f, Vector2(520, 80) if narrow else Vector2(403, 108)))
	if corp:
		CorpScreen.title_cards(self, grid)
	if sel_mode == "life":
		for sc in GameData.life_scenarios:
			var sb = Button.new()
			sb.text = "%s\n%d년 · %s" % [sc["title"], int(sc["year"]), sc["desc"]]
			sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sb.custom_minimum_size = Vector2(520 if narrow else 380, 84)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.add_theme_font_size_override("font_size", 15)
			sb.pressed.connect(_start_life.bind(sc))
			grid.add_child(sb)
	var note = Label.new()
	note.text = "나오는 기업과 총수는 모두 가상입니다." if corp else "중국·일본·북방의 세력은 컴퓨터가 맡습니다."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", Color("fff4d6"))
	note.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.9))
	note.add_theme_constant_override("outline_size", 3 if narrow else 0)
	note.add_theme_font_size_override("font_size", 14)
	v.add_child(note)
	var eb = Button.new()
	eb.text = "인물 백과 · 사료로 보는 실제 역사"
	Art.set_icon(eb, "book")
	eb.custom_minimum_size = Vector2(0, 40)
	eb.pressed.connect(_on_encyclopedia)
	v.add_child(eb)
	var sb2 = Button.new()
	sb2.text = "옵션"
	sb2.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sb2.offset_left = -270
	sb2.offset_right = -160
	sb2.offset_top = -62
	sb2.offset_bottom = -20
	sb2.pressed.connect(func(): _show_options([]))
	title_screen.add_child(sb2)
	var mb2 = Button.new()
	mb2.text = "창작마당"
	mb2.tooltip_text = "플레이어가 만든 인물, 사건, 그림, 곡을 켜고 끕니다."
	mb2.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mb2.offset_left = -430
	mb2.offset_right = -280
	mb2.offset_top = -62
	mb2.offset_bottom = -20
	mb2.pressed.connect(func():
		await ModWindow.open(self)
		_show_title(force_bg if force_bg != "" else bg_path))
	title_screen.add_child(mb2)
	var fb = Button.new()
	fb.text = "업적"
	fb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fb.offset_left = -560
	fb.offset_right = -440
	fb.offset_top = -62
	fb.offset_bottom = -20
	fb.pressed.connect(func(): FeatsWindow.open(self))
	title_screen.add_child(fb)
	var cb2 = Button.new()
	cb2.text = "도전"
	cb2.tooltip_text = "시작과 목표와 기한이 정해진 짧은 판"
	cb2.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cb2.offset_left = -690
	cb2.offset_right = -570
	cb2.offset_top = -62
	cb2.offset_bottom = -20
	cb2.pressed.connect(func(): TrialWindow.open(self))
	title_screen.add_child(cb2)
	var qb = Button.new()
	qb.text = "게임 종료"
	qb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	qb.offset_left = -150
	qb.offset_right = -20
	qb.offset_top = -62
	qb.offset_bottom = -20
	qb.pressed.connect(func(): GameMenu.quit.call())     # 놀이를 시작하기 전이라 묻지 않고 끈다
	title_screen.add_child(qb)
	if FileAccess.file_exists(Game.SAVE_PATH) and not corp:
		var lb = Button.new()
		lb.text = "저장된 게임 이어하기"
		Art.set_icon(lb, "save")
		lb.custom_minimum_size = Vector2(0, 44)
		lb.pressed.connect(func():
			if Game.load_game():
				sel_era = Game.era_id
				_ensure_map()
				_enter_game()
				if Game.over:   # 끝난 판이면 엔딩을 다시 보여 준다
					_after_events())
		v.add_child(lb)


## 시작 화면의 세력 카드: 문장, 이름, 시작 형편(나라마다 다른 처음의 처지. 난이도 설정과는 다르다), 소개.
func _faction_card(f: Dictionary, min_size: Vector2) -> Button:
	var col = Color(f["color"])
	var b = Button.new()
	b.custom_minimum_size = min_size
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n = UITheme.box(Color(0.08, 0.06, 0.045, 0.88), Color("4a3a28"), 1, 4, 12)
	n.border_width_left = 5
	n.border_color = col.darkened(0.1)
	var h = UITheme.box(Color(0.13, 0.09, 0.06, 0.95), GOLD, 1, 4, 12)
	h.border_width_left = 5
	h.shadow_color = Color(col, 0.45)
	h.shadow_size = 14
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.pressed.connect(_start.bind(f["id"]))
	var row = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14; row.offset_right = -12; row.offset_top = 8; row.offset_bottom = -8
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var em = Emblem.new(f["id"], 64)
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(em)
	var tv = VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_theme_constant_override("separation", 2)
	row.add_child(tv)
	var hr = HBoxContainer.new()
	hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(hr)
	var nm = Label.new()
	nm.text = f["name"]
	nm.add_theme_font_override("font", serif)
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", Color("f6e7c4"))
	hr.add_child(nm)
	var dl = Label.new()
	dl.text = "  시작 형편 " + f["difficulty"]
	dl.add_theme_color_override("font_color", {"쉬움": Color("9fd08a"), "보통": GOLD, "어려움": Color("f0a48f")}.get(f["difficulty"], MUTE))
	dl.add_theme_font_size_override("font_size", 14)
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.add_child(dl)
	var ds = Label.new()
	ds.text = f["desc"]
	ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ds.add_theme_color_override("font_color", Color("d8cab0"))
	ds.add_theme_font_size_override("font_size", 15)
	tv.add_child(ds)
	# 소개가 두세 줄이면 카드도 그만큼 길어진다 (단추는 안에 든 것의 높이를 스스로 따르지 않는다)
	row.minimum_size_changed.connect(func(): b.custom_minimum_size.y = maxf(min_size.y, row.get_combined_minimum_size().y + 16.0))
	return b


## 시작 화면에 이 판의 가상 설정과 꾸러미를 남기지 않는다.
func _drop_options() -> void:
	GameData.mods = []
	GameData.variant = ""
	GameData.load_era(sel_era)


## 시작 설정: 이 시대에 고를 수 있는 가상 설정(era.json variants의 option)과 이야기 꾸러미(창작마당에서 켠 것)를 켜고 끈다.
## 없으면 묻지 않는다. 취소하면 false. 인물의 일생(life)은 역사를 흘려보내고 시작하므로 판도를 바꾸는 것은 뺀다.
func _pick_options(life: bool = false) -> bool:
	GameData.variant = ""
	GameData.mods = []
	var packs: Array = Mods.stories_for(sel_era).filter(func(p): return not (life and Mods.starts(p, sel_era)))
	var opts: Array = GameData.era.get("variants", []).filter(func(v): return v.has("option") and not life)
	if opts.is_empty() and packs.is_empty():
		return true
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var checks: Array = []
	for v in opts:
		var cb = CheckBox.new()
		# 빈 칸 그림이 어두워 잘 안 보이므로 켜고 끈 것을 글로도 적는다
		cb.text = v["option"] + " · 끔"
		cb.toggled.connect(func(on): cb.text = v["option"] + (" · 켬" if on else " · 끔"))
		cb.set_meta("id", v["id"])
		checks.append(cb)
		box.add_child(cb)
		box.add_child(_text("[color=#b9aa92]%s[/color]" % v["desc"]))
	var pack_checks: Array = []
	if not packs.is_empty():
		box.add_child(_section("창작마당에서 켠 이야기"))
		box.add_child(_text("[color=#b9aa92]이야기를 하나라도 켜고 시작한 판에서는 업적을 얻지 못합니다.[/color]"))
	for p in packs:
		var cb = CheckBox.new()
		cb.text = "%s · 만든 사람 %s" % [p.info["name"], p.info["author"]]
		cb.set_meta("pack", p)
		box.add_child(cb)
		pack_checks.append(cb)
		if Mods.starts(p, sel_era):
			box.add_child(_text("[color=#b9aa92]%s[/color]" % ("시작 판도: %s. %s" % [p.story["start"]["name"], p.story["start"]["desc"]])))
			checks.append(cb)      # 다른 판도와 함께 켤 수 없다
		else:
			if p.info["desc"] != "":
				box.add_child(_text("[color=#b9aa92]%s[/color]" % p.info["desc"]))
			cb.button_pressed = true
	for cb in checks:
		# 판도는 한 번에 하나만 켤 수 있다
		cb.toggled.connect(func(on):
			if on:
				for o in checks:
					if o != cb:
						o.button_pressed = false)
	if not await _wait(_dialog("시작 설정", box, "시작", "취소")):
		return false
	for cb in checks:
		if cb.button_pressed and cb.has_meta("id"):
			GameData.variant = cb.get_meta("id")
	for cb in pack_checks:
		if cb.button_pressed:
			GameData.mods.append(cb.get_meta("pack").snapshot())
	return true


func _start(fid: String) -> void:
	var pick: Array = []
	var fx = "silrok"
	# 꾸러미의 인물과 가문도 고를 수 있게 시작 설정을 먼저 묻는다
	if not await _pick_options():
		return
	GameData.load_era(sel_era)
	if sel_mode == "clan":
		pick = await _pick_clan(fid)
		if pick.is_empty():
			_drop_options()
			return
		fx = await _pick_fixity()
		if fx == "":
			_drop_options()
			return
	var dif := await _pick_difficulty(sel_mode == "clan")
	if dif.is_empty():
		_drop_options()
		return
	Game.new_game(fid, sel_era)
	Game.fixity = fx
	_take_vows()
	Difficulty.begin(Game, dif)
	if sel_mode == "clan":
		var hero_id: String = pick[1]
		if pick[0] == "":
			hero_id = Game.found_clan(pick[2], pick[3], pick[4])
			pick[0] = Game.people[hero_id]["clan"]
		Game.start_clan(pick[0], hero_id)
	_ensure_map()
	_enter_game()
	await _show_stories()
	if sel_mode == "clan":
		var g: Dictionary = Game.people[Game.hero]
		await _message("%s의 이야기" % GameData.clans[Game.lead]["name"],
			"%d년. 주인공은 %s, 지금은 %s입니다.\n나라들은 저마다 움직이고, 주인공은 계절마다 두 가지 일을 합니다. 왕이 되면 나라 전체를, 성주가 되면 자기 성을 명령할 수 있습니다.\n공을 쌓아 벼슬에 오르고, 재산을 모으고, 자녀를 얻어 가문을 일으키십시오. 주인공이 죽으면 자녀가, 자녀가 없으면 가문의 다른 사람이 뒤를 잇습니다. 가문이 끊기면 끝입니다." % [
				Game.start_year, g["name"], Game.role(g)])
		return
	await _message("%s의 군주가 되었습니다" % Game.fname(fid),
		"%d년 봄. 도시를 눌러 내정·군사·인사 명령을 내리고, 위쪽 버튼으로 외교와 연표를 봅니다.\n실존 인물은 역사 속 시기에 맞춰 등장하고 세상을 떠납니다. %s\n%s은(는) %d년까지이고, 그때의 판도가 다음 시대의 출발점이 됩니다." % [
			Game.start_year, GameData.era.get("goal_text", ""), GameData.era["name"], int(GameData.era["end_year"])])


## 역사 고정도 고르기. 닫으면 "".
func _pick_fixity() -> String:
	var ids = Game.FIXITY.keys()
	var i = await _pick_list("역사 고정도", "다른 인물들이 역사를 얼마나 따를까요? 주인공과 그 가문이 겪는 갈림길은 어느 쪽이든 직접 고릅니다.",
		ids.map(func(k): return "%s · %s" % [Game.FIXITY[k][0], Game.FIXITY[k][1]]))
	return "" if i < 0 else ids[i]


## 난이도 고르기: 세 단계 가운데 하나, 또는 다섯 칸을 따로. {칸: 단계}를 돌려주고, 닫으면 {}.
## 스스로 거는 제약도 여기서 고른다 (vow_picks). clan이면 가문과 주인공이 있는 시작이다.
func _pick_difficulty(clan := false) -> Dictionary:
	vow_picks = []
	var ls: Array = Difficulty.levels()
	var opts: Array = ls.map(func(l): return "%s · %s" % [l["name"], l["desc"]])
	opts.append("직접 맞추기 · 싸움, 살림, 재해, 외교, 조정을 따로 고릅니다.")
	opts.append("")
	var i := ls.size() + 1
	while i == ls.size() + 1:
		opts[-1] = "제약 걸기 · 지키면 결산 창에 표가 남습니다." if vow_picks.is_empty() else "제약 걸기 · 지금 %d가지를 걸었습니다." % vow_picks.size()
		i = await _pick_list("난이도", "얼마나 어렵게 할까요? 놀다가 ESC 메뉴의 옵션에서 언제든 바꿀 수 있습니다. 어느 단계든 컴퓨터 나라가 공짜로 금이나 병사를 얻지는 않습니다.", opts)
		if i == ls.size() + 1:
			await _pick_vows(clan)
	if i < 0:
		return {}
	var picks := {}
	for k in Difficulty.knobs():
		picks[k["id"]] = ls[i]["id"] if i < ls.size() else Difficulty.NORMAL
	if i == ls.size():
		var box = VBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		for k in Difficulty.knobs():
			box.add_child(_difficulty_row(k, picks[k["id"]], func(l): picks[k["id"]] = l))
		if not await _wait(_dialog("난이도 직접 맞추기", box, "확인", "취소")):
			return {}
	return picks


## 스스로 거는 제약 고르기. 어겨도 벌은 없고 표만 사라진다.
func _pick_vows(clan: bool) -> void:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_wide_hint("건 제약을 끝까지 지키면 결산 창에 표가 남습니다. 어겨도 벌은 없고, 판은 그대로 이어집니다."))
	var checks: Array = []
	for w in Trials.vows_for(clan):
		var cb = CheckBox.new()
		cb.text = w["name"]
		cb.button_pressed = w["id"] in vow_picks
		cb.set_meta("id", w["id"])
		checks.append(cb)
		box.add_child(cb)
		box.add_child(_wide_hint(w["desc"]))
	if await _wait(_dialog("제약 걸기", box, "확인", "취소")):
		vow_picks = checks.filter(func(c): return c.button_pressed).map(func(c): return c.get_meta("id"))


func _take_vows() -> void:
	for id in vow_picks:
		Game.vows[id] = true
	vow_picks = []


## 난이도 한 칸: 이름과 고르개. told면 아래에 무엇이 달라지는지 적는다
func _difficulty_row(k: Dictionary, now: String, on_pick: Callable, told := true) -> Control:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var row = HBoxContainer.new()
	var name_lb = Label.new()
	name_lb.text = k["name"]
	name_lb.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_lb)
	var ob = OptionButton.new()
	for l in Difficulty.levels():
		ob.add_item(l["name"])
		if l["id"] == now:
			ob.select(ob.item_count - 1)
	ob.custom_minimum_size = Vector2(150, 0)
	ob.item_selected.connect(func(i): on_pick.call(Difficulty.levels()[i]["id"]))
	row.add_child(ob)
	v.add_child(row)
	ob.tooltip_text = k["desc"]
	if told:
		v.add_child(_wide_hint(k["desc"]))
	return v


## 인물의 일생: 그 인물이 등장하는 해까지 역사를 흘려보낸 뒤 주인공으로 시작한다.
func _start_life(sc: Dictionary) -> void:
	if not await _pick_options(true):
		return
	var fx = await _pick_fixity()
	if fx == "":
		_drop_options()
		return
	var dif := await _pick_difficulty(true)
	if dif.is_empty():
		_drop_options()
		return
	var ally_f = "silla"
	for f in GameData.factions:
		if f["playable"]:
			ally_f = f["id"]
			break
	Game.new_game(ally_f, sel_era)
	Game.fixity = fx
	_take_vows()
	Difficulty.begin(Game, dif)
	var wait = _dialog("역사가 흐르는 중", _text("%d년부터 %d년까지의 역사를 흘려보내고 있습니다..." % [Game.year(), int(sc["year"])]))
	wait.get_ok_button().visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var n0: int = Game.chron.size()
	await Game.skip_to(int(sc["year"]))
	wait.hide()
	wait.queue_free()
	var pid: String = sc["person"]
	Game.start_clan(sc["clan"], pid)
	var g: Dictionary = Game.people[pid]
	var alive: bool = Game._lives(pid)
	if not alive:
		Game.follow_line()
	_ensure_map()
	_enter_game()
	var marks: Array = Game.chron.slice(n0).filter(func(c): return c.get("k", "") in ["fork", "lost"]).map(func(c): return "· %s %s" % [c["d"], c["t"]])
	var text = "%d년, 고정도 %s.\n" % [Game.year(), Game.FIXITY[fx][0]]
	if alive:
		text += "주인공 %s, 지금은 %s입니다.\n%s\n\n살아가다 보면 일생의 갈림길이 찾아옵니다. 역사대로 갈지, 다른 길을 갈지 고르십시오." % [g["name"], Game.role(g), g.get("bio", "")]
	else:
		text += "역사가 달라져 %s은(는) 이미 세상에 없습니다. 가문의 다른 사람이 이야기를 잇습니다." % g["name"]
	if not marks.is_empty():
		text += "\n\n그동안 실제 역사와 달라진 일:\n" + "\n".join(marks.slice(-6))
	await _message(sc["title"], text)
	await _after_events()


## 가문 고르기: [가문 id, 주인공 id] 또는 새 가문이면 ["", "", 성씨, 신분, 고향 성]. 취소하면 [].
func _pick_clan(fid: String) -> Array:
	var y: int = int(GameData.era["start_year"])
	var act: Array = GameData.people.filter(func(p): return p["faction"] == fid and p["clan"] != null and int(p["appear"]) <= y and int(p["death"]) > y)
	var clans: Array = []
	var labels: Array = []
	for p in act:
		if p["clan"] in clans:
			continue
		clans.append(p["clan"])
		var c: Dictionary = GameData.clans.get(p["clan"], {})
		labels.append("%s · %d명 · %s" % [c.get("name", p["clan"]), act.filter(func(q): return q["clan"] == p["clan"]).size(), c.get("desc", "")])
	labels.append("새 가문을 세운다 · 귀족·평민·상인·기술자·하인·노예 가운데 하나로 시작")
	var i = await _pick_list("가문 고르기", "%s 땅에서 시작합니다. 어느 가문의 이야기를 쓸까요?" % GameData.faction_def(fid)["name"], labels)
	if i < 0:
		return []
	if i < clans.size():
		var members: Array = act.filter(func(q): return q["clan"] == clans[i])
		members.sort_custom(func(a, b): return (1 if a["ruler"] else 0) > (1 if b["ruler"] else 0) or (a["ruler"] == b["ruler"] and _ssum(a) > _ssum(b)))
		var ml: Array = members.map(func(p): return "%s%s · 통%d 무%d 지%d 정%d 매%d" % [p["name"], " (왕)" if p["ruler"] else "",
			p["stats"]["lead"], p["stats"]["war"], p["stats"]["int"], p["stats"]["pol"], p["stats"]["cha"]])
		var j = await _pick_list("주인공 고르기", "%s에서 누구를 주인공으로 삼을까요?" % GameData.clans[clans[i]]["name"], ml)
		return [] if j < 0 else [clans[i], members[j]["id"]]
	var cls_ids = ["noble", "commoner", "merchant", "artisan", "servant", "slave"]
	var cls_lab = ["몰락한 귀족 · 하급 관리로 시작", "평민 · 농사, 입대", "상인 · 장사로 재산을 모아 벼슬을 산다", "기술자 · 물건을 만든다", "하인 · 면천을 꿈꾼다", "노예 · 도망치거나 속량한다"]
	var k = await _pick_list("신분 고르기", "새 가문의 시조는 어떤 신분입니까?", cls_lab)
	if k < 0:
		return []
	var own: Array = GameData.map["cities"].filter(func(c): return c["owner"] == fid)
	var ci = await _pick_list("고향 고르기", "어느 성에서 시작합니까?", own.map(func(c): return c["name"]))
	if ci < 0:
		return []
	# 그 나라·시대에 기록된 성씨 (data/world/surnames.json). 기록이 없는 세력은 흔한 성씨에서 고른다.
	var opts: Array = GameData.surnames_for(fid)
	var note: String = "%s에 기록된 성씨입니다." % GameData.faction_def(fid)["name"]
	if opts.is_empty():
		note = ""
		opts = ["김", "이", "박", "최", "정", "장", "윤", "한", "신", "오", "조", "임", "강", "송"].map(func(x): return {"surname": x, "label": x})
	var si = await _pick_list("성씨 고르기", "가문의 성씨를 고르십시오. " + note, opts.map(func(o): return o["label"]))
	if si < 0:
		return []
	return ["", "", opts[si]["surname"], cls_ids[k], own[ci]["id"]]


func _ssum(p: Dictionary) -> int:
	var s: Dictionary = p["stats"]
	return int(s["lead"]) + int(s["war"]) + int(s["int"]) + int(s["pol"]) + int(s["cha"])

## 세로 목록에서 하나 고르기. 고른 번호, 닫으면 -1.
## pics는 앞 항목부터 차례로 붙일 초상화 (모자라거나 빈칸이면 글만)
func _pick_list(title: String, text: String, options: Array, pics: Array = []) -> int:
	var d = AcceptDialog.new()
	d.title = title
	d.ok_button_text = "닫기"
	return await _ask(d, text, options, false, "", pics)


func _enter_game() -> void:
	Bgm.scene("game")
	I18n.corp = null
	title_screen.visible = false
	hud.visible = true
	selected = ""
	_go_home()
	Game.note_circle()
	rebuild_guide()
	_refresh()


## 지금 판과 처지에 맞는 길잡이를 새로 단다.
func rebuild_guide() -> void:
	if guide != null:
		guide.queue_free()
	guide = EraGuide.new(self)
	hud.add_child(guide)


## 우리 도읍을 시작 배율로 비춘다.
func _go_home() -> void:
	map_view.set_zoom(map_view.home_zoom())
	map_view.focus(Game.capital(Game.player))
	if Taster.on():      # 칠 성까지 한눈에 들어오게
		map_view.set_zoom(map_view.home_zoom() * 0.72)
		map_view.move_to((GameData.city_pos["sabi"] + GameData.city_pos["hanseong"]) / 2.0)


# ───────────── 갱신 ─────────────
func _refresh() -> void:
	if Game.facs.is_empty():
		return
	var F: Dictionary = Game.facs[Game.player]
	top_emblem.set_faction(Game.player)
	top_name.text = F["name"]
	top_info.text = "%s · %s" % [Game.date_str(), GameData.era["name"] + ((" · %s 통일" % Game.fname(Game.unified)) if Game.unified != "" else "")
		+ ("" if Game.mode == "nation" else " · " + Game.mode_label())]
	for ch in top_res.get_children():
		top_res.remove_child(ch)   # 남아 있으면 _fit_top이 옛 칸까지 센다
		ch.queue_free()
	if Game.commands_nation():
		top_res.add_child(_chip("gold", "금", str(F["gold"]), Color("f3d98a")))
		top_res.add_child(_chip("food", "군량", str(F["food"]), Color("e9dcc0")))
		top_res.add_child(_chip("troops", "병력", map_view._fmt(Game.total_troops(Game.player)), Color("f0b8a0")))
		top_res.add_child(_chip("def", "성", str(Game.cities_of(Game.player).size())))
	spots.erase("phase")
	for ph in Game.phases:
		var full: String = "%s · 원정군 %s · %d계절" % [ph["name"], map_view._fmt(ph["army"]), ph["waves"]]
		var chip := _chip("attack", "⚔", full, Color("ff9c84"))
		chip.tooltip_text = full
		chip.set_meta("texts", [full, "%s · %d계절" % [map_view._fmt(ph["army"]), ph["waves"]]])   # 자리가 모자라면 짧은 글
		top_res.add_child(chip)
		if ph["target"] == Game.player:
			spots["phase"] = top_res.get_child(-1)
	dip_btn.disabled = Game.dip_used or busy or not Game.commands_nation()
	trade_btn.disabled = busy or not (Game.commands_nation() or not Game.fief().is_empty())
	trade_btn.tooltip_text = "교역 약속을 맺은 나라와 길을 열고, 받아 올 것을 고른다" if not trade_btn.disabled else "나라를 다스리거나 성주일 때 정할 수 있다"
	tech_btn.disabled = busy
	tech_btn.tooltip_text = "연구하는 것: %s · %d계절 남음" % [Tech.def(Game.tech["now"])["name"], Tech.left(Game, Tech.def(Game.tech["now"]), Game.tech["who"])] if Game.tech["now"] != "" else "나라가 가진 기술을 보고, 새 기술을 연구한다"
	# 이번 계절에 명령이 남은 성이 없으면 자동 내정을 누를 수 없다
	auto_btn.disabled = busy or not Game.can_auto_develop()
	auto_btn.tooltip_text = "이번 계절에 명령이 남은 성의 내정을 컴퓨터에게 맡긴다. 성주에게 맡긴 성은 성주가 하므로 뺀다" if not auto_btn.disabled else "이번 계절에 직접 명령할 성이 남아 있지 않다"
	end_btn.disabled = busy
	_fit_top()
	map_view.selected = selected
	map_view.targets = _targets()
	map_view.queue_redraw()
	_refresh_side()
	_fit_side()
	var lines = PackedStringArray()
	for l in Game.log_lines.slice(-60):
		var c = {"good": "e8b64a", "bad": "f0a48f", "info": "9fd0ff"}.get(l["k"], "b9aa92")
		lines.append("[color=#%s]%s[/color]" % [c, l["t"]])
	log_box.text = "\n".join(lines)
	trial_strip.update()
	if guide != null and hud.visible:
		guide.update()


## 위쪽 줄이 화면보다 길면 한 단계씩 좁혀 턴 종료가 밀려나지 않게 한다. 아이콘은 어느 단계에서도 떼지 않는다.
## 0 보통, 1 간격과 글씨를 줄이고 날짜 아래에 주인공을 적는다, 2 더 줄인다, 3 원정군을 짧게 적는다, 4 아이콘이 있는 단추는 글을 떼고 풍선말로 알린다, 5 나라 이름과 수치 사이도 좁힌다
func _fit_top() -> void:
	var bar: HBoxContainer = top_res.get_parent()
	var date: String = top_info.text.replace("\n" + Game.mode_label(), " · " + Game.mode_label())
	for level in 6:
		var small: int = mini(level, 2)
		bar.add_theme_constant_override("separation", [10, 5, 3][small])
		top_info.text = date if level == 0 or Game.mode == "nation" else date.replace(" · " + Game.mode_label(), "\n" + Game.mode_label())
		top_info.add_theme_font_size_override("font_size", 15 if level == 0 else (13 if level < 5 else 11))
		top_name.add_theme_font_size_override("font_size", 24 if level < 5 else 17)
		top_res.add_theme_constant_override("separation", 6 if level < 5 else 2)
		for b in bar.get_children():
			if b is Button and b != end_btn:
				b.add_theme_font_size_override("font_size", [16, 14, 13][small])
				b.add_theme_constant_override("h_separation", 4)
				b.add_theme_constant_override("icon_max_width", [26, 24, 22][small])
				b.custom_minimum_size.x = b.get_meta("wide") if level == 0 else 0.0
		for x in top_btns:
			var bare: bool = level >= 4
			x[0].text = "" if bare else x[1]
			var tip: String = x[0].tooltip_text.trim_prefix(x[1]).trim_prefix("\n")
			x[0].tooltip_text = (x[1] + ("\n" + tip if tip != "" else "")) if bare else tip
		for chip in top_res.get_children():
			if chip.has_meta("texts"):
				chip.get_child(0).get_child(-1).text = chip.get_meta("texts")[1 if level >= 3 else 0]
		# 진행 중에도 줄이 흔들리지 않게 두 글 가운데 넓은 쪽으로 잰다
		end_btn.add_theme_font_size_override("font_size", [18, 16, 15][small])
		end_btn.custom_minimum_size.x = 0
		var wide := 120.0 if level == 0 else 0.0
		for t in ["진행 중…", "턴 종료"]:
			end_btn.text = t
			wide = maxf(wide, end_btn.get_combined_minimum_size().x)
		end_btn.custom_minimum_size.x = wide
		if _wide(bar) + 16.0 <= hud.size.x:
			break
	end_btn.text = "진행 중…" if busy else "턴 종료"
	# 고도는 새 폭으로 한 박자 늦게 늘어놓는다
	await get_tree().process_frame
	(bar.get_parent() as Container).queue_sort()


## 지금 글과 글씨로 필요한 폭. 글씨 크기를 막 바꾼 Label은 고도가 한 박자 뒤에야 폭을 다시 재어, 그 값을 믿으면 같은 줄이 누를 때마다 다른 단계로 바뀐다.
static func _wide(c: Control) -> float:
	if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var font: Font = c.get_theme_font("font")
		var w := 0.0
		for line in I18n.t(c.text).split("\n"):
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
		return maxf(ceilf(w) + 1.0, c.custom_minimum_size.x)
	if c is HBoxContainer or c is PanelContainer:
		var kids: Array = c.get_children().filter(func(x): return x is Control and x.visible and not x.is_queued_for_deletion())
		var sum := 0.0
		for x in kids:
			sum += _wide(x)
		return sum + (c.get_theme_constant("separation") * maxi(0, kids.size() - 1) if c is HBoxContainer else c.get_theme_stylebox("panel").get_minimum_size().x)
	return c.get_combined_minimum_size().x


## 다른 말은 단추의 글이 옆 패널보다 길 수 있다. 줄을 바꿔 패널이 화면 밖으로 넓어지지 않게 한다.
func _fit_side() -> void:
	if I18n.lang == "ko":
		return
	for box in [side_box, cmd_grid, side_low]:
		for b in box.find_children("*", "Button", true, false):
			if b.text != "" and not b.is_queued_for_deletion():
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.add_theme_font_size_override("font_size", mini(b.get_theme_font_size("font_size"), 13 if box == cmd_grid else 15))
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if box == cmd_grid:      # 칸이 좁아 낱말이 잘리지 않게 그림을 줄인다
					b.add_theme_constant_override("icon_max_width", 20)
					b.add_theme_constant_override("h_separation", 2)
					b.add_theme_font_size_override("font_size", 12)


func _refresh_side() -> void:
	for ch in cmd_grid.get_children():
		ch.queue_free()
	for ch in side_box.get_children():
		ch.queue_free()
	for ch in side_low.get_children():
		ch.queue_free()
	for k in spots.keys():
		if ":" in k or k in ["people", "petition", "campaign", "steward", "back"]:
			spots.erase(k)
	if selected == "":
		if Game.mode == "clan":
			_hero_panel()
		else:
			var royal: String = Royal.title(Game, Game.player)
			_side_header(Game.player, Game.fname(Game.player), "군주 %s" % Game.ruler_name(Game.player) + (" · " + royal if royal != "" else ""), _royal_tip())
			side_box.add_child(_party_button())
			side_box.add_child(_talent_button(Game.player))
			_goal_rows()
		if Game.commands_nation():
			_travel_rows("길을 가는 관리", Travel.travellers(Game, Game.player), side_box)
		var hit: Array = Woes.of(Game, Game.player)
		if not hit.is_empty():
			side_box.add_child(_section("재해"))
			for w in hit:
				side_box.add_child(_hint("%s: %s" % [Woes.label(w), Woes.places(Game, w["cities"])]))
		var ctl: Array = Game.controlled_cities()
		if not ctl.is_empty():
			side_box.add_child(_section("명령할 수 있는 성", "지도에서 성을 누르면 명령을 내릴 수 있습니다. 성마다 계절당 명령 횟수는 머무는 장수 수(최대 3)입니다."))
			if Game.commands_nation():
				side_box.add_child(_steward_button())
		for c in ctl:
			var b = Button.new()
			b.text = "%s   병력 %s   민심 %d   %s" % [c["name"], map_view._fmt(c["tr"]), c["loy"], "맡김 · " + Steward.PLANS[c["steward"]["plan"]]["name"] if Steward.on(Game, c)
				else "명령 %d/%d" % [maxi(0, Game.max_act(c) - c["used"]), Game.max_act(c)]]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 34)
			b.add_theme_font_size_override("font_size", 14)
			b.pressed.connect(func():
				selected = c["id"]
				map_view.focus(c["id"])
				_refresh())
			side_box.add_child(b)
		return
	var c: Dictionary = Game.cities[selected]
	var mine: bool = Game.controlled_cities().any(func(x): return x["id"] == c["id"])
	var sub = Game.fname(c["f"])
	if not mine:
		sub += "  ·  관계 %d%s" % [Game.get_rel(Game.player, c["f"]), Game.bond_label(c["f"])]
	if GameData.is_village(c["id"]):
		sub += "  ·  군락"
	var about := PackedStringArray(["인접: " + ", ".join(GameData.adj[selected].map(func(id): return Game.cities[id]["name"]))])
	if GameData.site_text(selected) != "":
		about.append(GameData.site_text(selected))
	_side_header(c["f"], c["name"], sub, "\n".join(about))
	var inc: Dictionary = Game.city_income(c)
	var living: String = "이 %s의 살림: 봄 세금 금 %d · 장터 세금 금 %d/계절 · 가을 추수 군량 %d · 병사가 먹는 군량 %d/계절" % ["군락" if GameData.is_village(c["id"]) else "성", inc["tax"], inc["market"], inc["harvest"], inc["eat"]]
	if c.has("store"):
		# 주인공이 성주인 성: 성 창고와 왕에게 바치는 몫
		var dues: String = "이 성의 세금과 추수는 성 창고에 쌓이고, 병사 군량과 성주 몫(계절마다 금 %d)도 여기서 나갑니다. 봄 세금과 가을 추수(병사가 한 해 먹을 군량을 남긴 나머지) 가운데 왕에게 바치는 몫: %s" % [Game.GOVERNOR_PAY, Game.tribute_label(c, Game.tribute_key())]
		if Game.on_border(c):
			dues += "\n\n" + "남의 나라와 맞닿은 국경 성이라 규정이 %d%%입니다. 군사를 먹이고 성벽을 쌓으라고 왕이 덜어 준 몫입니다. 안쪽 성은 %d%%입니다." % [roundi(Game.tribute_rule(c) * 100), roundi((Game.tribute_rule(c) - Game.TRIBUTE_EDGE + Game.TRIBUTE_RULE) * 100)]
		side_box.add_child(_store_row("성 창고", c["store"], living + "\n\n" + dues))
	elif mine:
		side_box.add_child(_store_row("나라 창고", Game.facs[c["f"]], living + "\n\n" + "금과 군량은 나라 창고 하나에 모입니다. 명령에 드는 금도 여기서 나갑니다."))
	var back = Button.new()
	back.text = "◀ 주인공 화면으로" if Game.mode == "clan" else "◀ 나라 화면으로"
	back.tooltip_text = "지도의 빈 곳을 눌러도 됩니다"
	back.disabled = busy
	back.add_theme_font_size_override("font_size", 13)
	back.pressed.connect(func():
		selected = ""
		_refresh())
	side_box.add_child(back)
	spots["back"] = back
	side_box.add_child(_talent_button(c["f"]))
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	side_box.add_child(grid)
	if not Spy.sees(Game, c["id"]):
		_unknown_city(c, grid)
		return
	grid.add_child(_stat("troops", "병력", map_view._fmt(c["tr"]), -1, Color("f0b8a0")))
	grid.add_child(_stat("pop", "인구", map_view._fmt(c["pop"]), -1, Color("e9dcc0")))
	grid.add_child(_stat("agri", "농업", str(c["agri"]), c["agri"] / float(Game.dev_cap(c["id"], "agri")), Color("9cc27a")))
	grid.add_child(_stat("comm", "상업", str(c["comm"]), c["comm"] / float(Game.dev_cap(c["id"], "comm")), Color("e2c06a")))
	grid.add_child(_stat("def", "울타리" if GameData.is_village(c["id"]) else "성벽", str(c["def"]), c["def"] / float(Game.dev_cap(c["id"], "def")), Color("b9b2a2")))
	grid.add_child(_stat("loy", "민심", str(c["loy"]), c["loy"] / 100.0, Color("e58a6e")))
	grid.add_child(_stat("train", "훈련", str(c["train"]), c["train"] / 100.0, Color("8fb4d8")))
	if mine:
		grid.add_child(_stat("", "명령", "%d / %d" % [maxi(0, Game.max_act(c) - c["used"]), Game.max_act(c)], -1, GOLD))
	if not mine:
		# 나라 창고는 왕이거나 나라로 할 때만 보인다
		var CF: Dictionary = Game.facs[c["f"]]
		side_box.add_child(_noted(_hint("%s 나라 창고: 금 %d · 군량 %d" % [Game.fname(c["f"]), CF["gold"], CF["food"]]) if Game.commands_nation() else _hint("성의 살림"), living))
	if not Spy.open(Game, c["id"]):
		var more: int = Spy.left(Game, c["id"])
		side_box.add_child(_hint("알아낸 사정입니다. %d계절이 지나면 다시 가려집니다." % more))
		if more <= 1:
			_add_spy(c)
	var woe: Dictionary = Woes.at_city(Game, c["id"])
	if not woe.is_empty():
		side_box.add_child(_hint(_woe_text(woe)))
	if mine or c.has("works"):
		side_box.add_child(_works_row(c))
	if c.has("store"):
		if Royal.title(Game, c["f"]) != "":
			side_box.add_child(_noted(_hint("군주 %s" % Game.ruler_name(c["f"]) + " · " + Royal.title(Game, c["f"])), _royal_tip()))
		var tb = Button.new()
		tb.text = "상납 몫 바꾸기"
		Art.set_icon(tb, "tribute")
		tb.disabled = busy
		tb.pressed.connect(func():
			var keys: Array = Game.TRIBUTE.keys()
			var i = await _choose("왕에게 바칠 몫", "봄 세금과 가을 추수 가운데 얼마를 왕에게 바칠까요?",
				keys.map(func(k): return "%s · %s" % [Game.tribute_label(c, k), Game.TRIBUTE[k][2]]))
			if i >= 0:
				Game.set_tribute(keys[i])
			_refresh())
		side_box.add_child(tb)
	var gs = Game.gens_in(selected, c["f"])
	var fr = Game.free_in(selected)
	var cid: String = selected
	var folk: Array = Bonds.people_in(Game, cid)
	if folk.any(func(g): return Bonds.near(Game, g["id"]) or Bonds.commands(Game, g["id"])):
		side_box.add_child(_people_button(cid, "성 안 사람들 %d명 · 만남 %d/%d" % [folk.size(), Game.meet_ap, Bonds.MEET_AP]))
	side_low.add_child(_section("장수 %d명" % gs.size()))
	_add_cards(gs, cid)
	_travel_rows("길을 가다 묵는 사람", Travel.travellers(Game, c["f"]).filter(func(g): return g["c"] == cid), side_low)
	if not fr.is_empty():
		side_low.add_child(_section("재야 %d명" % fr.size()))
		_add_cards(fr, cid)
	if not mine:
		if c["f"] == Game.player:
			side_box.add_child(_noted(_hint("이 성에는 명령을 내릴 수 없습니다."), "주인공이 왕이거나 이 성의 성주일 때만 징병 같은 명령을 내립니다."))
		return
	var can: bool = c["used"] < Game.max_act(c) and not busy
	var F: Dictionary = Game.purse(c)
	var foes: bool = GameData.adj[selected].any(func(id): return Game.cities[id]["f"] != Game.player)
	var friends: bool = GameData.adj[selected].any(func(id): return Game.cities[id]["f"] == Game.player)
	if Game.commands_nation():
		_steward_section(c)
	side_box.add_child(_section("명령"))
	_cmd("개간\n금 80", can and F["gold"] >= 80, func(): _do(Game.cmd_dev(c, "agri"), "farm"), "agri")
	_cmd("상업\n금 80", can and F["gold"] >= 80, func(): _do(Game.cmd_dev(c, "comm"), "market"), "comm")
	_cmd("%s\n금 100" % ("울타리" if GameData.is_village(c["id"]) else "성벽"), can and F["gold"] >= 100, func(): _do(Game.cmd_dev(c, "def"), "wall"), "def")
	_cmd("구휼\n군량 500", can and F["food"] >= 500, func(): _do(Game.cmd_relief(c), "relief"), "relief")
	_cmd("재해 대비\n금 %d부터" % int(Woes.data()["works_cost"][0]), can and Woes.next_work(c) != "", func(): _on_works(c), "craft", "둑과 저수지, 구휼 창고, 의원을 짓는다. 명령 하나를 쓴다")
	var block: Array = Game.recruit_block(c)
	_cmd("징병\n" + ("천 명 금 %d" % Game.recruit_price(c) if block.is_empty() else block[0]), can and block.is_empty(), _on_recruit, "recruit", "" if block.is_empty() else block[1])
	var tired: Array = Game.train_block(c)
	_cmd("훈련\n" + ("계절에 한 번" if tired.is_empty() else tired[0]), can and tired.is_empty(), func(): _do(Game.cmd_train(c), "train"), "train",
		"금이 들지 않는다. 명령 하나를 쓰고, 성마다 한 계절에 한 번만 할 수 있다" if tired.is_empty() else tired[1])
	_cmd("출진", can and foes and c["tr"] >= 1000, func(): _set_mode("attack"), "attack")
	_cmd("부대 이동\n" + ("철도로 %d칸" % Travel.HAUL if Travel.step(Game, Game.player) > Travel.STEP else "이웃 성"), can and friends, func(): _set_mode("move"), "move", "군사와 장수를 맞닿은 우리 성으로 곧바로 보낸다. 명령 하나를 쓴다")
	_cmd("관리 이동\n계절에 %d칸" % Travel.step(Game, Game.player), not busy and not gs.is_empty() and not Travel.targets(Game, c).is_empty(), func(): _set_mode("travel"), "people",
		"군사 없이 사람만 먼 우리 성으로 보낸다. 이 성의 명령은 쓰지 않는다. 도착할 때까지는 어느 성에서도 일하지 못한다")
	_cmd("등용\n재야 %d명" % fr.size(), can and not fr.is_empty(), _on_hire, "hire")
	_cmd("수소문\n금 %d" % Talent.SEEK_COST, can and F["gold"] >= Talent.SEEK_COST, _on_seek, "seek", "가까운 다른 성에 있는 재야를 찾아 이 성으로 부른다")
	if Talent.eligible(Game):
		var tw: int = Talent.wait(Game)
		_cmd("인재 요청\n" + ("왕에게" if tw == 0 else "%d계절 뒤" % tw), tw == 0 and not busy, _on_ask_talent, "ask_talent", "왕에게 이 성에서 일할 사람을 보내 달라고 청한다. 이 성의 명령은 쓰지 않는다")


## 왕의 성격과 그 근거. 보통이면 ""
func _royal_tip() -> String:
	var f: String = Game.player
	if Royal.title(Game, f) == "":
		return ""
	var d: Dictionary = Royal.def(Game, f)
	var r: Dictionary = Royal.record(Game, Game.facs[f]["ruler"])
	return "%s은(는) %s입니다. %s." % [Game.ruler_name(f), d["name"], d["desc"]] + "\n\n" + ("가상 역사의 왕이라 성격도 지어낸 것입니다." if r.is_empty() else "기록: %s." % r["why"])


## 재해 대비 시설: 그림과 단계
func _works_row(c: Dictionary) -> Control:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var tips := PackedStringArray()
	for w in Woes.data()["works"]:
		var part := _chip(w["id"], w["name"], "%d/%d" % [Woes.level(c, w["id"]), Woes.MAX_WORK])
		part.tooltip_text = "%s\n%s" % [w["name"], w["desc"]]
		h.add_child(part)
		tips.append("%s: %s" % [w["name"], w["desc"]])
	h.add_child(InfoDot.new("재해 대비\n" + "\n".join(tips)))
	return h


## 사정을 모르는 남의 성: 이름과 자리, 소문난 재해만 보이고 나머지는 물음표다 (spy.gd)
func _unknown_city(c: Dictionary, grid: GridContainer) -> void:
	for s in [["troops", "병력"], ["pop", "인구"], ["agri", "농업"], ["comm", "상업"], ["def", "울타리" if GameData.is_village(c["id"]) else "성벽"], ["loy", "민심"], ["train", "훈련"], ["people", "장수"]]:
		grid.add_child(_stat(s[0], s[1], "?", -1, MUTE))
	side_box.add_child(_hint("이 성의 사정을 모릅니다. 사람을 보내 알아내면 %d계절 동안 보입니다." % Spy.LAST))
	_add_spy(c)
	side_box.add_child(_noted(_hint("성의 경계: %s" % I18n.t(Spy.GUARD[Spy.guard(Game, c["id"])]["name"])), "지력이 높은 사람이 있는 성일수록 경계가 삼엄해 첩보가 어렵습니다."))
	var woe: Dictionary = Woes.at_city(Game, c["id"])
	if not woe.is_empty() and woe["st"] != "omen":
		side_box.add_child(_hint(_woe_text(woe)))


## 첩보 단추. 지금 보낼 수 없으면 까닭을 아래에 적는다
func _add_spy(c: Dictionary) -> void:
	var b = Button.new()
	b.text = "첩보 · 금 %d" % Spy.COST
	Art.set_icon(b, "seek")
	var why := Spy.block(Game, c["id"])
	b.tooltip_text = "사람을 몰래 보내 이 성의 병력과 살림, 사람을 알아낸다. 성의 명령은 쓰지 않는다"
	b.disabled = busy or why != ""
	b.pressed.connect(func(): _on_spy(c["id"]))
	side_box.add_child(b)
	if why != "":
		side_box.add_child(_hint(why))


## 첩보: 보낼 사람을 고르고 결과를 알린다
func _on_spy(cid: String) -> void:
	var c: Dictionary = Game.cities[cid]
	var who: Array = Spy.agents(Game)
	var i := await _pick_list("%s 첩보" % c["name"], "누구를 보낼까요? 지력이 높을수록 잘 해냅니다. 실패하면 붙잡혀 %d계절 동안 돌아오지 못하고 관계가 %d 떨어질 수 있습니다.\n성의 경계: %s · 우리 땅에서 %d칸" % [
		Spy.HELD, -Spy.ANGER, I18n.t(Spy.GUARD[Spy.guard(Game, cid)]["name"]), Spy.steps(Game, cid)],
		who.map(func(g): return "%s · 지력 %d · 가망 %d%%" % [g["name"], g["s"][2], Spy.chance(Game, g, cid)]))
	if i < 0:
		return
	var res := Spy.send(Game, cid, who[i]["id"])
	if res.is_empty():
		return
	Sfx.play("page")
	await _message("알아냈다" if res["ok"] else "알아내지 못했다", res["text"])
	_refresh()


## 성 화면에 적는 재해 한 줄
func _woe_text(w: Dictionary) -> String:
	match w["st"]:
		"omen": return "%s: %s. 다음 계절에 닥칠 수 있습니다." % [Woes.label(w), Woes.kind(w)["omen"]]
		"after": return "%s: 민심이 내리고 사람이 떠나고 있습니다. 구휼하면 이 성의 뒤끝이 가십니다." % Woes.label(w)
	return "%s: %s." % [Woes.label(w), Woes.kind(w)["hit"]]


## 재해 대비 시설 짓기
func _on_works(c: Dictionary) -> void:
	var ks: Array = Woes.data()["works"].filter(func(w): return Woes.work_cost(c, w["id"]) > 0)
	var gold: int = Game.purse(c)["gold"]
	var i := await _pick_list("재해 대비 · %s" % c["name"], "무엇을 지을까요? 시설마다 세 단계까지 지을 수 있습니다. 창고의 금 %d." % gold,
		ks.map(func(w): return "%s %d단계 · 금 %d · %s" % [w["name"], Woes.level(c, w["id"]) + 1, Woes.work_cost(c, w["id"]), w["desc"]]))
	if i < 0:
		return
	if not Woes.can_build(Game, c, ks[i]["id"]):
		await _message("금이 모자랍니다", "%s을(를) 지으려면 금 %d이(가) 있어야 합니다." % [ks[i]["name"], Woes.work_cost(c, ks[i]["id"])])
		return
	_do(Game.cmd_works(c, ks[i]["id"]), "wall")


# ───────────── 성주에게 맡기기 (steward.gd) ─────────────
func _steward_button() -> Button:
	var mine: Array = Game.controlled_cities()
	var n: int = mine.filter(func(c): return Steward.on(Game, c)).size()
	var b = Button.new()
	b.text = "성주에게 성 맡기기 · %d곳 중 %d곳 맡김" % [mine.size(), n]
	Art.set_icon(b, "offices", 26)
	b.tooltip_text = "맡긴 성은 계절이 끝날 때 성주가 내정, 훈련, 징병을 알아서 한다. 언제든 되찾을 수 있다"
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(_on_stewards)
	spots["steward"] = b
	return b


## 고른 성의 맡기기: 맡은 성주와 방침, 지난 계절에 한 일, 되찾기
func _steward_section(c: Dictionary) -> void:
	var why := Steward.block(Game, c)
	side_box.add_child(_section("성주에게 맡기기"))
	if why != "":
		side_box.add_child(_hint(why))
		return
	var given: bool = Steward.on(Game, c)
	var who: String = Steward.who(Game, c)
	if given:
		side_box.add_child(_noted(_hint("%s에게 맡긴 성입니다. 방침: %s\n지난 계절에 한 일: %s" % [who, Steward.PLANS[c["steward"]["plan"]]["name"], _steward_did(c)]),
			"남은 명령은 계절이 끝날 때 알아서 씁니다. 그 전에 직접 명령할 수도 있습니다."))
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	side_box.add_child(row)
	var add = func(text: String, cb: Callable):
		var b = Button.new()
		b.text = text
		b.disabled = busy
		b.custom_minimum_size = Vector2(0, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(cb)
		row.add_child(b)
	add.call("방침 바꾸기" if given else "%s에게 맡기기" % who, func(): _on_steward_plan(c))
	if given:
		add.call("직접 다스리기", func():
			Steward.take(c)
			_refresh())
	else:
		add.call("여러 성 맡기기", _on_stewards)


func _steward_did(c: Dictionary) -> String:
	var st: Dictionary = c["steward"]
	if not st["did"].is_empty():
		return ", ".join(st["did"])
	return st["idle"] if st["idle"] != "" else "아직 없음"


func _on_steward_plan(c: Dictionary) -> void:
	var ks: Array = Steward.PLANS.keys()
	var i = await _pick_list("%s 맡기기" % c["name"], "%s에게 어떤 방침으로 맡길까요? 내정, 훈련, 징병을 맡습니다. 출진, 부대 이동, 관리 이동, 등용은 직접 명령해야 합니다." % Steward.who(Game, c),
		ks.map(func(k): return "%s · %s" % [Steward.PLANS[k]["name"], Steward.PLANS[k]["desc"]]))
	if i >= 0 and Steward.give(Game, c, ks[i]):
		Sfx.play("stamp")
	_refresh()


## 모든 성을 한 창에서 맡기고 되찾는다. 고르는 대로 바로 바뀐다.
func _on_stewards() -> void:
	if busy:
		return
	var ks: Array = Steward.PLANS.keys()
	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.custom_minimum_size = Vector2(860, 0)
	var bulk = HBoxContainer.new()
	bulk.add_theme_constant_override("separation", 8)
	root.add_child(bulk)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(860, 420)
	root.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var fill = func():
		for ch in list.get_children():
			list.remove_child(ch)
			ch.queue_free()
		for c in Game.controlled_cities():
			list.add_child(_steward_row(c, ks))
	for a in [["모두 알아서 맡기기", func(): Steward.give_all(Game, "auto"), "맡길 수 있는 성을 모두 「알아서」로 맡긴다"],
			["국경은 방어, 안쪽은 성장", func(): Steward.give_all(Game, "split"), "맡길 수 있는 성을 모두 맡기되, 남의 나라와 맞닿은 성은 방어, 나머지는 성장으로 한다"],
			["모두 되찾기", func(): Steward.take_all(Game), "맡긴 성을 모두 직접 다스린다"]]:
		var b = Button.new()
		b.text = a[0]
		b.tooltip_text = a[2]
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(func():
			a[1].call()
			fill.call())
		bulk.add_child(b)
	var gap = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bulk.add_child(gap)
	var kl = Label.new()
	kl.text = "창고에 남길 금"
	bulk.add_child(kl)
	var keep = OptionButton.new()
	keep.tooltip_text = "성주들은 나라 창고의 금이 이만큼 남으면 더 쓰지 않는다"
	for v in Steward.KEEPS:
		keep.add_item(str(v))
	keep.select(maxi(0, Steward.KEEPS.find(Game.steward_keep)))
	keep.item_selected.connect(func(i): Game.steward_keep = Steward.KEEPS[i])
	bulk.add_child(keep)
	bulk.add_child(InfoDot.new("맡긴 성은 계절이 끝날 때 성주가 남은 명령으로 내정, 훈련, 징병을 합니다. 출진, 부대 이동, 관리 이동, 등용은 직접 명령해야 합니다. 장수가 없는 성은 고을 관리들이 맡으며, 능력은 모두 40입니다. 성주가 죽거나 떠나면 그 성의 다른 장수나 고을 관리들이 이어 맡습니다."))
	fill.call()
	await _wait(_dialog("성주에게 성 맡기기", root, "닫기"))
	_refresh()


## 맡기기 창의 한 줄: 성, 성주, 지난 계절에 한 일, 방침 고르기 (첫 칸은 직접 다스리기)
func _steward_row(c: Dictionary, ks: Array) -> Control:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("140f0b"), Color("3a2f22"), 1, 3, 8))
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var nm = Label.new()
	nm.text = c["name"]
	nm.custom_minimum_size = Vector2(110, 0)
	nm.add_theme_font_override("font", serif)
	nm.add_theme_font_size_override("font_size", 18)
	nm.add_theme_color_override("font_color", Color("f6e7c4"))
	h.add_child(nm)
	var why := Steward.block(Game, c)
	var text := why
	if why == "":
		var g: Array = Steward.stats(Game, c)
		text = "%s · %s · 통%d 지%d 정%d 매%d" % ["국경" if Steward.border(Game, c) else "안쪽", Steward.who(Game, c), g[0], g[2], g[3], g[4]]
	var l := _hint(text)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if why != "":
		return p
	var did = func(): l.text = text + ("\n지난 계절: " + _steward_did(c) if Steward.on(Game, c) else "")
	did.call()
	var o = OptionButton.new()
	o.custom_minimum_size = Vector2(140, 0)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	o.add_item("직접")
	for k in ks:
		o.add_item("맡김 · " + Steward.PLANS[k]["name"])
		o.set_item_tooltip(o.item_count - 1, Steward.PLANS[k]["desc"])
	o.select(ks.find(c["steward"]["plan"]) + 1 if Steward.on(Game, c) else 0)
	o.item_selected.connect(func(i):
		if i == 0:
			Steward.take(c)
		else:
			Steward.give(Game, c, ks[i - 1])
		did.call())
	h.add_child(o)
	return p


## 옆 패널의 인물 카드. 사람이 많으면 앞의 몇 명만 보이고 나머지는 성 안 사람들 화면에서 본다. 카드를 누르면 그 사람을 연다.
func _add_cards(gs: Array, cid: String) -> void:
	for g in gs.slice(0, SIDE_CARDS):
		var card := _gen_card(g)
		if g["id"] != Bonds.me(Game):
			var id: String = g["id"]
			card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not busy:
					_on_people(cid, id))
		side_low.add_child(card)
	if gs.size() > SIDE_CARDS:
		side_low.add_child(_people_button(cid, "나머지 %d명도 보기" % (gs.size() - SIDE_CARDS)))


func _people_button(cid: String, label: String) -> Button:
	var b = Button.new()
	b.text = Josa.fix(label)
	Art.set_icon(b, "people", 26)
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(func(): _on_people(cid))
	return b


## 성 안 사람들: 왼쪽에서 사람을 찾고, 오른쪽에서 대화·금일봉·명령·부탁을 한다.
func _on_people(cid: String, pick: String = "") -> void:
	var my := Bonds.me(Game)
	var root = HBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	var left = VBoxContainer.new()
	left.custom_minimum_size = Vector2(330, 0)
	root.add_child(left)
	var row = HBoxContainer.new()
	left.add_child(row)
	var kind = OptionButton.new()
	for k in ["모두", "벼슬아치", "재야·백성", "우리 가문", "아직 안 만난 사람", "우리 계파"]:
		kind.add_item(k)
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(kind)
	var order = OptionButton.new()
	for k in ["친밀도순", "관직순", "능력순", "이름순"]:
		order.add_item(k)
	row.add_child(order)
	var search = LineEdit.new()
	search.placeholder_text = "이름 찾기"
	search.clear_button_enabled = true
	left.add_child(search)
	var list = ItemList.new()
	list.custom_minimum_size = Vector2(330, 380)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list)
	var all_btn = Button.new()
	all_btn.custom_minimum_size = Vector2(0, 38)
	left.add_child(all_btn)
	var right = VBoxContainer.new()
	right.custom_minimum_size = Vector2(500, 500)
	right.add_theme_constant_override("separation", 8)
	root.add_child(right)
	var st = {"id": pick, "msg": ""}
	var shown: Array = []
	var fn = {}
	fn["list"] = func():
		var q: String = search.text.strip_edges()
		var ours := Party.leader_of(Game, my) if my != "" else ""
		shown.assign(Bonds.people_in(Game, cid).filter(func(g):
			if q != "" and not g["name"].contains(q):
				return false
			match kind.selected:
				1: return g["st"] == "act"
				2: return g["st"] != "act"
				3: return my != "" and g["clan"] != null and g["clan"] == Game.people[my]["clan"]
				4: return not Bonds.met_now(Game, g["id"])
				5: return ours != "" and Party.leader_of(Game, g["id"]) == ours
			return true))
		var score = func(g):
			match order.selected:
				1: return Game.pv(g)["off"]
				2: return g["s"][0] + g["s"][1] + g["s"][2] + g["s"][3] + g["s"][4]
				3: return 0
			return Bonds.bond(Game, g["id"], my)
		var sc = {}
		for g in shown:
			sc[g["id"]] = score.call(g)
		shown.sort_custom(func(a, b): return a["name"] < b["name"] if sc[a["id"]] == sc[b["id"]] else sc[a["id"]] > sc[b["id"]])
		list.clear()
		for g in shown:
			var i: int = list.add_item("%s · %s · %d%s%s" % [g["name"], Game.role(g), Bonds.bond(Game, g["id"], my), "  ◆" if ours != "" and Party.leader_of(Game, g["id"]) == ours else "", "  ✓" if Bonds.met_now(Game, g["id"]) else ""])
			if g["id"] == st["id"]:
				list.select(i)
				list.ensure_current_is_visible()
		var who: Array = Bonds.gift_all_targets(Game, cid)
		var cost: int = who.size() * Bonds.GIFT_ALL
		all_btn.visible = Bonds.people_in(Game, cid).any(func(g): return Bonds.commands(Game, g["id"]))
		all_btn.text = "모두에게 금일봉 · %d명 금 %d" % [who.size(), cost] if not who.is_empty() else "이번 계절 금일봉을 모두 돌렸다"
		all_btn.disabled = who.is_empty() or Bonds.purse(Game)["gold"] < cost
	fn["detail"] = func():
		for ch in right.get_children():
			right.remove_child(ch)
			ch.queue_free()
		_people_detail(right, st, func():
			fn["list"].call()
			fn["detail"].call())
	kind.item_selected.connect(func(_i): fn["list"].call())
	order.item_selected.connect(func(_i): fn["list"].call())
	search.text_changed.connect(func(_t): fn["list"].call())
	list.item_selected.connect(func(i):
		st["id"] = shown[i]["id"]
		st["msg"] = ""
		fn["detail"].call())
	all_btn.pressed.connect(func():
		st["msg"] = Bonds.gift_all(Game, cid)
		fn["list"].call()
		fn["detail"].call())
	fn["list"].call()
	if st["id"] == "" and not shown.is_empty():
		st["id"] = shown[0]["id"]
		list.select(0)
	fn["detail"].call()
	await _wait(_dialog("%s 사람들" % Game.cities[cid]["name"], root, "닫기"))
	fn.clear()
	_refresh()


## 성 안 사람들 화면의 오른쪽: 고른 사람과 할 수 있는 일. 일을 하면 again으로 화면을 다시 그린다.
func _people_detail(right: VBoxContainer, st: Dictionary, again: Callable) -> void:
	var id: String = st["id"]
	var my := Bonds.me(Game)
	if id == "" or not Game.people.has(id) or my == "":
		right.add_child(_wide_hint("왼쪽에서 사람을 고르십시오."))
		return
	var g: Dictionary = Game.pv(Game.people[id])
	var b: int = Bonds.bond(Game, id, my)
	right.add_child(_gen_card(g))
	var line := _hint("%s · 관직 %s · %d세 · 충성 %d" % [Game.role(g), Offices.label(Game, g), Game.age(g), g["loy"]])
	line.custom_minimum_size = Vector2(470, 0)
	right.add_child(line if str(g.get("bio", "")) == "" else _noted(line, g["bio"]))
	var pl := Party.leader_of(Game, id)
	if pl != "" and Party.members(Game, pl).size() >= 2:
		right.add_child(_wide_hint("%s%s" % [Party.title(Game, pl), "의 우두머리" if pl == id else "에 든 사람"] + (" ◆ 우리 계파" if pl == Party.leader_of(Game, my) else "")))
	right.add_child(_stat("", "나와의 친밀도 · " + Bonds.label(b), "%d / 100" % b, absi(b) / 100.0, Color("e58a6e") if b < 0 else GOLD))
	var left_l := _hint("남은 만남 %d/%d · %s 금 %d" % [Game.meet_ap, Bonds.MEET_AP, "나라 창고" if Game.commands_nation() else "내 재산", Bonds.purse(Game)["gold"]])
	left_l.custom_minimum_size = Vector2(470, 0)
	right.add_child(_noted(left_l, "대화·명령·부탁은 한 사람에게 계절마다 한 번입니다."))
	var act = func(grid: GridContainer, text: String, ok: bool, cb: Callable, tip: String, icon_name: String):
		var bt = Button.new()
		bt.text = text
		Art.set_icon(bt, icon_name, 22)
		bt.tooltip_text = tip
		bt.disabled = not ok
		bt.custom_minimum_size = Vector2(0, 36)
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.add_theme_font_size_override("font_size", 14)
		bt.pressed.connect(func():
			st["msg"] = cb.call()
			again.call())
		grid.add_child(bt)
	var make = func() -> GridContainer:
		var gr = GridContainer.new()
		gr.columns = 3
		gr.add_theme_constant_override("h_separation", 6)
		gr.add_theme_constant_override("v_separation", 6)
		right.add_child(gr)
		return gr
	var near: bool = Bonds.near(Game, id)
	var cmd: bool = Bonds.commands(Game, id)
	if not near and not cmd:
		right.add_child(_wide_hint("다른 성에 있는 사람입니다. 그 성에 가야 만날 수 있습니다."))
	else:
		var g1: GridContainer = make.call()
		if near:
			act.call(g1, "대화", Bonds.can_talk(Game, id), func(): return Bonds.talk(Game, id), "이야기를 나누며 가까워진다. 매력이 높을수록 잘 통한다", "talk")
			var k: int = Bonds.learn_stat(Game, id)
			if k >= 0:
				act.call(g1, "가르침 청하기 · %s" % Bonds.STATS[k], Bonds.can_learn(Game, id), func(): return Bonds.learn(Game, id), "내 %s +1. 친밀도 %d부터" % [Bonds.STATS[k], Bonds.LEARN_BOND], "learn")
			if Bonds.recommender(Game, id):
				act.call(g1, "추천 부탁", Bonds.can_recommend(Game, id), func(): return Bonds.recommend(Game, id), "벼슬길을 열거나 공적을 얻는다. 친밀도 %d부터" % Bonds.RECOMMEND_BOND, "recommend")
			if Party.can_lead(Game) and Party.target(Game, id):
				act.call(g1, "계파에 들이기 · %d%%" % Party.invite_chance(Game, id) if b >= Party.JOIN_BOND else "계파에 들이기", Party.can_invite(Game, id), func(): return Party.invite(Game, id), "내 계파에 들기를 권한다. 친밀도 %d부터" % Party.JOIN_BOND, "invite")
			elif Party.joinable(Game, id):
				act.call(g1, "이 계파에 들기", Party.can_join(Game, id), func(): return Party.join(Game, id), "이 사람을 우두머리로 따른다. 해마다 공적이 조금 오른다. 친밀도 %d부터" % Party.ASK_BOND, "party")
		right.add_child(_section("금일봉" if cmd else "선물"))
		var g2: GridContainer = make.call()
		for n in Bonds.GIFTS:
			act.call(g2, "금 %d · 친밀도 +%d" % [n, Bonds.gift_gain(Game, id, n)], Bonds.can_gift(Game, id, n), func(): return Bonds.gift(Game, id, n), "한 계절에 한 번 줄 수 있다", "gift")
		if cmd:
			right.add_child(_section("명령 · 잘 따를 확률 %d%%" % Bonds.obey_chance(Game, id)))
			var g3: GridContainer = make.call()
			for o in Bonds.ORDERS:
				act.call(g3, Bonds.ORDERS[o][0], Bonds.order_ok(Game, id, o), func(): return Bonds.order(Game, id, o), "%s을(를) 올린다. 이 사람의 %s %d" % [Bonds.ORDERS[o][2], Bonds.STATS[Bonds.ORDERS[o][1]], g["s"][Bonds.ORDERS[o][1]]], o)
		var why := ""
		if Bonds.met_now(Game, id):
			why = "이번 계절에 이미 만났습니다."
		elif Game.meet_ap <= 0:
			why = "이번 계절에 만날 수 있는 횟수를 다 썼습니다."
		if why != "":
			right.add_child(_wide_hint(why))
	if st["msg"] != "":
		var l := _wide_hint(st["msg"])
		l.add_theme_color_override("font_color", GOLD)
		l.add_theme_font_size_override("font_size", 15)
		right.add_child(l)


func _talent_button(f: String) -> Button:
	var b = Button.new()
	b.text = "나라별 인재" if f == Game.player else "%s의 인재 보기" % Game.fname(f)
	Art.set_icon(b, "people", 26)
	b.tooltip_text = "나라마다 누가 무엇에 뛰어난지 한눈에 본다. 다른 나라는 첩보로 알아낸 만큼만 보인다 (F2)"
	b.disabled = busy
	b.pressed.connect(func(): _on_talents(f))
	return b


## 나라별 인재. 사람을 보러 가면 그 창을 닫은 뒤 이 창으로 돌아온다
func _on_talents(f: String) -> void:
	if busy:
		return
	var st := {"f": f}
	var go := ["people", ""]
	while go[0] == "people":
		go = ["", ""]
		var w := TalentWindow.new(self, st)
		var d := _dialog("나라별 인재", w, "닫기")
		w.leave.connect(func(what, id):
			go[0] = what
			go[1] = id
			d.hide())
		await _wait(d)
		if go[0] == "people":
			await _on_people(Game.people[go[1]]["c"], go[1])
	if go[0] == "map":
		selected = Game.people[go[1]]["c"]
		map_view.focus(selected)
	_refresh()


## 대화 상자 안의 작은 글. 폭을 정해 두어야 창 높이가 줄 수에 맞는다.
func _wide_hint(text: String) -> Label:
	var l := _hint(text)
	l.custom_minimum_size = Vector2(500, 0)
	return l


## 가문 모드의 주인공 패널: 신분, 능력, 개인 자원, 이번 계절의 행동.
## 찾아오는 일: 다음 벼슬까지 남은 것과 저울, 이번 계절의 일 (affairs.gd)
func _affair_rows() -> void:
	var goal := Affairs.goal(Game)
	if goal != "":
		var gl := _hint(Josa.fix("%s(으)로 오르려면\n%s" % [Affairs.goal_name(Game), goal]))
		gl.add_theme_color_override("font_color", GOLD)
		side_box.add_child(_noted(gl, "큰일은 「큰일」이라고 적힌 일을 해내거나, 싸움에 이기거나, 사신으로 가서 약속을 맺으면 는다"))
	var peril := Peril.status(Game)
	if peril != "":
		var pl := _hint(peril)
		pl.add_theme_color_override("font_color", Color("f0a48f"))
		side_box.add_child(_noted(pl, "혐의가 %d 아래면 무사하고, %d부터 강등, %d부터 낙향, %d부터 귀양입니다. 처형은 무거운 죄에서 조짐과 추국을 모두 외면했거나 목숨을 건 답을 골랐을 때만 일어납니다." % [Peril.LINES[0], Peril.LINES[0], Peril.LINES[2], Peril.LINES[3]]))
	if not Affairs.eligible(Game) and not Peril.exiled(Game, Game.people[Game.hero]):
		return
	var sl := _hint(Affairs.scale_text(Game))
	side_box.add_child(_noted(sl, "왕의 뜻으로 많이 기울면 승진이 한 해 빨라지지만 탄핵을 받기 쉽다. 공론으로 많이 기울면 명성을 절반 더 얻지만 왕의 노여움을 산다"))
	var cards: Array = Game.affairs["cards"]
	if cards.is_empty():
		side_box.add_child(_hint("이번 계절에는 찾아온 일이 없습니다."))
		return
	side_box.add_child(_section("찾아온 일"))
	for i in cards.size():
		var card: Dictionary = cards[i]
		var b = Button.new()
		b.text = "%s\n%s" % ["[큰일] %s" % Affairs.title(card) if Affairs.is_big(card) else Affairs.title(card), Affairs.from(Game, card) + (" · 마침" if card.get("done", false) else "")]
		b.text = Josa.fix(b.text)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 48)
		b.add_theme_font_size_override("font_size", 14)
		b.tooltip_text = "일손이 들지 않는다. 고를 때까지 남아 있다" if Affairs.is_free(card) else "맡으면 이번 계절에 할 일을 한 번 쓴다. 그냥 두면 계절이 바뀔 때 지나간다"
		b.disabled = busy
		b.pressed.connect(func(): await _on_affair(card))
		if not card.get("done", false):
			spots["affair:%d" % i] = b
		side_box.add_child(b)


func _on_affair(card: Dictionary) -> void:
	if busy:
		return
	var name_l := Affairs.title(card)
	if card.get("done", false):
		await _message(name_l, card["result"])
		return
	if Game.hero_ap <= 0 and not Affairs.is_free(card):
		await _message(name_l, Affairs.body(Game, card) + "\n\n이번 계절에는 일할 틈이 없습니다.")
		return
	var opts: Array = Affairs.def(card["id"])["opts"]
	var ok: Array = range(opts.size()).filter(func(i): return Affairs.can(Game, opts[i], card))
	var text := Affairs.body(Game, card)
	if ok.size() < opts.size():
		text += "\n\n금이 모자라거나 형편이 바뀌어 고를 수 없는 답이 있습니다."
	var i: int = await _choose(name_l, text, ok.map(func(k): return Affairs.option_text(Game, card, opts[k])) + ["나중에 정한다"])
	if i < 0 or i >= ok.size():
		return
	var res := Affairs.answer(Game, card, ok[i])
	Game.follow_line()   # 추국의 답으로 목숨을 잃었을 수 있다
	_refresh()
	if res != "":
		await _message(name_l, res)
	if Peril.pack().size() > 0 and await _show_posting():
		_refresh()
	if Game.over:
		await _after_events()


func _hero_panel() -> void:
	if not Game.people.has(Game.hero):
		return
	var g: Dictionary = Game.pv(Game.people[Game.hero])
	var where: String = Game.cities[g["c"]]["name"] if Game.cities.has(g["c"]) else ""
	_side_header(Game.player, g["name"], "%s · %s · %s · %d세" % [Game.role(g), GameData.clans.get(Game.lead, {}).get("name", ""), where, Game.age(g)])
	side_box.add_child(_gen_card(g))
	var pay: int = Game.salary(g)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	side_box.add_child(grid)
	for x in [["gold", "재산", g["gold"], Color("f3d98a")], ["fame", "명성", g["fame"], Color("e9dcc0")], ["prestige", "가문 위세", Game.prestige(Game.lead), GOLD], ["years", "이어 온 해", Game.survived_years(), Color("e9dcc0")]]:
		grid.add_child(_stat(x[0], x[1], str(x[2]), -1, x[3]))
	var track: String = Offices.track_name(g) + (" · " + Offices.bone(Game, g) if Offices.bone(Game, g) != "" else "")
	side_box.add_child(_noted(_hint("%s · %s\n공적 %d/%d · 영향력 %d · 충성 %d" % [track, Offices.label(Game, g), g["merit"], Court.next_merit(Game, g), g["infl"], g["loy"]]),
		"녹봉: %s\n지금 %d세 (%d년생쯤), %d세 무렵까지 산다고 전한다" % [
			("계절마다 금 %d (나라 창고에서)" % pay) if pay > 0 else "없음", Game.age(g), g["a"] - 20, g["d"] - g["a"] + 20]
		+ "\n\n" + "벼슬은 조건이 차면 오릅니다. 명성은 출사와 가문 위세에 보탬이 됩니다. 영향력은 조정에서의 힘이고, 충성이 낮으면 의심을 삽니다."))
	_goal_rows()
	if Affairs.on(Game):
		_affair_rows()
	if Travel.on(g) and not Game.commands_nation():
		_travel_rows("길을 가는 중", [g], side_box)
	if Bonds.me(Game) != "" and Game.cities.has(g["c"]):
		var pb := _people_button(g["c"], "%s 사람들 만나기 · 만남 %d/%d" % [where, Game.meet_ap, Bonds.MEET_AP])
		side_box.add_child(pb)
		spots["people"] = pb
	if g["st"] == "act":
		side_box.add_child(_party_button())
	side_box.add_child(_talent_button(Game.player))
	side_box.add_child(_house_button())
	if Heirs.on(Game):
		side_box.add_child(_heir_button())
	if Princes.live(Game):
		side_box.add_child(_prince_button())
	if Petition.eligible(Game):
		_petition_buttons(g)
	if Pacts.held(Game, g):
		side_box.add_child(_hint("다른 나라에 붙잡혀 있습니다. %d계절 뒤에 돌아옵니다." % (int(g["held_t"]) - Game.t)))
	if Pacts.can_go(Game):
		var mb = Button.new()
		var mw: int = Pacts.go_wait(Game)
		mb.text = "사신으로 가기를 청한다" + ("" if mw == 0 else " · %d계절 뒤" % mw)
		Art.set_icon(mb, "diplomacy")
		mb.tooltip_text = "이웃 나라에 가서 조약을 맺겠다고 청한다. 계절의 할 일 횟수는 쓰지 않는다"
		mb.disabled = busy or mw > 0
		mb.pressed.connect(_on_mission)
		spots["mission"] = mb
		side_box.add_child(mb)
	if Tech.can_ask(Game):
		var rb = Button.new()
		var rw: int = Tech.ask_wait(Game)
		rb.text = "왕에게 연구를 건의한다" + ("" if rw == 0 else " · %d계절 뒤" % rw)
		Art.set_icon(rb, "learn")
		rb.tooltip_text = "기술을 골라 연구하자고 청한다. 받아들여지면 내가 맡는다. 계절의 할 일 횟수는 쓰지 않는다"
		rb.disabled = busy or rw > 0 or Tech.open(Game).is_empty()
		rb.pressed.connect(_on_tech)
		spots["ask_tech"] = rb
		side_box.add_child(rb)
	if Campaign.eligible(Game):
		var wb = Button.new()
		var ww: int = Campaign.wait(Game)
		wb.text = "왕에게 출전을 건의한다" + ("" if ww == 0 else " · %d계절 뒤" % ww)
		Art.set_icon(wb, "attack")
		wb.tooltip_text = "칠 성을 골라 군사를 내자고 청한다. 받아들여지면 곧바로 출진한다. 계절의 할 일 횟수는 쓰지 않는다"
		wb.disabled = busy or ww > 0
		wb.pressed.connect(_on_campaign)
		spots["campaign"] = wb
		side_box.add_child(wb)
	if Talent.eligible(Game):
		var ab = Button.new()
		var tw: int = Talent.wait(Game)
		ab.text = "왕에게 인재를 청한다" + ("" if tw == 0 else " · %d계절 뒤" % tw)
		Art.set_icon(ab, "ask_talent")
		ab.tooltip_text = "%s에서 일할 사람을 보내 달라고 청한다. 계절의 할 일 횟수는 쓰지 않는다" % where
		ab.disabled = busy or tw > 0
		ab.pressed.connect(_on_ask_talent)
		side_box.add_child(ab)
	var tb = Button.new()
	tb.text = "관직표 보기"
	Art.set_icon(tb, "offices")
	tb.add_theme_font_size_override("font_size", 13)
	tb.pressed.connect(_on_offices)
	side_box.add_child(tb)
	side_box.add_child(_section("이번 계절에 할 일 · 남은 %d번" % Game.hero_ap))
	for a in Game.hero_actions():
		var b = Button.new()
		b.text = a[1] + ("  · 더 오를 수 없음" if "더 오를 수 없습니다" in a[2] else "")
		Art.set_icon(b, Art.HERO_ICONS.get(a[0], ""))
		b.tooltip_text = a[2]
		b.disabled = not a[3] or busy
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 32)
		b.add_theme_font_size_override("font_size", 14)
		var aid: String = a[0]
		spots["hero:" + aid] = b
		if aid == "caravan":
			b.pressed.connect(_on_caravan)
			side_box.add_child(b)
			continue
		if aid == "child":
			b.pressed.connect(func():
				await HouseWindow.wed(self, Game.hero)
				_refresh())
			side_box.add_child(b)
			continue
		b.pressed.connect(func():
			var msg: String = Game.hero_act(aid)
			Sfx.hero(aid)
			Game.follow_line()
			# 자리가 바뀐 일(간언하다 밀려남, 외직, 찬탈)은 사건 화면이 결과까지 알린다
			var told: bool = await _show_posting()
			if not told and aid in ["usurp", "child"]:
				await _message("주인공의 선택", msg)
			if Game.over:
				await _after_events()
			else:
				await _show_crowns()
			_refresh())
		side_box.add_child(b)


func _house_button() -> Button:
	var b = Button.new()
	var at := Houses.place_now(Game)
	b.text = "가문" + (" · " + "세도 %d위" % at if at > 0 else "")
	if Houses.can_pick_way(Game):
		b.text += " · 가풍을 고를 수 있음"
	Art.set_icon(b, "family", 26)
	b.tooltip_text = "이 나라 가문들의 순위와 우리와의 사이를 본다. 혼담을 넣고, 화해를 청하고, 가풍을 고른다"
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(func():
		await HouseWindow.open(self)
		_refresh())
	spots["house"] = b
	return b


func _heir_button() -> Button:
	var b = Button.new()
	var n := Heirs.named(Game)
	b.text = "후계" + (" · " + Game.people[n]["name"] if Game.people.has(n) else "")
	if not Heirs.pupils(Game).is_empty():
		b.text += " · 스승을 붙일 아이가 있음"
	Art.set_icon(b, "learn", 26)
	b.tooltip_text = "자녀를 가르치고, 뒤를 이을 사람을 정한다. 밀려난 형제를 달래고, 자녀가 없으면 양자를 들인다"
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(func():
		await HeirWindow.open(self)
		_refresh())
	spots["heirs"] = b
	return b


func _prince_button() -> Button:
	var b = Button.new()
	var n := Princes.side(Game)
	b.text = "왕위 다툼" + (" · 직접 나섬" if n == Game.hero else (" · %s의 편" % Game.people[n]["name"] if Game.people.has(n) else ""))
	Art.set_icon(b, "party", 26)
	b.tooltip_text = "왕의 뒤를 두고 왕자들이 다툰다. 한 사람의 편에 서거나, 끝까지 지켜본다"
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(func():
		await PrinceWindow.open(self)
		_refresh())
	spots["princes"] = b
	return b


func _party_button() -> Button:
	var my := Bonds.me(Game)
	var l := Party.leader_of(Game, my) if my != "" else ""
	var n := Party.members(Game, l).size()
	var b = Button.new()
	b.text = "조정의 계파 살펴보기"
	Art.set_icon(b, "party", 26)
	if n >= 2:
		b.text = "%s · %d명 · 조정의 %d%%" % ["우리 계파" if l == my else Party.title(Game, l), n, roundi(Party.share(Game, l) * 100)]
	b.tooltip_text = "친한 벼슬아치를 모아 계파를 이룬다. 건의, 왕의 부름, 왕위를 노릴 때 힘이 된다"
	b.disabled = busy
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(_on_party)
	return b


## 조정의 계파: 나라 안 계파의 우두머리, 세력, 사람들.
func _on_party() -> void:
	var my := Bonds.me(Game)
	var mine := Party.leader_of(Game, my) if my != "" else ""
	var ps: Array = Party.parties(Game, Game.player)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var how := "친밀도 %d이(가) 넘는 벼슬아치에게 「성 안 사람들」에서 계파에 들기를 권할 수 있습니다." % Party.JOIN_BOND
	if Game.commands_nation():
		how = "신하들이 이룬 계파입니다. 한 계파가 너무 커지면 왕위도 안심할 수 없습니다."
	elif mine != "" and mine != my:
		how = "%s에 들어 있습니다. 해마다 우두머리가 뒤를 봐줍니다. 자기 계파를 세우려면 먼저 나와야 합니다." % Party.title(Game, mine)
	elif not Party.can_lead(Game):
		how = "중급 관리나 성주가 되면 자기 계파를 이룰 수 있습니다. 그 전에는 친밀도 %d부터 다른 우두머리의 계파에 들 수 있습니다." % Party.ASK_BOND
	box.add_child(_section("조정의 계파 %d곳" % ps.size(), how))
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, mini(440, maxi(60, ps.size() * (170 if Scheme.eligible(Game) else 128))))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)
	var out = [false]
	var against = [""]
	var dlg = [null]   # 람다는 만들 때의 값을 붙잡으므로, 나중에 만드는 창은 배열에 담아 건넨다
	if ps.is_empty():
		list.add_child(_hint("아직 이 나라에는 계파라 할 만한 무리가 없습니다."))
	for p in ps:
		var h: Dictionary = Game.people[p["lead"]]
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(PortraitFrame.new(Game.portrait(h["id"]), Vector2(56, 70), GOLD if p["lead"] == mine else Game.color_of(h["f"])))
		var v = VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(_section(Party.title(Game, p["lead"]) + ("  ◆ 우리 계파" if p["lead"] == mine else "")))
		v.add_child(_stat("", "%s · %d명" % [Offices.label(Game, h), p["men"].size()], "조정의 %d%%" % roundi(p["share"] * 100), p["share"], GOLD))
		var men: Array = p["men"].filter(func(g): return g["id"] != p["lead"])
		men.sort_custom(func(a, b): return Party.weight(Game, a) > Party.weight(Game, b))
		var names: Array = men.slice(0, 12).map(func(g):
			var bond := " · 친밀도 %d" % Bonds.bond(Game, g["id"], my) if p["lead"] == my else ""
			return "%s(%s%s)" % [g["name"], Game.cities[g["c"]]["name"] if Game.cities.has(g["c"]) else "", bond])
		var l := _hint(", ".join(names) + (" 외 %d명" % (men.size() - 12) if men.size() > 12 else ""))
		l.custom_minimum_size = Vector2(520, 0)
		v.add_child(l)
		if Scheme.eligible(Game) and Scheme.rival(Game, p["lead"]):
			if Scheme.grudge(Game, p["lead"]):
				v.add_child(_hint("우리에게 원한을 품고 있다."))
			var sb = Button.new()
			sb.text = "계략을 쓴다" if Scheme.ready(Game) else "이번 계절에는 이미 계략을 썼다"
			Art.set_icon(sb, "scheme")
			sb.disabled = not Scheme.ready(Game)
			sb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			sb.add_theme_font_size_override("font_size", 14)
			sb.pressed.connect(func():
				against[0] = p["lead"]
				dlg[0].hide())
			v.add_child(sb)
		list.add_child(row)
	if mine != "" and Party.members(Game, mine).size() >= 2:
		var b = Button.new()
		b.text = "계파를 해산한다" if mine == my else "계파에서 나온다"
		Art.set_icon(b, "leave")
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func():
			out[0] = true
			dlg[0].hide())
		box.add_child(b)
	var d := _dialog("%s 조정의 계파" % Game.fname(Game.player), box, "닫기")
	dlg[0] = d
	await _wait(d)
	if against[0] != "":
		await _on_scheme(against[0])
	if out[0]:
		var ask := "계파를 해산하면 따르던 사람들이 모두 나가고, 나와의 친밀도가 10씩 줄어듭니다." if mine == my else "우두머리와 친밀도가 15 줄어듭니다."
		if await _choose("계파", ask + " 그렇게 하시겠습니까?", ["그만둔다", "그렇게 한다"]) == 1:
			await _message("계파", Party.leave(Game))
	_refresh()


## 계략 고르기: 종류, (이간질이면) 노릴 사람을 고르고 결과를 보여 준다.
func _on_scheme(lead: String) -> void:
	var g: Dictionary = Game.pv(Game.people[Bonds.me(Game)])
	var who := ""
	var kinds: Array = Scheme.KINDS.keys().filter(func(k): return int(g["gold"]) >= Scheme.KINDS[k][1])
	var title := "%s에 쓰는 계략" % Party.title(Game, lead)
	if kinds.is_empty():
		await _message(title, "계략을 쓸 돈이 모자랍니다. 가장 싼 뒷조사에도 금 %d이(가) 듭니다." % Scheme.KINDS["probe"][1])
		return
	var men: Array = Scheme.rift_targets(Game, lead)
	var labels: Array = kinds.map(func(k):
		var d: Array = Scheme.KINDS[k]
		var p := "사람마다 다름" if k == "rift" else "%d%%" % Scheme.chance(Game, k, lead)
		return "%s · 금 %d · %s\n%s" % [d[0], d[1], p, d[3]])
	var text := "내 재산 금 %d. 계략은 계절마다 한 번 쓸 수 있습니다. 실패하면 들킬 수 있고, 들키면 상대가 원한을 품고 되갚으려 합니다." % g["gold"]
	if Scheme.probed(Game, lead):
		text += "\n\n[color=#e8b64a]알아낸 것:[/color] 우두머리와의 사이는 " + ", ".join(men.slice(0, 8).map(func(m): return "%s %d" % [m["name"], Bonds.bond(Game, m["id"], lead)])) + "."
	var i = await _pick_list(title, text, labels)
	if i < 0:
		return
	var kind: String = kinds[i]
	if kind == "rift":
		var j = await _pick_list("누구를 이간질할까요?", "우두머리와 덜 가까운 사람일수록, 나와 친할수록 잘 흔들립니다.", men.map(func(m):
			return "%s · %s · %d%%" % [m["name"], Offices.label(Game, m), Scheme.chance(Game, kind, lead, m["id"])]))
		if j < 0:
			return
		who = men[j]["id"]
	var msg := Scheme.act(Game, kind, lead, who)
	Sfx.play("page")
	await _message(Scheme.KINDS[kind][0], msg)
	await _show_posting()


## 왕에게 올리는 건의와 재상의 정책. 계절의 할 일 횟수와는 따로 센다.
func _petition_buttons(g: Dictionary) -> void:
	var left: int = Petition.left(Game)
	var b = Button.new()
	b.text = "왕에게 건의한다 · 남은 %d/%d" % [left, Petition.limit(Game, g)]
	Art.set_icon(b, "petition")
	b.tooltip_text = "%s에 관한 일을 왕에게 청한다. 받아들여지면 나라 창고의 금으로 이루어지고 공적을 얻는다" % "·".join(Petition.kinds(g).map(func(k): return Petition.KINDS[k][0]))
	b.disabled = busy or left <= 0
	b.pressed.connect(_on_petition)
	spots["petition"] = b
	side_box.add_child(b)
	if Petition.is_chief(Game):
		var p = Button.new()
		p.text = "나라의 정책을 편다 · 해마다 한 번 · 금 %d" % Petition.policy_cost(Game)
		Art.set_icon(p, "policy")
		p.tooltip_text = "왕에게 묻지 않고 모든 성에 일을 시킨다. 나라 창고에 드는 금의 두 배가 있어야 한다"
		p.disabled = busy or not Petition.can_policy(Game)
		p.pressed.connect(_on_policy)
		side_box.add_child(p)


func _on_petition() -> void:
	var g: Dictionary = Game.people[Game.hero]
	var ks: Array = Petition.kinds(g)
	var i = await _pick_list("왕에게 건의한다", "무엇을 건의하시겠습니까? 받아들여지면 나라 창고에서 금 %d이(가) 나갑니다. (나라 창고 금 %d)" % [Petition.COST, Game.facs[g["f"]]["gold"]],
		ks.map(func(k): return "%s · %s" % [Petition.KINDS[k][0], Petition.KINDS[k][1]]))
	if i < 0:
		return
	var kind: String = ks[i]
	var key: String = Petition.KINDS[kind][2]
	var ts: Array = Petition.targets(Game, kind)
	if ts.is_empty():
		await _message("왕에게 건의한다", "이미 더할 것이 없습니다.")
		return
	var j = await _pick_list("%s 건의 · 어느 성" % Petition.KINDS[kind][0], "뒤처진 성일수록, 왕과 가깝고 공적과 관직이 높을수록 잘 받아들여집니다.",
		ts.map(func(c): return "%s · %s %d · 받아들일 가망 %d%%" % [c["name"], Petition.VALUE_NAME[key], c[key], Petition.weigh(Game, kind, c["id"])["sum"]]))
	if j < 0:
		return
	Sfx.play("page")
	await _message("왕의 대답", Petition.submit(Game, kind, ts[j]["id"]))
	_refresh()


## 왕에게 출전을 건의한다: 칠 성, 군사가 떠날 성을 고르고, 받아들여지면 싸움까지 치른다.
func _on_campaign() -> void:
	var title := "왕에게 출전을 건의한다"
	var routes: Array = Campaign.routes(Game)
	if routes.is_empty():
		await _message(title, "지금은 칠 만한 성이 없습니다. 남의 성과 맞닿은 우리 성에 군사가 %d명 넘게 있어야 합니다.%s" % [ceili(Campaign.MIN_TROOPS / Campaign.SHARE),
			"\n내가 맡은 성의 군사는 건의하지 않고 직접 출진시킬 수 있습니다." if not Game.controlled_cities().is_empty() else ""])
		return
	# 같은 성을 여러 곳에서 칠 수 있으면 가망이 가장 높은 길을 앞세운다 (routes는 가망이 높은 순)
	var by_tgt := {}
	for r in routes:
		if not by_tgt.has(r["tgt"]):
			by_tgt[r["tgt"]] = []
		by_tgt[r["tgt"]].append(r)
	var ids: Array = by_tgt.keys()
	var i = await _pick_list(title, "어느 성을 치자고 하시겠습니까? 승산이 높을수록, 왕과 가깝고 공적과 관직이 높을수록 잘 받아들여집니다. 사정을 모르는 성은 먼저 첩보로 알아보십시오. 이기면 건의한 공을 얻고, 지면 책임을 집니다.",
		ids.map(func(id):
			var c: Dictionary = Game.cities[id]
			var best: Dictionary = by_tgt[id][0]
			if not best["known"]:
				return "%s · %s%s · 병력과 승산을 모름\n받아들일 가망 %d%%" % [c["name"], Game.fname(c["f"]), Game.bond_label(c["f"]), best["sum"]]
			return "%s · %s%s · 병력 %d · 성벽 %d\n승산 %d%% · 받아들일 가망 %d%%" % [c["name"], Game.fname(c["f"]), " (동맹)" if Game.allied(Game.player, c["f"]) else Game.bond_label(c["f"]),
				c["tr"], c["def"], roundi(best["odds"] * 100), best["sum"]]))
	if i < 0:
		return
	var ways: Array = by_tgt[ids[i]]
	var p: Dictionary = ways[0]
	var tname: String = Game.cities[p["tgt"]]["name"]
	if ways.size() > 1:
		var j = await _pick_list("%s 출전 · 어디에서 떠날까" % tname, "군사가 떠날 우리 성을 고르십시오. 가까운 우리 성들도 지킬 군사를 남기고 군사를 보탭니다.", ways.map(func(r):
			if not r["known"]:
				return "%s에서 · 군사 %d명 · 장수 %s\n받아들일 가망 %d%%" % [Game.cities[r["src"]]["name"], r["n"], Game.people[r["gen"]]["name"] if r["gen"] != "" else "없음", r["sum"]]
			return "%s에서 · 군사 %d명 · 장수 %s\n승산 %d%% · 받아들일 가망 %d%%" % [Game.cities[r["src"]]["name"], r["n"], Game.people[r["gen"]]["name"] if r["gen"] != "" else "없음",
				roundi(r["odds"] * 100), r["sum"]]))
		if j < 0:
			return
		p = ways[j]
	Sfx.play("page")
	var ans: Dictionary = Campaign.submit(Game, p)
	if ans.is_empty():
		return
	if not ans["yes"]:
		await _message("왕의 대답", ans["text"])
		_refresh()
		return
	var lead := false
	if Campaign.can_lead(Game):
		lead = await _choose("왕의 대답", ans["text"] + "\n\n누가 군사를 이끌겠습니까? 직접 이끌면 싸움을 지휘하고 더 큰 공을 세울 수 있지만, 싸우다 죽을 수도 있습니다.",
			["%s에게 맡긴다" % (Game.people[p["gen"]]["name"] if p["gen"] != "" else "그 성의 군관"), "직접 이끈다"]) == 1
	else:
		await _message("왕의 대답", ans["text"])
	busy = true
	Sfx.play("horn")
	_refresh()
	var res: Dictionary = await Campaign.march(Game, p, lead)
	if not res.has("seen"):
		await _show_battle(res)
	if res.has("note"):
		await _message("%s 출전" % tname, "%s\n\n%s" % ["이겼습니다." if res["win"] else "성을 빼앗지 못했습니다.", res["note"]])
	if Campaign.can_settle(Game, res):
		var stay: bool = await _choose("빼앗은 성", Offices.josa("%s을(를) 빼앗았습니다. 왕이 이 성을 맡아 다스리겠느냐고 묻습니다." % tname), ["%s의 성주가 된다" % tname, Offices.josa("%s(으)로 돌아간다" % Game.cities[res["home"]]["name"])]) == 0
		Campaign.settle(Game, res, stay)
	Game.follow_line()   # 싸우다 죽었으면 뒤를 잇는다
	busy = false
	await _after_events()


func _on_policy() -> void:
	var ks: Array = Petition.kinds(Game.people[Game.hero])
	var i = await _pick_list("나라의 정책", "올해 온 나라에 무엇을 시키시겠습니까?", ks.map(func(k): return "%s · 모든 성의 %s" % [Petition.KINDS[k][4], Petition.VALUE_NAME[Petition.KINDS[k][2]]]))
	if i < 0:
		return
	Sfx.play("stamp")
	await _message("나라의 정책", Petition.policy(Game, ks[i]))
	_refresh()


## 패널 머리: 문장, 큰 이름, 작은 설명.
func _side_header(f: String, title: String, sub: String, tip: String = "") -> void:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(Emblem.new(f, 56))
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var t = Label.new()
	t.text = title
	t.add_theme_font_override("font", serif)
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("f6e7c4"))
	if tip == "":
		v.add_child(t)
	else:
		v.add_child(_noted(t, tip, false))
	var s2 = Label.new()
	s2.text = sub
	s2.add_theme_color_override("font_color", Game.color_of(f).lightened(0.35))
	s2.add_theme_font_size_override("font_size", 14)
	s2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 긴 말이 패널을 넓히지 않게
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(s2)
	side_box.add_child(h)
	var rule = ColorRect.new()
	rule.color = Color(GOLD, 0.35)
	rule.custom_minimum_size = Vector2(0, 1)
	side_box.add_child(rule)


func _section(text: String, tip: String = "") -> Control:
	var l = Label.new()
	l.text = Josa.fix(text)
	l.add_theme_font_override("font", serif)
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", GOLD)
	return l if tip == "" else _noted(l, tip, false)


## 글 옆에 (i)를 달고 긴 설명은 풍선말에 넣는다. fill이면 글이 남는 폭을 채우고 (i)는 오른쪽 끝에 선다.
func _noted(what: Control, tip: String, fill: bool = true) -> Control:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	if fill:
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(what)
	h.add_child(InfoDot.new(tip))
	return h


## 성 이름 바로 아래의 창고: 금과 군량을 크게
func _store_row(title: String, from: Dictionary, tip: String) -> Control:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("0f0b08"), GOLD.darkened(0.45), 1, 4, 8))
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var name_l = _hint(title)
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(name_l)
	for x in [["gold", "금", Color("f3d98a")], ["food", "군량", Color("e9dcc0")]]:
		var part = HBoxContainer.new()
		part.tooltip_text = x[1]
		part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(part)
		var tr = TextureRect.new()
		tr.texture = Art.icon(x[0])
		tr.custom_minimum_size = Vector2(30, 30)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		part.add_child(tr)
		var l = Label.new()
		l.text = str(from[x[0]])
		l.add_theme_font_size_override("font_size", 20 if maxi(from["gold"], from["food"]) < 1000000 else 15)
		l.add_theme_color_override("font_color", x[2])
		part.add_child(l)
	h.add_child(InfoDot.new(tip))
	return p


func _hint(text: String) -> Label:
	var l = Label.new()
	l.text = Josa.fix(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", MUTE)
	l.add_theme_font_size_override("font_size", 13)
	return l


## 능력치 한 칸: 아이콘·이름·값, 그리고 0~1 막대(-1이면 막대 없음).
func _stat(icon_name: String, label: String, value: String, ratio: float, col: Color) -> Control:
	var v = VBoxContainer.new()
	v.custom_minimum_size = Vector2(160, 0)
	v.add_theme_constant_override("separation", 2)
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var t = Art.icon(icon_name) if icon_name != "" else null
	if t != null:
		var tr = TextureRect.new()
		tr.texture = t
		tr.custom_minimum_size = Vector2(26, 26)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var l = Label.new()
	l.text = label
	l.add_theme_color_override("font_color", MUTE)
	l.add_theme_font_size_override("font_size", 14)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val = Label.new()
	val.text = value
	val.add_theme_color_override("font_color", col)
	val.add_theme_font_size_override("font_size", 15)
	h.add_child(val)
	if ratio >= 0:
		var bar = ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = 1.0
		bar.value = clampf(ratio, 0, 1)
		bar.show_percentage = false
		bar.add_theme_stylebox_override("fill", UITheme.box(col.darkened(0.15), Color(0, 0, 0, 0), 0, 2, 0))
		v.add_child(bar)
	return v


## 장수 카드: 초상화, 이름(군주는 ★), 능력치 다섯.
func _gen_card(g: Dictionary) -> Control:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("140f0b"), Color("3a2f22"), 1, 3, 6))
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var col: Color = Game.color_of(g["f"]) if Game.facs.has(g["f"]) else MUTE
	h.add_child(PortraitFrame.new(Game.portrait(g["id"]), Vector2(44, 55), col))
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var nm = Label.new()
	nm.text = g["name"] + ("  ★" if Game.facs.has(g["f"]) and Game.facs[g["f"]]["ruler"] == g["id"] else "")
	nm.add_theme_font_override("font", serif)
	nm.add_theme_font_size_override("font_size", 17)
	nm.add_theme_color_override("font_color", Color("f6e7c4"))
	v.add_child(nm)
	if g["st"] == "act" and Game.facs.has(g["f"]):
		var off_l = Label.new()
		off_l.text = Offices.label(Game, g)
		off_l.add_theme_font_size_override("font_size", 12)
		off_l.add_theme_color_override("font_color", MUTE)
		v.add_child(off_l)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var names = ["통", "무", "지", "정", "매"]
	for i in 5:
		var val: int = g["s"][i]
		var l = Label.new()
		l.text = "%s %d" % [names[i], val]
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", GOLD if val >= 85 else (Color("e9dcc0") if val >= 65 else MUTE))
		row.add_child(l)
	p.tooltip_text = g.get("bio", "")
	return p


func _cmd(label: String, enabled: bool, cb: Callable, icon_name: String = "", tip: String = "") -> void:
	var b = Button.new()
	b.text = Josa.fix(label)
	b.tooltip_text = tip
	b.icon = Art.icon(icon_name) if icon_name != "" else null
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("icon_max_width", 26)
	b.add_theme_constant_override("h_separation", 2)
	b.custom_minimum_size = Vector2(100, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.disabled = not enabled
	b.pressed.connect(cb)
	if icon_name != "":
		spots["cmd:" + icon_name] = b
	cmd_grid.add_child(b)


func _do(result: String, sfx: String = "") -> void:
	Sfx.command(result, sfx)
	if result != "":
		Game.add_log(result, "good")
	_refresh()


# ───────────── 지도 클릭과 대상 선택 ─────────────
func _targets() -> Array:
	if mode == "":
		return []
	if mode == "travel":
		return Travel.targets(Game, Game.cities[mode_src])
	if mode == "move":
		return Travel.haul(Game, Game.cities[mode_src])
	return GameData.adj[mode_src].filter(func(id): return Game.cities[id]["f"] != Game.player)


func _set_mode(m: String) -> void:
	if m == "attack":
		Sfx.play("horn")
	mode = m
	mode_src = selected
	Game.add_log("%s: %s 도시를 지도에서 고르세요. (빈 곳을 누르면 취소)" % [Game.cities[selected]["name"], {"attack": "공격할", "move": "옮겨 갈", "travel": "관리를 보낼"}[m]], "info")
	_refresh()


func _on_city(id: String) -> void:
	if busy:
		return
	if mode != "":
		var tg = _targets()
		var m = mode
		var src = mode_src
		mode = ""
		if id in tg:
			if m == "attack":
				await _attack_dialog(src, id)
			elif m == "travel":
				await _travel_dialog(src, id)
			else:
				await _move_dialog(src, id)
		_refresh()
		return
	selected = id
	Sfx.play("city")
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1 and hud.visible:
		get_viewport().set_input_as_handled()
		_on_help()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2 and hud.visible:
		get_viewport().set_input_as_handled()
		_on_talents(Game.player if selected == "" else Game.cities[selected]["f"])
		return
	# 현대, 싸움, 시작 화면에서는 hud가 꺼져 있다
	if not event.is_action_pressed("ui_cancel") or not hud.visible:
		return
	get_viewport().set_input_as_handled()
	if mode != "":
		mode = ""
		_refresh()
	else:
		_on_menu()


# ───────────── 대화 상자 ─────────────
func _dialog(title: String, body: Control, ok_text: String = "확인", cancel_text: String = "") -> AcceptDialog:
	var d: AcceptDialog = ConfirmationDialog.new() if cancel_text != "" else AcceptDialog.new()
	d.title = Josa.fix(title)
	d.ok_button_text = ok_text
	if cancel_text != "":
		(d as ConfirmationDialog).cancel_button_text = cancel_text
	d.add_child(body)
	d.min_size = Vector2i(520, 0)
	ui.add_child(d)
	d.popup_centered()
	return d


## 확인을 누르면 true, 닫거나 취소하면 false.
func _wait(d: AcceptDialog) -> bool:
	var result = [false]
	d.confirmed.connect(func(): result[0] = true)
	await d.visibility_changed
	# 창은 먼저 닫히고 그다음에 confirmed를 알린다. 한 프레임 기다려야 확인을 누른 것을 안다
	await get_tree().process_frame
	d.queue_free()
	return result[0]


func _text(t: String) -> RichTextLabel:
	var r = RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(500, 0)
	r.text = Josa.fix(t)
	return r


func _message(title: String, text: String) -> void:
	await _wait(_dialog(title, _text(text)))


## 관직표. 벼슬 사다리가 있는 나라는 글이 화면보다 길어 굴려서 본다
func _on_offices() -> void:
	if Ladder.system(Game.player).is_empty():
		await _message("관직표", Offices.table_text(Game.player, Game.fname(Game.player), Game.year()))
	else:
		await _choose("관직표", Ladder.table_text(Game, Game.player), ["닫기"])


## 여러 선택지 중 하나를 고른다. 고른 번호(0부터), 닫으면 -1.
## bg가 있으면 글 아래에 "역사 배경" 단추를 단다 (GameData.backgrounds의 id).
func _choose(title: String, text: String, options: Array, bg: String = "") -> int:
	var d = AcceptDialog.new()
	d.title = title
	d.get_ok_button().visible = false
	return await _ask(d, text, options, true, bg)


const ASK_W := 620.0   # 선택 창 본문의 너비

## 설명과 선택지를 창에 넣고 고르기를 기다린다. 선택지는 세로로 쌓고, 긴 글은 줄을 바꾸고, 화면보다 길면 굴려서 본다.
## row_ok면 한 줄에 다 들어가는 짧은 선택지는 창 아래에 나란히 놓는다.
func _ask(d: AcceptDialog, text: String, options: Array, row_ok: bool = false, bg: String = "", pics: Array = []) -> int:
	d.title = Josa.fix(d.title)
	options = options.map(func(o): return Josa.fix(str(o)))
	d.min_size = Vector2i(520, 0)
	ui.add_child(d)
	var picked = [-1]
	d.custom_action.connect(func(a):
		picked[0] = int(str(a))
		d.hide())
	var font: Font = d.get_theme_font("font", "Button")
	var fs: int = d.get_theme_font_size("font_size", "Button")
	var row_w := 0.0
	for o in options:
		row_w += font.get_string_size(I18n.t(str(o)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 32.0
	var in_row: bool = row_ok and row_w <= ASK_W
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	d.add_child(scroll)
	var box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	# 창이 뜨기 전에 높이를 알아야 가운데에 놓을 수 있어서, 정해진 너비로 미리 잰다 (14는 스크롤 막대 자리)
	var w := ASK_W - 14.0
	var label = _text(text)
	box.add_child(label)
	label.size = Vector2(w, 0)
	var h: float = label.get_content_height() + 6.0
	if bg != "":
		var hb = Button.new()
		hb.text = HistoryWindow.BUTTON
		hb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		hb.custom_minimum_size = Vector2(0, 38)
		hb.pressed.connect(func(): HistoryWindow.open(self, d, bg))
		box.add_child(hb)
		h += 44.0
	for i in options.size():
		if in_row:
			d.add_button(options[i], false, str(i))
			continue
		var b = Button.new()
		b.text = options[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var pic_w := 0.0
		if i < pics.size() and pics[i] != "":
			b.icon = Art.picture(pics[i])
			b.add_theme_constant_override("icon_max_width", 48)
			b.add_theme_constant_override("h_separation", 12)
			pic_w = 60.0
		var th: float = font.get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, w - 20.0 - pic_w, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
		b.custom_minimum_size = Vector2(0, maxf(38.0 if pic_w == 0.0 else 72.0, th + 18.0))
		b.pressed.connect(func(): d.custom_action.emit(str(i)))
		box.add_child(b)
		h += b.custom_minimum_size.y + 6.0
	# 260은 창 제목, 단청 테두리, 아래 단추 줄의 몫
	scroll.custom_minimum_size = Vector2(ASK_W, minf(h, ui.get_viewport_rect().size.y - 260.0))
	d.popup_centered()
	await d.visibility_changed
	d.queue_free()
	await get_tree().process_frame   # 닫힌 창이 자리를 비운 뒤에 다음 창을 띄운다
	return picked[0]


func _slider(min_v: int, max_v: int, value: int, step: int, label_fn: Callable) -> Array:
	var box = VBoxContainer.new()
	var s = HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(480, 28)
	var l = Label.new()
	var upd = func(_v = 0): l.text = label_fn.call(int(s.value))
	s.value_changed.connect(upd)
	upd.call()
	box.add_child(s)
	box.add_child(l)
	return [box, s]


func _on_recruit() -> void:
	var c: Dictionary = Game.cities[selected]
	var mx = Game.recruit_max(c)
	var sl = _slider(1000, mx, mini(3000, mx), 1000, func(v): return "%d명 · 금 %d · 민심 -%d" % [v, int(v) / 1000 * Game.recruit_price(c), roundi(v / 1000.0 * 1.5)])
	if await _wait(_dialog("%s 징병" % c["name"], sl[0], "징병", "취소")):
		_do(Game.cmd_recruit(c, int(sl[1].value)), "recruit")


func _on_hire() -> void:
	var c: Dictionary = Game.cities[selected]
	var fr = Game.free_in(selected)
	var opts: Array = fr.map(func(g): return "%s (%d%%) · %s" % [g["name"], Game.recruit_chance(Game.player, g), g["bio"]])
	var i = await _choose("재야 인물 등용", "누구를 불러 볼까요? 괄호 안은 부름에 응할 가능성입니다.", opts)
	if i >= 0:
		var msg = Game.cmd_hire(c, fr[i]["id"])
		_do(msg, "hire" if fr[i]["st"] == "act" else "deny")


## 수소문: 가까운 성의 재야를 골라 이 성으로 부른다.
func _on_seek() -> void:
	var c: Dictionary = Game.cities[selected]
	var found: Array = Talent.seekable(Game, c)
	if found.is_empty():
		await _message("재야 수소문", "지금은 가까운 성에 재야 인물이 없습니다. 재야는 계절마다 성 사이를 떠도니 나중에 다시 알아볼 수 있습니다.")
		return
	var i = await _pick_list("재야 수소문", "누구를 %s에 부를까요? 금 %d과(와) 명령 하나를 씁니다. 부름에 응해 온 사람은 한 해쯤 머물고, 등용은 따로 해야 합니다." % [c["name"], Talent.SEEK_COST],
		found.map(func(x):
			var g: Dictionary = x["g"]
			return "%s (%d%%) · %s에 있음 · 통%d 무%d 지%d 정%d 매%d" % ([g["name"], x["p"], Game.cities[g["c"]]["name"]] + g["s"])))
	if i >= 0:
		var gid: String = found[i]["g"]["id"]
		var msg := Talent.cmd_seek(Game, c, gid)
		_do(msg, "hire" if Game.people[gid]["c"] == c["id"] else "deny")


## 성주가 왕에게 인재를 청한다.
func _on_ask_talent() -> void:
	var ks: Array = Talent.KINDS.keys()
	var c: Dictionary = Game.cities[Game.people[Game.hero]["c"]]
	var i = await _pick_list("왕에게 인재를 청한다", "%s에는 지금 주인공 말고 %d명이 있습니다. 사람이 모자란 성일수록, 공적이 높고 왕과 가까울수록 잘 들어줍니다. 누구를 보낼지는 왕이 고릅니다." % [c["name"], Talent.weigh(Game, ks[0])["others"]],
		ks.map(func(k):
			var w: Dictionary = Talent.weigh(Game, k)
			return "%s · %s · %s" % [Talent.KINDS[k][0], Talent.KINDS[k][1], "들어줄 가망 %d%% (보낼 만한 사람 %d명)" % [w["sum"], w["spare"]] if w["spare"] > 0 else "보낼 만한 사람이 없음"]))
	if i < 0:
		return
	Sfx.play("page")
	await _message("왕의 대답", Talent.ask(Game, ks[i]))
	_refresh()


func _attack_dialog(src_id: String, tgt_id: String) -> void:
	var src: Dictionary = Game.cities[src_id]
	var tgt: Dictionary = Game.cities[tgt_id]
	var lord_bond: bool = Game.lord_of(tgt["f"]) == Game.player or Game.lord_of(Game.player) == tgt["f"]
	if lord_bond:
		if await _choose("속국 관계", "%s%s입니다. 공격하면 속국 관계가 끊어집니다." % [Game.fname(tgt["f"]), Game.bond_label(tgt["f"])], ["그만둔다", "그래도 공격"]) != 1:
			return
	elif Game.allied(Game.player, tgt["f"]):
		if await _choose("동맹국 공격", "%s은(는) 동맹국입니다. 공격하면 동맹이 깨지고 신의가 30 떨어집니다." % Game.fname(tgt["f"]), ["그만둔다", "그래도 공격"]) != 1:
			return
	elif Pacts.has(Game, Game.player, tgt["f"], "truce"):
		if await _choose("불가침을 맺은 나라", "%s과(와) 서로 치지 않기로 했습니다. 공격하면 약속이 깨지고 신의가 25 떨어집니다." % Game.fname(tgt["f"]), ["그만둔다", "그래도 공격"]) != 1:
			return
	var gs = Game.gens_in(src_id, Game.player)
	var box = VBoxContainer.new()
	var dg = Game.best_gen(tgt_id, tgt["f"])
	var known: bool = Spy.sees(Game, tgt_id)
	if not known:
		box.add_child(_text("수비: %s · 병력과 장수를 모릅니다. 먼저 그 성을 눌러 [b]첩보[/b]를 보내면 승산을 알 수 있습니다." % Game.fname(tgt["f"])))
	else:
		box.add_child(_text("수비: %s · 병력 %d · 성벽 %d · 훈련 %d%s" % [Game.fname(tgt["f"]), tgt["tr"], tgt["def"], tgt["train"], (" · 장수 " + Game.people[dg]["name"]) if dg != "" else ""]))
	var aid: Array = Game.aid_for(tgt, Game.player)
	if known and not aid.is_empty():
		box.add_child(_text("원군: " + ", ".join(aid.map(func(a): return "%s %d명" % [Game.fname(a["f"]), a["n"]]))))
	var ter: Dictionary = Game.battlefield(src_id, tgt_id)
	box.add_child(_text("지형: " + Battle.terrain_text(ter)))
	var sea_s: Dictionary = Game.sea_sides({"g": gs[0]["id"] if not gs.is_empty() else "", "f": src["f"], "tr": src["tr"], "train": src["train"]}, {"f": tgt["f"], "terrain": ter}, src, tgt) if ter["sea"] else {}
	if not known and ter["sea"]:
		box.add_child(_text("바다: 적의 수군이 나와 바닷길을 막을 수도 있다"))
	elif not sea_s.is_empty():
		box.add_child(_text("바다: 적의 수군 %d명이 나와 바닷길을 막을 수 있다" % sea_s["D"]["tr"]))
	var arms := Troops.edge_text(Game, src["f"], tgt["f"])
	if arms != "":
		box.add_child(_text("무기: " + arms))
	var ob = OptionButton.new()
	for g in gs:
		ob.add_item("%s (통%d 무%d 지%d)" % [g["name"], g["s"][0], g["s"][1], g["s"][2]])
	ob.add_item("장수 없이")
	box.add_child(ob)
	# 전술: 장수의 지력과 길의 지형에 따라 고를 수 있는 것이 달라진다
	var tb = OptionButton.new()
	box.add_child(tb)
	var tdesc = _text("")
	box.add_child(tdesc)
	var tacs: Array = []
	var odds_l = Label.new()
	odds_l.add_theme_color_override("font_color", GOLD)
	var gid_of = func() -> String: return gs[ob.selected]["id"] if ob.selected < gs.size() else ""
	var tac_of = func() -> String: return tacs[tb.selected] if tb.selected >= 0 and tb.selected < tacs.size() else "front"
	var sl = _slider(1000, src["tr"], maxi(1000, int(src["tr"] * 0.8 / 500) * 500), 500, func(v): return "%d명 출진 · 성에 %d명 남음 · 군량 %d" % [v, src["tr"] - v, roundi(v / 20.0)])
	var upd = func(_v = 0):
		var tac: String = tac_of.call()
		var t: Dictionary = Battle.TACTICS[tac]
		tdesc.text = t["desc"] + ("" if tac == "front" or not known else " (성공 %d%%)" % roundi(Battle.tactic_chance(Game, gid_of.call(), dg, tac) * 100))
		if not known:
			odds_l.text = "승산을 알 수 없음"
			return
		var p = Battle.odds(Game, {"g": gid_of.call(), "f": src["f"], "tr": int(sl[1].value), "train": src["train"], "tactic": tac},
			{"g": dg, "f": tgt["f"], "tr": tgt["tr"] + Game.aid_total(aid), "train": tgt["train"], "def": tgt["def"], "terrain": ter}, 60)
		odds_l.text = "자동으로 처리할 때의 승산 %d%%" % roundi(p * 100)
	var fill_tacs = func(_i = 0):
		var keep: String = tac_of.call()
		tacs.clear()
		tacs.append_array(Battle.tactics_for(Game, gid_of.call(), ter))
		tb.clear()
		for id in tacs:
			tb.add_item(Battle.TACTICS[id]["name"])
		tb.select(maxi(0, tacs.find(keep)))
		upd.call()
	sl[1].value_changed.connect(upd)
	ob.item_selected.connect(fill_tacs)
	tb.item_selected.connect(upd)
	fill_tacs.call()
	box.add_child(sl[0])
	box.add_child(odds_l)
	if not await _wait(_dialog("%s → %s 출진" % [src["name"], tgt["name"]], box, "출진", "취소")):
		return
	busy = true
	var res = await Game.attack(src, tgt, gid_of.call(), int(sl[1].value), tac_of.call())
	if not res.has("seen"):
		await _show_battle(res)
	for gid in res["captives"]:
		var g: Dictionary = Game.people[gid]
		var is_ruler: bool = Game.facs[res["df"]]["alive"] and Game.facs[res["df"]]["ruler"] == gid
		var opts = ["처형", "풀어 준다"]
		if not is_ruler:
			opts.append("등용 (%d%%)" % Game.recruit_chance(Game.player, g))
		var i = await _choose("포로: " + g["name"], "%s\n\n%s의 %s을(를) 사로잡았습니다." % [g["bio"], Game.fname(res["df"]), "군주" if is_ruler else "장수"], opts)
		Game.add_log(Game.resolve_captive(gid, res["df"], ["kill", "free", "hire"][i if i >= 0 else 1]), "good")
	busy = false
	await _after_events()


func _move_dialog(src_id: String, dst_id: String) -> void:
	var src: Dictionary = Game.cities[src_id]
	var dst: Dictionary = Game.cities[dst_id]
	var box = VBoxContainer.new()
	var checks: Array = []
	for g in Game.gens_in(src_id, Game.player):
		var cb = CheckBox.new()
		cb.text = g["name"]
		cb.set_meta("gid", g["id"])
		box.add_child(cb)
		checks.append(cb)
	var sl = _slider(0, src["tr"], int(src["tr"] / 2 / 500) * 500, 500, func(v): return "병력 %d명 이동" % v)
	box.add_child(sl[0])
	if await _wait(_dialog("%s → %s 부대 이동" % [src["name"], dst["name"]], box, "이동", "취소")):
		var gids: Array = checks.filter(func(cb): return cb.button_pressed).map(func(cb): return cb.get_meta("gid"))
		if int(sl[1].value) > 0 or not gids.is_empty():
			_do(Game.cmd_move(src, dst, int(sl[1].value), gids), "march")
			await _show_posting()


## 관리 이동: 길과 걸리는 계절을 보이고, 떠날 사람을 고른다 (travel.gd)
func _travel_dialog(src_id: String, dst_id: String) -> void:
	var src: Dictionary = Game.cities[src_id]
	var dst: Dictionary = Game.cities[dst_id]
	var path: Array = Travel.route(Game, src["f"], src_id, dst_id)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_section("%d칸 · %d계절 뒤 도착" % [path.size(), Travel.seasons(path.size(), Travel.step(Game, src["f"]))]))
	var gov: String = Game.governor(src_id)
	var text: String = "가는 길: " + " → ".join(([src_id] + path).map(func(id): return Game.cities[id]["name"]))
	text += "\n떠난 사람은 도착할 때까지 어느 성에서도 일하거나 싸우지 못합니다."
	if gov == Game.hero and not Game.commands_nation():
		text += "\n주인공이 떠나면 %s의 성주 자리를 내놓고, 성 창고에 남은 것은 나라 창고로 돌아갑니다." % src["name"]
	var note := _hint(text)
	note.custom_minimum_size = Vector2(520, 0)
	box.add_child(note)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var checks: Array = []
	for g in Game.gens_in(src_id, src["f"]):
		var cb = CheckBox.new()
		var post: String = Offices.label(Game, g)
		cb.text = "%s · %s · 통%d 무%d 지%d 정%d 매%d" % ([g["name"], post + (" (이 성을 다스림)" if g["id"] == gov else "")] + g["s"])
		cb.set_meta("gid", g["id"])
		list.add_child(cb)
		checks.append(cb)
	scroll.custom_minimum_size = Vector2(520, minf(300, checks.size() * 44))
	var d := _dialog("%s → %s 관리 이동" % [src["name"], dst["name"]], box, "떠나보낸다", "취소")
	var ok := d.get_ok_button()
	ok.disabled = true
	for cb in checks:
		cb.toggled.connect(func(_on): ok.disabled = not checks.any(func(x): return x.button_pressed))
	if await _wait(d):
		_do(Travel.cmd_go(Game, src, dst, checks.filter(func(cb): return cb.button_pressed).map(func(cb): return cb.get_meta("gid"))), "march")


## 길을 가는 사람마다 한 줄: 누가 어디로, 몇 계절 뒤에. 우리 성에 묵는 동안에는 멈추게 할 수 있다.
func _travel_rows(title: String, who: Array, into: Container) -> void:
	if who.is_empty():
		return
	into.add_child(_section("%s %d명" % [title, who.size()]))
	for g in who:
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		into.add_child(row)
		var n: int = Travel.left(Game, g)
		var l := _hint("%s · %s → %s · %s" % [g["name"], Game.cities[g["c"]]["name"], Game.cities[g["trip"]["to"]]["name"], "%d계절 뒤 도착" % n if n > 0 else "길이 끊김"])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		if Travel.can_stop(Game, g):
			var b = Button.new()
			b.text = "멈추기"
			b.tooltip_text = Josa.fix("%s에 머물게 한다. 여기서 다시 다른 성으로 보낼 수 있다" % Game.cities[g["c"]]["name"])
			b.disabled = busy
			b.add_theme_font_size_override("font_size", 13)
			b.pressed.connect(func(): _do(Travel.stop(Game, g)))
			row.add_child(b)


## 플레이어가 낀 싸움이 벌어졌다 (공격이든 수비든 여기서 멈춰 기다린다).
## 직접 지휘하면 끝난 Skirmish를, 자동으로 맡기면 null을 돌려준다. ctx = Game._fight가 넘기는 싸움의 사정
func _on_battle(ctx: Dictionary) -> Variant:
	var sea: Dictionary = ctx.get("sea", {})
	if auto_battles and Game.in_turn:
		return "stay" if sea.get("stay", false) and not sea["sortie"] else null
	var A: Dictionary = ctx["A"]
	var D: Dictionary = ctx["D"]
	var gname = func(id): return Game.people[id]["name"] if id != "" else "장수 없음"
	var text = "[b]%s[/b] %s · 병력 %d\n[b]%s[/b] %s · 병력 %d · 성벽 %d\n지형: %s" % [Game.fname(ctx["src"]["f"]), gname.call(A["g"]), A["tr"],
		Game.fname(ctx["tgt"]["f"]), gname.call(D["g"]), D["tr"], D["def"], Battle.terrain_text(D.get("terrain", {}))]
	if D.get("weather", "clear") != "clear":
		var sky: Dictionary = Game.weather_def(D["weather"])
		text += "\n%s: %s" % [sky["name"], sky["desc"]]
	var arms := Troops.edge_text(Game, ctx["src"]["f"], ctx["tgt"]["f"])
	if arms != "":
		text += "\n무기: " + arms
	if not sea.is_empty():
		text = "[b]%s[/b] %s · 함대 %d명\n[b]%s[/b] %s · 함대 %d명" % [Game.fname(A["f"]), gname.call(A["g"]), A["tr"], Game.fname(D["f"]), gname.call(D["g"]), D["tr"]]
		if sea.has("desc"):
			text = I18n.t(sea["desc"]) + "\n\n" + text
		var fleets := Naval.sea_edge_text(Game, A, D)
		if fleets != "":
			text += "\n" + fleets
		if D.get("weather", "clear") != "clear":
			text += "\n%s: %s" % [Game.weather_def(D["weather"])["name"], Game.weather_def(D["weather"])["desc"]]
		if sea.get("stay", false):
			text += "\n\n바다에서 이기면 적은 뭍에 오르지 못합니다. 지면 그만큼 적은 군사로 성을 지켜야 하고, 적이 거침없이 상륙합니다."
		elif not sea.has("set"):
			text += "\n\n적의 수군이 바닷길을 막아섰습니다. 이겨야 상륙할 수 있고, 이기면 상륙이 쉬워집니다."
	if ctx["role"] == "officer":
		text += "\n\n%s은(는) 성을 지키는 한 부대를 맡습니다." % Game.people[Game.hero]["name"]
	var opts = ["직접 싸운다", "자동으로 처리"]
	if sea.has("set"):
		opts[1] = "역사에 맡긴다"
	elif sea.get("stay", false):
		opts = ["나가서 직접 싸운다", "나가서 자동으로 처리", "성에서 기다린다"]
	if Game.in_turn:
		opts.append("이번 계절은 모두 자동으로")
	Sfx.play("horn")
	var i = await _choose(sea.get("title", "%s 공방전" % ctx["tgt"]["name"]), text, opts)
	if i != 0:
		auto_battles = Game.in_turn and i == opts.size() - 1
		return "stay" if sea.get("stay", false) and (i == 2 or auto_battles and not sea["sortie"]) else null
	var sk = (Naval if not sea.is_empty() else Skirmish).new(Game, A, D, ctx["src"], ctx["tgt"], ctx["side"], ctx["role"])
	var scene = SkirmishScene.new(sk)
	scene.title = sea.get("title", "")
	scene.menu_open = func(): await GameMenu.open(self, Callable(), _option_rows)
	_keep_wheel(scene)
	ui.add_child(scene)
	Bgm.scene("battle")
	# 가려진 지도는 그리지 않는다
	map_view.visible = false
	hud.visible = false
	await scene.run()
	map_view.visible = true
	hud.visible = true
	Bgm.scene("game")
	scene.queue_free()
	return sk


func _show_battle(res: Dictionary) -> void:
	var A: Dictionary = res["A"]
	var D: Dictionary = res["D"]
	var t = "[b]%s[/b] %s %d명  對  [b]%s[/b] %s %d명\n\n" % [Game.fname(res["af"]), Game.people[A["g"]]["name"] if A["g"] != "" else "장수 없음", A["tr"],
		Game.fname(res["df"]), Game.people[D["g"]]["name"] if D["g"] != "" else "장수 없음", D["tr"]]
	for a in res.get("aid", []):
		t += "[color=#9fd08a]%s의 원군 %d명이 수비를 돕는다.[/color]\n" % [Game.fname(a["f"]), a["n"]]
	for r in res["rounds"]:
		t += ("[color=#e8b64a]%s[/color]\n" if r["key"] else "%s\n") % r["text"]
	var end := "공격군이 물러났다."
	if res["win"] and res.get("raid", false):
		end = "%s의 군사가 %s을(를) 노략질하고 바다로 물러갔다. 금 %d, 군량 %d을(를) 빼앗겼다. 성은 지켰다." % [
			Game.fname(res["af"]), Game.cities[res["tgt"]]["name"], res["loot"]["gold"], res["loot"]["food"]]
	elif res["win"]:
		end = "%s이(가) %s을(를) 함락했다!" % [Game.fname(res["af"]), Game.cities[res["tgt"]]["name"]]
	t += "\n[b]%s[/b]" % end
	var body: Control = _text(t)
	var bg = Art.tex("ui/battle_bg")
	if bg != null:
		var wrap = VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 12)
		var ban = TextureRect.new()
		ban.texture = bg
		ban.custom_minimum_size = Vector2(620, 220)
		ban.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ban.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		wrap.add_child(ban)
		(body as RichTextLabel).custom_minimum_size = Vector2(620, 0)
		wrap.add_child(body)
		body = wrap
	Sfx.battle(res, Game.player)
	Bgm.scene("battle")
	await _wait(_dialog(Game.cities[res["tgt"]]["name"] + " 공방전", body))
	Sfx.hush()
	Bgm.scene("game")


# ───────────── 상단 버튼 ─────────────
func _on_auto() -> void:
	if not busy:
		Game.auto_develop()


func _on_sound() -> void:
	await _wait(_dialog("소리 설정", Sfx.settings_panel(), "닫기"))
	Sfx.save_settings()


## 옵션 창: 화면, 이 놀이의 설정(rows), 소리. ESC 메뉴와 시작 화면에서 연다.
func _show_options(rows: Array) -> void:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(_section("화면"))
	box.add_child(screen_mode.option())
	if not rows.is_empty():
		box.add_child(_section("게임"))
		for r in rows:
			box.add_child(r)
	if not Taster.on():
		box.add_child(_section("언어"))
		box.add_child(Lang.row())
	box.add_child(_section("소리"))
	box.add_child(Sfx.settings_panel(230.0 if rows.is_empty() else 110.0))   # 놀이 중에는 줄이 더 많다
	await _wait(_dialog("옵션", box, "닫기"))
	Sfx.save_settings()


## ESC 메뉴. 턴이 도는 중이나 다른 창이 떠 있을 때는 열지 않는다.
func _on_menu() -> void:
	if busy or not GameMenu.can_open(self):
		return
	if await GameMenu.open(self, _save, _option_rows):
		mode = ""
		sel_era = Game.era_id
		_drop_options()          # 이 판에서 더해진 세력과 가상 설정을 시작 화면에 남기지 않는다
		_show_title()


func _on_help() -> void:
	if not busy and GameMenu.can_open(self):
		guide.open_help()


func _option_rows() -> Array:
	var rows: Array = [guide.option_row(), _crown_check("왕 교체는 로그로만 보기")]
	if not Game.vows.is_empty():
		rows.append(_wide_hint("스스로 건 제약: %s" % Trials.vow_line(Game)))
	if Trials.live(Game):
		return rows + [_wide_hint("도전을 하는 동안에는 난이도를 바꿀 수 없습니다.")]
	# 옵션 창이 화면보다 길어지지 않게 난이도 다섯 칸은 두 줄씩 놓고 설명은 풍선말로 보인다
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	for k in Difficulty.knobs():
		grid.add_child(_difficulty_row(k, Difficulty.level(Game, k["id"]), func(l): Difficulty.put(Game, k["id"], l), false))
	return rows + [_section("난이도"), grid]


func _save() -> bool:
	var ok = Game.save_game(true)
	Sfx.play("stamp" if ok else "deny")
	Game.add_log("게임을 저장했다." if ok else "저장하지 못했다.", "good")
	_refresh()
	return ok


func _on_end_turn() -> void:
	if busy or Game.over:
		return
	busy = true
	auto_battles = false
	mode = ""
	Sfx.play("turn")
	_refresh()
	await get_tree().process_frame
	await Game.end_turn()
	for res in Game.reports:
		await _show_battle(res)
	busy = false
	await _after_events()
	if gone_modern() or title_screen.visible:
		return
	Game.save_game()
	_refresh()


## 턴이나 전투 뒤에 생긴 일(분기점 선택, 통일, 멸망)을 차례로 보여 준다.
func _after_events() -> void:
	Feats.check(Game)      # 턴 사이에 치른 전투로 통일했을 수도 있다
	FeatsWindow.tell(self)
	await _show_stories()
	while not Game.pending_choices.is_empty():
		var fk: Dictionary = Game.pending_choices[0]
		if fk.has("person"):
			Game.meet(Game.life_person(fk), "갈림길 「%s」" % fk["title"])
		var opts: Array = [fk["history"]["label"] + " (역사대로)"]
		for a in fk["alts"]:
			opts.append(a["label"])
		var head = "역사의 분기점 · %d년" % int(fk["year"])
		var body = "실제 역사에서는 이렇게 흘러갔습니다: %s.\n어느 길을 가시겠습니까?" % fk["history"]["label"]
		if fk.get("fiction", false):
			opts[0] = fk["history"]["label"]
			head = "가상 역사의 갈림길 · %d년" % int(fk["year"])
			body = "%s\n\n지어낸 역사이므로 정해진 답이 없습니다. 어느 길을 가시겠습니까?" % Game.fill_text(fk["desc"], {})
		elif fk.has("person"):
			var who: Dictionary = Game.people.get(Game.life_person(fk), {})
			head = "%s · %d년 · %s" % [fk["title"], int(fk["year"]), who.get("name", "")]
			body = "%s\n\n실제 역사에서는: %s.\n어느 길을 가시겠습니까?" % [fk["desc"], fk["history"]["label"]]
		Sfx.play("fork")
		var i = await _choose(head, body, opts, GameData.background_of(fk["id"]))
		Game.resolve_fork(fk, maxi(i, 0))
		await Game.run_sea()
		FeatsWindow.tell(self)
		await _show_stories()
	await _show_woes()
	await _show_mends()
	await _show_whim()
	await _show_goals()
	await _show_envoy()
	await _show_prowl()
	await _show_crowns()
	await _show_posting()
	await _show_births()
	if not Game.steward_news.is_empty() and not Game.over:
		var news := "\n".join(Game.steward_news)
		Game.steward_news.clear()
		await _message("직접 다스릴 성", news)
	if not Game.travel_news.is_empty() and not Game.over:
		var halted := "\n".join(Game.travel_news)
		Game.travel_news.clear()
		await _message("길이 끊긴 관리", halted)
	while not Game.recall.is_empty() and not Game.over:
		await _recall_dialog()
	if not Game.plot.is_empty() and not Game.over:
		await _plot_dialog()
	Trials.check(Game)
	var after := await TrialWindow.result(self, Game)
	if after != "":
		sel_era = Game.era_id
		_drop_options()
		_show_title()
		if after != "title":
			await TrialWindow.start(self, after)
		return
	if Game.era_end != "" and not Trials.live(Game) and not Game.fired.has("_era_prompt_" + Game.era_end) and not Game.over:
		Game.fired["_era_prompt_" + Game.era_end] = true
		await _era_end_dialog()
		if gone_modern():
			return
	if Game.over:
		await EndingWindow.show(self, Epilogue.build(Game, "line" if Game.over_reason == "line" else "fall"), "시작 화면으로")
		Game.save_game()      # 끝난 판도 저장 칸에 남긴다. 시작 화면으로 가면 판이 비워진다
		_show_title()
	_refresh()


## 근대의 판을 마치고 현대의 기업 화면으로 넘어갔는가. 이때 GameData는 이미 현대를 읽고 있어 나라 화면을 그리거나 저장하면 안 된다
func gone_modern() -> bool:
	return GameData.era_id != Game.era_id


## 왕의 부름: 까닭을 알아보면 같은 창을 다시 띄우고, 답하면 결과를 보여 준다. 창을 닫으면 사양한 것으로 본다.
func _recall_dialog() -> void:
	var l: Array = Court.letter(Game)
	var opts: Array = Court.options(Game)
	var i = await _choose(l[0], l[1], opts.map(func(o): return o[1]))
	var msg: String = Court.answer(Game, opts[i][0] if i >= 0 else "stay")
	var told: bool = await _show_posting()
	if msg != "" and not told:
		await _message("왕의 부름", msg)


## 상대 계파의 계략: 조짐을 보여 주고 어떻게 할지 묻는다. 창을 닫으면 내버려 둔 것으로 본다.
func _plot_dialog() -> void:
	var l: Array = Scheme.letter(Game)
	if l.is_empty():
		return
	var opts: Array = Scheme.options(Game)
	Sfx.play("story")
	var i = await _choose(l[0], l[1], opts.map(func(o): return o[1]))
	var msg: String = Scheme.answer(Game, opts[i][0] if i >= 0 else "ignore")
	if msg != "":
		await _message(l[0], msg)


## 시대 결산: 통일했거나 시대가 저물면 엔딩 창으로 돌아보고, 다음 시대로 넘어갈지 묻는다.
func _era_end_dialog() -> void:
	var era_name: String = GameData.era["name"]
	await EndingWindow.show(self, Epilogue.build(Game, Game.era_end), "다음")
	var alive: Array = GameData.faction_ids().filter(func(f): return Game.facs[f]["alive"])
	alive.sort_custom(func(a, b): return Game.cities_of(a).size() > Game.cities_of(b).size())
	var board: Array = alive.slice(0, 6).map(func(f): return "%s %d성" % [Game.fname(f), Game.cities_of(f).size()])
	var text = "%d년의 판도: %s" % [Game.year(), ", ".join(board)]
	var nxt: Dictionary = GameData.era_def(GameData.era.get("next_era", ""))
	if Game.can_advance():
		text += "\n\n지금의 판도와 살아 있는 인물을 그대로 안고 %s(%s)(으)로 넘어갈 수 있습니다." % [Game.next_era_name(), nxt["years"]]
		var i = await _choose("시대 결산 · %s" % era_name, text, ["%s(으)로 넘어간다" % Game.next_era_name(), "이 시대를 계속한다"])
		if i == 0:
			Game.advance_era()
			Sfx.play("unify")
			_ensure_map()
			_enter_game()
			await _show_stories()
			await _show_posting()
	else:
		if nxt.get("kind", "") == "corp":
			text += "\n\n다음 시대(%s)는 나라가 아니라 기업 가문의 이야기입니다. %s" % [nxt["name"], Legacy.describe(Legacy.of(Game))]
			if await _choose("시대 결산 · %s" % era_name, text, ["%s(으)로 넘어간다" % nxt["name"], "이 시대를 계속한다"]) == 0 and await CorpScreen.inherit(self):
				return
			_refresh()
			return
		elif not nxt.is_empty():
			text += "\n\n다음 시대(%s)는 아직 준비 중입니다. 이 시대를 계속 이어 갈 수 있습니다." % nxt["name"]
		await _message("시대 결산 · %s" % era_name, text)


# ───────────── 사건 설명 화면 ─────────────
## 쌓인 사건 스크립트를 차례로 보여 준다. 장면마다 초상화·이름·대사, [다음]과 [건너뛰기].
## 큰 재해에 어떻게 답할지 묻는다. 닫으면 내버려 두는 것이 아니라 다시 묻는다.
func _show_woes() -> void:
	for w in Game.woes.filter(func(x): return x.get("ask", false)):
		while w.get("ask", false):      # 왕에게 청했다가 거절당하면 다시 고른다
			if Game.over:
				return
			var names := "·".join(w["cities"].map(func(id): return Game.cities[id]["name"]))
			var id: String = await _choose_aid("재해 대응 · %s" % Game.date_str(), "%s에 %s이(가) 들었습니다. 어떻게 하시겠습니까?" % [names, Woes.title(w)], w["cities"][0], Woes.options(Game, w))
			Woes.answer(Game, w, id)
			if w.has("reply"):
				await _message("왕의 대답", w["reply"])
				w.erase("reply")
			Game.add_log("%s 대응: %s." % [Woes.title(w), Woes.said(id)], "info")
	_refresh()


## 전쟁으로 무너진 성의 복구: 나라를 맡았으면 여러 성을, 성주면 맡은 성을 정한다
func _show_mends() -> void:
	for a in Relief.asks(Game).duplicate():
		while a in Relief.asks(Game):
			if Game.over:
				return
			var names := "·".join(a["cities"].map(func(id): return Game.cities[id]["name"]))
			var id: String = await _choose_aid("전쟁 뒤의 복구 · %s" % Game.date_str(), "싸움으로 %s의 성벽이 무너지고 백성이 지쳤습니다. 어떻게 하시겠습니까?" % names, a["cities"][0], Relief.options(Game, a))
			var msg: String = Relief.answer(Game, a, id)
			if id == "beg":
				await _message("왕의 대답", msg)
	_refresh()


## 창고를 보여 주고 고르게 한다. 모자라 고를 수 없는 것은 글로만 적는다. 닫으면 다시 묻는다.
func _choose_aid(title: String, text: String, cid: String, opts: Array) -> String:
	var P: Dictionary = Game.purse(Game.cities[cid])
	var open: Array = opts.filter(func(o): return o["ok"])
	text += "\n창고: 금 %d · 군량 %d" % [P["gold"], P["food"]]
	for o in opts:
		if not o["ok"]:
			text += "\n[color=#b9aa92]창고가 모자라 고를 수 없음: %s[/color]" % o["text"]
	var i := -1
	while i < 0:
		i = await _choose(title, text, open.map(func(o): return o["text"]))
	return open[i]["id"]


## 왕의 고집: 나라를 맡은 플레이어가 왕을 말릴지 정한다. 닫으면 다시 묻는다.
func _show_whim() -> void:
	var w: Dictionary = Royal.whim(Game)
	if w.is_empty() or Game.over or not Game.commands_nation():
		return
	var W: Dictionary = Royal.whim_def(w)
	var opts: Array = Royal.options(Game)
	var text := "%s\n나라 창고: 금 %d · 이 일에 드는 금 %d" % [W["text"], Game.facs[Game.player]["gold"], int(w["gold"])]
	Sfx.play("story")
	var i := -1
	while i < 0:
		i = await _choose("가상 역사 · 왕의 고집 · %s" % W["title"], text, opts.map(func(o): return o[1]))
	var msg: String = Royal.answer(Game, opts[i][0])
	if msg != "":
		await _message("왕의 고집", msg)
	_refresh()


## 나라의 목표: 세운 것마다 한 줄. 빈 자리가 있으면 정하는 단추를 둔다.
func _goal_rows() -> void:
	if Taster.on() or not Game.facs.has(Game.player) or not Game.facs[Game.player]["alive"]:
		return
	var now: Dictionary = Game.goals["now"]
	var free: Array = Goals.SPANS.filter(func(s): return not now.has(s) and not Goals.offers(Game, s).is_empty()) if Game.commands_nation() else []
	if now.is_empty() and free.is_empty():
		return
	side_box.add_child(_section("나라의 목표", "단기는 2년, 중기는 10년, 장기는 40년 안에 이룹니다. 공사는 계절마다 나라 창고의 금을 쓰고 봄마다 민심을 1씩 깎습니다." + ("" if Game.commands_nation() else "\n왕이 정합니다. 정무 보좌나 출전·순찰로 거들수록 공사가 빨라지고, 네 번 이상 거들면 이룰 때 공적을 얻습니다.")))
	for s in Goals.SPANS:
		if now.has(s):
			var l := _noted(_hint(Goals.line(Game, s)), Goals.tip(Game, s))
			side_box.add_child(l)
			spots["goal:" + s] = l
	for s in free:
		var b = Button.new()
		b.text = "%s 목표를 정한다" % Goals.data()["spans"][s]["name"]
		b.disabled = busy
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func(): await _pick_goal(s))
		side_box.add_child(b)


## 나라의 목표를 고르는 창
func _pick_goal(span: String) -> void:
	var sp: Dictionary = Goals.data()["spans"][span]
	var ds: Array = Goals.offers(Game, span)
	var opts: Array = ds.map(func(d): return "\n".join([d["name"], d["why"], Goals.ask_text(Game, d), Goals.reward(Game, d)]))
	var i: int = await _choose("나라의 %s 목표" % sp["name"], "%d년 안에 이룰 일을 하나 고르십시오. 고르면 이루거나 기한이 지날 때까지 바꿀 수 없습니다." % int(sp["years"]), opts + ["다음에 정한다"])
	if i >= 0 and i < ds.size():
		Goals.take(Game, ds[i]["id"])
	else:
		Goals.later(Game, span)
	_refresh()


## 이루거나 놓친 목표를 알리고, 급한 일이 닥쳤으면 하던 목표를 어떻게 할지 묻고, 빈 자리가 있으면 하나를 고르게 한다.
func _show_goals() -> void:
	var G: Dictionary = Game.goals
	while not G["news"].is_empty() and not Game.over:
		var n: Array = G["news"].pop_front()
		Sfx.play("story")
		await _message(n[0], n[1])
	if Game.over or not Game.commands_nation():
		return
	if not G["ask"].is_empty() and G["now"].has("mid"):
		var opts: Array = Goals.options(Game)
		var text := "%s\n\n%s\n%s" % [G["ask"]["why"], "하던 일을 어떻게 하시겠습니까?", Goals.line(Game, "mid")]
		Sfx.play("fork")
		var i := -1
		while i < 0:
			i = await _choose("급한 일과 나라의 목표", text, opts.map(func(o): return o[1]))
		await _message("나라의 목표", Goals.answer(Game, opts[i][0]))
		_refresh()
		return
	var span: String = Goals.empty_span(Game)
	if span != "":
		await _pick_goal(span)


func _show_stories() -> void:
	while not Game.stories.is_empty():
		var st: Dictionary = Game.stories.pop_front()
		await _story_dialog(st)


## 주인공의 벼슬, 맡은 성, 머무는 성이 바뀌었으면 사건 화면으로 알린다. 보여 주었으면 true.
func _show_posting() -> bool:
	var st: Dictionary = Posting.take(Game)
	if st.is_empty() or Game.over:
		return false
	await _story_dialog(st)
	return true


## 주인공 가문에 태어난 아이를 한 창에 모아 알린다. 실제 인물은 역사의 이름 그대로, 가상 인물은 이름을 짓는다.
func _show_births() -> void:
	var bs: Array = Game.births.filter(func(b): return Game.people.has(b["id"]) and Game.people.has(b["parent"]))
	Game.births.clear()
	if bs.is_empty() or Game.over:
		return
	var taken = func(n: String): return Game.people.values().any(func(x): return x["name"] == n and not bs.any(func(b): return b["id"] == x["id"]))
	var rows: Array = []
	for b in bs:
		var k: Dictionary = Game.people[b["id"]]
		var g: Dictionary = Game.people[b["parent"]]
		var female: bool = k.get("gender", "m") == "f"
		var r = {"who": g["name"], "portrait": Game.portrait(g["id"]), "name": k["name"], "taken": taken,
			"line": "%s, %s 부부가 %s을(를) 얻었습니다." % [g["name"], g["spouse"], "딸" if female else "아들"],
			"note": "%d년에 어른이 됩니다." % int(k["a"])}
		if k.get("fic", false):
			var def: Dictionary = GameData.clans.get(k["clan"], {})
			r["parts"] = Naming.parts(k["name"], def.get("surname", ""), def.get("name_style", "kr"))
			r["suggest"] = func(): return Game._heir_name(str(k["clan"]), female)
		else:
			r["note"] = "역사에 이름이 남은 인물이라 그 이름을 그대로 씁니다. " + r["note"]
		rows.append(r)
	var names: Array = await BirthDialog.ask(self, Game.date_str(), rows)
	for i in bs.size():
		Game.name_child(bs[i], names[i])
	_refresh()


func _load_crown_log_only() -> bool:
	var cf = ConfigFile.new()
	return cf.load(Sfx.SETTINGS) == OK and bool(cf.get_value("news", "crown_log_only", false))


func _set_crown_log_only(on: bool) -> void:
	if on == crown_log_only:
		return
	crown_log_only = on
	crown_cb.button_pressed = on
	var cf = ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	cf.set_value("news", "crown_log_only", on)
	cf.save(Sfx.SETTINGS)


## "로그로만 보기" 체크. 알림 창과 기록 위에 하나씩 있고 같은 설정을 바꾼다.
func _crown_check(label: String) -> CheckBox:
	var cb = CheckBox.new()
	# 빈 칸 그림이 어두워 잘 안 보이므로 켜고 끈 것을 글로도 적는다
	var write = func(on: bool): cb.text = label + (" · 켬" if on else " · 끔")
	cb.button_pressed = crown_log_only
	write.call(crown_log_only)
	cb.tooltip_text = "켜면 어느 나라의 왕이 바뀌어도 창을 띄우지 않고 기록에만 남긴다. 기록 위나 메뉴(ESC)의 옵션에서 언제든 다시 끌 수 있다"
	cb.toggled.connect(func(on):
		write.call(on)
		_set_crown_log_only(on))
	return cb


## 지난번 뒤로 왕이 바뀐 나라들을 한 창에 모아 알린다. "로그로만 보기"를 켰으면 띄우지 않는다.
func _show_crowns() -> void:
	var rows: Array = Crown.take(Game)
	if rows.is_empty() or crown_log_only or Game.over:
		return
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	for r in rows:
		list.add_child(_crown_row(r))
	# 세 나라까지는 한눈에, 더 많으면 굴려서 본다
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(700, mini(rows.size(), 3) * (CROWN_ROW_H + 10.0) - 10.0)
	scroll.add_child(list)
	box.add_child(scroll)
	box.add_child(_crown_check("로그로만 보기"))
	Sfx.play("story")
	var title: String = "%s의 새 군주" % rows[0]["fname"] if rows.size() == 1 else "새 군주가 선 나라 %d곳" % rows.size()
	await _wait(_dialog("%s · %s" % [Game.date_str(), title], box, "닫기"))


const CROWN_ROW_H := 146.0   # 왕 교체 창에서 나라 하나의 높이

## 나라 하나: 옛 왕(흐리게) → 새 왕의 초상화, 나라 이름과 문장, 무슨 일이 있었는지
func _crown_row(r: Dictionary) -> Control:
	var pp = PanelContainer.new()
	pp.custom_minimum_size = Vector2(0, CROWN_ROW_H)
	pp.add_theme_stylebox_override("panel", UITheme.box(UITheme.LACQUER_HI, GOLD if r["f"] == Game.player else UITheme.LINE, 1, 4, 10))
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	pp.add_child(row)
	for id in [r["old"], r["new"]]:
		var gone: bool = id == r["old"]
		var col = VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 4)
		var pic = PortraitFrame.new(Game.portrait(id), Vector2(76, 95), UITheme.LINE if gone else GOLD)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.modulate = Color(0.6, 0.6, 0.6) if gone else Color.WHITE
		col.add_child(pic)
		var nm = Label.new()
		nm.text = Game.people[id]["name"]
		nm.custom_minimum_size = Vector2(104, 0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", MUTE if gone else GOLD)
		col.add_child(nm)
		row.add_child(col)
		if gone:
			var arrow = Label.new()
			arrow.text = "→"
			arrow.add_theme_font_size_override("font_size", 24)
			arrow.add_theme_color_override("font_color", GOLD)
			row.add_child(arrow)
	var tv = VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 6)
	row.add_child(tv)
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	tv.add_child(head)
	head.add_child(Emblem.new(r["f"], 32))
	var fl = Label.new()
	fl.text = r["fname"] + (" (우리 나라)" if r["f"] == Game.player else "")
	fl.add_theme_font_override("font", serif)
	fl.add_theme_font_size_override("font_size", 20)
	fl.add_theme_color_override("font_color", GOLD)
	head.add_child(fl)
	var body = Label.new()
	body.text = r["text"]
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(body)
	return pp


func _story_dialog(st: Dictionary) -> void:
	for l in st["lines"]:
		Game.meet(l.get("who", ""), "사건 「%s」" % st["title"])
	var d = AcceptDialog.new()
	d.title = Josa.fix("%s%s · %s" % ["창작 · " if st.get("mod", "") != "" else ("가상 역사 · " if st.get("fiction", false) else ""), st["date"], st["title"]])
	d.min_size = Vector2i(820, 320)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var pic = TextureRect.new()
	pic.custom_minimum_size = Vector2(150, 188)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(pic)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var who = Label.new()
	who.add_theme_font_override("font", serif)
	who.add_theme_font_size_override("font_size", 22)
	who.add_theme_color_override("font_color", GOLD)
	col.add_child(who)
	var body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.custom_minimum_size = Vector2(580, 150)
	body.add_theme_font_size_override("normal_font_size", 18)
	body.add_theme_font_size_override("bold_font_size", 18)
	col.add_child(body)
	var page = Label.new()
	page.add_theme_color_override("font_color", MUTE)
	col.add_child(page)
	if st.get("mod", "") != "":
		# 게임이 말하는 역사와 섞이지 않게 누가 지은 글인지 늘 밝힌다
		var made = Label.new()
		made.text = "꾸러미 「%s」, 만든 사람 %s" % [st["mod"], st["by"]]
		if not st["sources"].is_empty():
			made.text += "\n" + I18n.t("만든 사람이 적은 출처: %s" % ", ".join(st["sources"]))
		made.custom_minimum_size.x = 580    # 폭을 모르면 한 글자씩 접힌 높이로 창이 길어진다
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made.add_theme_font_size_override("font_size", 14)
		made.add_theme_color_override("font_color", MUTE if Art.tex("ui/paper_tile") == null else Color("6b5536"))
		col.add_child(made)
	row.add_child(col)
	# 한지 종이(assets/art/ui/paper_tile.png)가 있으면 장면 본문을 종이 위에 먹색 글씨로
	var paper_tex = Art.tex("ui/paper_tile")
	var holder: Control = row
	if paper_tex != null:
		var pp = PanelContainer.new()
		var ps = StyleBoxTexture.new()
		ps.texture = paper_tex
		ps.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		ps.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		ps.set_content_margin_all(18)
		pp.add_theme_stylebox_override("panel", ps)
		pp.add_child(row)
		holder = pp
		who.add_theme_color_override("font_color", Color("8f2c1f"))
		body.add_theme_color_override("default_color", Color("2a1d12"))
		page.add_theme_color_override("font_color", Color("6b5536"))
	var art: Texture2D = null
	for k in st.get("art", [st["id"]]):
		art = Art.event(k)
		if art != null:
			break
	if art != null:
		var wrap = VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 14)
		var ban = TextureRect.new()
		ban.texture = art
		ban.custom_minimum_size = Vector2(780, 325)
		ban.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ban.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		wrap.add_child(ban)
		wrap.add_child(holder)
		d.add_child(wrap)
	else:
		d.add_child(holder)
	d.ok_button_text = "다음 ▶"
	d.get_ok_button().set_meta("sfx", "page")
	d.add_button("건너뛰기", true, "skip")
	if st.get("bg", "") != "":
		d.add_button(HistoryWindow.BUTTON).pressed.connect(func(): HistoryWindow.open(self, d, st["bg"], st.get("outcome", "")))
	var lines: Array = st["lines"]
	var idx = [0]
	var show_line = func():
		var l: Dictionary = lines[idx[0]]
		var narr: bool = l["name"] == ""
		who.text = "" if narr else l["name"]
		pic.visible = not narr
		if not narr:
			pic.texture = Art.picture(l["portrait"])
		body.text = Josa.fix(l["text"] if l.get("plain", false) else ("[i]%s[/i]" if narr else "“%s”") % l["text"])
		page.text = "%d / %d" % [idx[0] + 1, lines.size()]
		d.ok_button_text = "닫기" if idx[0] == lines.size() - 1 else "다음 ▶"
	show_line.call()
	d.dialog_hide_on_ok = false
	d.confirmed.connect(func():
		idx[0] += 1
		if idx[0] >= lines.size():
			d.hide()
		else:
			show_line.call())
	d.custom_action.connect(func(_a): d.hide())
	Sfx.play("story")
	ui.add_child(d)
	d.popup_centered()
	await d.visibility_changed
	d.queue_free()
	await get_tree().process_frame   # 닫힌 창이 자리를 비운 뒤에 다음 창을 띄운다


func _on_diplomacy() -> void:
	if busy or Game.dip_used:
		return
	var others: Array = GameData.faction_ids().filter(func(f): return f != Game.player and Game.facs[f]["alive"])
	if others.is_empty():
		return
	var men: Array = Pacts.envoys(Game, Game.player)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_text("우리의 신의 [b]%d[/b] · %s" % [Pacts.trust(Game, Game.player), Pacts.trust_word(Pacts.trust(Game, Game.player))]))
	var fo = OptionButton.new()
	for f in others:
		fo.add_item("%s · 관계 %d%s" % [Game.fname(f), Game.get_rel(Game.player, f), Game.bond_label(f)])
	box.add_child(fo)
	var about := _text("")
	box.add_child(about)
	var who = OptionButton.new()
	for g in men:
		who.add_item("사신 %s · 매력 %d · 지력 %d" % [g["name"], g["s"][4], g["s"][2]])
	if men.is_empty():
		who.add_item("왕의 이름으로")
	box.add_child(who)
	var ao = OptionButton.new()
	box.add_child(ao)
	var tip := _text("")
	tip.custom_minimum_size = Vector2(560, 74)
	box.add_child(tip)
	var acts: Array = []
	var envoy = func() -> String: return men[who.selected]["id"] if not men.is_empty() else ""
	var explain = func(_i = 0):
		tip.text = "[color=#b9aa92]%s[/color]" % Josa.fix(acts[ao.selected]["tip"])
	# 상대와 맺은 사이, 고른 사신에 따라 할 수 있는 일과 가망이 달라진다
	var fill = func(_i = 0):
		var f: String = others[fo.selected]
		var was: String = acts[ao.selected]["id"] if not acts.is_empty() and ao.selected >= 0 else ""
		var pacts: Array = Pacts.list(Game, Game.player, f)
		about.text = Josa.fix("%d성 · 병력 %s · 신의 %d\n맺은 약속: %s\n관계의 까닭: %s" % [Game.cities_of(f).size(), Spy.army_text(Game, f), Pacts.trust(Game, f),
			", ".join(pacts) if not pacts.is_empty() else "없음",
			Pacts.rows_text(Pacts.reasons(Game, Game.player, f).slice(0, 5)) if Game.get_rel(Game.player, f) != 0 else "아직 데면데면하다"])
		acts.assign(Pacts.acts(Game, f, envoy.call()))
		if Game.lord_of(f) == Game.player:
			acts.append({"id": "release", "text": "속국에서 놓아주기", "ok": true, "tip": "관계가 20 오릅니다."})
		elif Game.lord_of(Game.player) == f:
			acts.append({"id": "independence", "text": "독립 선언", "ok": true, "tip": "조공을 끊습니다. 관계가 40 떨어집니다."})
		else:
			var p: float = Game.vassal_chance(Game.player, f)
			if p >= 0:
				acts.append({"id": "vassal", "text": "속국 요구 · 가망 %d%%" % roundi(p), "ok": true, "tip": "우리 병력이 훨씬 많고 맞닿아 있을 때 통합니다. 해마다 봄에 조공을 받습니다."})
			if Game.lord_of(Game.player) == "" and Game.lord_of(f) == "" and Game.total_troops(f) > Game.total_troops(Game.player):
				acts.append({"id": "submit", "text": "속국 되기", "ok": true, "tip": "해마다 봄에 조공을 바치고 보호를 받습니다."})
		acts.append({"id": "surrender", "text": "항복 권고", "ok": true, "tip": "병력이 세 배를 크게 넘고 상대의 성이 적을 때만 노려볼 만합니다."})
		ao.clear()
		var pick := -1
		for i in acts.size():
			ao.add_item(Josa.fix(acts[i]["text"]))
			ao.set_item_disabled(i, not acts[i]["ok"])
			if acts[i]["ok"] and (pick < 0 or acts[i]["id"] == was):
				pick = i
		ao.select(pick)
		explain.call()
	fo.item_selected.connect(fill)
	who.item_selected.connect(fill)
	ao.item_selected.connect(explain)
	fill.call()
	if await _wait(_dialog("외교 (한 계절에 한 번)", box, "실행", "닫기")):
		Sfx.play("envoy")
		var msg = Game.diplomacy(others[fo.selected], acts[ao.selected]["id"], envoy.call())
		await _message("외교 결과", msg)
		await _after_events()


func _on_trade() -> void:
	if busy:
		return
	await _wait(_dialog("무역", TradeWindow.new(self), "닫기"))
	_refresh()


func _on_tech() -> void:
	if busy:
		return
	await _wait(_dialog("기술", TechWindow.new(self), "닫기"))
	_refresh()


## 상단: 갈 곳, 물건, 밑천을 고른다
func _on_caravan() -> void:
	var g: Dictionary = Game.people[Game.hero]
	var to: Array = Trade.trips(Game)
	if to.is_empty():
		await _message("상단을 꾸린다", "지금은 갈 만한 곳이 없습니다.")
		return
	var stakes: Array = Trade.STAKES.filter(func(s): return s <= g["gold"])
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(_text("%s에서 떠나 한 계절에 다녀옵니다. 가진 재산은 금 %d입니다." % [Game.cities[g["c"]]["name"], g["gold"]]))
	var too = OptionButton.new()
	for id in to:
		if id.begins_with(Trade.FAR):
			too.add_item("%s · 먼 나라에서 온 상인" % Trade.far_def(id.trim_prefix(Trade.FAR))["name"])
			continue
		if not Spy.sees(Game, id):
			too.add_item("%s (%s) · %s" % [Game.cities[id]["name"], Game.fname(Game.cities[id]["f"]), "바닷길" if Trade.by_sea(g["c"], id) else "뭍길"])
			continue
		too.add_item("%s (%s) · 상업 %d · %s" % [Game.cities[id]["name"], Game.fname(Game.cities[id]["f"]), Game.cities[id]["comm"], "바닷길" if Trade.by_sea(g["c"], id) else "뭍길"])
	var ko = OptionButton.new()
	var so = OptionButton.new()
	for s in stakes:
		so.add_item("밑천 금 %d" % s)
	so.select(so.item_count - 1 if so.item_count < 3 else 1)
	for o in [too, ko, so]:
		box.add_child(o)
	var tip := _text("")
	tip.custom_minimum_size = Vector2(500, 52)
	box.add_child(tip)
	var kinds: Array = []
	var fill = func(_i = 0):
		var was := maxi(0, ko.selected)
		kinds.assign(Trade.CARGO.filter(func(k): return stakes[so.selected] >= k["min"]))
		ko.clear()
		for k in kinds:
			ko.add_item("싣는 물건: %s" % Trade.trip(Game, to[too.selected], k)["name"])
		ko.select(mini(was, kinds.size() - 1))
		var p: Dictionary = Trade.trip(Game, to[too.selected], kinds[ko.selected])
		var s: int = stakes[so.selected]
		tip.text = Josa.fix("잘 되면 금 %d에서 %d을(를) 남깁니다.\n[color=#b9aa92]풍랑이나 도적을 만날 가망은 %d%%이고, 그때는 밑천의 절반쯤이나 모두를 잃습니다.[/color]" % [roundi(s * p["gain"] * 0.6), roundi(s * p["gain"] * 1.4), roundi(p["risk"] * 100)])
	for o in [too, ko, so]:
		o.item_selected.connect(fill)
	fill.call()
	if await _wait(_dialog("상단을 꾸린다", box, "떠난다", "그만둔다")):
		var msg: String = Trade.go(Game, to[too.selected], kinds[ko.selected], stakes[so.selected])
		Sfx.hero("trade")
		await _message("상단이 돌아왔다", msg)
		_refresh()


## 찾아온 사신과 다가오는 원정의 소문
func _show_envoy() -> void:
	if Game.over:
		return
	if not Game.dip["rumor"].is_empty():
		var told: String = Pacts.rumor_text(Game)
		Game.dip["rumor"] = {}
		await _message("국경 너머의 소문 · %s" % Game.date_str(), told)
	var ask: Dictionary = Game.dip["ask"]
	if ask.is_empty():
		return
	if not Game.commands_nation() or not Game.facs[ask["f"]]["alive"]:
		Game.dip["ask"] = {}
		return
	Sfx.play("envoy")
	var q: Dictionary = Pacts.question(Game, ask)
	var open: Array = q["opts"].filter(func(o): return o["ok"])
	var head := "%s\n지금 관계 %d · 병력 %s (우리 %s)" % [q["text"], Game.get_rel(Game.player, ask["f"]), Spy.army_text(Game, ask["f"]), map_view._fmt(Game.total_troops(Game.player))]
	var i := -1
	while i < 0:
		i = await _choose("%s에서 온 사신 · %s" % [Game.fname(ask["f"]), Game.date_str()], head, open.map(func(o): return o["text"]))
	var said: String = Pacts.answer(Game, ask, open[i]["id"])
	Game.add_log(said, "info")
	await _message("외교 결과", said)
	_refresh()


## 우리 성에서 들킨 첩자. 나라를 다스리면 붙잡은 첩자를 어떻게 할지 고르고, 아니면 왕이 처분한 결과를 듣는다
func _show_prowl() -> void:
	var a: Dictionary = Game.prowl["ask"]
	var news: String = Game.prowl["news"]
	Game.prowl["news"] = ""
	if Game.over or (a.is_empty() and news == ""):
		return
	var head := "숨어든 첩자 · %s" % Game.date_str()
	Sfx.play("envoy")
	if a.is_empty():
		await _message(head, news)
		return
	var text := Prowl.story(Game)
	if a["k"] == "fled" or not Game.commands_nation() or not Game.facs[a["f"]]["alive"]:
		Prowl.answer(Game, Prowl.king_pick(Game))
		await _message(head, text + "\n지력이 높은 사람을 둔 성일수록 첩자를 잘 잡아냅니다.")
		return
	var open: Array = Prowl.options(Game).filter(func(o): return o["ok"])
	var i := -1
	while i < 0:
		i = await _choose(head, "%s\n지금 관계 %d. 어떻게 하시겠습니까?" % [text, Game.get_rel(Game.player, a["f"])], open.map(func(o): return o["text"]))
	await _message("첩자의 처분", Prowl.answer(Game, open[i]["id"]))
	_refresh()


## 벼슬아치가 사신으로 가겠다고 왕에게 청한다
func _on_mission() -> void:
	var ms: Array = Pacts.missions(Game)
	var i = await _pick_list("사신으로 가기를 청한다", "왕이 보내 줄 가망은 %d%%입니다. 뜻을 이루면 공적과 영향력을 얻고, 사이가 나쁜 나라에서 틀어지면 붙잡힐 수도 있습니다." % Pacts.leave_chance(Game),
		ms.map(func(m): return m["text"]))
	if i < 0:
		return
	Sfx.play("envoy")
	await _message("사행의 결과", Pacts.go(Game, ms[i]))
	_refresh()



const ModWindow = preload("res://scripts/ui/mod_window.gd")
const HistoryWindow = preload("res://scripts/ui/history_window.gd")
const EndingWindow = preload("res://scripts/ui/ending_window.gd")
const GenealogyView = preload("res://scripts/ui/genealogy_view.gd")

## 족보: 성씨·본관을 골라 가계도를 본다. target은 처음 보일 사람의 족보 id. 이름을 누르면 인물 백과로 간다.
func _on_family(target: String = "") -> void:
	var book: RefCounted = GameData.genealogy()
	var view = GenealogyView.new(book, _our_clans(book), func(id): return _met_of(id) != "")
	var d = _dialog("족보", view, "닫기")
	if target != "":
		view.go(target)
	var next = [""]
	view.opened.connect(func(id):
		next[0] = id
		d.hide())
	await _wait(d)
	if next[0] != "":
		_on_encyclopedia(next[0])


## 우리 세력을 섬기는 가문마다 이번 판의 가계도. 가상 후손은 흐리게, 고인은 †.
func _our_clans(book: RefCounted) -> Array:
	var clans = {}
	for g in Game.gens_of(Game.player):
		if g["clan"] != null and str(g["clan"]) != "":
			clans[g["clan"]] = true
	var out: Array = []
	for clan in clans:
		var c: Dictionary = GameData.clans.get(clan, {})
		var rows: Array = []
		for row in Game.family_tree(clan):
			var g: Dictionary = row[0]
			var mark = ""
			if g["st"] == "dead":
				mark = " †"
			elif Game.facs.has(g["f"]) and Game.facs[g["f"]]["ruler"] == g["id"]:
				mark = " ★"
			if g.get("fic", false):
				mark += " (가상)"
			if g["st"] == "wait":
				mark += " · 어림"
			if g.get("spouse"):
				mark += " · 배우자 " + str(g["spouse"])
			var where = "  " + Game.fname(g["f"]) if Game.facs.has(g["f"]) and g["st"] != "dead" else ""
			rows.append(["%s%s  %d–%s%s" % [g["name"], mark, g["a"], str(g.get("dy", g["d"])) if g["st"] == "dead" else "", where], row[1],
				Color("8f8576" if g.get("fic", false) else ("b9aa92" if g["st"] == "dead" else "f1e8d8")),
				"" if g.get("fic", false) else book.place(GameData.era_id, g["id"])])
		out.append({"name": c.get("name", clan), "desc": c.get("desc", ""), "rows": rows})
	return out


## 족보의 이 사람을 게임에서 만났으면 Game.met의 열쇠, 아니면 "".
func _met_of(id: String) -> String:
	for link in GameData.genealogy().links(id):
		var pid: String = link.get_slice(":", 1)
		var key: String = pid + "|" + GameData.pack_def(link.get_slice(":", 0), "people", pid).get("name", "")
		if Game.met.has(key):
			return key
	return ""


func _on_chronicle() -> void:
	var t = ""
	for i in range(Game.chron.size() - 1, -1, -1):
		var e: Dictionary = Game.chron[i]
		var c = {"fork": "f0a48f", "turn": "e8b64a", "lost": "a9b8c8", "fiction": "c7a6e0"}.get(e["k"], "f1e8d8")
		# 한 사건이 여러 줄을 남기면 마지막 줄에만 역사 배경을 단다
		var link := ""
		if GameData.backgrounds.has(e.get("bg", "")) and (i == Game.chron.size() - 1 or Game.chron[i + 1].get("bg", "") != e["bg"]):
			link = "  [url=%s|%s][color=#9fc5d8]역사 배경[/color][/url]" % [e["bg"], "none" if e["k"] in ["fork", "lost"] else ""]
		if e.has("mod"):
			link += "  [color=#b9aa92]창작 「%s」[/color]" % e["mod"]
		t += "[color=#b9aa92]%s[/color]  [color=#%s]%s[/color]%s\n" % [e["d"], c, e["t"], link]
	var r = _text("[color=#b9aa92]붉은 줄은 실제 역사와 갈라진 순간, 금빛 줄은 큰 전환점, 보랏빛 줄은 이 세계에서만 있는 가상 역사입니다. 「창작」은 플레이어가 만든 꾸러미의 사건입니다.[/color]\n\n" + t)
	r.fit_content = false
	r.custom_minimum_size = Vector2(620, 480)
	var d = _dialog("연표 · 내가 쓴 역사", r)
	r.meta_clicked.connect(func(meta): HistoryWindow.open(self, d, str(meta).get_slice("|", 0), str(meta).get_slice("|", 1)))
	await _wait(d)


## 인물 백과: 플레이어가 겪거나 엮인 역사 인물만 실린다 (Game.met). 실제 역사·사료·성씨를 본다.
## target은 처음 보일 사람의 족보 id. 만나지 못한 사람이면 이름과 가족만 보인다.
func _on_encyclopedia(target: String = "") -> void:
	Game.note_circle()
	Game.save_met()
	var cats: Array = [["", "만난 인물 모두"]]
	for e in GameData.eras:
		if Game.met.values().any(func(m): return m["era"] == e["id"]):
			cats.append([e["id"], e["name"]])
	var root = HBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	var left = VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	root.add_child(left)
	var cat = OptionButton.new()
	for c in cats:
		cat.add_item(c[1])
	left.add_child(cat)
	var search = LineEdit.new()
	search.placeholder_text = "이름·한자·역할 찾기"
	search.clear_button_enabled = true
	left.add_child(search)
	var list = ItemList.new()
	list.custom_minimum_size = Vector2(250, 470)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list)
	var detail = _text("")
	detail.fit_content = false
	detail.custom_minimum_size = Vector2(460, 520)
	detail.selection_enabled = true
	root.add_child(detail)
	var shown: Array = []
	var refill = func():
		list.clear()
		shown.clear()
		var q: String = search.text.strip_edges()
		var key: String = cats[cat.selected][0]
		for m in Game.met.values():
			if key != "" and m["era"] != key:
				continue
			var e: Dictionary = GameData.name_entry_for(m["era"], m["id"])
			var bio: String = GameData.pack_def(m["era"], "people", m["id"]).get("bio", "")
			var hay: String = "%s %s %s %s %s %s" % [m["name"], e.get("name", ""), str(e.get("hanja", "")), e.get("alias", ""), e.get("role", ""), bio]
			if q == "" or hay.contains(q) or I18n.known(m["name"], q) or I18n.lang != "ko" and I18n.t(bio).containsn(q):
				shown.append(m)
		shown.sort_custom(func(x, y): return I18n.t(x["name"]) < I18n.t(y["name"]))
		for m in shown:
			var known: String = GameData.name_entry_for(m["era"], m["id"]).get("name", m["name"])
			list.add_item(m["name"] if known == m["name"] else "%s (%s)" % [m["name"], known])   # 왕은 시호를 함께
		if Game.met.is_empty():
			detail.text = "아직 만난 인물이 없습니다.\n\n[color=#b9aa92]게임에서 함께 지내거나, 싸우거나, 외교로 마주하거나, 사건에서 만난 역사 인물이 여기에 실립니다.[/color]"
		else:
			detail.text = "[color=#b9aa92]%d명. 왼쪽에서 인물을 고르십시오.\n겪거나 엮인 역사 인물이 늘어날수록 백과가 채워집니다.[/color]" % shown.size()
	cat.item_selected.connect(func(_i): refill.call())
	search.text_changed.connect(func(_t): refill.call())
	list.item_selected.connect(func(i):
		detail.text = _enc_person(shown[i])
		detail.scroll_to_line(0))
	var show_kin = func(id: String):
		var key: String = _met_of(id)
		list.deselect_all()
		detail.text = _enc_stranger(id) if key == "" else _enc_person(Game.met[key])
		for i in shown.size():
			if key != "" and shown[i] == Game.met[key]:
				list.select(i)
				list.ensure_current_is_visible()
		detail.scroll_to_line(0)
	refill.call()
	if target != "":
		show_kin.call(target)
	var d = _dialog("인물 백과", root, "닫기")
	# 가족 이름을 누르면 그 사람에게, "족보에서 보기"를 누르면 족보 창의 그 자리로 간다
	var next = [""]
	detail.meta_clicked.connect(func(meta):
		var a: PackedStringArray = str(meta).split(":", true, 1)
		if a[0] == "tree":
			next[0] = a[1]
			d.hide()
		else:
			show_kin.call(a[1]))
	await _wait(d)
	if next[0] != "":
		_on_family(next[0])


func _enc_sources(src: Array) -> String:
	if src.is_empty():
		return "[color=#8f8576]기록된 사료가 아직 없습니다.[/color]\n"
	var t = ""
	for s in src:
		t += "· %s\n" % s
	return t


func _enc_surname(sid) -> String:
	var s: Dictionary = GameData.surname_def(sid)
	if s.is_empty():
		return ""
	var t = "\n[color=#e8b64a]성씨[/color]  %s%s · %s\n%s\n" % [(I18n.tagged("본관", s["bon"]) + " ") if s.get("bon") != null else "",
		I18n.tagged("성씨", s["surname"] + ("(%s)" % s["hanja"] if s.get("hanja", "") != "" else "")), I18n.tagged("신분", s["rank"]), s["desc"]]
	if s.has("note"):
		t += "[color=#b9aa92]※ %s[/color]\n" % I18n.t(s["note"])
	return t


## 가족의 이름. 누르면 백과에서 그 사람에게 간다. 만나지 못한 사람은 흐리게 보인다.
func _enc_kin_name(id: String) -> String:
	var n: Dictionary = GameData.genealogy().people[id]
	return "[url=kin:%s][color=#%s]%s[/color][/url]" % [id, "a2978a" if _met_of(id) == "" else "e8c987", n["n"]]


## 기록에 나오는 아버지·형제·자녀와 족보로 가는 단추. id는 족보 id.
func _enc_family(id: String) -> String:
	var book: RefCounted = GameData.genealogy()
	if not book.people.has(id):
		return ""
	var t = "\n[color=#e8b64a]가족[/color]  %s  [url=tree:%s][color=#9fc5d8]족보에서 보기[/color][/url]\n" % [book.clan_name(id), id]
	var f = book.people[id]["f"]
	var sib: Array = book.people[id]["sib"].duplicate()
	if f != null:
		t += "아버지  %s\n" % _enc_kin_name(f)
		for x in book.sons[f]:
			if x != id and not x in sib:
				sib.append(x)
	if not sib.is_empty():
		t += "형제  %s\n" % ", ".join(sib.map(_enc_kin_name))
	if book.sons.has(id):
		t += "자녀  %s\n" % ", ".join(book.sons[id].map(_enc_kin_name))
	return t


## 족보에는 있지만 아직 만나지 못한 사람: 행적은 가리고 이름과 가족만 보인다.
func _enc_stranger(id: String) -> String:
	var book: RefCounted = GameData.genealogy()
	var p: Dictionary = book.people[id]
	return "[font_size=22][color=#f6e7c4]%s[/color][/font_size]  [color=#b9aa92]%s  %s[/color]\n\n[color=#b9aa92]아직 만나지 못한 인물입니다. 게임에서 겪거나 엮이면 행적과 사료가 여기에 실립니다.[/color]\n%s" % [
		p["n"], p["h"], book.years(id), _enc_family(id)]


## 만난 인물 한 사람: 인연, 실제 역사(생몰·횡사), 이 판에서의 처지, 가문, 사료.
func _enc_person(m: Dictionary) -> String:
	var p: Dictionary = GameData.pack_def(m["era"], "people", m["id"])
	if p.is_empty():
		return "[color=#8f8576]기록을 찾지 못했습니다.[/color]"
	var t = "[font_size=22][color=#f6e7c4]%s[/color][/font_size]  [color=#b9aa92]%s · %s[/color]\n" % [p["name"],
		GameData.era_def(m["era"])["name"], GameData.pack_def(m["era"], "factions", p["faction"]).get("name", "")]
	var e: Dictionary = GameData.name_entry_for(m["era"], m["id"])
	if str(e.get("hanja", "")) != "":
		t += "[color=#b9aa92]%s%s%s[/color]\n" % ["" if e["name"] == m["name"] else e["name"] + " ", e["hanja"], ("  다른 이름 " + e["alias"]) if e.has("alias") else ""]
	t += "\n[color=#9fc59a]인연  %d년 · %s[/color]\n" % [int(m["y"]), m["how"]]
	t += "\n%s\n" % p.get("bio", "")
	t += "\n[color=#e8b64a]실제 역사[/color]\n"
	t += "%s%d년 무렵 활동 시작 – %d년 세상을 떠남\n" % ["(연도는 추정) " if p.get("approx_years", false) else "", int(p["appear"]), int(p["death"])]
	if p.get("historical_violent_death") != null:
		t += "[color=#f0a48f]실제로는 %d년에 전사·횡사했다. 이 세계에서는 강제로 죽이지 않는다.[/color]\n" % int(p["historical_violent_death"])
	if e.has("note"):
		t += "[color=#b9aa92]※ %s[/color]\n" % I18n.t(e["note"])
	var g: Dictionary = Game.people.get(m["id"], {})
	if g.get("name", "") == m["name"]:
		var now = {"act": "활동 중", "wait": "아직 등장 전", "free": "재야", "captive": "포로", "dead": "고인"}.get(g["st"], "초야에 있음")
		t += "\n[color=#e8b64a]이 판에서[/color]  %s%s\n" % [now, (" · " + Game.fname(g["f"])) if g["st"] == "act" and Game.facs.has(g["f"]) else ""]
		if Travel.on(g) and (g["f"] == Game.player or Spy.sees(Game, g["c"])):
			t += Josa.fix("%s(으)로 길을 가는 중\n" % Game.cities[g["trip"]["to"]]["name"])
	var c: Dictionary = GameData.pack_def(m["era"], "clans", p.get("clan"))
	if not c.is_empty():
		t += "\n[color=#e8b64a]가문[/color]  %s · %s\n" % [c["name"], c.get("desc", "")]
	t += _enc_family(GameData.genealogy().place(m["era"], m["id"]))
	if e.get("surname") == null and e.get("bon") != null:
		t += "\n[color=#e8b64a]본관[/color]  %s\n" % I18n.tagged("본관", e["bon"])
	t += _enc_surname(e.get("surname"))
	var src: Array = p.get("sources", []).duplicate()
	for x in e.get("sources", []):
		if not x in src:
			src.append(x)
	t += "\n[color=#e8b64a]사료[/color]\n" + _enc_sources(src)
	return t
