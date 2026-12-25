extends SceneTree
## 기업 후계자의 다툼과 기업 사이의 은혜와 원한 (scripts/core/corp_kin.gd)을 확인한다.
## godot --headless --path . --script res://tests/corp_kin_test.gd

var bad := 0
var Corp
var K

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "  FAIL  ") + what)
	if not ok:
		bad += 1

## 자녀 셋(35, 32, 28세)과 두 사업을 둔 회사
func _start(seed_n: int) -> Array:
	var c = Corp.new()
	c.new_game({"name": "새벽상회", "surname": "한", "given": "길수", "origin": "mill", "city": "daegu"}, seed_n)
	var f: Dictionary = c.firm()
	var boss: Dictionary = c.person(f["chair"])
	boss["born"] = c.year() - 62
	var ids: Array = []
	for n in [35, 32, 28]:
		var k: Dictionary = c._child(boss, c.year() - n)
		k["s"] = [60, 60, 60, 60, 60]
		k["bond"] = 60
		ids.append(k["id"])
	c._build(f, "busan", "food", 2)
	for p in f["plants"]:
		p["at"] = 0
	c.ap = 4
	return [c, ids]

func _init() -> void:
	await process_frame
	root.get_node("GameData").load_era("contemporary")
	Corp = load("res://scripts/core/corp.gd")
	K = load("res://scripts/core/corp_kin.gd")
	Corp.save_path = "user://save_corp_kin_test.save"

	print("[점수와 정하기]")
	var x := _start(3)
	var c = x[0]
	var k: Array = x[1]
	var f: Dictionary = c.firm()
	var ls: Array = K.rivals(c)
	_check(ls.size() >= 3 and ls[0]["id"] == k[0], "맏이가 앞선다: %s" % K.line(ls[0]))
	print("    ", c.act_heir(k[1])["msg"])
	_check(c.person(k[0])["bond"] == 50 and c.person(k[2])["bond"] == 55, "손위가 더 서운해한다")
	_check(not c.act_heir(k[0])["ok"], "두 해 안에는 바꿀 수 없다")
	var stake: float = f["stake"]
	print("    ", K.soothe(c, k[0])["msg"])
	_check(c.person(k[0])["bond"] == 75 and f["stake"] == stake - 3 and not K.can_soothe(c, k[0]), "주식을 나누어 달랜다")
	c.t += 8
	var rep: float = f["rep"]
	print("    ", c.act_heir(k[0])["msg"])
	_check(f["rep"] == maxf(0, rep - 4), "바꾸면 평판이 내린다")

	print("[지분 다툼]")
	var kinds := {}
	var split := 0
	for i in 60:
		x = _start(10 + i)
		c = x[0]
		k = x[1]
		f = c.firm()
		c.person(k[0])["bond"] = 15
		c.act_heir(k[1])
		c._die(c.person(f["chair"]))
		_check(f["chair"] == k[1], "세워 둔 사람이 잇는다") if i == 0 else null
		while not c.prompts.is_empty():
			var p: Dictionary = c.prompts[0]
			kinds[p["kind"]] = kinds.get(p["kind"], 0) + 1
			if p["kind"] == "feud" and i >= 24:
				p["win"] = 0.0
			var said: String = c.resolve(i % 3 if p["kind"] == "feud" else 0)
			if p["kind"] == "feud" and i < 24:
				print("    ", c.josa(said))
			for r in c.rivals():
				if r["id"].begins_with("split") and K.tie(c, r["id"]) == -60:
					split += 1
					_check(not c.in_laws(c.me, r["id"]) and r["chair"] == k[0] and c.businesses(r).size() == 1 and c.businesses(f).size() >= 1, "사업 하나를 들고 나가 원수가 된다")
	print("    예순 번에 ", kinds, " 갈라섬 ", split)
	_check(kinds.get("feud", 0) >= 12 and kinds["feud"] <= 48 and split > 0, "다툼이 때때로 난다")

	print("[은혜와 원한]")
	x = _start(5)
	c = x[0]
	f = c.firm()
	var r: Dictionary = c.rivals()[0]
	c.ap = 4
	c.act_war(r["id"], c.businesses(f)[0])
	_check(K.tie(c, r["id"]) == -15, "출혈 경쟁을 걸면 나빠진다")
	print("    ", K.about(c, r["id"]))
	K.add(c, r["id"], -45, "시험")
	for i in 40:
		c.t += 4
		c.prompts.clear()
		K.season(c)
	_check(K.tie(c, r["id"]) <= -60, "깊은 원한은 옅어지지 않는다")
	c.prompts.clear()
	c.wars.clear()
	var from := 0
	for i in 400:
		c.wars.clear()
		c.t += 1
		f["sales"][c.businesses(r)[0]] = 1.0
		K.season(c)
		from += c.wars.filter(func(w): return w["a"] == r["id"] and w["b"] == c.me).size()
		c.prompts.clear()
		c.ties[r["id"]]["v"] = -80
	print("    원한 -80인 기업이 백 해에 건 출혈 경쟁 %d번" % from)
	_check(from > 5 and from < 35, "원한이 깊으면 먼저 싸움을 건다")
	c.ties.clear()
	K.add(c, r["id"], 60, "혼인")
	f["distress"] = 1
	f["debt"] = c.limit(f) * 1.2
	r["distress"] = 0
	c.prompts.clear()
	K.season(c)
	_check(c.prompts.size() == 1 and c.prompts[0]["kind"] == "aid", "가까운 기업이 자금난 때 돕는다")
	var debt: float = f["debt"]
	print("    ", c.josa(c.resolve(0)))
	_check(f["debt"] < debt and K.tie(c, r["id"]) in [39, 40], "빚이 줄고 은혜를 갚은 셈이 된다")
	_check(c.save_game(), "저장")
	var b = Corp.new()
	_check(b.load_game() and b.ties == c.ties, "저장에 남는다")
	print("실패 %d" % bad)
	quit(1 if bad else 0)
