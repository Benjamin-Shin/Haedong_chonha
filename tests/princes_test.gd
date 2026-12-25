extends SceneTree
## 왕실의 후계 다툼 (scripts/core/princes.gd)을 확인한다.
## godot --headless --path . --script res://tests/princes_test.gd [-- long 시대 나라 고정도]

var G
var P
var Bonds
var bad := 0

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "  FAIL  ") + what)
	if not ok:
		bad += 1

## 조선에서 벼슬하는 주인공과, 기록에 없는 왕자 둘
func _start(fix: String) -> Array:
	G.fixity = fix
	G.new_game("joseon", "joseon")
	G.fixity = fix
	var me: String = G.found_clan("진", "noble", G.capital("joseon"))
	G.start_clan(G.people[me]["clan"], me)
	var g: Dictionary = G.people[me]
	g["gold"] = 5000
	g["off"] = 2
	g["fame"] = 50
	g["d"] = G.year() + 40
	var king: String = G.facs["joseon"]["ruler"]
	# 기록에 나오는 다른 왕족은 물러나 있게 한다
	for o in G.people.values():
		if (o["royal"] and o["st"] == "act" or o["father"] == king) and o["f"] == "joseon" and o["id"] != king:
			o["st"] = "gone"
	var out: Array = [me, king]
	for n in [30, 26]:
		var k: Dictionary = G._make_child(G.people[king], G.year() + 20 - n)
		k["born"] = true
		k["gender"] = "m"
		k["st"] = "act"
		k["s"] = [60, 60, 60, 60, 60]
		out.append(k["id"])
	G.hero_ap = 3
	return out

