extends "res://scripts/ui/map_view.gd"
## 현대 지도: 바탕과 확대·끌기는 map_view.gd를 그대로 쓰고, 영역은 그 도시에서 가장 많이 파는 기업의 색으로 칠한다.

var corp: Corp


func _sync_territory() -> void:
	if corp == null or _terr_vp == null:
		return
	var sig := ""
	var cols := {}
	for id in _terr_polys:
		var c := Color(0, 0, 0, 0)
		if corp.city_share.has(id):
			var l: Array = corp.city_leader(id)
			if l[0] != "":
				c = Color(corp.firm(l[0])["color"])
				c.a = clampf(0.3 + l[1] * 2.0, 0.3, 1.0)
		cols[id] = c
		sig += c.to_html()
	if sig == _owner_sig:
		return
	_owner_sig = sig
	for id in _terr_polys:
		for poly in _terr_polys[id]:
			poly.color = cols[id]
	_terr_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	_sync_territory()
	var z: float = camera.zoom.x if camera else 1.0
	for e in GameData.map["edges"]:
		var a: Vector2 = GameData.city_pos[e["a"]]
		var b: Vector2 = GameData.city_pos[e["b"]]
		if e["sea"]:
			_dashed_curve(a, b, SEA_ROUTE, 1.4 / z + 0.3, 6.0)
		else:
			draw_line(a, b, ROAD, minf(3.0 / z + 0.6, 5.0 / z), true)
	for s in GameData.map["sea_labels"]:
		var p := GameData.project(s[0], s[1])
		if _bounds.has_point(p):
			_spaced(p, s[2], 22, Color(0.82, 0.90, 0.92, 0.5))
	if corp == null:
		return
	var fs := label_size(z)
	var me := corp.firm()
	# 남쪽 도시가 북쪽 도시 앞에 오게 위에서부터 그리고, 이름표는 그림을 다 그린 뒤에 얹는다
	var by_y: Array = GameData.map["cities"].duplicate()
	by_y.sort_custom(func(a, b): return GameData.city_pos[a["id"]].y < GameData.city_pos[b["id"]].y)
	var plates: Array = []
	for c in by_y:
		var id: String = c["id"]
		var pos: Vector2 = GameData.city_pos[id]
		if c.get("closed", false):
			draw_circle(pos, 3.0 / z + 1.0, Color(0.2, 0.15, 0.1, 0.5))
			_text(pos + Vector2(6, 4) / z, c["name"], fs * 0.75, Color(0.2, 0.15, 0.1, 0.6), font)
			continue
		var s: float = (7.0 + sqrt(corp.weight(id)) * 2.0) / sqrt(z) + 1.5
		var mine: Array = me["plants"].filter(func(p): return p["city"] == id)
		var lead: Array = corp.city_leader(id)
		var art := _mark("town_%d" % _town_level(id))
		plates.append([_plate_rect(Vector2(pos.x, pos.y + s * (1.0 if art == null else 1.25) + fs), c["name"], fs, serif), c["name"], GOLD if not mine.is_empty() else PAPER_HI])
		if art != null:
			_draw_city_art(id, art, pos, s, Color(corp.firm(lead[0])["color"]) if lead[0] != "" else Color("8a8070"), z, lead[0] != "")
			# 우리 공장과 영업소: 도시 오른쪽 아래에 우리 기업 색 받침을 깔고 작게 세운다
			var side := pos + Vector2(s * 1.9, s * 0.45)
			if not mine.is_empty():
				var site: bool = mine.all(func(p): return p["at"] > corp.t)
				_draw_city_art("", _mark("plant_site" if site else "plant"), side, s * 0.62, Color(me["color"]), z, false)
			elif me["branch"].has(id):
				_draw_city_art("", _mark("branch"), side, s * 0.42, Color(me["color"]), z, false)
			continue
		if id == selected:
			draw_circle(pos, s * 2.1, Color(1, 0.95, 0.8, 0.14 + 0.06 * sin(_pulse * 4.0)))
			draw_arc(pos, s * 1.8, 0, TAU, 48, Color(1, 0.97, 0.88, 0.95), 2.0 / z + 0.5, true)
		_draw_town(pos, s, Color(corp.firm(lead[0])["color"]) if lead[0] != "" else Color("8a8070"))
		if not mine.is_empty():
			_draw_factory(pos + Vector2(s * 1.35, s * 0.1), s * 0.95, Color(me["color"]), mine.any(func(p): return p["at"] > corp.t))
		elif me["branch"].has(id):
			draw_circle(pos + Vector2(s * 1.2, 0), s * 0.32, Color("2a1d12"))
			draw_circle(pos + Vector2(s * 1.2, 0), s * 0.24, Color(me["color"]))
	for p in plates:
		_plate(p[0], p[1], fs, p[2], serif, PLATE)


