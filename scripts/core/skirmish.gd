class_name Skirmish
extends RefCounted
## 칸 위에서 부대를 움직여 싸우는 공성전. 플레이어가 끼어 직접 지휘하는 싸움만 이것을 쓰고,
## 나머지(컴퓨터끼리, 자동 처리)는 Battle.fight로 바로 판정한다. 화면은 scripts/ui/skirmish_scene.gd, 설명은 docs/skirmish.md.
##
## 한 차례 = 공격 측이 모두 움직이고 수비 측이 모두 움직인다. 부대마다 옮긴 뒤 한 가지 행동을 한다.
## 화면이 연출할 수 있도록 행동은 모두 일어난 일의 목록(events)을 돌려준다.

const W := 18
const H := 12
const TURNS := 15            # 이만큼 버티면 수비 측이 이긴다
const WALL_X := 12
const GATES := [3, 8]
const FORT_GATES := [6]       # 산성은 성문이 하나다
const KEEP := Vector2i(16, 6)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const MAX_UNITS := 6
const BLOCK := 99

## 지형: 걸음 값(보병 계열, 기병), 수비 보정
const TERRAIN := {
	"plain": {"name": "들", "foot": 1, "horse": 1, "def": 1.0},
	"court": {"name": "성안", "foot": 1, "horse": 1, "def": 1.0},
	"forest": {"name": "숲", "foot": 2, "horse": 3, "def": 1.2},
	"hill": {"name": "언덕", "foot": 2, "horse": 3, "def": 1.3},
	"mountain": {"name": "산", "foot": BLOCK, "horse": BLOCK, "def": 1.0},
	"river": {"name": "강", "foot": 3, "horse": 4, "def": 0.75},
	"ford": {"name": "나루", "foot": 1, "horse": 1, "def": 0.9},
	"wall": {"name": "성벽", "foot": 1, "horse": 2, "def": 1.5},
	"gate": {"name": "성문", "foot": 1, "horse": 1, "def": 1.2},
	"rubble": {"name": "무너진 성벽", "foot": 2, "horse": 3, "def": 1.0},
	"keep": {"name": "본성", "foot": 1, "horse": 1, "def": 1.35},
	"paddy": {"name": "논밭", "foot": 2, "horse": 3, "def": 0.9},
	"village": {"name": "마을", "foot": 1, "horse": 2, "def": 1.15},
	"slope": {"name": "비탈", "foot": 2, "horse": 3, "def": 0.9},
	"sea": {"name": "바다", "foot": 2, "horse": 2, "def": 0.8},
	"sand": {"name": "모래톱", "foot": 1, "horse": 2, "def": 0.9},
	"ice": {"name": "언 강", "foot": 1, "horse": 2, "def": 0.85},
	"house": {"name": "건물", "foot": 3, "horse": 4, "def": 1.7},
	"street": {"name": "거리", "foot": 1, "horse": 1, "def": 0.8},
	# 해전 (naval.gd)
	"water": {"name": "바다", "foot": 1, "horse": 1, "def": 1.0},
	"shoal": {"name": "암초", "foot": 2, "horse": 2, "def": 0.8},
	"current": {"name": "물살", "foot": 1, "horse": 1, "def": 1.0},
	"isle": {"name": "섬", "foot": BLOCK, "horse": BLOCK, "def": 1.0},
	"land": {"name": "뭍", "foot": BLOCK, "horse": BLOCK, "def": 1.0},
}
## 책략: 지력으로 쓴다. ally = 우리 부대에 쓴다
const ARTS := {
	"fire": {"name": "화계", "cost": 4, "int": 50, "range": 3, "desc": "불을 질러 적을 태운다. 숲에 있는 적에게 더 크다. 물 위의 적에게는 쓸 수 없다."},
	"water": {"name": "수계", "cost": 5, "int": 60, "range": 3, "desc": "강물을 터뜨린다. 강이나 강 옆에 있는 적에게만 쓸 수 있고 화계보다 세다."},
	"confuse": {"name": "교란", "cost": 6, "int": 65, "range": 3, "desc": "거짓 소문으로 적을 흔든다. 먹히면 다음 차례에 움직이지 못하고 반격도 못 한다."},
	"rocks": {"name": "돌 굴리기", "cost": 3, "int": 0, "range": 2, "desc": "높은 곳에서 돌과 통나무를 굴린다. 고갯길이나 산성에서, 언덕이나 성벽 위에 선 부대만 아래의 적에게 쓸 수 있다."},
	"rally": {"name": "격려", "cost": 4, "int": 40, "range": 3, "ally": true, "desc": "흩어진 군사를 다시 모은다. 잃은 병력의 40%까지만 돌아온다."},
	"lure": {"name": "유인", "cost": 4, "int": 60, "range": 6, "sea": true, "desc": "거짓으로 물러나 적의 배를 두 칸 끌어낸다. 끌려 나온 배는 이번 차례에 피해를 25% 더 입는다."},
}
const HIT := 0.18            # 한 번 칠 때 병력에 견준 피해
const COUNTER := 0.5         # 반격은 이만큼
const SHELTER := 1500.0      # 성벽이 이만큼이면 두 배
const GATE_HP := 4.0         # 성문의 단단함 = 성벽 × 이 값
const DEAD := 0.6            # 잃은 병력 가운데 다시 모을 수 없는 몫
const DUEL_WAR := 65
const RELIEF_SHARE := 0.25   # 이웃 성 병력 가운데 구원군으로 오는 몫
const RELIEF_TURNS := 3
const RETREAT_SAVE := 0.85   # 성을 버릴 때 데리고 나오는 병력
const HIGH := ["hill", "wall"]      # 활이 한 칸 더 나가고 돌을 굴릴 수 있는 곳
const LOW := ["plain", "paddy", "slope", "river", "ford", "ice", "sand", "gate"]
const LANDING := 0.75        # 배에서 막 내린 군사가 치는 힘
const LANDING_TURNS := 2
const FORT_FOOD := 10        # 산성은 이 차례부터 군량이 떨어져
const FORT_HUNGER := 0.04    # 차례마다 이만큼 흩어진다
const PAIR := 1.15           # 별무반의 보병과 기병이 나란히 설 때
const ROUT_KEEP := 0.3       # 공격군이 처음의 이 아래로 줄면 물러난다

