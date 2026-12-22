class_name BattleField
extends Control
## 전투 장면 가운데의 전황도: 한지 위에 두 군대의 부대, 강·고개, 성벽을 먹으로 그린다.
## at/dt/def는 화면에 보이는 값이고 want_* 쪽으로 천천히 따라간다.

const INK := Color("2a1d12")
const BLOCKS := 24          # 한쪽이 그리는 부대 수의 상한

var d: Defence
var at := 0.0
var dt := 0.0
var def := 0.0
var want_at := 0.0
var want_dt := 0.0
var want_def := 0.0
var sally := false          # 우리 군사가 성 밖으로 나가 싸운다
var volley := 0.0           # 싸우는 중이면 1 (부대가 들썩인다)
var _unit := 500.0          # 부대 하나의 병력
var _out := 0.0
var _near := 0.0            # 적이 성벽에 다가온 정도 0~1
var _t := 0.0


func _init(battle: Defence) -> void:
	d = battle
	at = d.A["tr"]
	dt = d.D["tr"]
	def = d.D["def"]
	want_at = at
	want_dt = dt
	want_def = def
	_unit = maxf(250.0, ceilf(maxf(at, dt) / BLOCKS / 250.0) * 250.0)
	clip_contents = true


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 - exp(-delta * 5.0)
	at = lerpf(at, want_at, k)
	dt = lerpf(dt, want_dt, k)
	def = lerpf(def, want_def, k)
	_out = move_toward(_out, 1.0 if sally else 0.0, delta * 1.5)
	var goal := 0.0 if d.st.is_empty() else (0.55 if d.phase == 0 and not d.done else 1.0)
	if not d.st.is_empty() and d.done and not d.st["win"]:
		goal = 0.1
	_near = move_toward(_near, goal, delta * 0.45)
	queue_redraw()


func _draw() -> void:
	var paper := Art.tex("ui/paper_tile.png")
	if paper != null:
		draw_texture_rect(paper, Rect2(Vector2.ZERO, size), true)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("d9c49a"))
	var font := get_theme_default_font()
	var w := size.x
	var h := size.y
	var ter: Dictionary = d.D.get("terrain", {})
	var pass_name: String = str(ter.get("pass", ""))
	var river: String = str(ter.get("river", ""))
	var tx := w * 0.4
	if pass_name != "":
		_mountains(tx - (w * 0.06 if river != "" else 0.0), h)
		_text(font, pass_name, Vector2(tx - (w * 0.06 if river != "" else 0.0), h - 10), INK)
	if river != "":
		var rx := tx + (w * 0.07 if pass_name != "" else 0.0)
		_river(rx, h)
		_text(font, river, Vector2(rx, h - 10), Color("1f4257"))
	_wall(w * 0.76, h)
	_text(font, d.tgt["name"], Vector2(w * 0.88, h - 10), INK)
	_text(font, d.src["name"] + " 쪽", Vector2(w * 0.07, h - 10), INK)
	_army(at, Vector2(lerpf(w * 0.17, w * 0.66, _near), h * 0.5), -1.0, Game.color_of(d.src["f"]))
	_army(dt, Vector2(lerpf(w * 0.8, w * 0.7, _out), h * 0.5), 1.0, Game.color_of(d.tgt["f"]))
	_text(font, "깃발 하나 = 약 %d명" % int(_unit), Vector2(w * 0.5, 20), Color(INK, 0.7))
	draw_rect(Rect2(Vector2.ZERO, size), Color("6e5634"), false, 2.0)


