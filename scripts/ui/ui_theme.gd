class_name UITheme
extends RefCounted
## 화면 전체의 테마: 검은 옻칠 바탕에 금박 가는 선, 붉은 칠 강조. 코드로 만들고,
## assets/art/ui/frame 그림이 있으면 대화 상자 테두리를 그 그림으로 바꾼다.

const LACQUER := Color("1b1410")
const LACQUER_HI := Color("2a2019")
const LINE := Color("6e5634")
const GOLD := Color("e8b64a")
const INK := Color("f1e8d8")
const MUTE := Color("b9aa92")
const CRIMSON := Color("8f2c1f")


static func box(bg: Color, border: Color = LINE, bw: int = 1, radius: int = 3, margin: float = 10.0) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	s.anti_aliasing = true
	return s


## 본문 글꼴: 본고딕(Noto Sans KR). 여기 없는 드문 한자는 HanjaFallback, 그다음 HanjaRare에서 찾는다.
## 글꼴을 바꾸려면 이 파일과 project.godot의 theme/custom_font를 함께 고친다.
static func body_font() -> Font:
	var f = FontVariation.new()
	_bodies.append(f)
	_set_fonts(f, false)
	# 본고딕은 줄 높이가 넉넉해서 좁은 패널에 맞게 조금 줄인다
	f.spacing_top = -1
	f.spacing_bottom = -2
	return f


## 언어마다 앞세울 본문 글꼴과 제목 글꼴. 같은 한자도 나라마다 꼴이 달라서 저마다의 글꼴을 쓴다.
const LANG_FONTS := {
	"ja": ["res://assets/fonts/NotoSansJP-Medium.otf", "res://assets/fonts/NotoSerifJP-Bold.otf"],
	"zh": ["res://assets/fonts/NotoSansSC-Medium.otf", "res://assets/fonts/NotoSerifSC-Bold.otf"],
}
static var _bodies: Array = []     # 만들어 준 본문 글꼴들
static var _tracked: Dictionary = {}   # 바로 쓰는 글꼴(제목, 지도, 싸움터) → 명조 계열인가


## 바로 쓰는 글꼴이 언어를 따라 바뀌도록 올려 둔다. 고운바탕과 나눔고딕에는 한자도 가나도 없어서 없는 글자는 뒤따르는 글꼴로 그린다.
static func track(f: FontFile, is_serif: bool = true) -> void:
	_tracked[f] = is_serif
	_set_fonts(f, is_serif)


static func apply_lang(_lang: String) -> void:
	for f in _bodies:
		_set_fonts(f, false)
	for f in _tracked:
		_set_fonts(f, _tracked[f])


static func _set_fonts(f: Font, is_serif: bool) -> void:
	var rest: Array[Font] = [preload("res://assets/fonts/NotoSansKR-Medium.ttf"), preload("res://assets/fonts/HanjaFallback-Medium.ttf"), preload("res://assets/fonts/HanjaRare-Regular.ttf")]
	if LANG_FONTS.has(I18n.lang):
		rest.push_front(load(LANG_FONTS[I18n.lang][1 if is_serif else 0]))
		if I18n.lang == "ja":
			rest.append(load(LANG_FONTS["zh"][0]))   # 왕의 이름에 쓴 드문 한자 몇 자
	if f is FontVariation:
		(f as FontVariation).base_font = rest[0]
		f.fallbacks = rest.slice(1)
	else:
		f.fallbacks = rest


