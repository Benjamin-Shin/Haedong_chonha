class_name MapScenery
extends Node2D
## 지도의 자연과 명소: 호수, 강, 산줄기, 이름난 산, 명소. 육지 바탕 위, 길과 성 아래에 그린다.
## 강 모양은 data/world/geo.json의 river_art, 명산과 명소는 data/world/landmarks.json,
## 그림은 assets/art/scenery/. map은 map_view.gd (현대는 corp_map.gd).

const LANDMARKS := "res://data/world/landmarks.json"
const HOME_Z := 10.4              # 아래 크기들은 이 배율(사국시대 시작 배율)의 화면을 기준으로 잡았다
const PEAK_W := 17.0              # 산줄기 그림의 폭 (지도 좌표)
const MOUNT_W := 19.0
const SITE_W := 9.5
const SITE_ZOOM := 3.0            # 이보다 축소하면 명소는 감춘다
const NAME_ZOOM := 2.4
const INK := Color("2a1d12")
const PAPER := Color("f4e8cd")

var map: Node2D

var _u := 1.0                     # 사국시대 지도에 견준 이 시대 지도 좌표의 크기
var _river: MeshInstance2D
var _lakes: Array = []            # PackedVector2Array
var _peaks: Array = []            # [발 위치, 폭, 그림, 뒤집기]
var _mounts: Array = []
var _sites: Array = []
var _sig := ""

static var _data: Dictionary = {}
static var _art: Dictionary = {}


func _init(m: Node2D) -> void:
	map = m
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(LANDMARKS))
	_u = float(GameData.map["projection"]["sx"]) / 50.0
	for l in GameData.map.get("lakes", []):
		var pts: PackedVector2Array = map._proj(l["pts"])
		if map.bounds().has_point(pts[0]):
			_lakes.append(pts)
	_build_rivers()
	for m2 in _data["mountains"]:
		_add_mark(_mounts, m2, MOUNT_W)
	for s in _data["sites"]:
		_add_mark(_sites, s, SITE_W)
	_build_peaks()


func _add_mark(to: Array, d: Dictionary, w: float) -> void:
	var at := GameData.project(d["lon"], d["lat"])
	var t := _tex(d["id"])
	if t != null and map.bounds().grow(-20.0).has_point(at):
		to.append({"name": d["name"], "at": at, "w": w * float(d["size"]) * _u, "tex": t,
			"from": int(d.get("from", -9999)), "to": int(d.get("to", 9999)), "dir": deg_to_rad(float(d.get("dir", 0)))})


## 작게 줄여도 깨지지 않게 밉맵을 붙인 그림. 없으면 null
static func _tex(name: String) -> Texture2D:
	if not _art.has(name):
		var t := Art.tex("scenery/" + name)
		var img: Image = t.get_image() if t != null else null
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
		_art[name] = t
	return _art[name]


# ───────────── 강 ─────────────
## 모든 강을 그물 하나로 만든다. 폭은 셰이더가 벌리므로 확대·축소할 때 다시 만들지 않는다.
func _build_rivers() -> void:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var area: Rect2 = map.bounds()
	for r in GameData.map.get("river_art", []):
		var pts: PackedVector2Array = map._smooth(map._proj(r["pts"]), 3)
		var total := 0.0
		for i in pts.size() - 1:
			total += pts[i].distance_to(pts[i + 1])
		var along := 0.0
		var linked := false
		for i in pts.size():
			if i > 0:
				along += pts[i].distance_to(pts[i - 1])
			if not area.has_point(pts[i]):
				linked = false
				continue
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var ang := dir.orthogonal().angle()
			var t := along / total
			var w: float = lerpf(r["w"][0], r["w"][1], pow(t, 0.8)) / 64.0
			# 물이 솟는 곳은 스르르 나타난다. 바다에서는 하구가 스르르 사라진다
			var fade := 1.0
			if float(r["w"][0]) < 8.0:
				fade = clampf(along / (2.0 * _u), 0.0, 1.0)
			if r.get("mouth", false):
				fade = minf(fade, clampf((total - along) / (3.0 * _u), 0.0, 1.0))
			var n := v.size()
			for side in [0.0, 1.0]:
				v.append(pts[i])
				uv.append(Vector2(along, ang))
				col.append(Color(w, side, fade))
			if linked:
				idx.append_array([n - 2, n - 1, n, n - 1, n + 1, n])
			linked = true
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_river = MeshInstance2D.new()
	_river.mesh = mesh
	_river.show_behind_parent = true
	_river.material = ShaderMaterial.new()
	_river.material.shader = preload("res://assets/shaders/map_river.gdshader")
	add_child(_river)


