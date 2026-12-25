extends Node2D
## 동아시아 지도: 바다, 육지, 세력 영역(보로노이 셀을 육지로 자른 것), 강, 산, 길, 도시.

signal city_clicked(id: String)
signal empty_clicked

## 바탕(바다·육지·영역)은 셰이더(assets/shaders/map_terrain.gdshader)가 그리고,
## 강·산·명소는 map_scenery.gd가, 이 노드의 _draw는 그 위에 길·성·글자를 그린다.

const MASK_SCALE := 2.0
const INK := Color("2a1d12")
const ROAD := Color(0.30, 0.20, 0.11, 0.42)
const TRADE_ROUTE := Color(0.95, 0.75, 0.25, 0.9)
const TRADE_CUT := Color(0.85, 0.25, 0.18, 0.9)
const SEA_ROUTE := Color(0.85, 0.92, 0.93, 0.32)
const PLATE := Color(0.10, 0.07, 0.05, 0.78)
const PAPER_HI := Color("fbf3e0")
const GOLD := Color("e8b64a")
## 표시 그림(assets/art/map/)의 폭: 성은 기호 크기 s의, 나루·고개는 u의 몇 배로 그리나
const ART_W := 2.6
const CROSS_W := 2.2

# 지도 글씨는 확대해도 번지지 않게 MSDF(거리장)로 그린다. 화면 UI의 글꼴 설정은 그대로 둔다
var font: Font = _msdf(preload("res://assets/fonts/NanumGothic-Bold.ttf"))
var serif: Font = _msdf(preload("res://assets/fonts/GowunBatang-Bold.ttf"))

static func _msdf(f: FontFile) -> FontFile:
	var d: FontFile = f.duplicate()
	d.multichannel_signed_distance_field = true
	UITheme.track(d)
	return d
var camera: Camera2D
var land_polys: Array = []      # Array[PackedVector2Array]
var cells: Dictionary = {}      # city id -> Array[PackedVector2Array]
var selected = ""
var targets: Array = []

const HOME_SCALE := 520.0   # 시작 축척: 경도 1도가 화면에서 차지하는 폭 (맨 처음 130의 4배)
const ZOOM_MIN := 0.6
const ZOOM_MAX := 20.0
const LABEL_PX := 32

# 지도를 가리는 화면 요소의 폭: 위쪽 바와 오른쪽 패널. 화면을 만드는 쪽에서 맞춰 준다
var cover_top := 58.0
var cover_right := 0.0

var _bounds: Rect2
var _land_vp: SubViewport
var _terr_vp: SubViewport
var _terr_polys: Dictionary = {}   # city id -> Array[Polygon2D]
var _terrain: Sprite2D
var _owner_sig = ""
var _pulse = 0.0
var _looks: Dictionary = {}     # city id -> 그림 갈래(korea, japan_court …). map.json 도시의 look
var _river_pts: Array = []     # 그려진 강마다 [둘레, 점들] (나룻배 자리를 찾을 때)
var _ferry_at: Dictionary = {}
var _ferry_sig := ""
var _marks: Dictionary = {}     # 그림 이름 -> 작게 줄여도 깨지지 않게 밉맵을 붙인 텍스처 (없으면 null)

var _drag = false
var _moved = false
var _press_pos = Vector2.ZERO
var _touches: Dictionary = {}   # 손가락 index -> 화면 위치 (두 손가락으로 벌리고 오므려 확대·축소)
var _pinch_d = 0.0


