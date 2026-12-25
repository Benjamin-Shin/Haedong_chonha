extends SceneTree
## 우리 가문의 후계 (scripts/core/heirs.gd)를 확인한다.
## godot --headless --path . --script res://tests/heirs_test.gd [-- long]

var G
var H
var Houses
var Bonds
var bad := 0

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "  FAIL  ") + what)
	if not ok:
		bad += 1

## 조선의 새 귀족 가문. ages의 나이로 자녀를 낳아 둔다
func _start(ages: Array, f := "joseon", era := "joseon") -> Array:
	G.new_game(f, era)
	var me: String = G.found_clan("진", "noble", G.capital(f))
	G.start_clan(G.people[me]["clan"], me)
	var g: Dictionary = G.people[me]
	g["a"] = G.year() - 25
	g["d"] = G.year() + 30
	g["gold"] = 5000
	var out: Array = []
	for n in ages:
		var k: Dictionary = G._make_child(g, G.year() + 20 - n)
		k["born"] = true
		k["gender"] = "m"
		k["s"] = [50, 50, 50, 50, 50]
		if n >= 20:
			k["st"] = "act"
			k["c"] = g["c"]
		out.append(k["id"])
	return out

func _init() -> void:
	await process_frame
	G = root.get_node("Game")
	H = load("res://scripts/core/heirs.gd")
	Houses = load("res://scripts/core/houses.gd")
	Bonds = load("res://scripts/core/bonds.gd")
	seed(11)
	if "long" in OS.get_cmdline_user_args():
		await _long()
		return

	print("[점수와 정하기]")
	var k := _start([30, 26, 22, 8])
	var ls: Array = H.rivals(G, G.hero)
	_check(ls.map(func(r): return r["id"]) == k.slice(0, 3), "어른이 된 자녀 셋이 태어난 순서로 앞선다")
	_check(H.choose(G, G.hero) == k[0], "정하지 않으면 합이 큰 맏이가 잇는다")
	G.people[k[1]]["s"] = [80, 80, 80, 80, 80]
	_check(H.choose(G, G.hero) == k[1], "능력이 훨씬 높으면 둘째가 앞선다")
	G.people[k[0]]["temper"] = "ambit"
	var was: int = Bonds.bond(G, k[0], k[2])
	print("    ", H.name_heir(G, k[2]))
	_check(H.choose(G, G.hero) == k[2] and Bonds.bond(G, k[0], k[2]) == was - 24, "세워 둔 사람이 잇고, 야심 있는 맏이는 크게 서운해한다")
	_check(not H.can_name(G, k[0]), "바로 다시 바꿀 수 없다")
	G.t += 8
	var fame: int = G.people[G.hero]["fame"]
	G.people[G.hero]["fame"] = 40
	H.name_heir(G, k[1])
	_check(H.named(G) == k[1] and G.people[G.hero]["fame"] == 25, "바꾸면 명성을 잃는다")

	print("[달래기]")
	ls = H.rivals(G, G.hero)
	var of := func(id): return H.rivals(G, G.hero).filter(func(r): return r["id"] == id)[0]
	var p0: float = H.split_chance(G, of.call(k[0]), of.call(k[1]))
	H.soothe(G, k[0])
	_check(H.split_chance(G, of.call(k[0]), of.call(k[1])) < p0, "달래면 갈라설 가망이 준다")
	_check(H.soothe(G, k[0]) == "", "한 번만 달랜다")
	print("    ", H.branch(G, k[2]))
	var h: String = G.people[k[2]]["clan"]
	_check(h != G.lead and Houses.ours(G, h) == 40 and H.rivals(G, G.hero).size() == 2, "분가하면 가까운 집안이 된다")
	_check(Houses.name_of(G, h) == "%s의 집안" % G.people[k[2]]["name"] and Houses.list(G, G.player).any(func(r): return r["id"] == h), "새 집안이 순위에 든다")

	print("[가르치기와 성격]")
	_check(H.pupils(G).size() == 0, "열 살이 넘게 자란 아이를 빼고 센다") if G.age(G.people[k[3]]) > 15 else _check(H.pupils(G).size() == 1, "스승을 붙일 아이가 있다")
	var by: Dictionary = H.teachers(G, 2)[0]
	print("    ", H.school(G, k[3], 2, by["id"]))
	_check(H.school(G, k[3], 1, by["id"]) == "", "아이마다 한 번이다")
	G.people[k[3]]["a"] = G.year() + 4
	H.yearly(G)
	_check(G.people[k[3]]["s"][2] == 50 + H.gain(by["s"][2]) and G.people[k[3]].has("temper"), "열여섯에 배움이 끝나고 성격이 드러나 있다")
	H.yearly(G)
	_check(G.people[k[3]]["s"][2] == 50 + H.gain(by["s"][2]), "한 번만 오른다")
	var ap: int = G.hero_ap
	H.together(G, k[0])
	_check(G.hero_ap == ap - 1 and H.task(G, k[0]) == "", "할 일을 쓰고, 한 해에 한 번이다")

	print("[저장]")
	G.save_game()
	G.load_game()
	_check(H.named(G) == k[1] and G.people[k[3]]["school"]["done"] and Houses.name_of(G, h) == "%s의 집안" % G.people[k[2]]["name"], "저장하고 불러와도 그대로다")

	print("[자리가 넘어갈 때]")
	var parted := 0
	var calmly := 0
	for i in 60:
		k = _start([30, 26])
		G.people[k[0]]["temper"] = "ambit"
		H.name_heir(G, k[1])
		if i >= 30:
			H.soothe(G, k[0])
		G.kill_gen(G.hero, "세상을 떠났다")
		G.follow_line()
		if G.hero != k[1]:
			bad += 1
		if G.people[k[0]]["clan"] != G.lead:
			if i < 30:
				parted += 1
			else:
				calmly += 1
			if parted == 1 and i < 30:
				_check(Houses.ours(G, G.people[k[0]]["clan"]) == -40 and H.named(G) == "", "갈라선 집안과 원한이 남고, 새 주인공은 새로 정한다")
				Houses._pick_foes(G)
				_check(G.people[k[0]]["clan"] in G.houses["foes"], "갈라선 집안이 맞수가 된다")
	print("    갈라섬 %d/30, 달랬을 때 %d/30" % [parted, calmly])
	_check(parted > calmly, "달래면 덜 갈라선다")

	print("[후계에서 빼기]")
	k = _start([30, 26])
	H.bar(G, k[0])
	_check(H.choose(G, G.hero) == k[1], "뺀 자녀는 잇지 않는다")
	H.bar(G, k[1])
	G.kill_gen(G.hero, "세상을 떠났다")
	G.follow_line()
	_check(not G.over and G.hero in k, "아무도 없으면 뺀 자녀를 불러들인다")

	print("[길이 막힌 자손]")
	k = _start([30, 26])
	G.people[k[0]]["barred"] = true
	_check(H.choose(G, G.hero) == k[1], "막힌 동안에는 후보가 아니다")
	G.people[k[0]].erase("barred")
	_check(H.choose(G, G.hero) == k[0], "풀리면 다시 겨룬다")

	print("[양자]")
	_start([])
	_check(H.can_adopt(G), "자녀가 없으면 들일 수 있다")
	print("    ", H.adopt(G, ""))
	var kid: Array = H.kids(G, G.hero)
	_check(kid.size() == 1 and H.can_school(G, kid[0]["id"]) and not H.can_adopt(G), "양자를 가르칠 수 있다")

	print("[손주]")
	k = _start([30])
	var gk: Dictionary = G._make_child(G.people[k[0]], G.year())
	gk["st"] = "act"
	G.kill_gen(k[0], "세상을 떠났다")
	_check(H.choose(G, G.hero) == gk["id"], "자녀가 없으면 손주가 잇는다")

	print("[태자]")
	k = _start([30, 26])
	for id in [G.hero] + k:
		G.people[id]["royal"] = true
	G.facs["joseon"]["ruler"] = G.hero
	H.name_heir(G, k[1])
	G.kill_gen(G.hero, "세상을 떠났다")
	G.follow_line()
	_check(G.facs["joseon"]["ruler"] == k[1] and G.hero == k[1], "왕이 세운 태자가 왕위와 가문을 함께 잇는다")

	print("실패 %d" % bad)
	quit(1 if bad else 0)

## 아무것도 하지 않고 오래 돌려도 이야기가 이어지는가
func _long() -> void:
	for s in [["silla", "four_kingdoms"], ["goryeo", "goryeo"], ["joseon", "joseon"], ["joseon", "modern"]]:
		var gens := 0
		var parts := 0
		var runs := 0
		for run in 3:
			_start([25, 21, 10], s[0], s[1])
			G.fixity = "yeonui"
			var last: String = G.hero
			var lead: String = G.lead
			for i in 240:
				if i % 40 == 0:
					G.people[G.hero]["gold"] += 200
					G.hero_act("child")
				await G.end_turn()
				G.pending_choices.clear(); G.stories.clear(); G.reports.clear()
				if G.hero != last:
					gens += 1
					last = G.hero
				if G.over:
					break
			runs += 1
			parts += G.chron.filter(func(x): return "후계를 다투고" in x["t"]).size()
			_check(G.lead == lead, "%s %s %s" % [s[1], G.date_str(), G.mode_label()])
		print("    %s: 대물림 %d, 갈라섬 %d (%d판)" % [s[1], gens, parts, runs])
	print("실패 %d" % bad)
	quit(1 if bad else 0)