static func build() -> Theme:
	var th = Theme.new()
	th.default_font = body_font()
	th.default_font_size = 16
	var serif: FontFile = preload("res://assets/fonts/GowunBatang-Bold.ttf")
	track(serif)

	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_font("bold_font", "RichTextLabel", serif)

	# 패널
	var panel = box(LACQUER, LINE, 1, 4, 12)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 10
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("panel", "Panel", panel)

	# 버튼
	var normal = box(LACQUER_HI, LINE, 1, 3, 8)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 3
	normal.shadow_offset = Vector2(0, 2)
	var hover = box(Color("3a2c1f"), GOLD, 1, 3, 8)
	hover.shadow_color = Color(GOLD, 0.25)
	hover.shadow_size = 6
	var pressed = box(Color("140f0b"), GOLD, 1, 3, 8)
	var disabled = box(Color("1a1511"), Color("3a2f22"), 1, 3, 8)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", Color("fff4d6"))
	th.set_color("font_pressed_color", "Button", GOLD)
	th.set_color("font_disabled_color", "Button", Color("8a7c67"))
	th.set_constant("h_separation", "Button", 8)
	th.set_constant("icon_max_width", "Button", 28)

	# 대화 상자 (창): 창 테두리는 옻칠 상자, 본문은 frame.png(단청 테두리)가 있으면 그 그림으로 감싼다
	var frame = Art.tex("ui/frame")
	var f = box(LACQUER, GOLD.darkened(0.35), 2, 6, 6 if frame != null else 18)
	f.expand_margin_top = 34
	f.shadow_color = Color(0, 0, 0, 0.6)
	f.shadow_size = 28
	th.set_stylebox("embedded_border", "Window", f)
	th.set_stylebox("embedded_unfocused_border", "Window", f)
	th.set_font("title_font", "Window", serif)
	th.set_font_size("title_font_size", "Window", 19)
	th.set_color("title_color", "Window", GOLD)
	th.set_constant("title_height", "Window", 34)
	if frame != null:
		var t = StyleBoxTexture.new()
		t.texture = frame
		t.set_texture_margin_all(round(frame.get_width() * 0.235))
		t.set_content_margin_all(round(frame.get_width() * 0.15))
		th.set_stylebox("panel", "AcceptDialog", t)
	else:
		th.set_stylebox("panel", "AcceptDialog", box(LACQUER, Color(0, 0, 0, 0), 0, 0, 16))
	th.set_constant("buttons_separation", "AcceptDialog", 14)

	# 막대
	th.set_stylebox("background", "ProgressBar", box(Color("120d09"), Color("3a2f22"), 1, 2, 0))
	th.set_stylebox("fill", "ProgressBar", box(GOLD.darkened(0.2), Color(0, 0, 0, 0), 0, 2, 0))
	th.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))

	# 슬라이더·스크롤
	var grab = box(GOLD, GOLD, 0, 6, 0)
	# 막대의 폭은 "scroll" 상자의 안쪽 여백에서 나온다. 여백이 0이면 폭도 0이라 보이지 않는다
	th.set_stylebox("grabber", "VScrollBar", box(GOLD.darkened(0.35), Color(0, 0, 0, 0), 0, 4, 0))
	th.set_stylebox("grabber_highlight", "VScrollBar", box(GOLD.darkened(0.1), Color(0, 0, 0, 0), 0, 4, 0))
	th.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, Color(0, 0, 0, 0), 0, 4, 0))
	th.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 0, 4, 5))
	th.set_stylebox("slider", "HSlider", box(Color("120d09"), LINE, 1, 3, 3))
	th.set_stylebox("grabber_area", "HSlider", box(GOLD.darkened(0.3), Color(0, 0, 0, 0), 0, 3, 3))
	th.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color(0, 0, 0, 0), 0, 3, 3))
	th.set_stylebox("panel", "TooltipPanel", box(Color("120d09"), GOLD.darkened(0.3), 1, 3, 8))
	th.set_color("font_color", "TooltipLabel", INK)
	return th


## 강조 버튼(턴 종료 등): 붉은 옻칠.
static func accent(btn: Button) -> void:
	var n = box(CRIMSON, GOLD.darkened(0.2), 1, 3, 8)
	n.shadow_color = Color(0, 0, 0, 0.4)
	n.shadow_size = 4
	var h = box(CRIMSON.lightened(0.12), GOLD, 1, 3, 8)
	h.shadow_color = Color(GOLD, 0.35)
	h.shadow_size = 8
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", box(CRIMSON.darkened(0.2), GOLD, 1, 3, 8))
	btn.add_theme_color_override("font_color", Color("fff4d6"))