# ───────────── 산줄기 ─────────────
## 산맥 선을 따라 산 그림을 놓는다 (같은 지도면 늘 같은 모양). 성, 강, 이름난 산의 자리는 비운다.
func _build_peaks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220
	var wet := {}
	for r in GameData.map.get("river_art", []):
		for p in map._smooth(map._proj(r["pts"]), 3):
			wet[Vector2i((p / (3.0 * _u)).floor())] = true
	var lines: Array = GameData.map.get("ranges", []).map(func(r): return [r["pts"], _data["range_art"].get(r["name"], ["peak_a", "peak_b", "hill_b"]), 1.0])
	for h in _data["hills"]:
		lines.append([h["pts"], ["hill_a", "hill_b", "peak_a"], 0.75])
	for l in lines:
		var pts: PackedVector2Array = map._smooth(map._proj(l[0]), 6)
		var next := 0.0
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			var dir := (pts[i + 1] - pts[i]).normalized()
			while next < seg:
				var w: float = PEAK_W * _u * l[2] * rng.randf_range(0.8, 1.15)
				var at := pts[i] + dir * next + dir.orthogonal() * rng.randf_range(-4.0, 4.0) * _u
				_put_peak(at, w, l[1], rng, wet)
				if rng.randf() < 0.6:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					_put_peak(at + dir.orthogonal() * side * rng.randf_range(8.0, 13.0) * _u, w * 0.75, ["hill_a", "hill_b"], rng, wet)
				next += rng.randf_range(8.0, 11.5) * _u * l[2]
			next -= seg
	_peaks.sort_custom(func(a, b): return a[0].y < b[0].y)


func _put_peak(at: Vector2, w: float, arts: Array, rng: RandomNumberGenerator, wet: Dictionary) -> void:
	var t := _tex(arts[rng.randi() % arts.size()])
	var flip := rng.randf() < 0.5
	if t == null or not map.bounds().grow(-10.0).has_point(at):
		return
	for c in GameData.city_pos.values():
		if absf(c.x - at.x) < w * 0.5 + 5.0 * _u and at.y - c.y < w * 0.6 + 4.0 * _u and at.y - c.y > -5.0 * _u:
			return
	for m in _mounts:
		if m["at"].distance_to(at) < m["w"] * 0.6:
			return
	var cell := 3.0 * _u
	for dx in range(int(floor((at.x - w * 0.4) / cell)), int(floor((at.x + w * 0.4) / cell)) + 1):
		for dy in [floor((at.y - w * 0.25) / cell), floor(at.y / cell)]:
			if wet.has(Vector2i(dx, int(dy))):
				return
	_peaks.append([at, w, t, flip])


# ───────────── 그리기 ─────────────
func _process(_delta: float) -> void:
	var sig := "%s|%s|%s" % [map.camera.zoom.x, map.year(), map.mark_sig()]
	if sig != _sig:
		_sig = sig
		queue_redraw()


var shown: Array = []             # 지금 그려진 명산과 명소의 이름

