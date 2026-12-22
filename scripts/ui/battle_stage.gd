class_name BattleStage
extends Control
## 전투 장면 위쪽의 전장 그림. 공성전 그림(assets/art/ui/battle_bg.png)에 화살, 불길, 물, 밤, 눈, 흔들림을 얹는다.

var winter := false
var settle := false         # 싸움이 끝나 화살이 멎는다
var night := 0.0            # 1이면 밤으로 바뀐다
var fire := 0.0
var flood := 0.0
var flash := 0.0
var shake := 0.0
var _dark := 0.0
var _t := 0.0
var _arrows: Array = []     # {a, b, t, v}  그림 위 0~1 좌표
var _snow: Array = []


func _ready() -> void:
	clip_contents = true
	for i in 140:
		_snow.append(Vector3(randf(), randf(), randf_range(0.4, 1.0)))


## 성벽과 들판이 서로 쏘는 화살 n대
func arrows(n: int) -> void:
	for i in n:
		var wall := Vector2(randf_range(0.42, 0.95), randf_range(0.22, 0.34))
		var land := Vector2(randf_range(0.2, 0.85), randf_range(0.66, 0.92))
		var down := randf() < 0.6
		_arrows.append({"a": wall if down else land, "b": land if down else wall, "t": -randf() * 0.5, "v": randf_range(1.1, 1.6)})


func _process(dt: float) -> void:
	_t += dt
	_dark = move_toward(_dark, night, dt * 2.0)
	fire = move_toward(fire, 0.0, dt * 0.45)
	flood = move_toward(flood, 0.0, dt * 0.5)
	flash = move_toward(flash, 0.0, dt * 2.5)
	shake = move_toward(shake, 0.0, dt * 1.6)
	if settle:
		_arrows.clear()
	for a in _arrows:
		a["t"] += dt * a["v"]
	_arrows = _arrows.filter(func(a): return a["t"] < 1.0)
	queue_redraw()


func _draw() -> void:
	var off := Vector2(sin(_t * 61.0), cos(_t * 53.0)) * 7.0 * shake
	var bg := Art.tex("ui/battle_bg.png")
	var full := Rect2(Vector2.ZERO, size)
	var r := full
	if bg != null:
		# 화면을 채우되 조금 크게 그려 천천히 흐르고, 흔들려도 가장자리가 비지 않게 한다
		var k := maxf(size.x / bg.get_width(), size.y / bg.get_height()) * 1.05
		var sz := bg.get_size() * k
		r = Rect2(Vector2((size.x - sz.x) * (0.5 + 0.4 * sin(_t * 0.07)), (size.y - sz.y) * 0.55) + off, sz)
		draw_texture_rect(bg, r, false)
	else:
		draw_rect(full, Color("4a3b30"))
		draw_rect(Rect2(size.x * 0.45, size.y * 0.35, size.x * 0.55, size.y * 0.3), Color("6e6255"))
	if _dark > 0.0:
		draw_rect(full, Color(0.03, 0.05, 0.16, 0.6 * _dark))
	for i in 9:
		# 성벽 위 불길: 평소에도 일렁이고, 화공이면 크게 번진다
		var p := r.position + r.size * Vector2(0.5 + 0.055 * i, 0.3 - 0.012 * i)
		var a := (0.05 + 0.4 * fire) * (0.7 + 0.3 * sin(_t * (5.0 + i) + i * 2.0))
		for q in 5:
			draw_circle(p, (26.0 + 90.0 * fire) * (1.0 - q * 0.18), Color(1.0, 0.42 + q * 0.09, 0.1, a * 0.3))
	for a in _arrows:
		if a["t"] <= 0.0:
			continue
		var p0 := _arc(a, a["t"])
		var p1 := _arc(a, minf(a["t"] + 0.035, 1.0))
		draw_line(r.position + r.size * p0, r.position + r.size * p1, Color(1.0, 0.7, 0.3, 0.95) if fire > 0.1 or _dark > 0.3 else Color(0.09, 0.06, 0.04, 0.9), 2.0, true)
	if flood > 0.0:
		var h := size.y * 0.42 * sin(minf(1.0, (1.0 - flood) * 1.6) * PI / 2.0) * minf(1.0, flood * 3.0)
		for w in 4:
			var pts := PackedVector2Array()
			for i in 41:
				pts.append(Vector2(size.x * i / 40.0, size.y - h * (1.0 - w * 0.2) + sin(i * 0.7 + _t * (6.0 + w) + w) * 9.0))
			pts.append(size)
			pts.append(Vector2(0, size.y))
			draw_colored_polygon(pts, Color(0.25 + w * 0.08, 0.42 + w * 0.07, 0.52 + w * 0.06, 0.4))
	if winter:
		for s in _snow:
			var p := Vector2(fposmod(s.x + sin(_t * 0.6 + s.z * 9.0) * 0.02 - _t * 0.02, 1.0), fposmod(s.y + _t * 0.09 * s.z, 1.0))
			draw_circle(p * size, 2.4 * s.z, Color(1, 1, 1, 0.75 * s.z))
	if flash > 0.0:
		draw_rect(full, Color(1.0, 0.95, 0.8, 0.7 * flash))
	# 아래 글자가 읽히도록 어둡게 스민다
	for i in 24:
		draw_rect(Rect2(0, size.y - 96 + i * 4, size.x, 4), Color(0.05, 0.04, 0.03, i / 24.0 * 0.9))


static func _arc(a: Dictionary, t: float) -> Vector2:
	var p: Vector2 = a["a"].lerp(a["b"], t)
	p.y -= sin(t * PI) * 0.16
	return p