func setup(cam: Camera2D) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	camera = cam
	_looks.clear()
	for c in GameData.map["cities"]:
		if c.has("look"):
			_looks[c["id"]] = c["look"]
	land_polys.clear()
	for poly in GameData.map["land"]:
		land_polys.append(_proj(poly))
	for isle in GameData.map.get("isles", []):
		land_polys.append(_ellipse(GameData.project(isle[0], isle[1]), isle[2] / 2.0, isle[3] / 2.0))
	_bounds = _map_bounds()
	_ferry_sig = ""
	_river_pts.clear()
	for r in GameData.map.get("river_art", []):
		var line := _smooth(_proj(r["pts"]), 3)
		var box := Rect2(line[0], Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		_river_pts.append([box, line])
	_build_cells()
	_build_layers()
	queue_redraw()


## 그리는 범위: 투영 범위에 margin만큼 둘레를 더한다. 육지 자료는 이 폭 안까지만 있다.
func _map_bounds() -> Rect2:
	var p: Dictionary = GameData.map["projection"]
	return Rect2(0, 0, p["width"], p["height"]).grow(p.get("margin", 260))


func _proj(points: Array) -> PackedVector2Array:
	var out = PackedVector2Array()
	for p in points:
		out.append(GameData.project(p[0], p[1]))
	return out


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in 24:
		var a = TAU * i / 24.0
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


## Catmull-Rom 곡선으로 꺾인 선을 부드럽게 만든다.
func _smooth(pts: PackedVector2Array, steps: int) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out = PackedVector2Array()
	for i in pts.size() - 1:
		var p0 = pts[maxi(i - 1, 0)]
		var p1 = pts[i]
		var p2 = pts[i + 1]
		var p3 = pts[mini(i + 2, pts.size() - 1)]
		for k in steps:
			var t = k / float(steps)
			var t2 = t * t
			var t3 = t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out


## 각 도시의 보로노이 셀을 반평면 자르기로 만들고 육지와 교차시킨다.
func _build_cells() -> void:
	cells.clear()
	var ids: Array = GameData.city_pos.keys()
	var w: float = GameData.map["projection"]["width"]
	var h: float = GameData.map["projection"]["height"]
	for i in ids:
		var pi: Vector2 = GameData.city_pos[i]
		var poly = PackedVector2Array([Vector2(-400, -400), Vector2(w + 400, -400), Vector2(w + 400, h + 400), Vector2(-400, h + 400)])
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
	# 가까운 성을 따르면 역사와 어긋나는 땅(lands)은 잘라 내어 정해 둔 성(city)에 준다. 성이 없으면 색을 칠하지 않는다
	for area in GameData.map.get("lands", []):
		var edge := _proj(area["area"])
		var cut: Array = []
		for i in cells:
			var kept: Array = []
			for piece in cells[i]:
				cut.append_array(Geometry2D.intersect_polygons(piece, edge))
				kept.append_array(Geometry2D.clip_polygons(piece, edge))
			cells[i] = kept
		if cells.has(area.get("city", "")):
			cells[area["city"]].append_array(cut)


## 육지 마스크와 세력 영역을 오프스크린 뷰포트에 그려 셰이더에 넘긴다.
func _build_layers() -> void:
	var size = Vector2i(int(_bounds.size.x * MASK_SCALE), int(_bounds.size.y * MASK_SCALE))
	for ch in get_children():
		ch.queue_free()
	var bg = ColorRect.new()
	bg.color = Color("16303d")
	bg.position = Vector2(-3000, -3000)
	bg.size = Vector2(8000, 8000)
	bg.show_behind_parent = true
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_land_vp = _make_vp(size)
	var root = Node2D.new()
	root.scale = Vector2(MASK_SCALE, MASK_SCALE)
	root.position = -_bounds.position * MASK_SCALE
	_land_vp.add_child(root)
	for p in land_polys:
		var poly = Polygon2D.new()
		poly.polygon = p
		poly.color = Color.WHITE
		poly.antialiased = true
		root.add_child(poly)
	_terr_vp = _make_vp(size)
	var troot = Node2D.new()
	troot.scale = root.scale
	troot.position = root.position
	_terr_vp.add_child(troot)
	_terr_polys.clear()
	for id in cells:
		_terr_polys[id] = []
		for piece in cells[id]:
			var poly = Polygon2D.new()
			poly.polygon = piece
			poly.color = Color(0, 0, 0, 0)
			troot.add_child(poly)
			_terr_polys[id].append(poly)
	_terrain = Sprite2D.new()
	_terrain.centered = false
	_terrain.texture = _land_vp.get_texture()
	_terrain.position = _bounds.position
	_terrain.scale = Vector2(1.0 / MASK_SCALE, 1.0 / MASK_SCALE)
	_terrain.show_behind_parent = true
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat = ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/map_terrain.gdshader")
	mat.set_shader_parameter("territory", _terr_vp.get_texture())
	mat.set_shader_parameter("texel", Vector2(1.0 / size.x, 1.0 / size.y))
	_terrain.material = mat
	add_child(_terrain)
	# 강·산·명소는 이 노드의 길과 성보다 아래에 그린다
	var scenery := MapScenery.new(self)
	scenery.show_behind_parent = true
	add_child(scenery)
	_owner_sig = ""


func _make_vp(size: Vector2i) -> SubViewport:
	var vp = SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	return vp


## 성 주인이 바뀌었으면 영역 텍스처를 다시 그린다.
func _sync_territory() -> void:
	if Game.cities.is_empty() or _terr_vp == null:
		return
	var sig = ",".join(Game.cities.values().map(func(c): return c["f"]))
	if sig == _owner_sig:
		return
	_owner_sig = sig
	for id in _terr_polys:
		var col: Color = Game.color_of(Game.cities[id]["f"])
		for poly in _terr_polys[id]:
			poly.color = col
	_terr_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	if selected != "" or not targets.is_empty():
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	_sync_territory()
	var z = camera.zoom.x if camera else 1.0
	# 길과 바닷길
	for e in GameData.map["edges"]:
		var a: Vector2 = GameData.city_pos[e["a"]]
		var b: Vector2 = GameData.city_pos[e["b"]]
		if e["sea"]:
			_dashed_curve(a, b, SEA_ROUTE, 1.4 / z + 0.3, 6.0)
		else:
			_dotted(a, b, ROAD, minf(1.0 / sqrt(z) + 0.4, 4.0 / z), minf(6.0, 26.0 / z))
	# 우리 교역로: 금빛 선. 막힌 길은 붉게
	for r in Game.trade["routes"]:
		if GameData.city_pos.has(r["from"]) and GameData.city_pos.has(r["to"]):
			_dashed_curve(GameData.city_pos[r["from"]], GameData.city_pos[r["to"]], TRADE_CUT if int(r["cut"]) > Game.t else TRADE_ROUTE, 2.2 / z + 0.4, 3.0)
		elif r.get("far", "") != "" and GameData.city_pos.has(r["from"]):
			_dashed_curve(GameData.city_pos[r["from"]], _far_exit(r["far"]), TRADE_CUT if int(r["cut"]) > Game.t else TRADE_ROUTE, 2.2 / z + 0.4, 3.0)
	# 길 위의 지형: 강을 건너는 곳(물결 두 줄)과 산을 넘는 고갯길(봉우리 꺾쇠). 전투에서 수비 측이 유리하다
	var seen := {}
	var boats: Array = []
	for k in GameData.edge_terrain:
		var t: Dictionary = GameData.edge_terrain[k]
		var pk: String = str(t["at"])
		if seen.has(pk):
			continue
		seen[pk] = true
		var m: Vector2 = t["at"]
		var u: float = 9.0 / z + 1.5
		# 표시 그림이 있는 시대: 동그라미 대신 나룻배와 고갯길 그림
		var ferry: Texture2D = null if _looks.is_empty() else _mark("ferry")
		var pass_art: Texture2D = null if _looks.is_empty() else _mark("pass")
		if ferry != null and pass_art != null:
			if t["pass"] != "":
				var both: bool = t["river"] != ""
				var pm := _clear_of_cities(k, m, u * CROSS_W * (1.1 if both else 0.55), 1.0 / sqrt(z))
				_draw_mark(pass_art, pm + Vector2(u * 1.1 if both else 0.0, u * 0.9), u * CROSS_W)
			if t["river"] != "":
				var fm := _ferry_spot(m, u * CROSS_W * 0.55, z)
				if not boats.any(func(b): return b.distance_to(fm) < u * CROSS_W * 0.9):
					boats.append(fm)
					_draw_mark(ferry, fm + Vector2(0, u * 0.6), u * CROSS_W)
			continue
		if t["river"] != "":
			# 나루: 파란 동그라미 안에 물결 두 줄
			draw_circle(m, u * 1.25, Color(0.08, 0.22, 0.34, 0.85))
			draw_arc(m, u * 1.25, 0, TAU, 24, Color(0.75, 0.9, 1.0, 0.9), 1.2 / z + 0.3, true)
			for dy in [-0.35, 0.35]:
				var pts := PackedVector2Array()
				for i in 7:
					var x: float = -u * 0.8 + i * u * 0.8 / 3.0
					pts.append(m + Vector2(x, dy * u + sin(i * 1.6) * u * 0.18))
				draw_polyline(pts, Color(0.8, 0.94, 1.0), 1.6 / z + 0.4, true)
		if t["pass"] != "":
			# 고개: 갈색 동그라미 안에 봉우리 꺾쇠
			var o := Vector2(u * 2.4, 0) if t["river"] != "" else Vector2.ZERO
			draw_circle(m + o, u * 1.25, Color(0.36, 0.25, 0.15, 0.9))
			draw_arc(m + o, u * 1.25, 0, TAU, 24, Color(0.95, 0.85, 0.65, 0.9), 1.2 / z + 0.3, true)
			draw_polyline(PackedVector2Array([m + o + Vector2(-u * 0.75, u * 0.45), m + o + Vector2(0, -u * 0.55), m + o + Vector2(u * 0.75, u * 0.45)]),
				Color(0.98, 0.92, 0.78), 2.0 / z + 0.5, true)
	for s in GameData.map["sea_labels"]:
		var p = GameData.project(s[0], s[1])
		if not _bounds.has_point(p):
			continue
		_spaced(p, s[2], 18, Color(0.82, 0.90, 0.92, 0.55))
	if Game.cities.is_empty():
		return
	var k = 1.0 / sqrt(z)
	# 이름표는 확대해도 화면에서 거의 같은 크기로 보인다: 확대하면 성 사이가 벌어져 이름이 덜 겹친다
	var fs := label_size(z)
	# 도시: 기호를 먼저 다 그리고, 이름표는 겹치지 않게 중요한 것부터 놓는다
	var order: Array = Game.cities.keys()
	order.sort_custom(func(a, b): return _label_rank(a) > _label_rank(b))
	var placed: Array = []
	var show_troops = z >= 1.5
	# 남쪽 성이 북쪽 성 앞에 오게 위에서부터 그린다
	var by_y: Array = Game.cities.keys()
	by_y.sort_custom(func(a, b): return GameData.city_pos[a].y < GameData.city_pos[b].y)
	for id in by_y:
		var c: Dictionary = Game.cities[id]
		var pos: Vector2 = GameData.city_pos[id]
		var is_cap: bool = Game.facs[c["f"]]["cap"] == id
		var s = _city_size(id, k)
		var art := _city_art(id)
		if art != null:
			_draw_city_art(id, art, pos, s, Game.color_of(c["f"]), z)
			continue
		if id in targets:
			var t = fmod(_pulse * 1.4, 1.0)
			draw_arc(pos, s * (1.4 + t * 0.9), 0, TAU, 40, Color(GOLD, 1.0 - t), 2.4 / z + 0.4, true)
			draw_arc(pos, s * 1.4, 0, TAU, 40, GOLD, 1.6 / z + 0.4, true)
		if id == selected:
			var t2 = 0.5 + 0.5 * sin(_pulse * 4.0)
			draw_circle(pos, s * 2.2, Color(1, 0.95, 0.8, 0.10 + 0.08 * t2))
			draw_arc(pos, s * 1.75, 0, TAU, 48, Color(1, 0.97, 0.88, 0.95), 2.0 / z + 0.5, true)
		if GameData.is_village(id):
			_draw_village(pos, s, Game.color_of(c["f"]), is_cap)
		else:
			_draw_castle(pos, s, Game.color_of(c["f"]), is_cap)
	# 이름을 모두 놓은 뒤 남는 자리에 병력을 적는다. 이름은 성 위에, 막히면 성 아래에 놓는다
	var below = {}
	for id in order:
		var c: Dictionary = Game.cities[id]
		var pos: Vector2 = GameData.city_pos[id]
		var s = _city_size(id, k)
		var art := _city_art(id)
		var up_y: float = pos.y - s * 1.35 - 3.0 * k
		if art != null:
			up_y = _art_foot(pos, s).y - _mark_size(art, s * ART_W).y - fs * 0.35
		var up = _plate_rect(Vector2(pos.x, up_y), c["name"], fs, serif)
		var down = _plate_rect(Vector2(pos.x, pos.y + s * 1.05 + fs * 0.95), c["name"], fs, serif)
		var name_r = up
		if placed.any(func(r): return r.intersects(up)):
			if not placed.any(func(r): return r.intersects(down)):
				name_r = down
			elif not (id == selected or id in targets):
				continue
		below[id] = name_r == down
		placed.append(name_r)
		_plate(name_r, c["name"], fs, PAPER_HI, serif, PLATE)
	for id in order:
		var force = id == selected or id in targets
		if not below.has(id) or not (show_troops or force):
			continue
		var c: Dictionary = Game.cities[id]
		var pos: Vector2 = GameData.city_pos[id]
		var s = _city_size(id, k)
		var ty = pos.y + s * 1.05 + fs * (1.95 if below[id] else 0.75)
		# 사정을 모르는 남의 성은 병력을 적지 않고, 고른 성에만 물음표를 단다
		var known: bool = Spy.sees(Game, id)
		if not known and not force:
			continue
		var tr_t: String = _fmt(c["tr"]) if known else "?"
		var tr_r = _plate_rect(Vector2(pos.x, ty), tr_t, fs * 0.78, font)
		if force or not placed.any(func(r): return r.intersects(tr_r)):
			placed.append(tr_r)
			_plate(tr_r, tr_t, fs * 0.78, Color("ffe3a6"), font, Color(0.10, 0.07, 0.05, 0.6))
	# 먼 나라로 가는 길 끝에 나라 이름을 적는다
	var ends_at := {}
	var fs_far := fs * 0.85
	for r in Trade.far_routes(Game):
		var at := _far_exit(r["far"])
		var name: String = Trade.partner_name(Game, r)
		var n: int = ends_at.get(at, 0)
		ends_at[at] = n + 1
		var box = _plate_rect(at - Vector2(0, n * fs_far * 1.4), name, fs_far, font)
		box.position.x = maxf(4.0, box.position.x)
		_plate(box, name, fs_far, Color("ffe3a6"), font, Color(0.10, 0.07, 0.05, 0.75))
	# 재해: 성 옆에 갈래를 적는다. 조짐은 누렇게, 닥친 것은 붉게, 뒤끝은 잿빛
	for id in order:
		if not below.has(id):
			continue
		var w: Dictionary = Woes.at_city(Game, id)
		if w.is_empty() or (Game.cities[id]["f"] != Game.player and w["st"] == "omen"):
			continue
		var s = _city_size(id, k)
		var text: String = Woes.label(w)
		var wr = _plate_rect(GameData.city_pos[id] + Vector2(s * 1.6 + fs * 1.4, 0), text, fs * 0.72, font)
		wr.position.x += maxf(0.0, GameData.city_pos[id].x + s * 1.3 - wr.position.x)
		_plate(wr, text, fs * 0.72, Color.WHITE, font, {"omen": Color(0.62, 0.44, 0.08, 0.92), "after": Color(0.32, 0.30, 0.28, 0.9)}.get(w["st"], Color(0.66, 0.16, 0.10, 0.94)))


func _label_rank(id: String) -> float:
	var c: Dictionary = Game.cities[id]
	var r = 0.0
	if id == selected: r += 100
	if id in targets: r += 50
	if Game.facs[c["f"]]["cap"] == id: r += 20
	if c["f"] == Game.player: r += 5
	return r + c["pop"] / 100000.0


## 나루나 고개가 길 끝의 성 그림에 가리면 길을 따라 밖으로 옮긴다. edge는 "a|b", half는 표시의 반폭.
func _clear_of_cities(edge: String, at: Vector2, half: float, k: float) -> Vector2:
	if Game.cities.is_empty():
		return at
	var ends := edge.split("|")
	for i in 2:
		var here: Vector2 = GameData.city_pos[ends[i]]
		var there: Vector2 = GameData.city_pos[ends[1 - i]]
		var need: float = _city_size(ends[i], k) * ART_W * 0.6 + half
		if at.distance_to(here) < need:
			return here + here.direction_to(there) * minf(need, here.distance_to(there) / 2.0)
	return at


## 나룻배 자리. 성 그림에 가리면 강을 따라 위나 아래로 옮긴다. half는 배의 반폭.
func _ferry_spot(at: Vector2, half: float, z: float) -> Vector2:
	var sig := "%s|%s" % [z, mark_sig()]
	if sig != _ferry_sig:
		_ferry_sig = sig
		_ferry_at.clear()
	if _ferry_at.has(at):
		return _ferry_at[at]
	var k := 1.0 / sqrt(z)
	var near: Array = [] if Game.cities.is_empty() else Game.cities.keys().filter(func(id): return GameData.city_pos[id].distance_to(at) < 40.0)
	var clear := func(p: Vector2) -> bool:
		return near.all(func(id): return p.distance_to(GameData.city_pos[id]) >= _city_size(id, k) * ART_W * 0.62 + half)
	var best := at
	if not clear.call(at):
		var best_d := 30.0
		for r in _river_pts:
			if not r[0].grow(best_d).has_point(at):
				continue
			for p in r[1]:
				var d: float = p.distance_to(at)
				if d < best_d and clear.call(p):
					best_d = d
					best = p
	_ferry_at[at] = best
	return best


## 도시 기호의 크기. 도읍이 더 크다
func _city_size(id: String, k: float) -> float:
	return (11.0 if Game.facs[Game.cities[id]["f"]]["cap"] == id else 8.0) * k + 1.5


## 이 도시에 쓸 표시 그림. look이 없는 시대나 그림이 없는 자리는 null이고, 그때는 코드로 그린 기호를 쓴다.
func _city_art(id: String) -> Texture2D:
	if not _looks.has(id):
		return null
	var look: String = _looks[id]
	var is_cap: bool = Game.facs[Game.cities[id]["f"]]["cap"] == id
	if GameData.is_village(id) and not is_cap:
		return _mark("village")
	var t: Texture2D = _mark("capital_" + look) if is_cap else null
	return t if t != null else _mark("castle_" + look)


func _mark(name: String) -> Texture2D:
	if not _marks.has(name):
		var t := Art.tex("map/%s" % name)
		var img: Image = t.get_image() if t != null else null
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
		_marks[name] = t
	return _marks[name]


func _mark_size(t: Texture2D, w: float) -> Vector2:
	return Vector2(w, w * t.get_height() / t.get_width())


## 그림의 아래 가운데를 foot에 맞춰 폭 w로 그린다.
func _draw_mark(t: Texture2D, foot: Vector2, w: float) -> void:
	var size := _mark_size(t, w)
	draw_texture_rect(t, Rect2(foot - Vector2(size.x / 2.0, size.y), size), false)


func _art_foot(pos: Vector2, s: float) -> Vector2:
	return pos + Vector2(0, s * 0.75)


## 그림으로 된 성·마을: 세력 색 받침, 그림, 세력 색 깃발. 고른 곳과 갈 수 있는 곳은 받침 둘레에 테를 두른다.
func _draw_city_art(id: String, art: Texture2D, pos: Vector2, s: float, col: Color, z: float, flag := true) -> void:
	var dark := INK
	var foot := _art_foot(pos, s)
	var w := s * ART_W
	var r := w * 0.60
	# 땅에 누운 원으로 보이게 세로를 눌러 그린다
	draw_set_transform(foot - Vector2(0, s * 0.35), 0.0, Vector2(1.0, 0.5))
	if id in targets:
		var t := fmod(_pulse * 1.4, 1.0)
		draw_arc(Vector2.ZERO, r * (1.15 + t * 0.5), 0, TAU, 40, Color(GOLD, 1.0 - t), 3.4 / z + 0.5, true)
		draw_arc(Vector2.ZERO, r * 1.15, 0, TAU, 40, GOLD, 3.0 / z + 0.5, true)
	if id != "" and id == selected:
		draw_circle(Vector2.ZERO, r * 1.45, Color(1, 0.95, 0.8, 0.22 + 0.12 * sin(_pulse * 4.0)))
		draw_arc(Vector2.ZERO, r * 1.3, 0, TAU, 48, Color(1, 0.97, 0.88, 0.95), 3.0 / z + 0.6, true)
	draw_circle(Vector2.ZERO, r + 1.2 / z + 0.3, dark)
	draw_circle(Vector2.ZERO, r, col)
	draw_set_transform(Vector2.ZERO)
	_draw_mark(art, foot, w)
	if not flag:
		return
	# 깃발: 그림 오른쪽 위로 솟는다
	var h := _mark_size(art, w).y
	var top := foot + Vector2(w * 0.36, -h - s * 0.25)
	var tip := top + Vector2(s * 0.95, s * 0.30)
	var low := top + Vector2(0, s * 0.62)
	var line := 1.1 / z + 0.25
	draw_line(top, top + Vector2(0, h * 0.62), dark, line * 1.5, true)
	draw_colored_polygon(PackedVector2Array([top, tip, low]), col.lightened(0.1))
	draw_polyline(PackedVector2Array([top, tip, low, top]), dark, line, true)


## 성 기호: 성벽과 여장(성가퀴), 도읍은 기와지붕 누각을 얹는다. 깃발은 세력 색.
func _draw_castle(p: Vector2, s: float, col: Color, cap: bool) -> void:
	var stone = Color("d9ccb0")
	var dark = Color("2a1d12")
	draw_circle(p + Vector2(0, s * 0.35), s * 1.05, Color(0, 0, 0, 0.28))
	var w = s * 1.5
	var h = s * 0.75
	var base = Rect2(p.x - w / 2, p.y - h * 0.3, w, h)
	draw_rect(base.grow(1.2), dark)
	draw_rect(base, stone)
	draw_rect(Rect2(base.position.x, base.position.y + h * 0.62, w, h * 0.38), col.darkened(0.15))
	var n = 4
	for i in n:
		var cx = base.position.x + (i + 0.5) * w / n
		var cr = Rect2(cx - w / (n * 3.2), base.position.y - h * 0.32, w / (n * 1.6), h * 0.34)
		draw_rect(cr.grow(0.8), dark)
		draw_rect(cr, stone)
	draw_rect(Rect2(p.x - w * 0.11, base.position.y + h * 0.35, w * 0.22, h * 0.65), dark)
	if cap:
		var ry = base.position.y - h * 0.35
		var roof = PackedVector2Array([
			Vector2(p.x - w * 0.62, ry + h * 0.05), Vector2(p.x - w * 0.42, ry - h * 0.32),
			Vector2(p.x + w * 0.42, ry - h * 0.32), Vector2(p.x + w * 0.62, ry + h * 0.05),
			Vector2(p.x + w * 0.4, ry - h * 0.1), Vector2(p.x - w * 0.4, ry - h * 0.1)])
		draw_rect(Rect2(p.x - w * 0.3, ry - h * 0.1, w * 0.6, h * 0.4), col)
		draw_colored_polygon(roof, Color("3a2a1c"))
		draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[3]]), dark, 1.0, true)
	# 깃발
	var pole = Vector2(p.x + w * 0.42, base.position.y - h * (0.9 if cap else 0.55))
	draw_line(pole, pole + Vector2(0, h * 0.9), dark, 1.0, true)
	draw_colored_polygon(PackedVector2Array([pole, pole + Vector2(s * 0.75, s * 0.18), pole + Vector2(0, s * 0.4)]), col.lightened(0.1))