var game
var A: Dictionary
var D: Dictionary
var src: Dictionary
var tgt: Dictionary
var me := "d"                # 플레이어가 있는 쪽: "a" | "d"
var role := "command"        # command | governor | officer (officer는 주인공 부대만 움직인다)
var grid: Array = []         # grid[y][x] = 지형 이름
var gates: Dictionary = {}   # Vector2i → 남은 단단함
var gate_max := 1.0
var field: Dictionary = {}   # 전장: Game.battlefield()가 돌려준 것
var weather := "clear"       # data/battle.json의 weather
var units: Array = []
var turn := 1
var turns := TURNS           # 이 싸움의 차례 수
var side := "a"              # 지금 움직이는 쪽
var done := false
var win := false             # 공격 측이 이겼는가
var reason := ""
var opening: Array = []      # 싸움이 열릴 때의 이야기 (전술, 지형)
var log_lines: Array = []
var duel: Variant = null
var killed: Array = []
var relief: Dictionary = {}  # 오고 있는 구원군 {from, tr, at(차례)}
var relief_total := 0
var relief_used := false
var retreated := ""
var fled_share := 0.0        # 물러날 때 빠져나간 병력이 처음 병력에서 차지하는 몫
var _st: Dictionary
var _start := {"a": 0.0, "d": 0.0}
var _rng := RandomNumberGenerator.new()   # 지형 모양만 정한다: 같은 길이면 늘 같은 전장


func _init(g, a: Dictionary, d: Dictionary, s: Dictionary, t: Dictionary, my_side: String, r: String) -> void:
	game = g
	A = a
	D = d
	src = s
	tgt = t
	me = my_side
	role = r
	field = D.get("terrain", {})
	weather = str(D.get("weather", "clear"))
	_st = _open()
	opening = _st["rounds"].map(func(x): return x["text"])
	if weather != "clear":
		opening.append("날씨: %s. %s." % [weather_def()["name"], weather_def()["desc"]])
	log_lines = opening.duplicate()
	_build_map()
	_build_units("a", _st["at"], A, src, A.get("tactic", "front"))
	_build_units("d", _st["dt"], D, tgt, "")
	_start = {"a": float(A["tr"]), "d": float(D["tr"])}


func _open() -> Dictionary:
	return Battle.open(game, A, D)


# ───────────── 전장 ─────────────
func _build_map() -> void:
	_rng.seed = hash(src["id"] + ">" + tgt["id"])
	var ter: Dictionary = field
	var ice: bool = str(ter.get("frozen", "")) != ""
	var river: bool = str(ter.get("river", "")) != "" or ice
	var pass_: bool = str(ter.get("pass", "")) != ""
	for y in H:
		var row: Array = []
		for x in W:
			row.append("plain" if x < WALL_X else ("wall" if x == WALL_X else "court"))
		grid.append(row)
	# 숲과 언덕을 흩뿌린다
	for i in 9:
		var c := Vector2i(_rng.randi_range(3, WALL_X - 2), _rng.randi_range(0, H - 1))
		var kind := "forest" if _rng.randf() < 0.65 else "hill"
		for k in _rng.randi_range(1, 4):
			if inside(c) and c.x > 2 and c.x < WALL_X - 1:
				grid[c.y][c.x] = kind
			c += DIRS[_rng.randi_range(0, 3)]
	var soft := ["plain", "forest", "hill"]      # 다른 것을 덮어 그려도 되는 땅
	_scatter(ter, ice or pass_)
	if pass_:
		var px := 4
		var gaps := [_rng.randi_range(1, 4), _rng.randi_range(7, 10)]
		for y in H:
			for x in [px, px + 1]:
				grid[y][x] = "plain" if y in gaps else ("mountain" if _rng.randf() < 0.85 or x == px else "hill")
		for y in gaps:      # 길목을 굽어보는 언덕
			grid[y - 1 if y > 5 else y + 1][px + 2] = "hill"
	if river:
		var rx := 8 if pass_ else 6
		var fords := [_rng.randi_range(1, 4), _rng.randi_range(7, 10)]
		var bend := 0
		for y in H:
			if y > 0 and not (y in fords) and _rng.randf() < 0.3 and not (y - 1 in fords):
				var nb := clampi(bend + _rng.randi_range(-1, 1), 0, 1)
				if nb != bend:
					grid[y][rx + bend] = "ice" if ice else "river"      # 꺾이는 곳도 이어지게
				bend = nb
			grid[y][rx + bend] = "ice" if ice else ("ford" if y in fords else "river")
	if ter.get("sea", false):
		for y in H:
			for x in 3:
				grid[y][x] = "sea" if x < 2 else "sand"
	if site() == "town":
		_build_town()
		return
	if site() == "fort":
		for y in H:
			for x in range(WALL_X - 3, WALL_X):
				if y in [0, 1, H - 2, H - 1] and x > WALL_X - 3:
					grid[y][x] = "mountain"
				elif grid[y][x] in soft + ["paddy", "village"]:
					grid[y][x] = "slope"
	# 성: 성벽이 약하면 무너진 곳이 있다
	for y in gate_rows():
		grid[y][WALL_X] = "gate"
		grid[y][WALL_X - 1] = "slope" if site() == "fort" else "plain"
	var holes := 2 if _st["def"] < 150 else (1 if _st["def"] < 320 else 0)
	for i in holes:
		grid[[5, 10][i]][WALL_X] = "rubble"
	grid[KEEP.y][KEEP.x] = "keep"
	gate_max = maxf(1.0, _st["def"] * GATE_HP)
	for y in gate_rows():
		gates[Vector2i(WALL_X, y)] = gate_max if _st["walls"] else 0.0      # 유인에 넘어가면 성문이 열린 채로 시작한다


## 들판의 논과 마을. 농사짓는 땅에만 있다.
func _scatter(ter: Dictionary, cramped: bool) -> void:
	if ter.get("sea", false) or not look().get_slice("_", 0) in ["korea", "joseon", "china", "japan"]:
		return
	for i in 1 if cramped else 3:
		var c := Vector2i(_rng.randi_range(3, WALL_X - 4), _rng.randi_range(0, H - 2))
		for dy in 2:
			for dx in 2:
				if grid[c.y + dy][c.x + dx] == "plain":
					grid[c.y + dy][c.x + dx] = "paddy"
	for i in 1 if cramped else 2:
		var c := Vector2i(_rng.randi_range(4, WALL_X - 3), _rng.randi_range(0, H - 1))
		if grid[c.y][c.x] == "plain":
			grid[c.y][c.x] = "village"


