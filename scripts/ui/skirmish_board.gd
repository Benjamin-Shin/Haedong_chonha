class_name SkirmishBoard
extends Control
## 격자 전장 그림: 지형, 이동·공격 칸, 부대, 움직임과 타격 연출. 규칙은 Skirmish에 있다.
## 부대는 코드로 그린 작은 병사들이고, 화면에 보이는 자리(show_pos)와 병력(show_tr)은 규칙의 값을 따라 움직인다.

signal cell_pressed(p: Vector2i)
signal cell_hovered(p: Vector2i)
signal cancelled

const INK := Color("20160e")

var sk: Skirmish
var cell := 64.0
var origin := Vector2.ZERO
var move_cells: Array = []
var hit_cells: Array = []        # 칠 수 있는 칸 (붉은색)
var art_cells: Array = []        # 책략을 쓸 수 있는 칸 (보라색)
var zone_cells: Array = []       # 부대를 세울 수 있는 칸
var path: Array = []
var chosen = null                # 고른 부대
var hover := Vector2i(-1, -1)
var speed := 1.0
var _show: Dictionary = {}       # 부대 id → {pos: Vector2(칸), tr, bump: Vector2, fade, hurt, face}
var _fx: Array = []              # 뜨는 숫자·불·물·화살 {k, at, to, t, life, text, col}
var _shake := 0.0
var _t := 0.0
var _ground: Control
var _front: Control
var _font: Font = preload("res://assets/fonts/NanumGothic-Bold.ttf")


func _init(s: Skirmish) -> void:
	sk = s
	UITheme.track(_font, false)
	clip_contents = true
	for u in sk.units:
		_track(u)


func _track(u: Dictionary) -> void:
	_show[u["id"]] = {"pos": Vector2(u["pos"]), "tr": u["tr"], "bump": Vector2.ZERO, "fade": 1.0, "hurt": 0.0, "face": 1.0 if u["side"] == "a" else -1.0}


func _ready() -> void:
	_ground = Control.new()
	_front = Control.new()
	for c in [_ground, _front]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_ground.draw.connect(_draw_ground)
	_front.draw.connect(_draw_front)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	cell = floorf(minf(size.x / Skirmish.W, size.y / Skirmish.H))
	origin = ((size - Vector2(Skirmish.W, Skirmish.H) * cell) / 2.0).floor()
	_ground.queue_redraw()


## 성문이 부서지는 등 지형 그림이 바뀌었을 때
func redraw_ground() -> void:
	_ground.queue_redraw()


func center(p: Vector2) -> Vector2:
	return origin + (p + Vector2(0.5, 0.5)) * cell


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := Vector2i(((e.position - origin) / cell).floor())
		if h != hover:
			hover = h
			cell_hovered.emit(h)
	elif e is InputEventMouseButton and e.pressed:
		var p := Vector2i(((e.position - origin) / cell).floor())
		if e.button_index == MOUSE_BUTTON_RIGHT:
			cancelled.emit()
		elif e.button_index == MOUSE_BUTTON_LEFT and sk.inside(p):
			cell_pressed.emit(p)


func clear_marks() -> void:
	move_cells = []
	hit_cells = []
	art_cells = []
	path = []


func _process(dt: float) -> void:
	_t += dt
	_shake = move_toward(_shake, 0.0, dt * 2.0)
	for u in sk.units:
		if not _show.has(u["id"]):
			_track(u)
		var s: Dictionary = _show[u["id"]]
		s["tr"] = lerpf(s["tr"], u["tr"], 1.0 - exp(-dt * 8.0 * speed))
		s["bump"] = s["bump"].lerp(Vector2.ZERO, 1.0 - exp(-dt * 9.0 * speed))
		s["hurt"] = move_toward(s["hurt"], 0.0, dt * 3.0 * speed)
		if u["tr"] <= 0.0:
			s["fade"] = move_toward(s["fade"], 0.0, dt * 1.6 * speed)
	for f in _fx:
		f["t"] += dt * speed
	_fx = _fx.filter(func(f): return f["t"] < f["life"])
	_front.queue_redraw()


# ───────────── 연출 ─────────────
func _pause(sec: float) -> void:
	var left := sec
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time() * speed


func place(u: Dictionary) -> void:
	if not _show.has(u["id"]):
		_track(u)
	_show[u["id"]]["pos"] = Vector2(u["pos"])


## 부대를 길을 따라 걷게 한다
func walk(u: Dictionary, way: Array) -> void:
	var s: Dictionary = _show[u["id"]]
	for i in range(1, way.size()):
		var a := Vector2(way[i - 1])
		var b := Vector2(way[i])
		if b.x != a.x:
			s["face"] = signf(b.x - a.x)
		var k := 0.0
		while k < 1.0:
			await get_tree().process_frame
			k = minf(1.0, k + get_process_delta_time() * 9.0 * speed)
			s["pos"] = a.lerp(b, k)