## 도시 그림의 단계(1~5). 해가 갈수록, 내수의 무게가 큰 도시일수록 높은 건물이 선다.
func _town_level(id: String) -> int:
	var w := corp.weight(id)
	var level := 1 + int(corp.year() >= 1962) + int(corp.year() >= 1975) + int(corp.year() >= 1988)
	if w >= 8.0:
		level += 1
	elif w < 3.0 and level > 2:
		level -= 1
	return clampi(level, 1, 5)


## 도시: 높낮이가 다른 건물 세 채
func _draw_town(p: Vector2, s: float, col: Color) -> void:
	var dark := Color("2a1d12")
	draw_circle(p + Vector2(0, s * 0.35), s * 0.95, Color(0, 0, 0, 0.25))
	for b in [[-0.72, 0.5, 0.75], [-0.2, 0.5, 1.25], [0.32, 0.45, 0.95]]:
		var r := Rect2(p.x + b[0] * s, p.y + s * 0.5 - b[2] * s, b[1] * s, b[2] * s)
		draw_rect(r.grow(0.9), dark)
		draw_rect(r, Color("d9ccb0"))
		draw_rect(Rect2(r.position, Vector2(r.size.x, s * 0.2)), col)


## 우리 공장: 톱니 지붕과 굴뚝. 짓는 중이면 흐리게
func _draw_factory(p: Vector2, s: float, col: Color, building: bool) -> void:
	var dark := Color("2a1d12")
	if building:
		col = col.lerp(Color("d9ccb0"), 0.6)
	var pts := PackedVector2Array([p + Vector2(-0.6, 0.5) * s, p + Vector2(-0.6, -0.1) * s, p + Vector2(-0.2, -0.4) * s, p + Vector2(-0.2, -0.1) * s,
		p + Vector2(0.2, -0.4) * s, p + Vector2(0.2, -0.1) * s, p + Vector2(0.6, -0.4) * s, p + Vector2(0.6, 0.5) * s])
	draw_rect(Rect2(p.x + s * 0.3, p.y - s * 0.95, s * 0.2, s * 0.9), dark)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, dark, maxf(0.8, s * 0.09), true)
	if not building:
		for i in 3:
			draw_circle(p + Vector2(0.45 + i * 0.22, -1.1 - i * 0.18) * s, s * (0.13 + i * 0.05), Color(0.95, 0.93, 0.88, 0.7 - i * 0.18))


## 미니맵에 찍을 점: 우리 공장이 있는 도시와 지금 고른 도시
func mini_marks() -> Array:
	var out: Array = []
	if corp != null:
		var cities := {}
		for p in corp.firm()["plants"]:
			cities[p["city"]] = true
		for id in cities:
			out.append([GameData.city_pos[id], GOLD, 3.0])
	if GameData.city_pos.has(selected):
		out.append([GameData.city_pos[selected], Color.WHITE, 2.5])
	return out


func year() -> int:
	return corp.year() if corp != null else int(GameData.era["start_year"])


func mark_sig() -> String:
	return ""


func city_boxes(z: float) -> Array:
	var out: Array = []
	var fs := label_size(z)
	for c in GameData.map["cities"]:
		var id: String = c["id"]
		var closed: bool = corp == null or c.get("closed", false)
		var s: float = 5.0 / sqrt(z) if closed else (7.0 + sqrt(corp.weight(id)) * 2.0) / sqrt(z) + 1.5
		var w := maxf(s * ART_W * 1.25, fs * 3.0)
		var plant: float = s * 1.3 if not closed and corp.firm()["plants"].any(func(p): return p["city"] == id) else 0.0
		out.append(Rect2(GameData.city_pos[id] - Vector2(w / 2.0, s * 2.4), Vector2(w + plant, s * 3.65 + fs * 1.6)))
	return out