## 시가: 성벽 대신 건물 사이로 골목이 난다. 큰길 둘(성문 자리)이 본성까지 이어진다.
func _build_town() -> void:
	for y in H:
		for x in range(WALL_X, W):
			var road: bool = y in GATES or y == KEEP.y or x == WALL_X + 2 or x == W - 1
			grid[y][x] = "street" if road or (x > WALL_X + 2 and _rng.randf() < 0.2) else "house"
	grid[KEEP.y][KEEP.x] = "keep"


func site() -> String:
	return str(field.get("site", ""))


## 성의 생김새 (map.json 도시의 look)
func look() -> String:
	return str(field.get("look", "korea"))


func gate_rows() -> Array:
	return [] if site() == "town" else (FORT_GATES if site() == "fort" else GATES)


func weather_def() -> Dictionary:
	return game.weather_def(weather)


func inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < W and p.y < H


func terrain_at(p: Vector2i) -> String:
	return grid[p.y][p.x]


func gate_closed(p: Vector2i) -> bool:
	return gates.get(p, 0.0) > 0.0


# ───────────── 부대 ─────────────
func _build_units(sd: String, troops: float, info: Dictionary, city: Dictionary, tactic: String) -> void:
	var f: String = city["f"]
	var gids: Array = []
	if info["g"] != "":
		gids.append(info["g"])
	var others: Array = game.gens_in(city["id"], f).filter(func(g): return g["id"] != info["g"])
	others.sort_custom(func(x, y): return x["s"][0] + x["s"][1] + x["s"][2] > y["s"][0] + y["s"][1] + y["s"][2])
	# 주인공이 성안에 있으면 반드시 부대를 맡는다
	if role == "officer" and sd == me and game.hero != info["g"]:
		gids.append(game.hero)
	for g in others:
		if not g["id"] in gids:
			gids.append(g["id"])
	var n := clampi(ceili(troops / 2500.0), 3, MAX_UNITS)
	gids = gids.slice(0, n)
	var weight := 0.0
	for i in n:
		weight += _share(i)
	var kinds := Troops.roster(game, f)
	var spare := ["foot", "bow", "foot", "horse", "bow", "foot"]
	if n >= 4 and kinds.has("siege"):
		spare[n - 1] = "siege"
	var used := {}
	for i in n:
		var gid: String = gids[i] if i < gids.size() else ""
		var s: Array = Battle.stats_of(game, gid) if gid != "" else [50, 50, 40, 40, 40]
		var type: String = spare[i]
		if gid != "":
			type = _type_for(s, i)
			if type == "sage" and units.filter(func(u): return u["side"] == sd and u["type"] == "sage").size() >= 2:
				type = "foot" if i % 2 == 0 else "bow"
		# 화포와 투석기는 맨 뒤의 장수가 맡는다
		if spare[i] == "siege" and type != "sage":
			type = "siege"
		var kind: String = kinds[type][used.get(type, 0) % kinds[type].size()]
		used[type] = used.get(type, 0) + 1
		var tr := troops * _share(i) / weight
		units.append({"id": units.size(), "side": sd, "gid": gid, "name": game.people[gid]["name"] if gid != "" else "", "type": type, "spec": {},
			"s": s, "tr": tr, "max": tr, "cap": tr, "train": float(info["train"]), "f": f, "pos": Vector2i.ZERO, "moved": false, "acted": false, "lead": i == 0,
			"mp": int(s[2] / 8) + (6 if type == "sage" else 0), "stun": false, "dueled": false, "routs": 0, "home": Vector2i.ZERO, "fired": -9})
		units[-1]["mp_max"] = units[-1]["mp"]
		set_kind(units[-1], kind)
	var spots := start_spots(sd, tactic)
	var mine: Array = units.filter(func(u): return u["side"] == sd)
	for i in mine.size():
		mine[i]["pos"] = spots[i]
		mine[i]["home"] = spots[i]


## 부대의 병종을 정한다. 이름 없는 부대는 이름도 따라 바뀐다.
func set_kind(u: Dictionary, kind: String) -> void:
	u["spec"] = Troops.spec(game, kind)
	u["type"] = u["spec"]["role"]
	if u["gid"] == "":
		u["name"] = u["spec"]["name"]


## 배치할 때 고를 수 있는 병종. 책사는 지력 60부터, 포는 한쪽에 둘까지
func kinds_for(u: Dictionary) -> Array:
	var out: Array = []
	var guns: int = units.filter(func(o): return o["side"] == u["side"] and o != u and o["type"] == "siege").size()
	var r := Troops.roster(game, u["f"])
	for role_id in Troops.ROLES:
		if role_id == "sage" and u["s"][2] < 60 or role_id == "siege" and guns >= 2:
			continue
		out.append_array(r.get(role_id, []))
	return out


static func _share(i: int) -> float:
	return 1.4 if i == 0 else 1.0


static func _type_for(s: Array, i: int) -> String:
	if s[2] >= 72 and s[2] > s[1] + 18:
		return "sage"
	if s[1] >= 72:
		return "horse"
	return "foot" if i % 2 == 0 else "bow"


## 처음 서는 자리 (앞에서부터 대장). 공격 측은 전술이 먹혔으면 강이나 고개를 이미 넘어와 있다.
func start_spots(sd: String, tactic: String = "") -> Array:
	var out: Array = []
	if sd == "d":
		out = [KEEP, Vector2i(13, 3), Vector2i(13, 8), Vector2i(12, 5), Vector2i(12, 6), Vector2i(14, 6)]
		if site() == "town":      # 큰길을 낀 건물에 들어가 기다린다
			out = [KEEP, Vector2i(12, 4), Vector2i(12, 7), Vector2i(15, 5), Vector2i(15, 7), Vector2i(12, 5)]
	else:
		var x := 0
		if _st["tactic_ok"] and tactic in ["night_cross", "ambush"]:
			x = 9 if str(D["terrain"].get("river", "")) != "" and str(D["terrain"].get("pass", "")) != "" else 7
			x -= 1 if tactic == "ambush" and str(D["terrain"].get("river", "")) != "" else 0
		for p in [Vector2i(0, 6), Vector2i(1, 3), Vector2i(1, 8), Vector2i(1, 5), Vector2i(1, 6), Vector2i(0, 8)]:
			out.append(_near_free(p + Vector2i(x, 0), out))
	return out