## 군락 기호: 풀로 이은 움집 세 채와 나무 울타리. 우두머리 마을은 가운데 집이 높은 다락집이다. 깃발은 세력 색.
func _draw_village(p: Vector2, s: float, col: Color, cap: bool) -> void:
	var dark = Color("2a1d12")
	draw_circle(p + Vector2(0, s * 0.35), s * 1.0, Color(0, 0, 0, 0.24))
	_draw_hut(p + Vector2(-s * 0.55, s * 0.18), s * 0.62)
	_draw_hut(p + Vector2(s * 0.55, s * 0.18), s * 0.62)
	if cap:
		for x in [-0.3, 0.3]:
			draw_line(p + Vector2(s * x, 0), p + Vector2(s * x, s * 0.5), dark, maxf(1.0, s * 0.12))
		_draw_hut(p + Vector2(0, -s * 0.02), s * 0.9)
	else:
		_draw_hut(p + Vector2(0, s * 0.42), s * 0.72)
	for i in 7:
		var x = p.x + lerpf(-s * 1.0, s * 1.0, i / 6.0)
		draw_line(Vector2(x, p.y + s * 0.5), Vector2(x, p.y + s * 0.78), Color("6b4a2a"), maxf(0.8, s * 0.09))
	draw_line(p + Vector2(-s, s * 0.62), p + Vector2(s, s * 0.62), Color("6b4a2a"), maxf(0.7, s * 0.07))
	var pole = p + Vector2(s * 0.5, -s * (1.35 if cap else 0.85))
	draw_line(pole, pole + Vector2(0, s * 0.8), dark, 1.0, true)
	draw_colored_polygon(PackedVector2Array([pole, pole + Vector2(s * 0.7, s * 0.17), pole + Vector2(0, s * 0.38)]), col.lightened(0.1))

