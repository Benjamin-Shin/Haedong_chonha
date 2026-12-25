class_name PortraitFrame
extends Control
## 초상화 액자: 어두운 바탕, 초상화, 금선 테두리. 그림 파일은 Game.portrait()가 고른다.

var tex: Texture2D
var accent = Color("c9a45c")


func _init(path: String = "", sz: Vector2 = Vector2(48, 60), col: Color = Color("c9a45c")) -> void:
	custom_minimum_size = sz
	# 옆의 글이나 단추가 길어 줄이 높아져도 사진은 늘어나지 않는다
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	accent = col
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if path != "":
		tex = Art.picture(path)


func set_portrait(path: String, col: Color) -> void:
	tex = Art.picture(path) if path != "" else null
	accent = col
	queue_redraw()


func _draw() -> void:
	var r = Rect2(Vector2.ZERO, size)
	draw_rect(r, Color("120d09"))
	draw_rect(Rect2(0, size.y * 0.55, size.x, size.y * 0.45), Color(accent, 0.18))
	if tex != null:
		draw_texture_rect(tex, r.grow(-2), false)
	draw_rect(r, accent.darkened(0.1), false, 1.5)
	draw_rect(r.grow(-3), Color(0, 0, 0, 0.35), false, 1.0)