func _near_free(p: Vector2i, taken: Array) -> Vector2i:
	for r in 6:
		for y in H:
			for x in range(maxi(0, p.x - r), mini(WALL_X, p.x + r + 1)):
				var q := Vector2i(x, y)
				if dist(p, q) == r and not q in taken and terrain_at(q) in ["plain", "forest", "hill", "paddy", "village", "sea", "sand"]:
					return q
	return p


## 싸움 전에 플레이어가 부대를 세울 수 있는 칸
func deploy_zone() -> Array:
	var out: Array = []
	for y in H:
		for x in W:
			var p := Vector2i(x, y)
			var ok: bool = (x >= WALL_X - 2 and x <= WALL_X + 3) or p == KEEP or (field.get("sea", false) and x in [3, 4]) if me == "d" else x <= 2
			if ok and not terrain_at(p) in ["mountain", "river", "ice"]:
				out.append(p)
	return out


func alive(sd: String = "") -> Array:
	return units.filter(func(u): return u["tr"] > 0.0 and (sd == "" or u["side"] == sd))


func unit_at(p: Vector2i) -> Variant:
	for u in units:
		if u["tr"] > 0.0 and u["pos"] == p:
			return u
	return null


func leader(sd: String) -> Variant:
	for u in units:
		if u["side"] == sd and u["lead"]:
			return u
	return null


func troops(sd: String) -> float:
	var n := 0.0
	for u in alive(sd):
		n += u["tr"]
	return n


## 플레이어가 이 부대를 움직일 수 있는가
func mine(u: Dictionary) -> bool:
	return u["side"] == me and (role != "officer" or (u["gid"] != "" and u["gid"] == game.hero))


func ready_units() -> Array:
	return alive(side).filter(func(u): return mine(u) and not u["acted"])


static func dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# ───────────── 이동 ─────────────
func step_cost(u: Dictionary, p: Vector2i) -> int:
	var t := terrain_at(p)
	if u["side"] == "a" and (t == "wall" or gate_closed(p)):
		return BLOCK
	if u["side"] == "d" and t == "sea":
		return BLOCK
	var c: int = TERRAIN[t]["horse" if u["type"] == "horse" else "foot"]
	return c + (int(u["spec"].get("rough", 0)) if c > 1 and c < BLOCK else 0)


## 멀리 쏠 수 있는가: 조총과 회선포는 움직인 차례에, 화차는 쏜 다음 차례에 못 쏜다
func can_shoot(u: Dictionary, p: Vector2i) -> bool:
	return not (u["spec"].get("steady", false) and p != u["home"] or u["spec"].get("reload", false) and turn - u["fired"] <= 1)


## p에서 at을 칠 수 있는가 (포는 붙은 적을 치지 못한다)
func can_hit(u: Dictionary, p: Vector2i, at: Vector2i) -> bool:
	var d := dist(p, at)
	return d >= int(u["spec"].get("min", 1)) and d <= range_of(u, p)


## 이 자리에서 치는 거리. 활은 언덕과 성벽 위에서 한 칸 더 나가고 안개 속에서는 한 칸 준다.
func range_of(u: Dictionary, p: Vector2i) -> int:
	var r: int = u["spec"]["range"]
	if r < 2:
		return r
	if not can_shoot(u, p):
		return 1
	return maxi(1, r + (1 if terrain_at(p) in HIGH else 0) + int(weather_def().get("sight", 0)))


## 지나갈 수 있는 칸 → 바로 앞 칸 (길 되짚기용). 우리 부대가 선 칸도 들어가므로 멈출 칸은 stops()로 고른다.
func reach(u: Dictionary) -> Dictionary:
	var busy := {}
	for o in alive():
		busy[o["pos"]] = o["side"]
	var cost := {u["pos"]: 0}
	var from := {u["pos"]: u["pos"]}
	var open: Array = [u["pos"]]
	var limit: int = u["spec"]["move"] + int(weather_def().get("move", 0))
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if cost[open[i]] < cost[open[bi]]:
				bi = i
		var p: Vector2i = open.pop_at(bi)
		for dv in DIRS:
			var q: Vector2i = p + dv
			if not inside(q) or (busy.has(q) and busy[q] != u["side"]):
				continue
			var c: int = cost[p] + step_cost(u, q)
			if c <= limit and c < cost.get(q, BLOCK):
				cost[q] = c
				from[q] = p
				if not q in open:
					open.append(q)
	return from


## 멈출 수 있는 칸
func stops(u: Dictionary, from: Dictionary) -> Array:
	return from.keys().filter(func(p): return p == u["pos"] or unit_at(p) == null)


func path_to(from: Dictionary, p: Vector2i) -> Array:
	var out: Array = [p]
	while from[p] != p:
		p = from[p]
		out.push_front(p)
	return out


func move(u: Dictionary, p: Vector2i) -> void:
	u["pos"] = p
	u["moved"] = true


# ───────────── 치기 ─────────────
## p에 섰을 때 칠 수 있는 적 부대들
func targets(u: Dictionary, p: Vector2i) -> Array:
	return alive().filter(func(o): return o["side"] != u["side"] and can_hit(u, p, o["pos"]))


## p에 섰을 때 칠 수 있는 닫힌 성문들 (공격 측만)
func gate_targets(u: Dictionary, p: Vector2i) -> Array:
	if u["side"] != "a":
		return []
	return gates.keys().filter(func(g): return gate_closed(g) and unit_at(g) == null and can_hit(u, p, g))


func _force(u: Dictionary, p: Vector2i) -> float:
	return Battle.power(u["tr"], u["s"], u["train"]) * _shelter(u, p) * _edge(u)


## 무기의 세대가 앞선 만큼. 치는 힘에 곱하고 받는 피해에서 나눈다
func _edge(u: Dictionary) -> float:
	return _st["edge"][0 if u["side"] == "a" else 1]