## 행동 뒤에 일어난 일들을 차례로 보여 준다. 말(say)은 caption(문구)로, 소리는 sound(id)로 넘긴다.
func play(events: Array, caption: Callable, sound: Callable) -> void:
	for e in events:
		match e["k"]:
			"hit", "counter":
				_lunge(e["u"], e["v"]["pos"])
				var far: bool = Skirmish.dist(e["u"]["pos"], e["v"]["pos"]) > 1 or e["u"]["type"] == "bow"
				if far and e["u"]["spec"].has("shot"):
					await _shoot(e["u"]["spec"]["shot"], center(Vector2(e["u"]["pos"])), center(Vector2(e["v"]["pos"])), sound)
				else:
					sound.call("clash")
					await _pause(0.12)
				_wound(e["v"], e["n"], Color("ffe2b0") if e["k"] == "hit" else Color("ffb38a"))
				await _pause(0.5)
			"splash":
				_wound(e["v"], e["n"], Color("ffd9a0"))
				await _pause(0.15)
			"crush":
				_add("rocks", center(Vector2(e["v"]["pos"])), 0.7, "", INK, center(Vector2(e["u"]["pos"])))
				sound.call("collapse")
				await _pause(0.5)
				_shake = 0.8
				_wound(e["v"], e["n"], Color("ffd9a0"))
				await _pause(0.6)
			"burn", "drown":
				_add("fire" if e["k"] == "burn" else "water", center(Vector2(e["v"]["pos"])), 0.9)
				sound.call("fire" if e["k"] == "burn" else "flood")
				await _pause(0.35)
				_wound(e["v"], e["n"], Color("ff8a4a") if e["k"] == "burn" else Color("9fd8ff"))
				await _pause(0.6)
			"art":
				_add("text", center(Vector2(e["u"]["pos"])) - Vector2(0, cell * 0.5), 0.9, Skirmish.ARTS[e["art"]]["name"] + "!", Color("e6c8ff"))
				await _pause(0.6)
				if e["ok"] and e["art"] == "confuse":
					_add("text", center(Vector2(e["v"]["pos"])), 0.9, "혼란", Color("d7a6ff"))
				elif not e["ok"]:
					_add("text", center(Vector2(e["v"]["pos"])), 0.9, "빗나감", Color("cfcfcf"))
					await _pause(0.4)
			"heal":
				_add("text", center(Vector2(e["v"]["pos"])), 0.9, "+%d" % roundi(e["n"]), Color("a8f0a0"))
				await _pause(0.4)
			"gate":
				_lunge(e["u"], e["at"])
				if e["u"]["spec"].has("shot") and Skirmish.dist(e["u"]["pos"], e["at"]) > 1:
					await _shoot(e["u"]["spec"]["shot"], center(Vector2(e["u"]["pos"])), center(Vector2(e["at"])), sound)
				sound.call("wall" if not e["open"] else "collapse")
				_shake = 1.0 if e["open"] else 0.4
				_add("text", center(Vector2(e["at"])), 0.9, "-%d" % roundi(e["n"]), Color("ffffff"))
				_ground.queue_redraw()
				await _pause(0.5)
			"drift":
				var dst := Vector2(e["to"])
				var go: Dictionary = _show[e["u"]["id"]]
				var was: Vector2 = go["pos"]
				var k := 0.0
				while k < 1.0:
					await get_tree().process_frame
					k = minf(1.0, k + get_process_delta_time() * 7.0 * speed)
					go["pos"] = was.lerp(dst, k)
			"rout":
				_add("dust", center(Vector2(e["v"]["pos"])), 0.8)
				if sk is Naval:
					_add("wreck", center(Vector2(e["v"]["pos"])), 2.4)
					sound.call("flood")
				await _pause(0.3)
			"arrive":
				_track(e["v"])
				sound.call("march")
			"say":
				caption.call(e["t"])
				await _pause(0.7)


## 멀리 쏜다: 활(arrow), 총(gun), 대포(ball), 투석(stone), 화차(rocket)
func _shoot(kind: String, from: Vector2, to: Vector2, sound: Callable) -> void:
	match kind:
		"arrow":
			for i in 5:
				_add("arrow", from, 0.3 + i * 0.03, "", INK, to)
			sound.call("arrows")
			await _pause(0.3)
		"gun":
			for i in 3:
				_add("shot", from, 0.45 + i * 0.12, "", INK, to)
			sound.call("musket")
			await _pause(0.25)
		"rocket":
			for i in 9:
				_add("rocket", from, 0.45 + i * 0.05, "", INK, to)
			sound.call("rockets")
			await _pause(0.55)
		"ball", "stone":
			_add(kind, from, 0.45, "", INK, to)
			if kind == "ball":
				_add("smoke", from + (to - from).normalized() * cell * 0.4, 1.0)
			sound.call("cannon" if kind == "ball" else "arrows")
			await _pause(0.45)
			_add("dust", to, 0.6)
			_shake = 0.6


func _lunge(u: Dictionary, at: Vector2i) -> void:
	var dv := (Vector2(at) - Vector2(u["pos"])).normalized()
	_show[u["id"]]["bump"] = dv * 0.45
	if absf(dv.x) > 0.1:
		_show[u["id"]]["face"] = signf(dv.x)


func _wound(v: Dictionary, n: float, col: Color) -> void:
	_show[v["id"]]["hurt"] = 1.0
	_shake = maxf(_shake, 0.35)
	_add("text", center(Vector2(v["pos"])) - Vector2(0, cell * 0.15), 0.9, "-%d" % roundi(n), col)


func _add(k: String, at: Vector2, life: float, text: String = "", col: Color = Color.WHITE, to: Vector2 = Vector2.ZERO) -> void:
	_fx.append({"k": k, "at": at, "to": to, "t": 0.0, "life": life, "text": text, "col": col, "s": randf() * 10.0})