func _init() -> void:
	await process_frame
	G = root.get_node("Game")
	P = load("res://scripts/core/princes.gd")
	Bonds = load("res://scripts/core/bonds.gd")
	seed(11)
	var a := OS.get_cmdline_user_args()
	if "long" in a:
		await _long(a)
		return

	print("[점수와 편들기]")
	var k := _start("cheonha")
	_check(P.live(G), "왕자가 둘이면 다툼이 열린다")
	var ls: Array = P.list(G)
	_check(ls.size() == 2 and ls[0]["id"] == k[2], "맏아들이 앞선다")
	var other := Bonds.bond(G, k[2], G.hero) as int
	print("    ", P.take_side(G, k[3]))
	_check(P.side(G) == k[3] and Bonds.bond(G, k[2], G.hero) == other - 10 and G.hero_ap == 2, "편들면 다른 왕자와 멀어진다")
	var was: int = P.list(G).filter(func(r): return r["id"] == k[3])[0]["back"]
	print("    ", P.help(G))
	_check(P.list(G).filter(func(r): return r["id"] == k[3])[0]["back"] == was + 6 and not P.can_help(G), "사람을 모으면 지지가 오르고 한 해에 한 번이다")
	print("    ", P.plead(G))
	_check(G.hero_ap == 0 and not P.can_plead(G), "왕에게 말하면 할 일을 쓴다")

	print("[이기고 지기]")
	G.people[k[3]]["s"] = [99, 99, 99, 99, 99]
	G.houses["crown"]["push"][k[3]] = 30
	G.people[k[2]]["s"] = [10, 10, 10, 10, 10]
	var merit: int = G.people[k[0]]["merit"]
	G.kill_gen(k[1], "세상을 떠났다")
	_check(G.facs["joseon"]["ruler"] == k[3], "합이 큰 왕자가 왕이 된다")
	_check(G.people[k[0]]["merit"] == merit + 25 and P.side(G) == "", "편든 쪽은 공신이 된다")
	print("    ", G.houses["crown"]["told"])
	_check(P.told(G, k[3]) != "", "새 왕을 알리는 창에 까닭이 붙는다")
	var fell := 0
	var lost := 0
	var down := 0
	for i in 30:
		k = _start("cheonha")
		P.take_side(G, k[3])
		G.people[k[2]]["s"] = [70, 70, 70, 70, 70]
		G.kill_gen(k[1], "세상을 떠났다")
		if G.facs["joseon"]["ruler"] == k[2]:
			lost += 1
			if G.people[k[0]]["st"] == "free":
				fell += 1
			else:
				down += 1 if G.people[k[0]]["off"] == 1 else 0
	print("    서른 판에 진 판 %d, 그 가운데 쫓겨난 판 %d" % [lost, fell])
	_check(fell > 0 and down == lost - fell, "지면 벼슬이 내려가거나 쫓겨난다")

	print("[역사 고정도]")
	k = _start("silrok")
	_check(not P.live(G), "실록에서는 기록에 있는 왕이 있으면 다투지 않는다")
	for o in G.people.values():
		if o["royal"] and o["st"] == "wait" and not o.get("fic", false):
			o["st"] = "gone"
	_check(P.live(G), "기록이 끊기면 실록에서도 다툰다")
	G.new_game("joseon", "joseon")
	var king: String = G.facs["joseon"]["ruler"]
	_check(P.blood(G, "joseon", king).size() >= 2, "이성계의 아들들이 후보다: %s" % " ".join(P.blood(G, "joseon", king).map(func(g): return g["name"])))
	var next := "js04"   # 이도 (세종)
	var win := 0
	for i in 20:
		k = _start("yeonui")
		var rec: Dictionary = G.people[next]
		rec["st"] = "act"
		rec["a"] = G.year() - 5
		rec["d"] = G.year() + 20
		_check(P.record(G, "joseon", k[1]) == next, "기록의 다음 왕을 찾는다") if i == 0 else null
		G.kill_gen(k[1], "세상을 떠났다")
		if G.facs["joseon"]["ruler"] == next:
			win += 1
	print("    연의 스무 판에 기록의 왕이 이은 판 %d" % win)
	_check(win >= 12, "연의에서는 역사의 왕이 크게 유리하다")

	print("[주인공이 왕족일 때]")
	k = _start("silrok")
	G.people[next]["st"] = "act"
	G.people[next]["a"] = G.year() - 5
	var clan: String = str(G.people[k[1]]["clan"])
	G.start_clan(clan, k[3])
	G.hero_ap = 3
	_check(P.live(G) and not P.can_side(G, k[2]) and P.can_side(G, k[3]), "실록에서도 왕족인 주인공은 스스로 나설 수 있다")
	print("    ", P.take_side(G, k[3]))
	G.people[k[3]]["s"] = [99, 99, 99, 99, 99]
	Bonds.add(G, k[1], k[3], 100)
	Bonds.add(G, k[3], k[1], 100)
	G.houses["crown"]["push"][k[3]] = 100
	G.kill_gen(k[1], "세상을 떠났다")
	_check(G.facs["joseon"]["ruler"] == k[3] and G.hero_is_ruler() and not P.live(G), "이기면 왕이 되고 다툼이 닫힌다")
	print("실패 %d" % bad)
	quit(1 if bad else 0)


## 자동으로 끝까지 넘기며 왕위 다툼과 난의 수를 센다
func _long(a: Array) -> void:
	var era: String = a[1]
	var f: String = a[2]
	var fix: String = a[3]
	for run in 2:
		seed(100 + run)
		G.new_game(f, era)
		G.fixity = fix
		var me: String = G.found_clan("진", "noble", G.capital(f))
		G.start_clan(G.people[me]["clan"], me)
		var from: int = G.year()
		var fights := 0
		var riots := 0
		var kings := 0
		var last: String = G.facs[f]["ruler"]
		var names: Array = []
		while not G.over and G.year() < from + 70:
			G.end_turn()
			G.stories.clear()
			if G.facs.has(f) and G.facs[f]["ruler"] != last:
				last = G.facs[f]["ruler"]
				kings += 1
				var t: String = G.houses.get("crown", {}).get("told", {}).get("text", "") if G.houses.get("crown", {}).get("told", {}).get("new", "") == last else ""
				fights += 1 if t != "" else 0
				riots += 1 if "부딪쳤다" in t else 0
				names.append("%s%s" % [G.people[last]["name"] if last != "" else "-", "*" if last != "" and G.people[last].get("fic", false) else ""])
		print("%s %s %s: %d년, 새 왕 %d, 다툼 %d, 난 %d, 끝 %s · %s" % [era, f, fix, G.year() - from, kings, fights, riots, G.over_reason if G.over else "", " ".join(names)])
	quit()