## 성안이나 성벽 위의 수비 부대는 성벽이 튼튼할수록 세게 치고 덜 다친다
func _shelter(u: Dictionary, p: Vector2i) -> float:
	return 1.0 + _st["def"] / SHELTER if u["side"] == "d" and p.x >= WALL_X else 1.0


## 어긋남(±10%)을 뺀 피해
func damage(u: Dictionary, v: Dictionary, from: Vector2i, at: Vector2i) -> float:
	var tu: Dictionary = u["spec"]
	var tv: Dictionary = v["spec"]
	var k := 1.0
	if v["type"] in tu["beats"]:
		k = float(tu.get("strong", 1.3))
	elif u["type"] in tv["beats"]:
		k = 0.8
	if tu.get("powder", false):
		k *= float(weather_def().get("powder", 1.0))
	elif tu.get("shot", "") == "arrow":
		k *= float(weather_def().get("bow", 1.0))
	if u["type"] == "bow" and dist(from, at) == 1:
		k *= 0.75
	if tu.get("pair", false) and _paired(u, from):
		k *= PAIR
	if u["side"] == "a" and landing():
		k *= LANDING
	var cover: float = TERRAIN[terrain_at(at)]["def"] * _shelter(v, at)
	if tu.get("pierce", false) and cover > 1.0:      # 화포는 엄폐의 이점을 반으로 줄인다
		cover = 1.0 + (cover - 1.0) * 0.5
	var guard: float = tv["def"] * cover * (0.75 + v["s"][0] / 240.0) * _edge(v)
	return minf(v["tr"], _force(u, from) * HIT * tu["atk"] * k / guard)


## 다른 역할의 짝(신보군과 신기군)이 곁에 있는가
func _paired(u: Dictionary, p: Vector2i) -> bool:
	return alive(u["side"]).any(func(o): return o["id"] != u["id"] and o["spec"].get("pair", false) and o["type"] != u["type"] and dist(p, o["pos"]) == 1)


## 바다를 건너온 군사가 아직 뭍에서 자리를 잡지 못했는가
func landing() -> bool:
	return field.get("sea", false) and not field.get("sea_won", false) and turn <= LANDING_TURNS


func counters(u: Dictionary, v: Dictionary, from: Vector2i) -> bool:
	return not v["stun"] and v["type"] != "siege" and can_hit(v, v["pos"], from)


## 공격 예측: {deal, take}
func forecast(u: Dictionary, v: Dictionary, from: Vector2i) -> Dictionary:
	var deal := damage(u, v, from, v["pos"])
	var take := 0.0
	if counters(u, v, from) and deal < v["tr"]:
		var w := v.duplicate()
		w["tr"] -= deal
		take = damage(w, u, v["pos"], from) * COUNTER
	return {"deal": deal, "take": take}


func strike(u: Dictionary, v: Dictionary) -> Array:
	var ev: Array = []
	u["acted"] = true
	u["fired"] = turn
	var near: Array = alive(v["side"]).filter(func(o): return o != v and dist(o["pos"], v["pos"]) == 1) if u["spec"].has("splash") else []
	_hurt(u, v, damage(u, v, u["pos"], v["pos"]) * randf_range(0.9, 1.1), "hit", ev)
	for o in near:
		_hurt(u, o, damage(u, o, u["pos"], o["pos"]) * u["spec"]["splash"], "splash", ev)
	if v["tr"] > 0.0 and counters(u, v, u["pos"]):
		_hurt(v, u, damage(v, u, v["pos"], u["pos"]) * COUNTER * randf_range(0.9, 1.1), "counter", ev)
	_check(ev)
	return ev


func gate_damage(u: Dictionary) -> float:
	return _force(u, u["pos"]) * HIT * u["spec"]["gate"]


func strike_gate(u: Dictionary, g: Vector2i) -> Array:
	u["acted"] = true
	u["fired"] = turn
	var n := gate_damage(u) * randf_range(0.9, 1.1)
	gates[g] = maxf(0.0, gates[g] - n)
	var ev: Array = [{"k": "gate", "u": u, "at": g, "n": n, "open": gates[g] <= 0.0}]
	if gates[g] <= 0.0:
		_say("%s이(가) 성문을 부수었다!" % u["name"], ev)
	return ev


func _hurt(u: Dictionary, v: Dictionary, n: float, kind: String, ev: Array) -> void:
	n = minf(n, v["tr"])
	v["tr"] -= n
	v["cap"] -= n * DEAD
	if v["tr"] < 1.0:
		v["tr"] = 0.0
	ev.append({"k": kind, "u": u, "v": v, "n": n})
	if v["tr"] <= 0.0:
		u["routs"] += 1
		ev.append({"k": "rout", "v": v})
		_say(_fell() % [u["name"], v["name"]], ev)


func _fell() -> String:
	return "%s이(가) %s을(를) 무너뜨렸다."


func _say(text: String, ev: Array) -> void:
	text = Josa.fix(text)
	log_lines.append(text)
	ev.append({"k": "say", "t": text})


# ───────────── 책략 ─────────────
func arts_of(u: Dictionary) -> Array:
	return ARTS.keys().filter(func(a): return not ARTS[a].has("sea") and u["gid"] != "" and u["s"][2] >= ARTS[a]["int"] and u["mp"] >= ARTS[a]["cost"] \
		and not (a == "fire" and weather_def().get("no_fire", false)))


func art_targets(u: Dictionary, a: String, p: Vector2i) -> Array:
	var x: Dictionary = ARTS[a]
	return alive().filter(func(o):
		if dist(p if o != u else u["pos"], o["pos"]) > x["range"] or (o["side"] == u["side"]) != x.has("ally"):
			return false
		match a:
			"fire": return not terrain_at(o["pos"]) in ["river", "ford"]
			"water": return _by_river(o["pos"])
			"confuse": return not o["stun"]
			"rocks": return _rolls(p if o != u else u["pos"], o["pos"])
			"rally": return o["tr"] < o["cap"] - o["max"] * 0.03
		return true)


func _rolls(from: Vector2i, at: Vector2i) -> bool:
	return (site() == "fort" or str(field.get("pass", "")) != "") and terrain_at(from) in HIGH and terrain_at(at) in LOW