# ───────────── 지형 ─────────────
func _draw_ground() -> void:
	var g := _ground
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	g.draw_rect(Rect2(Vector2.ZERO, size), Color("14100c"))
	var winter: bool = Game.season() == 3
	var autumn: bool = Game.season() == 2
	var grass := Color("cfd3cc") if winter else (Color("a59a5c") if autumn else Color("86985a"))
	for y in Skirmish.H:
		for x in Skirmish.W:
			var p := Vector2i(x, y)
			var t := sk.terrain_at(p)
			var r := Rect2(origin + Vector2(p) * cell, Vector2(cell, cell))
			var base := grass
			var stone := _wall_look()
			match t:
				"court", "keep": base = Color("b8a27c")
				"wall", "gate", "rubble": base = stone["ground"]
				"sea": base = Color("3a6a86")
				"water", "isle": base = Color("35708c")
				"shoal": base = Color("4b8a98")
				"current": base = Color("2b5f80")
				"land": base = grass.darkened(0.1)
				"sand": base = Color("d9c795")
				"ice": base = Color("cfe3ea")
				"slope": base = grass.lerp(Color("8a7350"), 0.35)
				"paddy": base = Color("dfe2dc") if winter else (Color("c9a63f") if autumn else Color("6f9a6a"))
				"street", "house": base = Color("a59a88")
			g.draw_rect(r, base.lightened(rng.randf_range(-0.05, 0.05) * (0.35 if sk is Naval else 1.0)))
			for i in 5:
				var q := r.position + Vector2(rng.randf(), rng.randf()) * cell
				if t in ["sea", "ice", "paddy", "street", "house", "water", "isle", "shoal", "current"]:
					continue
				if base == grass or t == "slope":
					g.draw_line(q, q + Vector2(rng.randf_range(-3, 3), -6), grass.darkened(0.2), 1.5)
				else:
					g.draw_circle(q, 1.5, base.darkened(0.15))
	# 강은 칸을 넘어 이어지게 한 번 더 넓게 칠한다
	for y in Skirmish.H:
		for x in Skirmish.W:
			var t := sk.terrain_at(Vector2i(x, y))
			if t in ["river", "ford"]:
				var r := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
				g.draw_rect(r, Color("44738c"))
				for i in 4:
					var q := r.position + Vector2(rng.randf_range(0.1, 0.7), (i + 0.5) / 4.0) * cell
					g.draw_arc(q, cell * 0.11, PI * 0.1, PI * 0.9, 8, Color("a9cfdc", 0.6), 2.0, true)
				for side_x in [-1, 1]:
					var n := Vector2i(x + side_x, y)
					if sk.inside(n) and not sk.terrain_at(n) in ["river", "ford"]:
						g.draw_rect(Rect2(r.position + Vector2(0.0 if side_x < 0 else cell - 5, 0), Vector2(5, cell)), Color("d6c593"))
				if t == "ford":
					for i in 4:
						g.draw_rect(Rect2(r.position + Vector2(-2, cell * (0.14 + i * 0.2)), Vector2(cell + 4, cell * 0.15)), Color("8a6238"))
						g.draw_rect(Rect2(r.position + Vector2(-2, cell * (0.14 + i * 0.2)), Vector2(cell + 4, cell * 0.15)), Color("4c331b"), false, 1.5)
	for y in Skirmish.H:
		for x in Skirmish.W:
			var p := Vector2i(x, y)
			var o := origin + Vector2(p) * cell
			match sk.terrain_at(p):
				"forest":
					if _pic(g, "troops/forest_" + ("winter" if winter else ("autumn" if autumn else "green")), o, 1.12):
						continue
					for i in 5:
						var q := o + Vector2([0.25, 0.7, 0.48, 0.2, 0.78][i], [0.4, 0.38, 0.62, 0.88, 0.9][i]) * cell
						var leaf: Color = Color("9fb0a4") if winter else ([Color("b5622c"), Color("c48a32")][i % 2] if autumn else Color("3f6b3a"))
						g.draw_line(q, q - Vector2(0, cell * 0.12), Color("4c331b"), 3.0)
						g.draw_circle(q - Vector2(0, cell * 0.22), cell * 0.16, leaf.darkened(0.25))
						g.draw_circle(q - Vector2(cell * 0.03, cell * 0.25), cell * 0.12, leaf)
				"hill":
					if not _pic(g, "scenery/hill_" + ["a", "b"][rng.randi() % 2], o, 1.3):
						_mound(g, o, 0.95, grass.darkened(0.3), grass.darkened(0.12).lerp(Color("9c8a58"), 0.4))
				"mountain":
					if not _pic(g, "scenery/" + ("snow_" + ["a", "b"][rng.randi() % 2] if winter else "peak_" + ["a", "b", "c"][rng.randi() % 3]), o, 1.7):
						_peak(g, o, rng, winter)
				"wall", "rubble", "gate":
					_wall(g, p, o)
				"keep":
					if not _pic(g, "map/castle_" + sk.look(), o, 1.75):
						_hall(g, o)
				"village":
					_pic(g, "map/village", o, 1.05)
				"paddy":
					_paddy(g, o, winter)
				"slope":
					for i in 3:
						var y0 := o.y + cell * (0.2 + i * 0.3)
						g.draw_polyline(PackedVector2Array([Vector2(o.x + cell * 0.1, y0 + 5), Vector2(o.x + cell * 0.45, y0), Vector2(o.x + cell * 0.9, y0 + 7)]), Color(0.2, 0.14, 0.08, 0.28), 2.0, true)
				"sea", "sand", "water", "current":
					_shore(g, p, o)
				"shoal":
					_pic(g, "troops/reef", o, 0.95)
				"isle":
					_pic(g, "troops/islet", o, 1.15)
				"land":
					# 물과 맞닿은 가장자리의 흰 물결
					for dv in Skirmish.DIRS:
						var n: Vector2i = p + dv
						if sk.inside(n) and sk.terrain_at(n) != "land":
							var at := o + (Vector2(0.5, 0.5) + Vector2(dv) * 0.47) * cell
							var along := Vector2(absf(dv.y), absf(dv.x)) * cell * 0.5
							g.draw_line(at - along, at + along, Color("d9c795"), cell * 0.12)
							g.draw_line(at - along + Vector2(dv) * 4.0, at + along + Vector2(dv) * 4.0, Color(1, 1, 1, 0.7), 2.5)
					if rng.randf() < 0.75:
						_pic(g, "troops/forest_" + ("winter" if winter else ("autumn" if autumn else "green")) if rng.randf() < 0.5 else "scenery/hill_a", o, 1.1)
				"ice":
					g.draw_polyline(PackedVector2Array([o + Vector2(0.15, 0.2) * cell, o + Vector2(0.45, 0.5) * cell, o + Vector2(0.35, 0.85) * cell]), Color(1, 1, 1, 0.8), 2.0, true)
					g.draw_line(o + Vector2(0.45, 0.5) * cell, o + Vector2(0.85, 0.4) * cell, Color("9dbecb"), 1.5, true)
				"house":
					if not _pic(g, "troops/house_" + ["brick", "tile"][rng.randi() % 2], o, 1.05):
						_house(g, o, rng)
	for x in Skirmish.W + 1:
		g.draw_line(origin + Vector2(x * cell, 0), origin + Vector2(x * cell, cell * Skirmish.H), Color(0, 0, 0, 0.13), 1.0)
	for y in Skirmish.H + 1:
		g.draw_line(origin + Vector2(0, y * cell), origin + Vector2(cell * Skirmish.W, y * cell), Color(0, 0, 0, 0.13), 1.0)


## 지도에 쓰는 그림을 칸의 아랫변에 맞춰 세운다. w = 칸에 견준 폭. 그림이 없으면 false
func _pic(g: Control, path: String, o: Vector2, w: float) -> bool:
	var t := Art.tex(path)
	if t == null:
		return false
	var sz := Vector2(w, w * t.get_height() / t.get_width()) * cell
	g.draw_texture_rect(t, Rect2(o + Vector2(cell * 0.5 - sz.x / 2.0, cell * 1.02 - sz.y), sz), false)
	return true