## front = 맨 앞줄의 자리, dir = 뒤로 늘어서는 쪽 (-1 왼쪽, 1 오른쪽)
func _army(n: float, front: Vector2, dir: float, col: Color) -> void:
	var cnt := ceili(n / _unit) if n >= 1.0 else 0
	var rows := 4
	var gap := Vector2(30, minf(44.0, (size.y - 64.0) / rows))
	for i in cnt:
		var c := i / rows
		var r := i % rows
		var jig := Vector2(sin(_t * 9.0 + i * 1.7) * 3.0, cos(_t * 7.0 + i) * 1.5) * volley
		var p := front + Vector2(dir * (c + 0.5) * gap.x, (r - (rows - 1) / 2.0) * gap.y) + jig
		var last := 1.0 if i < cnt - 1 else clampf(n / _unit - i + 0.25, 0.25, 1.0)
		# 창을 든 부대 하나: 몸통, 창, 깃발
		draw_rect(Rect2(p + Vector2(-10, -4), Vector2(20, 13)), Color(col.darkened(0.15), last))
		draw_rect(Rect2(p + Vector2(-10, -4), Vector2(20, 13)), Color(INK, last), false, 1.5)
		for s in 4:
			draw_line(p + Vector2(-7 + s * 5, -4), p + Vector2(-7 + s * 5 - dir * 3, -13), Color(INK, last), 1.2, true)
		var top := p + Vector2(dir * 8, -21)
		draw_line(p + Vector2(dir * 8, 6), top, Color(INK, last), 1.5, true)
		var fl := sin(_t * 5.0 + i) * 2.0
		draw_colored_polygon(PackedVector2Array([top, top + Vector2(dir * 13, 3 + fl), top + Vector2(0, 9)]), Color(col, last))


func _mountains(x: float, h: float) -> void:
	for i in 5:
		var b := Vector2(x + [-26, 22, -8, 30, -30][i], h * [0.3, 0.36, 0.56, 0.74, 0.8][i])
		var s: float = [30, 26, 36, 28, 26][i]
		draw_colored_polygon(PackedVector2Array([b + Vector2(-s, 0), b + Vector2(-s * 0.1, -s * 1.15), b + Vector2(s, 0)]), Color("8b7a58", 0.85))
		draw_polyline(PackedVector2Array([b + Vector2(-s, 0), b + Vector2(-s * 0.1, -s * 1.15), b + Vector2(s, 0)]), INK, 2.0, true)
		draw_line(b + Vector2(-s * 0.1, -s * 1.15), b + Vector2(s * 0.15, -s * 0.35), Color(INK, 0.6), 1.5, true)


func _river(x: float, h: float) -> void:
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	for i in 21:
		var y := h * i / 20.0
		var c := x + sin(i * 0.45) * 12.0
		l.append(Vector2(c - 19, y))
		r.append(Vector2(c + 19, y))
	var poly := l.duplicate()
	var back := r.duplicate()
	back.reverse()
	poly.append_array(back)
	draw_colored_polygon(poly, Color("5f8ea3", 0.8))
	draw_polyline(l, Color("1f4257"), 2.0, true)
	draw_polyline(r, Color("1f4257"), 2.0, true)
	for i in 7:
		var y := fposmod(h * i / 7.0 + _t * 14.0, h)
		var c := x + sin(y / h * 9.0) * 12.0
		draw_arc(Vector2(c, y), 7.0, PI * 0.15, PI * 0.85, 8, Color("dbe9ee", 0.8), 1.5, true)


## 성벽: 남은 성벽만큼 두껍고, 성문이 가운데에 있다
func _wall(x: float, h: float) -> void:
	var keep := clampf(def / maxf(1.0, d.D["def"]), 0.0, 1.0)
	var t := 9.0 + 13.0 * clampf(def / 999.0, 0.0, 1.0)
	var n := int(h / 22.0)
	for i in n:
		var y := i * h / n
		if absf(y + 11.0 - h * 0.5) < 20.0:
			continue
		var broken := float(i * 7 % n) / n > 0.35 + keep * 0.65
		var c := Color("9a8d78") if not broken else Color("6b5a45", 0.6)
		draw_rect(Rect2(x - t / 2, y, t, h / n - 2), c)
		draw_rect(Rect2(x - t / 2, y, t, h / n - 2), INK, false, 1.5)
	draw_rect(Rect2(x - 5, h * 0.5 - 18, 10, 36), Color("8f2c1f", 1.0 - _out * 0.8))
	draw_rect(Rect2(x - 5, h * 0.5 - 18, 10, 36), INK, false, 2.0)


func _text(font: Font, s: String, at_: Vector2, col: Color) -> void:
	var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string_outline(font, at_ - Vector2(tw / 2, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color("e6d5b0", 0.9))
	draw_string(font, at_ - Vector2(tw / 2, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
