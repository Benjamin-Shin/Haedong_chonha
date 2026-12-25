class_name InfoDot
extends Control
## 동그라미 안의 i. 마우스를 대면 긴 설명이 풍선말로 뜬다. 옆 패널에는 수치와 단추만 두고 설명은 여기에 넣는다.

const TIP_W := 380.0
const SIDE := 20.0


func _init(tip: String) -> void:
	tooltip_text = Josa.fix(tip)
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS   # 풍선말은 뜨고, 휠은 패널로 넘어간다
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var over := Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	var col: Color = UITheme.GOLD.lightened(0.3) if over else UITheme.GOLD
	var mid := size / 2.0
	draw_circle(mid, 8.0, Color(UITheme.GOLD, 0.28 if over else 0.12))
	draw_arc(mid, 8.0, 0, TAU, 32, col, 1.5, true)
	draw_circle(mid + Vector2(0, -3.6), 1.3, col)
	draw_line(mid + Vector2(0, -0.8), mid + Vector2(0, 4.6), col, 2.0)


## 고도의 풍선말은 줄을 바꾸지 않아 긴 설명이 화면을 벗어난다
func _make_custom_tooltip(raw: String) -> Object:
	var text := "\n\n".join(Array(raw.split("\n\n")).map(func(x): return I18n.t(x)))
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 위에서 문단마다 옮겼다
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", UITheme.INK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var font := get_theme_default_font()
	var wide := 0.0
	for line in text.split("\n"):
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	l.custom_minimum_size.x = minf(TIP_W, wide + 4.0)
	return l