func _paddy(g: Control, o: Vector2, winter: bool) -> void:
	var bank := Color("a8a08c") if winter else Color("7a6138")
	g.draw_rect(Rect2(o + Vector2(2, 2), Vector2(cell - 4, cell - 4)), bank, false, 4.0)
	g.draw_line(o + Vector2(0, 0.5) * cell, o + Vector2(1, 0.5) * cell, bank, 3.0)
	for row in 4:
		for c in 5:
			var q := o + Vector2(0.16 + c * 0.17, 0.22 + row * 0.2 + (0.05 if row > 1 else 0.0)) * cell
			g.draw_line(q, q - Vector2(0, cell * (0.04 if winter else 0.09)), bank.lerp(Color("e8d27a"), 0.3), 2.0)


func _shore(g: Control, p: Vector2i, o: Vector2) -> void:
	if sk.terrain_at(p) == "sand":
		var foam := PackedVector2Array()
		for i in 7:
			foam.append(o + Vector2(0.06 + 0.06 * sin(i * 1.7 + p.y), i / 6.0) * cell)
		g.draw_polyline(foam, Color(1, 1, 1, 0.75), 4.0, true)
		return
	for i in 3:
		var q := o + Vector2(0.25 + 0.4 * (i % 2), 0.2 + i * 0.3) * cell
		g.draw_arc(q, cell * 0.12, PI * 0.1, PI * 0.9, 8, Color("a9cfdc", 0.5), 2.0, true)


## 근대 도시의 집: 벽돌집과 기와집
func _house(g: Control, o: Vector2, rng: RandomNumberGenerator) -> void:
	var brick := rng.randf() < 0.5
	var wall := Color("9a4f3a") if brick else Color("d8ccb2")
	g.draw_rect(Rect2(o + Vector2(0.1, 0.38) * cell, Vector2(0.8, 0.54) * cell), wall)
	g.draw_rect(Rect2(o + Vector2(0.1, 0.38) * cell, Vector2(0.8, 0.54) * cell), INK, false, 1.5)
	for i in 3:
		g.draw_rect(Rect2(o + Vector2(0.18 + i * 0.25, 0.52) * cell, Vector2(0.13, 0.2) * cell), Color("3a3f45"))
	var roof := PackedVector2Array([Vector2(0.02, 0.4), Vector2(0.2, 0.12), Vector2(0.8, 0.12), Vector2(0.98, 0.4)])
	for i in roof.size():
		roof[i] = o + roof[i] * cell
	g.draw_colored_polygon(roof, Color("4b5358") if brick else Color("3c4a50"))
	roof.append(roof[0])
	g.draw_polyline(roof, INK, 1.5, true)


## 성벽의 빛깔: 한국은 돌, 중국은 흙과 벽돌, 일본은 돌 위의 흰 벽, 북방은 나무 울타리
func _wall_look() -> Dictionary:
	var l := sk.look()
	if l.begins_with("china") or l.begins_with("manchuria"):
		return {"ground": Color("8a7350"), "face": Color("b0946a"), "line": Color("7d6542"), "top": Color("c9ae82")}
	if l.begins_with("japan"):
		return {"ground": Color("6d6a64"), "face": Color("e6e1d4"), "line": Color("a9a294"), "top": Color("4a545c")}
	if l in ["steppe", "jurchen"]:
		return {"ground": Color("7d6a48"), "face": Color("7a5632"), "line": Color("4c331b"), "top": Color("946b40")}
	return {"ground": Color("8d8069"), "face": Color("a3967d"), "line": Color("6f6450"), "top": Color("c2b596")}


## 언덕: 볕 드는 쪽과 그늘진 쪽이 있는 낮은 둔덕 둘
func _mound(g: Control, o: Vector2, w: float, dark: Color, light: Color) -> void:
	for m in [[0.68, 0.72, 0.6], [0.4, 0.92, 0.9]]:
		var top := PackedVector2Array()
		for i in 17:
			var t := i / 16.0
			top.append(o + Vector2(m[0] + (t - 0.5) * m[2], m[1] - pow(sin(t * PI), 1.5) * 0.5 * w * m[2]) * cell)
		g.draw_colored_polygon(top, light)
		var shade := top.slice(8)
		shade.append(o + Vector2(m[0] + 0.12 * m[2], m[1]) * cell)
		g.draw_colored_polygon(shade, dark)
		g.draw_polyline(top, dark.darkened(0.3), 1.5, true)


func _peak(g: Control, o: Vector2, rng: RandomNumberGenerator, winter: bool) -> void:
	var tip := o + Vector2(0.5 + rng.randf_range(-0.1, 0.1), -0.12) * cell
	var l := o + Vector2(-0.06, 1.0) * cell
	var r := o + Vector2(1.06, 1.0) * cell
	var mid := o + Vector2(0.56, 1.0) * cell
	g.draw_colored_polygon(PackedVector2Array([l, tip, mid]), Color("8c8069"))
	g.draw_colored_polygon(PackedVector2Array([mid, tip, r]), Color("5d5444"))
	var cap := Color("f2f2ee") if winter else Color("a89b80")
	g.draw_colored_polygon(PackedVector2Array([tip, tip.lerp(l, 0.28), tip.lerp(mid, 0.2), tip.lerp(r, 0.28)]), cap)
	g.draw_polyline(PackedVector2Array([l, tip, r]), INK, 1.5, true)


