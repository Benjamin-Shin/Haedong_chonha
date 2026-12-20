extends Node2D
## 동아시아 지도: 바다, 육지, 세력 영역(보로노이 셀을 육지로 자른 것), 강, 길, 도시.

signal city_clicked(id: String)
signal empty_clicked

const SEA := Color("24485b")
const LAND := Color("cdbd92")
const COAST := Color("2a2016")
const RIVER := Color("5e93ad")
const ROAD := Color(0.24, 0.18, 0.12, 0.55)
const SEA_ROUTE := Color(0.66, 0.82, 0.88, 0.7)

var font: Font = preload("res://assets/fonts/NanumGothic-Bold.ttf")
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")
var camera: Camera2D
var land_polys: Array = []      # Array[PackedVector2Array]
var cells: Dictionary = {}      # city id -> Array[PackedVector2Array]
var rivers: Array = []
var selected = ""
var targets: Array = []

var _drag = false
var _moved = false
var _press_pos = Vector2.ZERO


func setup(cam: Camera2D) -> void:
	camera = cam
	land_polys.clear()
	for poly in GameData.map["land"]:
		land_polys.append(_proj(poly))
	for isle in GameData.map["isles"]:
		land_polys.append(_ellipse(GameData.project(isle[0], isle[1]), isle[2] / 2.0, isle[3] / 2.0))
	rivers = GameData.map["rivers"].map(func(r): return _proj(r))
	_build_cells()
	queue_redraw()


func _proj(points: Array) -> PackedVector2Array:
	var out = PackedVector2Array()
	for p in points:
		out.append(GameData.project(p[0], p[1]))
	return out


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in 16:
		var a = TAU * i / 16.0
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


## 각 도시의 보로노이 셀을 반평면 자르기로 만들고 육지와 교차시킨다.
func _build_cells() -> void:
	cells.clear()
	var ids: Array = GameData.city_pos.keys()
	var w: float = GameData.map["projection"]["width"]
	var h: float = GameData.map["projection"]["height"]
	for i in ids:
		var pi: Vector2 = GameData.city_pos[i]
		var poly = PackedVector2Array([Vector2(-200, -200), Vector2(w + 200, -200), Vector2(w + 200, h + 200), Vector2(-200, h + 200)])
		for j in ids:
			if i == j:
				continue
			var pj: Vector2 = GameData.city_pos[j]
			var n = pj - pi
			var m = (pi + pj) / 2.0
			var np = PackedVector2Array()
			for k in poly.size():
				var a = poly[k]
				var b = poly[(k + 1) % poly.size()]
				var sa = (a - m).dot(n)
				var sb = (b - m).dot(n)
				if sa <= 0:
					np.append(a)
				if (sa <= 0) != (sb <= 0):
					np.append(a + (b - a) * (sa / (sa - sb)))
			poly = np
		var parts: Array = []
		for land in land_polys:
			for piece in Geometry2D.intersect_polygons(poly, land):
				parts.append(piece)
		cells[i] = parts


func _draw() -> void:
	var z = camera.zoom.x if camera else 1.0
	draw_rect(Rect2(-2000, -2000, 5000, 5000), SEA)
	for p in land_polys:
		draw_colored_polygon(p, LAND)
	if Game.cities.size() > 0:
		for id in cells:
			var col: Color = Game.color_of(Game.cities[id]["f"])
			col.a = 0.5
			for piece in cells[id]:
				draw_colored_polygon(piece, col)
				draw_polyline(_closed(piece), Color(0.16, 0.11, 0.06, 0.35), 0.8 / z)
	for p in land_polys:
		draw_polyline(_closed(p), COAST, 2.0 / z)
	for r in rivers:
		draw_polyline(r, RIVER, 1.6 / z)
	for e in GameData.map["edges"]:
		var a: Vector2 = GameData.city_pos[e["a"]]
		var b: Vector2 = GameData.city_pos[e["b"]]
		if e["sea"]:
			draw_dashed_line(a, b, SEA_ROUTE, 1.3 / z, 5.0 / z)
		else:
			draw_line(a, b, ROAD, 1.5 / z)
	for s in GameData.map["sea_labels"]:
		var p = GameData.project(s[0], s[1])
		draw_string(serif, p + Vector2(-40, 0), s[2], HORIZONTAL_ALIGNMENT_CENTER, 80, int(16), Color("8fb4c6"))
	if Game.cities.is_empty():
		return
	var fs = clampi(int(13.0 / sqrt(z)), 7, 14)
	for id in Game.cities:
		var c: Dictionary = Game.cities[id]
		var pos: Vector2 = GameData.city_pos[id]
		var is_cap: bool = Game.facs[c["f"]]["cap"] == id
		var r = (8.0 if is_cap else 6.0) / sqrt(z) + 1.0
		if id in targets:
			draw_arc(pos, r + 6.0 / z, 0, TAU, 24, Color("e8b64a"), 3.0 / z)
		draw_circle(pos, r + 1.5 / z, Color("1a140e"))
		draw_circle(pos, r, Game.color_of(c["f"]))
		if is_cap:
			draw_circle(pos, r * 0.4, Color("fff8ea"))
		if id == selected:
			draw_arc(pos, r + 2.5 / z, 0, TAU, 24, Color.WHITE, 2.5 / z)
		_label(pos + Vector2(0, -r - 4), c["name"], fs, Color("fff8ea"))
		_label(pos + Vector2(0, r + fs * 0.95), _fmt(c["tr"]), int(fs * 0.8), Color("ffe1a0"))


func _label(pos: Vector2, text: String, size: int, col: Color) -> void:
	var w = 120.0
	draw_string_outline(font, pos - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, size, 4, Color("1a140e"))
	draw_string(font, pos - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var out = p.duplicate()
	if out.size() > 0:
		out.append(out[0])
	return out


static func _fmt(n: int) -> String:
	return "%.1f만" % (n / 10000.0) if n >= 10000 else str(n)


func city_at(world: Vector2) -> String:
	var z = camera.zoom.x
	var best = ""
	var best_d = 16.0 / sqrt(z)
	for id in GameData.city_pos:
		var d: float = world.distance_to(GameData.city_pos[id])
		if d < best_d:
			best_d = d
			best = id
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag = true
				_moved = false
				_press_pos = event.position
			else:
				_drag = false
				if not _moved:
					var id = city_at(get_global_mouse_position())
					if id != "":
						city_clicked.emit(id)
					else:
						empty_clicked.emit()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.15)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1 / 1.15)
	elif event is InputEventMouseMotion and _drag:
		if event.position.distance_to(_press_pos) > 6:
			_moved = true
		if _moved:
			camera.position -= event.relative / camera.zoom
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
	elif event is InputEventPanGesture:
		camera.position += event.delta * 8 / camera.zoom


func zoom_by(f: float) -> void:
	var z = clampf(camera.zoom.x * f, 0.6, 6.0)
	camera.zoom = Vector2(z, z)
	queue_redraw()


func focus(id: String) -> void:
	if GameData.city_pos.has(id):
		camera.position = GameData.city_pos[id]