## 움집 하나 (p는 지붕 밑변 가운데)
func _draw_hut(p: Vector2, s: float) -> void:
	var dark = Color("2a1d12")
	var roof = PackedVector2Array([p + Vector2(-s * 0.72, 0), p + Vector2(-s * 0.12, -s * 0.8), p + Vector2(s * 0.12, -s * 0.8), p + Vector2(s * 0.72, 0)])
	draw_rect(Rect2(p.x - s * 0.5, p.y - 0.5, s, s * 0.32), Color("a98a5c"))
	draw_colored_polygon(roof, Color("c9a35a"))
	draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[3], roof[0]]), dark, maxf(0.7, s * 0.08), true)
	draw_rect(Rect2(p.x - s * 0.13, p.y - s * 0.12, s * 0.26, s * 0.44), dark)


## 이름표 글자 크기(지도 좌표). 화면에서는 늘 17픽셀쯤이고, 아주 크게 확대하면 22픽셀까지 커진다.
func label_size(z: float) -> float:
	return minf(17.0 * clampf(sqrt(z / 4.0), 1.0, 1.3) / z, 16.0)


func _plate_rect(center: Vector2, text: String, size: float, f: Font) -> Rect2:
	var tw = f.get_string_size(I18n.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_PX).x * size / LABEL_PX
	return Rect2(center.x - tw / 2 - size * 0.35, center.y - size * 0.95, tw + size * 0.7, size * 1.25)