func _wall(g: Control, p: Vector2i, o: Vector2) -> void:
	var t := sk.terrain_at(p)
	if t == "rubble" or (t == "gate" and not sk.gate_closed(p)):
		for i in 7:
			var q := o + Vector2([0.15, 0.4, 0.7, 0.85, 0.3, 0.55, 0.12][i], [0.2, 0.75, 0.3, 0.8, 0.45, 0.12, 0.85][i]) * cell
			g.draw_rect(Rect2(q - Vector2(5, 4), Vector2(12, 9)), Color("6e624e") if t == "rubble" else Color("6b4526"))
			g.draw_rect(Rect2(q - Vector2(5, 4), Vector2(12, 9)), INK, false, 1.0)
		return
	var look := _wall_look()
	g.draw_rect(Rect2(o + Vector2(0.08, 0) * cell, Vector2(0.84, 1.0) * cell), look["face"])
	for row in 4:
		for c in 2:
			g.draw_rect(Rect2(o + Vector2(0.08 + c * 0.42 , row * 0.25) * cell, Vector2(0.42, 0.25) * cell), look["line"], false, 1.0)
		# 왼쪽(바깥)의 성가퀴
		g.draw_rect(Rect2(o + Vector2(0.0, row * 0.25 + 0.03) * cell, Vector2(0.16, 0.16) * cell), look["top"])
		g.draw_rect(Rect2(o + Vector2(0.0, row * 0.25 + 0.03) * cell, Vector2(0.16, 0.16) * cell), INK, false, 1.0)
	if t == "gate":
		g.draw_rect(Rect2(o + Vector2(0.04, 0.1) * cell, Vector2(0.92, 0.8) * cell), Color("7a2b1c"))
		for i in 4:
			g.draw_line(o + Vector2(0.04 + 0.23 * i, 0.1) * cell, o + Vector2(0.04 + 0.23 * i, 0.9) * cell, Color("4a170e"), 2.0)
		g.draw_rect(Rect2(o + Vector2(0.04, 0.1) * cell, Vector2(0.92, 0.8) * cell), Color("d0a04c"), false, 2.0)
		g.draw_circle(o + Vector2(0.5, 0.5) * cell, cell * 0.07, Color("d0a04c"))


## 본성: 기와지붕 전각
func _hall(g: Control, o: Vector2) -> void:
	g.draw_rect(Rect2(o + Vector2(0.02, 0.78) * cell, Vector2(0.96, 0.2) * cell), Color("9a8d78"))
	g.draw_rect(Rect2(o + Vector2(0.14, 0.4) * cell, Vector2(0.72, 0.4) * cell), Color("8f2c1f"))
	for i in 4:
		g.draw_rect(Rect2(o + Vector2(0.16 + i * 0.205, 0.4) * cell, Vector2(0.06, 0.4) * cell), Color("5a1810"))
	var roof := PackedVector2Array([Vector2(-0.08, 0.42), Vector2(0.18, 0.1), Vector2(0.82, 0.1), Vector2(1.08, 0.42), Vector2(0.85, 0.36), Vector2(0.15, 0.36)])
	for i in roof.size():
		roof[i] = o + roof[i] * cell
	g.draw_colored_polygon(roof, Color("3c4a50"))
	roof.append(roof[0])
	g.draw_polyline(roof, Color("d0a04c"), 1.5, true)


# ───────────── 부대와 칸 ─────────────
func _mark(p: Vector2i, fill: Color, line: Color) -> void:
	var r := Rect2(origin + Vector2(p) * cell, Vector2(cell, cell)).grow(-2)
	_front.draw_rect(r, fill)
	_front.draw_rect(r, line, false, 2.0)


func _draw_front() -> void:
	_front.draw_set_transform(Vector2(sin(_t * 67.0), cos(_t * 59.0)) * 5.0 * _shake)
	var glow := 0.8 + 0.2 * sin(_t * 4.0)
	for p in zone_cells:
		_mark(p, Color(0.95, 0.8, 0.35, 0.16), Color(0.95, 0.8, 0.35, 0.45))
	for p in move_cells:
		_mark(p, Color(0.25, 0.55, 1.0, 0.3 * glow), Color(0.6, 0.8, 1.0, 0.6))
	for p in hit_cells:
		_mark(p, Color(1.0, 0.2, 0.12, 0.38 * glow), Color(1.0, 0.6, 0.5, 0.8))
	for p in art_cells:
		_mark(p, Color(0.65, 0.3, 1.0, 0.38 * glow), Color(0.88, 0.7, 1.0, 0.8))
	if sk is Naval and sk.flow != 0:
		_flow()
	if path.size() > 1:
		var pts := PackedVector2Array()
		for p in path:
			pts.append(center(Vector2(p)))
		_front.draw_polyline(pts, Color(1, 1, 1, 0.8), 4.0, true)
	if sk.inside(hover):
		_front.draw_rect(Rect2(origin + Vector2(hover) * cell, Vector2(cell, cell)), Color(1, 1, 1, 0.8), false, 2.0)
	for g in sk.gates:
		if sk.gate_closed(g) and sk.gates[g] < sk.gate_max:
			_bar(origin + Vector2(g) * cell + Vector2(4, cell - 9), cell - 8, sk.gates[g] / sk.gate_max, Color("e0d2b0"))
	var order: Array = sk.units.duplicate()
	order.sort_custom(func(a, b): return _show[a["id"]]["pos"].y < _show[b["id"]]["pos"].y)
	for u in order:
		if _show[u["id"]]["fade"] > 0.0:
			_unit(u)
	for f in _fx:
		_effect(f)
	_sky()
	_front.draw_set_transform(Vector2.ZERO)


## 물살: 흐르는 쪽으로 움직이는 갈매기표
func _flow() -> void:
	for y in Skirmish.H:
		for x in Skirmish.W:
			if sk.terrain_at(Vector2i(x, y)) != "current":
				continue
			var k := fposmod(_t * 0.5 + (y % 3) * 0.33, 1.0)
			var c := origin + Vector2(x + (k if sk.flow > 0 else 1.0 - k), y + 0.5) * cell
			var d: float = cell * 0.12 * sk.flow
			_front.draw_polyline(PackedVector2Array([c + Vector2(-d, -absf(d)), c, c + Vector2(-d, absf(d))]), Color(0.8, 0.95, 1.0, 0.55 * sin(k * PI)), 3.0, true)


## 비, 눈, 안개
func _sky() -> void:
	var area := Vector2(Skirmish.W, Skirmish.H) * cell
	match "rain" if sk is Naval and sk.stormy() else sk.weather:
		"rain":
			_front.draw_rect(Rect2(origin, area), Color(0.12, 0.17, 0.26, 0.22))
			for i in 110:
				var q := Vector2(fposmod(i * 197.3 - _t * 140.0, area.x), fposmod(i * 83.7 + _t * (620.0 + i % 7 * 30.0), area.y))
				_front.draw_line(origin + q, origin + q + Vector2(-4, 16), Color(0.8, 0.88, 1.0, 0.38), 1.3)
		"snow":
			for i in 120:
				var q := Vector2(fposmod(i * 197.3 + sin(_t + i) * 18.0, area.x), fposmod(i * 83.7 + _t * (45.0 + i % 5 * 9.0), area.y))
				_front.draw_circle(origin + q, 1.6 + i % 3 * 0.7, Color(1, 1, 1, 0.8))
		"fog":
			_front.draw_rect(Rect2(origin, area), Color(0.86, 0.88, 0.86, 0.2))
			for i in 7:
				var q := Vector2(fposmod(i * 311.0 + _t * (9.0 + i), area.x + 500.0) - 250.0, area.y * (i + 0.5) / 7.0)
				_front.draw_colored_polygon(_oval(origin + q, Vector2(260, 46)), Color(0.93, 0.94, 0.92, 0.16))