func _by_river(p: Vector2i) -> bool:
	for q in [p] + DIRS.map(func(dv): return p + dv):
		if inside(q) and terrain_at(q) in ["river", "ford"]:
			return true
	return false


func art_chance(u: Dictionary, a: String, v: Dictionary) -> float:
	match a:
		"rally": return 1.0
		"rocks": return 0.8
		"confuse": return clampf(0.5 + (u["s"][2] - v["s"][2]) / 100.0, 0.1, 0.9)
	return clampf(0.7 + (u["s"][2] - v["s"][2]) / 100.0, 0.2, 0.95)


## 책략의 크기: 피해나 돌아오는 병력
func art_amount(u: Dictionary, a: String, v: Dictionary) -> float:
	var base: float = u["tr"] * (0.1 + u["s"][2] / 500.0)
	match a:
		"fire": return minf(v["tr"], base * (1.5 if terrain_at(v["pos"]) in ["forest", "sea", "house"] else 1.0))
		"water": return minf(v["tr"], base * 1.5)
		"rocks": return minf(v["tr"], u["tr"] * 0.2)
		"rally": return maxf(0.0, v["cap"] - v["tr"]) * (0.4 + u["s"][0] / 250.0)
	return 0.0


func cast(u: Dictionary, a: String, v: Dictionary) -> Array:
	u["acted"] = true
	u["mp"] -= ARTS[a]["cost"]
	var ok := randf() < art_chance(u, a, v)
	var ev: Array = [{"k": "art", "art": a, "u": u, "v": v, "ok": ok}]
	if not ok:
		_say("%s의 %s 실패. %s이(가) 알아챘다." % [u["name"], ARTS[a]["name"], v["name"]], ev)
		return ev
	match a:
		"fire", "water", "rocks":
			_hurt(u, v, art_amount(u, a, v) * randf_range(0.9, 1.1), {"fire": "burn", "water": "drown", "rocks": "crush"}[a], ev)
		"confuse":
			v["stun"] = true
			_say("%s이(가) 혼란에 빠졌다." % v["name"], ev)
		"lure":
			for i in 2:
				_drift(v, _toward(v["pos"], u["pos"]), ev)
			v["lured"] = turn
			_say("%s이(가) 꾐에 빠져 끌려 나왔다." % v["name"], ev)
		"rally":
			var n := art_amount(u, a, v)
			v["tr"] += n
			ev.append({"k": "heal", "v": v, "n": n})
	_check(ev)
	return ev


func _toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var dv := to - from
	return from + (Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y)))


## 제 뜻과 다르게 한 칸 밀린다. 막혀 있으면 그대로 있는다
func _drift(u: Dictionary, to: Vector2i, ev: Array) -> void:
	if inside(to) and unit_at(to) == null and TERRAIN[terrain_at(to)]["foot"] < BLOCK:
		u["pos"] = to
		ev.append({"k": "drift", "u": u, "to": to})


# ───────────── 일기토 ─────────────
func duel_targets(u: Dictionary, p: Vector2i) -> Array:
	if u["gid"] == "" or u["dueled"] or u["s"][1] < DUEL_WAR:
		return []
	return alive().filter(func(o): return o["side"] != u["side"] and dist(p, o["pos"]) == 1 and o["gid"] != "" and not o["dueled"] and o["s"][1] >= DUEL_WAR)


## 일기토에서 이길 확률 (둘 다 0~30의 운을 더해 겨룬다)
static func duel_chance(u: Dictionary, v: Dictionary) -> float:
	var x: float = clampf((u["s"][1] - v["s"][1]) / 30.0, -1.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x) / 2.0 if x >= 0.0 else (1.0 + x) * (1.0 + x) / 2.0


## 진 부대는 병력의 35%를 잃는다. 크게 지면 장수가 죽고 부대가 무너진다.
func fight_duel(u: Dictionary, v: Dictionary) -> Array:
	u["acted"] = true
	u["dueled"] = true
	v["dueled"] = true
	var ru: float = u["s"][1] + randf() * 30.0
	var rv: float = v["s"][1] + randf() * 30.0
	var w: Dictionary = u if ru >= rv else v
	var l: Dictionary = v if ru >= rv else u
	var kill := absf(ru - rv) > 22.0 and randf() < 0.35
	duel = {"win": w["gid"], "lose": l["gid"], "kill": kill, "attacker_won": w["side"] == "a"}
	var ev: Array = [{"k": "duel", "u": u, "v": v, "win": w, "kill": kill}]
	_say("일기토! %s이(가) %s을(를) 꺾었다%s." % [w["name"], l["name"], ". %s 전사" % l["name"] if kill else ""], ev)
	if kill:
		killed.append(l["gid"])
	_hurt(w, l, l["tr"] if kill else l["tr"] * 0.35, "hit", ev)
	_check(ev)
	return ev


# ───────────── 차례 ─────────────
func wait(u: Dictionary) -> void:
	u["acted"] = true


## 이기고 짐을 본다. 부대가 움직인 뒤에도 부른다 (본성을 밟으면 함락).
func _check(ev: Array) -> void:
	if done:
		return
	var k = unit_at(KEEP)
	if k != null and k["side"] == "a":
		_end(true, "%s이(가) 본성을 차지했다" % k["name"], ev)
	elif alive("d").is_empty():
		_end(true, "성을 지키던 부대가 모두 무너졌다", ev)
	elif alive("a").is_empty() or leader("a")["tr"] <= 0.0:
		_end(false, "공격군의 대장 부대가 무너졌다", ev)
	elif troops("a") < _start["a"] * ROUT_KEEP:
		_end(false, "공격군이 크게 줄어 무너졌다", ev)


func after_move() -> Array:
	var ev: Array = []
	_check(ev)
	return ev


func _end(attacker_won: bool, why: String, ev: Array) -> void:
	done = true
	win = attacker_won
	reason = Josa.fix(why)
	_say(why + ".", ev)
	if not relief.is_empty():      # 길 위의 구원군은 돌아간다
		game.cities[relief["from"]]["tr"] += relief["tr"]
		relief = {}


