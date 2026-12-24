class_name Minimap
extends Control
## 미니맵: 지도 전체와 세력 영역을 작게 보여 주고, 지금 화면에 보이는 곳을 네모로 표시한다.
## 누르거나 끌면 큰 지도가 그 자리로 옮겨 간다. map은 map_view.gd (현대는 corp_map.gd).

const MAX_SIZE := Vector2(300, 200)
const GAP := 16.0          # 화면 아래쪽과 오른쪽 패널에서 띄우는 거리
const FRAME := 3.0

var map: Node2D

var _base: TextureRect
var _over: Control
var _bounds := Rect2()


func _init(m: Node2D) -> void:
	map = m
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false   # 미니맵 위에서 굴린 휠이 큰 지도로 넘어가지 않게
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "누르거나 끌면 그곳으로 지도를 옮깁니다"
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_base = TextureRect.new()
	_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.material = ShaderMaterial.new()
	_base.material.shader = preload("res://assets/shaders/minimap.gdshader")
	add_child(_base)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.clip_contents = true
	_over.draw.connect(_draw_over)
	add_child(_over)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or map == null or map.land_texture() == null:
		return
	# 시대가 바뀌면 지도 크기와 바탕 그림이 달라진다
	if _bounds != map.bounds() or _base.texture != map.land_texture():
		_fit()
	_over.queue_redraw()


func _fit() -> void:
	_bounds = map.bounds()
	var k: float = minf(MAX_SIZE.x / _bounds.size.x, MAX_SIZE.y / _bounds.size.y)
	var inner: Vector2 = (_bounds.size * k).round()
	var full: Vector2 = inner + Vector2(FRAME, FRAME) * 2.0
	offset_right = -map.cover_right - GAP
	offset_left = offset_right - full.x
	offset_bottom = -GAP
	offset_top = offset_bottom - full.y
	for c in [_base, _over]:
		c.position = Vector2(FRAME, FRAME)
		c.size = inner
	_base.texture = map.land_texture()
	_base.material.set_shader_parameter("territory", map.territory_texture())
	queue_redraw()


func _draw() -> void:
	draw_style_box(UITheme.box(Color("15100c"), UITheme.GOLD.darkened(0.3), 2, 2, 0), Rect2(Vector2.ZERO, size))


## 지도 좌표 -> 미니맵 좌표
func to_mini(world: Vector2) -> Vector2:
	return (world - _bounds.position) / _bounds.size * _over.size


## 미니맵 좌표(이 컨트롤 기준) -> 지도 좌표
func to_world(at: Vector2) -> Vector2:
	return _bounds.position + (at - _over.position) / _over.size * _bounds.size


func _draw_over() -> void:
	if not _bounds.has_area():   # 아직 지도를 받지 못했다
		return
	for m in map.mini_marks():
		var p: Vector2 = to_mini(m[0])
		_over.draw_circle(p, m[2] + 1.2, Color("2a1d12"))
		_over.draw_circle(p, m[2], m[1])
	var v: Rect2 = map.view_rect()
	var r := Rect2(to_mini(v.position), v.size / _bounds.size * _over.size)
	# 지도 밖까지 보일 만큼 축소하면 네모는 미니맵 가장자리에 맞춘다
	r = r.intersection(Rect2(Vector2.ZERO, _over.size).grow(-1.0))
	_over.draw_rect(r, Color(1, 1, 1, 0.12))
	_over.draw_rect(r.grow(1.0), Color(0.1, 0.07, 0.05, 0.8), false, 1.0)
	_over.draw_rect(r, Color("fff3d0"), false, 2.0)


func _gui_input(event: InputEvent) -> void:
	var press: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var drag: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
	if press or drag:
		map.move_to(to_world(event.position))
		accept_event()