func _bar(at: Vector2, w: float, k: float, col: Color) -> void:
	_front.draw_rect(Rect2(at, Vector2(w, 6)), Color(0.06, 0.04, 0.03, 0.9))
	_front.draw_rect(Rect2(at + Vector2(1, 1), Vector2((w - 2) * clampf(k, 0.0, 1.0), 4)), col)


func _unit(u: Dictionary) -> void:
	var s: Dictionary = _show[u["id"]]
	var c: Vector2 = center(s["pos"] + s["bump"])
	var col: Color = Game.color_of(u["f"])
	var a: float = s["fade"]
	var tired: bool = u["acted"] and u["side"] == sk.side and not sk.done
	if u == chosen:
		_front.draw_arc(c + Vector2(0, cell * 0.28), cell * 0.42, 0, TAU, 32, Color(1, 0.9, 0.5, 0.6 + 0.4 * sin(_t * 6.0)), 3.0, true)
	elif sk.mine(u) and sk.side == sk.me and not u["acted"] and not sk.done:
		_front.draw_arc(c + Vector2(0, cell * 0.28), cell * 0.38, 0, TAU, 32, Color(1, 1, 1, 0.45), 1.5, true)
	# 병력이 줄수록 병사 수가 준다: 대장 하나와 뒤따르는 병사들
	var k: float = s["tr"] / maxf(1.0, u["max"])
	var men := clampi(ceili(k * 4.0), 1, 4)
	var spots := [Vector2(0.0, 0.1), Vector2(-0.27, -0.04), Vector2(0.27, -0.04), Vector2(0.0, -0.18)]
	var art := Art.tex("troops/" + str(u["spec"].get("art", u["spec"]["id"])))
	if art != null:
		_squad(art, c, s, col, a, tired, u["id"])
		men = 0
	for i in range(men - 1, -1, -1):
		var hop := absf(sin(_t * 5.0 + i * 1.3 + u["id"])) * (0.0 if tired else 0.025)
		var q: Vector2 = c + (spots[i] - Vector2(0, hop)) * cell
		_man(q, cell * (0.31 if i == 0 else 0.23), u, i == 0, s["face"], col, a, tired, s["hurt"])
	# 배에 탔으면 뱃전이 발을 가린다
	if u["pos"] == Vector2i(s["pos"].round()) and sk.terrain_at(u["pos"]) == "sea":
		_boat(c, a, s["face"])
	# 깃발
	var pole := c + Vector2(-s["face"] * cell * 0.36, cell * 0.22)
	var top := pole - Vector2(0, cell * (0.78 if u["lead"] else 0.6))
	_front.draw_line(pole, top, Color(INK, a), 2.0, true)
	var wave := sin(_t * 5.0 + u["id"]) * 2.0
	var fw := cell * (0.32 if u["lead"] else 0.25)
	_front.draw_colored_polygon(PackedVector2Array([top, top + Vector2(fw, wave), top + Vector2(fw, cell * 0.22 + wave), top + Vector2(0, cell * 0.22)]), Color(col.darkened(0.35) if tired else col, a))
	_front.draw_string(_font, top + Vector2(fw * 0.5 - cell * 0.085, cell * 0.17 + wave * 0.5), I18n.t(u["spec"]["mark"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(cell * 0.17), Color(1, 1, 1, a))
	if u["lead"]:
		_front.draw_rect(Rect2(top, Vector2(fw, cell * 0.22)), Color("ffd977", a), false, 1.5)
	if u["stun"]:
		for i in 3:
			var an: float = _t * 4.0 + i * TAU / 3.0
			_front.draw_circle(c + Vector2(cos(an) * 0.25, -0.36 + sin(an) * 0.07) * cell, 3.5, Color("f1d5ff"))
	if a >= 1.0:
		_bar(c + Vector2(-cell * 0.42, cell * 0.38), cell * 0.84, k, Color("7fd06b") if k > 0.5 else (Color("e8b64a") if k > 0.25 else Color("e0573a")))
		var txt := str(roundi(s["tr"]))
		var fs := int(cell * 0.18)
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_front.draw_string_outline(_font, c + Vector2(-tw / 2, cell * 0.37), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.85))
		_front.draw_string(_font, c + Vector2(-tw / 2, cell * 0.37), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("fff6e0"))


## 부대 그림 한 장. 오른쪽을 보고 그려져 있어 왼쪽을 볼 때는 뒤집는다. 발밑의 받침이 나라 색이다.
func _squad(art: Texture2D, c: Vector2, s: Dictionary, col: Color, a: float, tired: bool, id: int) -> void:
	_front.draw_colored_polygon(_oval(c + Vector2(0, cell * 0.27), Vector2(0.44, 0.15) * cell), Color(col.darkened(0.35), 0.75 * a))
	_front.draw_colored_polygon(_oval(c + Vector2(0, cell * 0.26), Vector2(0.39, 0.12) * cell), Color(col, 0.75 * a))
	var hop := 0.0 if tired else absf(sin(_t * 3.0 + id)) * 0.025
	var k := cell * 1.04 / maxf(art.get_width(), art.get_height())
	var sz := art.get_size() * k
	var tint := Color(0.62, 0.6, 0.58) if tired else Color.WHITE.lerp(Color(1.0, 0.45, 0.35), s["hurt"])
	_front.draw_set_transform(c + Vector2(0, (0.33 - hop) * cell), 0.0, Vector2(s["face"], 1.0))
	_front.draw_texture_rect(art, Rect2(Vector2(-sz.x / 2.0, -sz.y), sz), false, Color(tint, a))
	_front.draw_set_transform(Vector2.ZERO)


## 뭍에 닿기 전의 군사가 탄 배
func _boat(c: Vector2, a: float, face: float) -> void:
	var ship := Art.tex("troops/boat_" + ("new" if Game.year() >= 1890 else ("mid" if Game.year() >= 1400 else "old")))
	if ship != null:
		# 돛은 군사를 가리므로 아래쪽 선체만 그린다
		var part := Rect2(0, ship.get_height() * 0.6, ship.get_width(), ship.get_height() * 0.4)
		var sz := Vector2(1.15, 1.15 * part.size.y / part.size.x) * cell
		_front.draw_set_transform(c + Vector2(0, cell * 0.44), 0.0, Vector2(face, 1.0))
		_front.draw_texture_rect_region(ship, Rect2(Vector2(-sz.x / 2.0, -sz.y), sz), part, Color(1, 1, 1, a))
		_front.draw_set_transform(Vector2.ZERO)
		return
	var hull := PackedVector2Array([Vector2(-0.5, 0.08), Vector2(0.5, 0.08), Vector2(0.38 if face < 0 else 0.34, 0.36), Vector2(-0.34 if face < 0 else -0.38, 0.36)])
	for i in hull.size():
		hull[i] = c + hull[i] * cell
	_front.draw_colored_polygon(hull, Color(0.42, 0.27, 0.15, a))
	hull.append(hull[0])
	_front.draw_polyline(hull, Color(INK, a), 2.0, true)


## 병사 하나. r = 키의 반쯤, head = 앞에 선 대장
func _man(q: Vector2, r: float, u: Dictionary, head: bool, face: float, col: Color, a: float, tired: bool, hurt: float) -> void:
	var tint := func(c: Color) -> Color:
		var o := c.lerp(Color(0.35, 0.33, 0.3), 0.5) if tired else c
		return Color(o.lerp(Color.WHITE, hurt * 0.7), a)
	var body: Color = tint.call(col)
	var dark: Color = tint.call(col.darkened(0.4))
	var ink := Color(INK, a)
	_front.draw_circle(q + Vector2(0, r * 0.75), r * 0.6, Color(0, 0, 0, 0.18 * a))
	var type: String = u["type"]
	var up := 0.0
	if type == "horse":
		# 말: 몸통, 목, 머리, 다리
		var h: Color = tint.call(Color("7b5232"))
		var hb := q + Vector2(0, r * 0.35)
		for lx in [-0.55, -0.3, 0.3, 0.55]:
			_front.draw_line(hb + Vector2(lx * r, 0), hb + Vector2(lx * r + sin(_t * 8.0 + lx * 9.0) * 1.5, r * 0.55), h.darkened(0.3), maxf(2.0, r * 0.14))
		_front.draw_colored_polygon(_oval(hb, Vector2(r * 0.8, r * 0.35)), h)
		_front.draw_line(hb + Vector2(face * r * 0.6, 0), hb + Vector2(face * r * 0.95, -r * 0.6), h, r * 0.3)
		_front.draw_colored_polygon(_oval(hb + Vector2(face * r * 1.12, -r * 0.62), Vector2(r * 0.28, r * 0.16)), h)
		_front.draw_line(hb - Vector2(face * r * 0.75, 0), hb + Vector2(-face * r * 1.05, r * 0.3), h.darkened(0.4), r * 0.12)
		up = r * 0.45
	var b := q - Vector2(0, up)
	# 갑옷 몸통
	var robe := PackedVector2Array([b + Vector2(-r * 0.34, -r * 0.2), b + Vector2(r * 0.34, -r * 0.2), b + Vector2(r * 0.5, r * 0.65), b + Vector2(-r * 0.5, r * 0.65)])
	_front.draw_colored_polygon(robe, body)
	_front.draw_line(b + Vector2(-r * 0.42, r * 0.2), b + Vector2(r * 0.42, r * 0.2), dark, maxf(2.0, r * 0.13))
	robe.append(robe[0])
	_front.draw_polyline(robe, ink, 1.3, true)
	# 얼굴과 투구
	var f := b + Vector2(face * r * 0.04, -r * 0.5)
	_front.draw_circle(f, r * 0.36, ink)
	_front.draw_circle(f, r * 0.33, tint.call(Color("eac49a")))
	_front.draw_circle(f + Vector2(face * r * 0.14, r * 0.04), maxf(1.0, r * 0.05), ink)
	var hat: Color = tint.call(Color("4a4f57")) if type != "sage" else tint.call(Color("231d1a"))
	var cap := PackedVector2Array()
	for i in 9:
		var an := PI + PI * i / 8.0
		cap.append(f + Vector2(cos(an) * r * 0.4, sin(an) * r * 0.42 - r * 0.04))
	_front.draw_colored_polygon(cap, hat)
	if type == "sage":
		_front.draw_line(f + Vector2(-r * 0.62, -r * 0.08), f + Vector2(r * 0.62, -r * 0.08), hat, maxf(2.0, r * 0.1))
	elif head:
		_front.draw_line(f + Vector2(0, -r * 0.42), f + Vector2(-face * r * 0.18, -r * 0.85), tint.call(Color("d8452e")), maxf(2.0, r * 0.14), true)
	# 무기
	var hand := b + Vector2(face * r * 0.42, r * 0.1)
	match type:
		"bow":
			_front.draw_arc(hand, r * 0.55, -PI / 2 if face > 0 else PI / 2, PI / 2 if face > 0 else PI * 1.5, 12, tint.call(Color("6b4526")), 2.5, true)
			_front.draw_line(hand - Vector2(0, r * 0.55), hand + Vector2(0, r * 0.55), Color(1, 1, 1, 0.6 * a), 1.0)
		"sage":
			_front.draw_colored_polygon(PackedVector2Array([hand, hand + Vector2(face * r * 0.6, -r * 0.4), hand + Vector2(face * r * 0.65, r * 0.12)]), tint.call(Color("f4efe2")))
		_:
			var tip := hand + Vector2(face * r * 0.55, -r * 1.05)
			_front.draw_line(hand + Vector2(-face * r * 0.2, r * 0.45), tip, tint.call(Color("6b4526")), 2.0, true)
			_front.draw_line(tip, tip + Vector2(face * r * 0.12, -r * 0.24), tint.call(Color("e6e9ec")), 3.0, true)
			if type == "foot":
				_front.draw_circle(b + Vector2(-face * r * 0.3, r * 0.15), r * 0.27, dark)
				_front.draw_circle(b + Vector2(-face * r * 0.3, r * 0.15), r * 0.1, tint.call(Color("d0a04c")))


static func _oval(c: Vector2, r: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		out.append(c + Vector2(cos(TAU * i / 16.0) * r.x, sin(TAU * i / 16.0) * r.y))
	return out


func _effect(f: Dictionary) -> void:
	var k: float = f["t"] / f["life"]
	var at: Vector2 = f["at"]
	match f["k"]:
		"text":
			var fs := int(cell * 0.36)
			var w := _font.get_string_size(I18n.t(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var q := at + Vector2(-w / 2, -cell * 0.5 * sqrt(k))
			var al := 1.0 - maxf(0.0, k - 0.6) / 0.4
			_front.draw_string_outline(_font, q, I18n.t(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.9 * al))
			_front.draw_string(_font, q, I18n.t(f["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(f["col"], al))
		"arrow":
			var p: Vector2 = at.lerp(f["to"], k) - Vector2(0, sin(k * PI) * cell * 0.5) + Vector2(sin(f["s"] * 7.0), cos(f["s"] * 5.0)) * cell * 0.15
			var dv: Vector2 = (f["to"] - at).normalized() * cell * 0.25
			_front.draw_line(p, p + dv, INK, 2.5, true)
			_front.draw_circle(p + dv, 2.5, Color.WHITE)
		"fire":
			for i in 14:
				var h := fposmod(f["s"] + i * 0.37 + k * 1.6, 1.0)
				var q := at + Vector2(sin(i * 2.4 + f["s"]) * 0.42, 0.35 - h * 0.95) * cell
				_front.draw_circle(q, cell * 0.19 * (1.0 - h) + 2.0, Color(1.0, 0.75 - h * 0.5, 0.15, (1.0 - k) * 0.85))
		"water":
			for i in 3:
				_front.draw_arc(at, cell * (0.2 + k * 0.7 + i * 0.12), 0, TAU, 28, Color(0.55, 0.8, 0.95, 1.0 - k), 6.0, true)
			for i in 10:
				var an: float = i * TAU / 10.0
				_front.draw_circle(at + Vector2(cos(an) * k * 0.7, sin(an) * k * 0.4 - sin(k * PI) * 0.5) * cell, 4.0, Color(0.8, 0.93, 1.0, 1.0 - k))
		"shot":
			var dv: Vector2 = (f["to"] - at).normalized()
			var off := Vector2(-dv.y, dv.x) * sin(f["s"] * 9.0) * cell * 0.16
			var p: Vector2 = (at + off).lerp(f["to"] + off, minf(1.0, k * 1.8))
			if k < 0.55:
				_front.draw_line(p, p - dv * cell * 0.3, Color(1.0, 0.92, 0.6, 0.9), 2.5, true)
			if k < 0.25:
				_front.draw_circle(at + off + dv * cell * 0.42, cell * 0.1, Color(1.0, 0.85, 0.35))
			_front.draw_circle(at + off + dv * cell * (0.45 + k * 0.2) - Vector2(0, k * cell * 0.2), cell * (0.08 + k * 0.14), Color(0.9, 0.9, 0.88, 0.75 * (1.0 - k)))
		"rocket":
			var p: Vector2 = at.lerp(f["to"], k) - Vector2(0, sin(k * PI) * cell * 0.7) + Vector2(sin(f["s"] * 7.0), cos(f["s"] * 5.0)) * cell * 0.45 * k
			var dv: Vector2 = (f["to"] - at).normalized() * cell * 0.2
			_front.draw_line(p, p + dv, INK, 2.5, true)
			_front.draw_circle(p, 4.0, Color(1.0, 0.7, 0.25))
			_front.draw_circle(p - dv * 0.8, cell * 0.07, Color(0.9, 0.9, 0.88, 0.5 * (1.0 - k)))
		"ball", "stone":
			var p: Vector2 = at.lerp(f["to"], k) - Vector2(0, sin(k * PI) * cell * (0.5 if f["k"] == "ball" else 1.3))
			_front.draw_circle(p, cell * (0.07 if f["k"] == "ball" else 0.11), INK)
			_front.draw_circle(p - Vector2(1.5, 1.5), cell * (0.05 if f["k"] == "ball" else 0.09), Color("55565c") if f["k"] == "ball" else Color("8f8470"))
		"smoke":
			for i in 7:
				_front.draw_circle(at + Vector2(cos(i * 2.4) * (0.1 + k * 0.4), sin(i * 1.9) * 0.2 - k * 0.45) * cell, cell * (0.12 + k * 0.16), Color(0.92, 0.91, 0.88, 0.6 * (1.0 - k)))
		"rocks":
			for i in 6:
				var from: Vector2 = f["to"]
				var q := from.lerp(at, minf(1.0, k * (1.0 + i * 0.06))) + Vector2(sin(i * 2.1) * 0.25, cos(i * 1.7) * 0.2 - absf(sin(k * PI * 3.0)) * 0.18) * cell
				_front.draw_circle(q, cell * (0.08 + i % 3 * 0.02), Color("6e624e"))
				_front.draw_arc(q, cell * (0.08 + i % 3 * 0.02), 0, TAU, 10, INK, 1.2, true)
		"wreck":
			# 가라앉는 배: 기울며 물에 잠긴다
			var t := Art.tex("troops/" + ("wreck_steel" if Game.year() >= 1890 else "wreck"))
			if t != null:
				var sz := Vector2(1.0, float(t.get_height()) / t.get_width()) * cell * 1.05
				var sink := maxf(0.0, k - 0.45) / 0.55
				_front.draw_texture_rect(t, Rect2(at + Vector2(-sz.x / 2.0, cell * 0.45 - sz.y + sink * cell * 0.15), sz), false, Color(1, 1, 1, 1.0 - sink))
		"dust":
			for i in 8:
				var an: float = i * TAU / 8.0 + f["s"]
				_front.draw_circle(at + Vector2(cos(an), sin(an) * 0.6) * cell * 0.5 * k, cell * 0.14 * (1.0 - k) + 2.0, Color(0.8, 0.72, 0.58, 0.7 * (1.0 - k)))