## 지금 쪽의 차례를 마친다. 수비 측까지 마치면 다음 차례가 된다.
func end_side() -> Array:
	var ev: Array = []
	for u in units:
		if u["side"] == side:
			u["stun"] = false
			u["moved"] = false
			u["acted"] = false
		u["home"] = u["pos"]
	if side == "a":
		side = "d"
	else:
		side = "a"
		turn += 1
		if turn > turns:
			_end(false, _held() % turns, ev)
			return ev
		_tide(ev)
		if done:
			return ev
		if site() == "fort" and turn >= FORT_FOOD:
			for v in alive("d"):
				v["tr"] *= 1.0 - FORT_HUNGER
				v["cap"] = minf(v["cap"], v["tr"] + (v["cap"] - v["tr"]) * 0.5)
			if turn == FORT_FOOD:
				_say("%s의 군량이 떨어져 간다. 이제부터 차례마다 군사가 흩어진다." % Battle.fort_name(field), ev)
	# 본성의 부대는 숨을 돌린다
	var k = unit_at(KEEP) if terrain_at(KEEP) == "keep" else null
	if k != null and k["side"] == side and k["side"] == "d" and k["cap"] - k["tr"] >= 1.0:
		var n: float = (k["cap"] - k["tr"]) * 0.2
		k["tr"] += n
		ev.append({"k": "heal", "v": k, "n": n})
	for u in alive(side):
		if u["gid"] != "":
			u["mp"] = mini(u["mp"] + 1, u["mp_max"])
	if side == "d" and not relief.is_empty() and turn >= relief["at"]:
		_arrive(ev)
	return ev


## 차례를 다 버텼을 때의 말
func _held() -> String:
	return "%d차례를 버텨 공격군이 물러났다"


## 새 차례가 시작될 때 바다가 하는 일 (naval.gd)
func _tide(_ev: Array) -> void:
	pass


# ───────────── 구원군과 후퇴 ─────────────
func _friends() -> Array:
	var fs: Array = game.neighbors(tgt["id"]).filter(func(c): return c["f"] == tgt["f"])
	fs.sort_custom(func(x, y): return x["tr"] > y["tr"])
	return fs


## 구원군을 보낼 수 있는 성. 없으면 빈 사전
func helper() -> Dictionary:
	if me != "d" or role == "officer" or relief_used:
		return {}
	var fs := _friends()
	return fs[0] if not fs.is_empty() and fs[0]["tr"] >= 3000 else {}


func relief_chance() -> float:
	if role == "command":
		return 1.0
	var h: Dictionary = game.pv(game.people[game.hero])
	return clampf(0.4 + h["off"] * 0.1 + h["fame"] / 500.0, 0.2, 0.95)


func call_relief() -> String:
	var h := helper()
	relief_used = true
	if randf() >= relief_chance():
		return "%s은(는) 군사를 내주지 않았다." % h["name"]
	var n := int(h["tr"] * RELIEF_SHARE)
	h["tr"] -= n
	relief = {"from": h["id"], "tr": n, "at": turn + RELIEF_TURNS}
	return "%s에 구원을 청했다. %d차례 뒤 %d명이 온다." % [h["name"], RELIEF_TURNS, n]


func _arrive(ev: Array) -> void:
	var spot := Vector2i(-1, -1)
	for x in range(W - 1, WALL_X, -1):
		for y in H:
			if spot.x < 0 and unit_at(Vector2i(x, y)) == null and Vector2i(x, y) != KEEP:
				spot = Vector2i(x, y)
	var tr: float = relief["tr"]
	relief_total += relief["tr"]
	var u := {"id": units.size(), "side": "d", "gid": "", "name": game.cities[relief["from"]]["name"] + " 구원군", "type": "foot", "s": [55, 55, 40, 40, 40],
		"tr": tr, "max": tr, "cap": tr, "train": float(D["train"]), "f": tgt["f"], "pos": spot, "moved": false, "acted": false, "lead": false,
		"mp": 0, "mp_max": 0, "stun": false, "dueled": false, "routs": 0, "home": spot, "fired": -9}
	u["spec"] = Troops.spec(game, Troops.roster(game, tgt["f"])["foot"][0])
	units.append(u)
	relief = {}
	ev.append({"k": "arrive", "v": u})
	_say("%s %d명이 닿았다!" % [u["name"], int(tr)], ev)


## 물러날 수 있는가: 공격 측은 언제나, 수비 측은 이웃 우리 성이 있을 때
func can_retreat() -> bool:
	return role != "officer" and (me == "a" or not _friends().is_empty())


func retreat() -> Array:
	var ev: Array = []
	if me == "a":
		_end(false, "공격군이 군사를 거두어 물러났다", ev)
		return ev
	var to: Dictionary = _friends()[0]
	# 원군(속국·종주국의 군사)의 몫은 제 성으로 돌아간다
	fled_share = troops("d") * RETREAT_SAVE / _start["d"]
	var n := roundi(troops("d") * RETREAT_SAVE * float(D.get("own", D["tr"])) / D["tr"])
	retreated = to["id"]
	to["tr"] += n
	for g in game.staying_in(tgt["id"], tgt["f"]):
		if not g["id"] in killed:
			g["c"] = to["id"]
			Posting.note(game, g["id"], "%s을(를) 버리고 군사와 함께 %s(으)로 빠져나왔다." % [tgt["name"], to["name"]])
	for u in alive("d"):
		u["tr"] = 0.0
	_end(true, "성을 버리고 %d명이 %s(으)로 빠져나갔다" % [n, to["name"]], ev)
	return ev


# ───────────── 컴퓨터의 수 ─────────────
## 본성까지의 걸음 (부대는 무시). 닫힌 성문은 부술 시간을 더한다.
func _field_to(goal: Vector2i, sd: String) -> Dictionary:
	var d := {goal: 0}
	var open: Array = [goal]
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if d[open[i]] < d[open[bi]]:
				bi = i
		var p: Vector2i = open.pop_at(bi)
		var t := terrain_at(p)
		var c: int = TERRAIN[t]["foot"]
		if sd == "a" and t == "wall" or sd == "d" and t == "sea":
			continue
		if sd == "a" and gate_closed(p):
			c = 5
		if c >= BLOCK:
			continue
		for dv in DIRS:
			var q: Vector2i = p + dv
			if inside(q) and terrain_at(q) != "mountain" and not (sd == "a" and terrain_at(q) == "wall") and d[p] + c < d.get(q, 9999):
				d[q] = d[p] + c
				if not q in open:
					open.append(q)
	return d