func _draw() -> void:
	var z: float = map.camera.zoom.x
	var zn := z * _u
	if _river != null:
		_river.material.set_shader_parameter("zoom", z)
		_river.material.set_shader_parameter("width_scale", pow(zn / HOME_Z, 0.75))
	for l in _lakes:
		draw_colored_polygon(l, Color("4a7885"))
		draw_polyline(l + PackedVector2Array([l[0]]), Color(0.17, 0.19, 0.17, 0.8), 1.6 / z, true)
	# 이름난 것들은 축소해도 알아보게 화면에서 덜 작아진다
	var grow := pow(HOME_Z / zn, 0.35)
	var taken: Array = map.city_boxes(z)
	var show: Array = []
	for m in _mounts:
		_place(show, taken, m, m["w"] * grow, z, 20.0 * _u)
	if zn >= SITE_ZOOM:
		for s in _sites:
			if map.year() >= s["from"] and map.year() < s["to"] and not (map.year() >= 1953 and s["from"] >= 1953 and GameData.variant != ""):
				_place(show, taken, s, s["w"] * grow, z, 26.0 * _u)
	for p in _peaks:
		var size := Vector2(p[1], p[1] * p[2].get_height() / p[2].get_width())
		var r := Rect2(p[0] - Vector2(size.x / 2.0, size.y), size)
		if show.any(func(s): return s[0].grow(-s[0].size.x * 0.12).intersects(r)):
			continue
		draw_set_transform(p[0], 0.0, Vector2(-1.0 if p[3] else 1.0, 1.0))
		draw_texture_rect(p[2], Rect2(-size.x / 2.0, -size.y, size.x, size.y), false, Color(1, 1, 1, 0.92))
	draw_set_transform(Vector2.ZERO)
	shown = show.map(func(s): return s[1]["name"])
	show.sort_custom(func(a, b): return a[0].end.y < b[0].end.y)
	for s in show:
		draw_texture_rect(s[1]["tex"], s[0], false)
	if zn < NAME_ZOOM:
		return
	var fs: float = map.label_size(z) * 0.82
	for s in show:
		_name(Vector2(s[0].get_center().x, s[0].end.y + fs * 0.85), s[1]["name"], fs)


## 제자리에 놓되, 성이나 먼저 놓은 것과 겹치면 far(지도 좌표)까지 조금씩 비켜 놓는다. 자리가 없으면 그리지 않는다.
func _place(show: Array, taken: Array, m: Dictionary, w: float, z: float, far: float) -> void:
	var tex: Texture2D = m["tex"]
	var size := Vector2(w, w * tex.get_height() / tex.get_width())
	if size.y > w:
		size *= w / size.y      # 탑처럼 길쭉한 것은 높이를 맞춘다
	# 아래에 이름이 들어갈 자리까지 비운다
	var fs: float = map.label_size(z) * 0.82
	var room := Vector2(maxf(size.x, map._plate_rect(Vector2.ZERO, m["name"], fs, map.serif).size.x), size.y + fs * 1.2)
	var near := taken.filter(func(r): return r.grow(w * 3.0).has_point(m["at"]))
	for step in 13:
		var dist: float = step * w * 0.18
		if dist > far:
			return
		for turn in ([0.0] if step == 0 else [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]):
			var mid: Vector2 = m["at"] + Vector2.from_angle(m["dir"] + turn) * dist
			var r := Rect2(mid - Vector2(room.x / 2.0, size.y * 0.6), room)
			if not near.any(func(o): return o.intersects(r)):
				taken.append(r)
				show.append([Rect2(r.get_center().x - size.x / 2.0, r.position.y, size.x, size.y), m])
				return


## 이름: 종이빛 판에 먹 글씨. 어두운 판을 쓰는 성 이름표와 구별된다
func _name(at: Vector2, text: String, size: float) -> void:
	var r: Rect2 = map._plate_rect(at, text, size, map.serif)
	draw_rect(r.grow(0.06 * size), Color(INK, 0.45))
	draw_rect(r, Color(PAPER, 0.9))
	var px: int = map.LABEL_PX
	draw_set_transform(Vector2(r.position.x + size * 0.35, r.position.y + size * 0.95), 0.0, Vector2.ONE * (size / px))
	draw_string(map.serif, Vector2.ZERO, I18n.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)
	draw_set_transform(Vector2.ZERO)