func _plate(r: Rect2, text: String, size: float, col: Color, f: Font, bg: Color) -> void:
	draw_rect(r, bg)
	draw_rect(Rect2(r.position.x, r.end.y - size * 0.07, r.size.x, size * 0.07), Color(GOLD, 0.35))
	_text(Vector2(r.position.x + size * 0.35, r.position.y + size * 0.95), text, size, col, f)


## 글꼴 크기는 정수만 되므로, 큰 글자를 줄여 그려서 어느 배율에서든 알맞은 크기를 낸다.
func _text(at: Vector2, text: String, size: float, col: Color, f: Font) -> void:
	draw_set_transform(at, 0.0, Vector2.ONE * (size / LABEL_PX))
	draw_string(f, Vector2.ZERO, I18n.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_PX, col)
	draw_set_transform(Vector2.ZERO)


func _spaced(center: Vector2, text: String, size: int, col: Color) -> void:
	var chars = I18n.t(text).split("")
	var gap = size * 0.55
	var total = 0.0
	for ch in chars:
		total += serif.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
	var x = center.x - (total - gap) / 2
	for ch in chars:
		draw_string(serif, Vector2(x, center.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		x += serif.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap


func _dotted(a: Vector2, b: Vector2, col: Color, r: float, gap: float) -> void:
	var d = a.distance_to(b)
	var n = int(d / gap)
	for i in range(1, n):
		draw_circle(a.lerp(b, i / float(n)), r, col)


## 바닷길: 살짝 휘어진 점선.
## 먼 나라로 가는 길이 지도를 벗어나는 곳: 바닷길은 남쪽 끝, 뭍길은 서쪽 끝
func _far_exit(id: String) -> Vector2:
	var far := Trade.far_def(id)
	var p: Dictionary = GameData.map["projection"]
	if far["way"] == "land":
		return Vector2(8.0, GameData.project(0, 42.0).y)
	return Vector2(clampf(GameData.project(far["lon"], 0).x, 8.0, p["width"] - 8.0), p["height"] - 14.0)


func _dashed_curve(a: Vector2, b: Vector2, col: Color, width: float, dash: float) -> void:
	var mid = (a + b) / 2 + (b - a).orthogonal().normalized() * a.distance_to(b) * 0.12
	var pts = PackedVector2Array()
	for i in 33:
		var t = i / 32.0
		pts.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
	var acc = 0.0
	for i in pts.size() - 1:
		if int(acc / dash) % 2 == 0:
			draw_line(pts[i], pts[i + 1], col, width, true)
		acc += pts[i].distance_to(pts[i + 1])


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
	# 휴대폰·태블릿: 두 손가락 핀치로 확대·축소. 두 손가락이 닿아 있는 동안은 끌기·누르기를 하지 않는다
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() == 2:
			var p: Array = _touches.values()
			_pinch_d = p[0].distance_to(p[1])
			_drag = false
			_moved = true
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			var p: Array = _touches.values()
			var d: float = p[0].distance_to(p[1])
			if _pinch_d > 10.0 and d > 10.0:
				zoom_by(d / _pinch_d)
			_pinch_d = d
		return
	if _touches.size() >= 2:
		return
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
			_keep_inside()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
	elif event is InputEventPanGesture:
		camera.position += event.delta * 8 / camera.zoom
		_keep_inside()


func zoom_by(f: float) -> void:
	set_zoom(clampf(camera.zoom.x * f, ZOOM_MIN, ZOOM_MAX))


## 배율을 바꾼다. 패널에 가리지 않은 부분의 한가운데는 그 자리에 둔다.
func set_zoom(z: float) -> void:
	var mid: Vector2 = view_rect().get_center()
	camera.zoom = Vector2(z, z)
	move_to(mid)
	queue_redraw()


## 게임을 시작할 때의 배율. 시대마다 지도 좌표의 크기가 달라서, 어느 시대든 실제 거리로 같은 축척이 되게 맞춘다.
func home_zoom() -> float:
	return HOME_SCALE / float(GameData.map["projection"]["sx"])


func bounds() -> Rect2:
	return _bounds


func land_texture() -> Texture2D:
	return _land_vp.get_texture() if _land_vp else null


func territory_texture() -> Texture2D:
	return _terr_vp.get_texture() if _terr_vp else null


## 위쪽 바와 오른쪽 패널에 가리지 않고 보이는 부분 (지도 좌표)
func view_rect() -> Rect2:
	var full: Vector2 = get_viewport_rect().size
	var seen := Rect2(0, cover_top, full.x - cover_right, full.y - cover_top)
	return Rect2(camera.position + (seen.position - full / 2.0) / camera.zoom, seen.size / camera.zoom)


## world가 보이는 부분의 한가운데에 오게 옮긴다.
func move_to(world: Vector2) -> void:
	camera.position += world - view_rect().get_center()
	_keep_inside()


## 끌다가 지도 밖으로 나가 버리지 않게, 보이는 부분의 한가운데를 지도 안에 둔다.
func _keep_inside() -> void:
	var mid: Vector2 = view_rect().get_center()
	camera.position += mid.clamp(_bounds.position, _bounds.end) - mid


## 지금 해. 명소는 세워진 뒤에만 보인다
func year() -> int:
	return Game.year() if not Game.cities.is_empty() else int(GameData.era["start_year"])


## 명소가 보이는 때인가. 플레이어의 나라가 목표로 세우는 것은 다 지어야 선다
func site_shown(s: Dictionary) -> bool:
	var built := Goals.site_year(Game, s["id"])
	if built == 0:
		return false
	return year() >= (built if built > 0 else int(s["from"])) and year() < int(s["to"])


## 성 기호의 크기가 달라지는 때를 알리는 값 (도읍이 옮겨지면 명소 자리를 다시 잡는다)
func mark_sig() -> String:
	return ",".join(Game.facs.values().map(func(f): return f["cap"])) + str(Game.goals["sites"])


## 성 그림과 이름표가 차지하는 자리. 명소가 이 자리를 비켜 간다
func city_boxes(z: float) -> Array:
	var out: Array = []
	var fs := label_size(z)
	for id in Game.cities:
		var s := _city_size(id, 1.0 / sqrt(z))
		var w := maxf(s * ART_W * 1.25, fs * 3.4)
		out.append(Rect2(GameData.city_pos[id] - Vector2(w / 2.0, s * 2.0 + fs * 1.3), Vector2(w, s * 3.1 + fs * 2.6)))
	return out


## 미니맵에 찍을 점: [지도 좌표, 색, 반지름]. 우리 도읍과 지금 고른 성, 명령할 수 있는 성.
func mini_marks() -> Array:
	var out: Array = []
	if Game.facs.has(Game.player):
		var cap: String = Game.facs[Game.player]["cap"]
		if GameData.city_pos.has(cap):
			out.append([GameData.city_pos[cap], GOLD, 3.5])
	# 출진·이동할 곳은 화면 밖에 있을 때가 많으므로 미니맵에도 보인다
	for id in targets:
		out.append([GameData.city_pos[id], Color("ff7a4d"), 2.5])
	if GameData.city_pos.has(selected):
		out.append([GameData.city_pos[selected], Color.WHITE, 2.5])
	return out


func focus(id: String) -> void:
	if GameData.city_pos.has(id):
		move_to(GameData.city_pos[id])