## 이 부대가 할 가장 나은 일: {u, to, path, act("strike"|"gate"|"art"|"duel"|"wait"), v, art}
func plan(u: Dictionary) -> Dictionary:
	var stay := {"u": u, "to": u["pos"], "path": [u["pos"]], "act": "wait"}
	if u["stun"]:
		return stay
	var atk: bool = u["side"] == "a"
	var from := reach(u)
	var way := _field_to(KEEP, u["side"])
	var hold: bool = not atk and u["pos"] == KEEP
	# 수비 측은 병력이 넉넉할 때만 성 밖으로 나선다
	var bold: bool = not atk and troops("d") > troops("a") * 1.2
	var foe_lead = leader("a" if not atk else "d")
	var best := stay
	var bs := -1e9
	for p in stops(u, from):
		if hold and p != KEEP:
			continue
		var base := 0.0
		if atk:
			base -= way.get(p, 60) * u["max"] * 0.02
			if u["lead"]:
				# 대장이 무너지면 지므로 뒤에 선다
				for o in alive("d"):
					if dist(p, o["pos"]) <= 2:
						base -= u["max"] * (0.05 if u["tr"] > u["max"] * 0.6 else 0.25)
				base -= u["max"] * 0.05 * maxf(0.0, 4.0 - _nearest(p, "d", u))
			if p == KEEP:
				base += 1e8
		else:
			if p.x < WALL_X and not bold:
				base -= u["max"] * 0.4
			# 가장 본성에 가까운 적에게 다가선다
			base -= _nearest(p, "a", u) * u["max"] * 0.012 + way.get(p, 60) * u["max"] * 0.003
		base += (TERRAIN[terrain_at(p)]["def"] - 1.0) * u["max"] * 0.06
		if u["type"] == "siege" and _nearest(p, "d" if atk else "a", u) < 2.0:      # 포는 붙으면 무너진다
			base -= u["max"] * 0.15
		if base > bs:
			bs = base
			best = {"u": u, "to": p, "act": "wait"}
		for v in targets(u, p):
			var fc := forecast(u, v, p)
			var sc: float = base + fc["deal"] - fc["take"] * 0.7 + (v["max"] * 0.35 if fc["deal"] >= v["tr"] * 0.98 else 0.0)
			if v == foe_lead:
				sc += fc["deal"] * 0.5
			if v["pos"] == KEEP and atk:
				sc += fc["deal"] * 0.4
			if sc > bs:
				bs = sc
				best = {"u": u, "to": p, "act": "strike", "v": v}
		for v in duel_targets(u, p):
			var sc2: float = base + (duel_chance(u, v) * v["tr"] - (1.0 - duel_chance(u, v)) * u["tr"] * 1.3) * 0.4
			if sc2 > bs:
				bs = sc2
				best = {"u": u, "to": p, "act": "duel", "v": v}
		for g in gate_targets(u, p):
			var sg: float = base + minf(gate_damage(u), gates[g]) * 0.8
			if sg > bs:
				bs = sg
				best = {"u": u, "to": p, "act": "gate", "at": g}
		for a in arts_of(u):
			for v in art_targets(u, a, p):
				var val := art_amount(u, a, v)
				if a == "confuse":
					val = v["tr"] * 0.22
				elif a != "rally" and val >= v["tr"]:
					val += v["max"] * 0.35
				var sa: float = base + val * art_chance(u, a, v) - u["max"] * 0.02
				if sa > bs:
					bs = sa
					best = {"u": u, "to": p, "act": "art", "v": v, "art": a}
	best["path"] = path_to(from, best["to"])
	return best


func _nearest(p: Vector2i, foe: String, _u: Dictionary) -> float:
	var n := 30.0
	for o in alive(foe):
		n = minf(n, dist(p, o["pos"]))
	return n


## 정한 수를 둔다. 이동은 이미 화면에서 보여 주었다고 보고 일어난 일만 돌려준다.
func perform(pl: Dictionary) -> Array:
	var u: Dictionary = pl["u"]
	if pl["to"] != u["pos"]:
		move(u, pl["to"])
		var ev := after_move()
		if done:
			return ev
	match pl["act"]:
		"strike": return strike(u, pl["v"])
		"gate": return strike_gate(u, pl["at"])
		"duel": return fight_duel(u, pl["v"])
		"art": return cast(u, pl["art"], pl["v"])
	wait(u)
	return []


## 다음에 움직일 부대 (컴퓨터가 맡은 것만). 앞선 부대부터 움직여 길을 틔운다. 없으면 null
func next_auto(everyone: bool = false) -> Variant:
	var us: Array = alive(side).filter(func(u): return not u["acted"] and (everyone or not mine(u)))
	if us.is_empty():
		return null
	us.sort_custom(func(x, y): return x["pos"].x > y["pos"].x if side == "a" else x["pos"].x < y["pos"].x)
	return us[0]


## 남은 싸움을 양쪽 다 컴퓨터가 끝까지 둔다.
func finish_auto() -> void:
	while not done:
		var u = next_auto(true)
		if u == null:
			end_side()
		else:
			perform(plan(u))


## Battle.fight와 같은 모양의 결과
func result() -> Dictionary:
	var keep_def := 1.0 if gates.is_empty() else 0.0
	for g in gates:
		keep_def += gates[g] / gate_max / gates.size()
	var out := {"rounds": log_lines.map(func(t): return {"at": 0.0, "dt": 0.0, "def": 0.0, "key": true, "text": t}), "win": win, "at": troops("a"),
		"dt": 0.0 if win else troops("d"), "def": D["def"] * (0.75 + 0.25 * keep_def), "duel": duel, "rout": not win and turn <= turns,
		"tactic": A.get("tactic", "front"), "tactic_ok": _st["tactic_ok"], "seen": true, "killed": killed, "retreat": retreated}
	if retreated != "":
		out["fled_share"] = fled_share
	return out


## 주인공이 싸움에서 세운 공적: {merit, fame}
func hero_merit() -> Dictionary:
	var m := 0
	for u in units:
		if u["gid"] != "" and u["gid"] == game.hero:
			m = 4 + u["routs"] * 4
	if win == (me == "a"):
		m += 6
	return {"merit": m, "fame": m / 2}
