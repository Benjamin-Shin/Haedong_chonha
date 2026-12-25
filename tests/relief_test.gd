extends SceneTree
## 구휼과 전쟁 복구 시험: 피폐해진 성, 묻는 때, 고르는 길, 성주의 청, 왕의 성격, 재해의 새 답, 저장, 화면.
## 실행: godot --headless --path . --script res://tests/relief_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/relief_test.gd -- shot

var bad := 0
var G
var L
var W
var main

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _texts(n: Node, out: Array) -> Array:
	for ch in n.get_children():
		if ch.is_queued_for_deletion():
			continue
		if ch is Button or ch is Label:
			out.append(ch.text)
		elif ch is RichTextLabel:
			out.append(ch.get_parsed_text())
		_texts(ch, out)
	return out

func _snap(name: String) -> void:
	if not "shot" in OS.get_cmdline_user_args():
		return
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://relief_%s.png" % name)

## 기록으로 성격이 정해진 왕을 앉힌다
func _crown(id: String, y: int) -> void:
	G.t = (y - G.start_year) * 4 + 1
	G.people[id]["st"] = "act"
	G.people[id]["f"] = "joseon"
	G.facs["joseon"]["ruler"] = id

## 성 몇 곳을 싸움으로 무너뜨린다
func _wreck(list: Array) -> void:
	for c in list:
		c["def"] = 400
		c["loy"] = 50
		c.erase("taxfree")
		L.scar(G, c, 600.0, false)

func _again(list: Array) -> Dictionary:
	_wreck(list)
	G.facs["joseon"].erase("mend_t")
	G.facs["joseon"].erase("mends")
	L.season(G)
	return L.asks(G)[0]

func _run() -> void:
	for i in 10:
		await process_frame
	main = current_scene
	G = root.get_node("Game")
	G.met_path = ""
	L = load("res://scripts/core/relief.gd")
	W = load("res://scripts/core/woes.gd")
	seed(3)
	G.new_game("joseon", "joseon")
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	var F: Dictionary = G.facs["joseon"]
	var some: Array = G.cities_of("joseon").slice(0, 4)
	var a: Dictionary = some[0]
	F["gold"] = 50000

	# 피폐해진 성
	a["def"] = 590
	L.scar(G, a, 600.0, false)
	_check(not a.has("scar"), "성벽이 조금 상한 것은 그대로 둔다")
	L.scar(G, a, 600.0, true)
	_check(a["scar"]["def"] == 10, "함락한 성은 성벽이 덜 상했어도 돌본다")
	a["def"] = 400
	L.scar(G, a, 590.0, false)
	_check(a["scar"]["def"] == 200, "거듭 맞으면 피해가 쌓인다")
	var other: Dictionary = G.cities.values().filter(func(c): return c["f"] != "joseon")[0]
	L.scar(G, other, 600.0, true)
	_check(not other.has("scar"), "남의 나라 성은 세지 않는다")

	# 묻는 때: 한 해에 한 번
	var ask: Dictionary = _again(some)
	_check(ask["cities"].size() == 4 and not ask["fief"], "나라를 맡으면 무너진 성을 모아 한 번에 묻는다")
	_check(L.options(G, ask).map(func(o): return o["id"]) == ["rich", "mend", "few", "tax", "leave"], "다섯 가지로 답할 수 있다")
	L.answer(G, ask, "mend")
	_wreck([a])
	L.season(G)
	_check(L.asks(G).is_empty() and a.has("scar"), "같은 해에는 다시 묻지 않는다")
	G.t += 4
	L.season(G)
	_check(L.asks(G).size() == 1, "한 해가 지나면 묻는다")
	G.t += 9
	F.erase("mend_t")
	L.season(G)
	_check(L.asks(G).is_empty() and not a.has("scar"), "답하지 않으면 미룬 것이 되고 피해는 잊힌다")

	# 고르는 길
	ask = _again(some)
	var n: int = L.cost(G, ask["cities"])
	var gold: int = F["gold"]
	L.answer(G, ask, "mend")
	_check(F["gold"] == gold - n and a["def"] == 520 and a["loy"] == 56 and L.asks(G).is_empty(), "급한 곳부터 고치면 금 %d이(가) 나가고 성벽 60%%가 돌아온다" % n)
	ask = _again(some)
	n = L.cost(G, ask["cities"])
	gold = F["gold"]
	L.answer(G, ask, "rich")
	_check(F["gold"] == gold - n * 3 and a["def"] == 600 and a["loy"] == 62, "넉넉히 고치면 성벽이 모두 돌아온다")
	ask = _again(some)
	var few: Array = L._few(ask["cities"])
	L.answer(G, ask, "few")
	_check(few.size() == 2 and some.filter(func(c): return c["def"] == 600).size() == 2 and some.filter(func(c): return c["loy"] == 48).size() == 2, "심한 성만 고르면 나머지는 민심이 내린다")
	ask = _again(some)
	L.answer(G, ask, "tax")
	_check(a.get("taxfree", false) and a["loy"] == 54, "세금을 덜어 줄 수 있다")
	ask = _again(some)
	F["gold"] = 0
	_check(L.options(G, ask).filter(func(o): return o["ok"]).map(func(o): return o["id"]) == ["tax", "leave"], "금이 없으면 덜어 주거나 미룰 수만 있다")
	F["gold"] = 50000

	# 저장
	G.save_game()
	G.load_game()
	F = G.facs["joseon"]
	some = some.map(func(c): return G.cities[c["id"]])
	a = some[0]
	_check(L.asks(G).size() == 1 and L.options(G, L.asks(G)[0]).size() == 5 and L.cost(G, L.asks(G)[0]["cities"]) == n, "저장한 물음을 이어서 묻는다")

	# 창
	main._ensure_map()
	main._enter_game()
	main._show_mends()
	for i in 5:
		await process_frame
	var said := "\n".join(_texts(root, []))
	_check("넉넉히 고친다" in said and "가장 심한 성만" in said, "창에 고를 거리가 나온다")
	await _snap("mend")
	F.erase("mends")
	for d in root.find_children("*", "AcceptDialog", true, false):
		d.queue_free()
	await process_frame

	# 실제 싸움에서 이어진다
	for c in G.cities.values():
		c.erase("scar")
	var foe: Dictionary = {}
	var mine: Dictionary = {}
	for c in G.cities_of("joseon"):
		for o in G.neighbors(c["id"]):
			if o["f"] != "joseon" and o["f"] != "":
				foe = o
				mine = c
	foe["tr"] = 90000
	foe["train"] = 100
	mine["tr"] = 1500
	mine["def"] = 500
	G._meet_battle({"af": foe["f"], "df": "joseon", "tgt": mine["id"], "win": false, "captives": [], "A": {"g": ""}, "D": {"g": "", "def": 700}})
	_check(mine["scar"]["def"] == 200, "싸움이 끝나면 무너진 성벽을 적는다")
	mine.erase("scar")

	# 재해: 어려운 성에만 연다
	var w := {"id": "x", "k": "drought", "big": true, "f": "joseon", "at": G.t, "st": "hit", "cities": some.map(func(c): return c["id"]), "spread": 0, "left": 0, "soft": 0, "again": true, "ask": true}
	for i in 4:
		some[i]["loy"] = 50 + i
	F["food"] = 90000
	G.woes = [w]
	_check(W.options(G, w).any(func(o): return o["id"] == "few"), "재해에서도 어려운 성만 고를 수 있다")
	W.answer(G, w, "few")
	_check(some.map(func(c): return c["loy"]) == [60, 61, 52, 53], "민심이 낮은 두 성만 먹인다")
	_check(G.woes.size() == 1 and G.woes[0]["cities"].size() == 2 and G.woes[0]["soft"] == 2 and not G.woes[0].get("ask", false), "나머지는 뒤끝이 남는다")
	G.woes.clear()

	# 성주: 왕에게 청한다
	G.new_game("joseon", "joseon")
	G.stories.clear()
	var g: Dictionary = G.gens_of("joseon").filter(func(x): return x["clan"] != null and x["id"] != G.facs["joseon"]["ruler"])[0]
	G.start_clan(str(g["clan"]), g["id"])
	var home: Dictionary = G.cities[a["id"]]
	g["c"] = home["id"]
	home["lord"] = g["id"]
	G.sync_fief()
	var plain: String = G.facs["joseon"]["ruler"]
	_check(home.has("store") and not G.commands_nation(), "성주가 된다")
	F = G.facs["joseon"]
	F["gold"] = 50000
	F["food"] = 50000
	_crown("js04", 1430)
	var good: int = L.chance(G, 100, 0)
	_crown("js10", 1505)
	var evil: int = L.chance(G, 100, 0)
	_check(good >= 75 and evil <= 25 and good - evil >= 70, "어진 왕은 들어주고(%d%%) 포악한 왕은 거의 듣지 않는다(%d%%)" % [good, evil])
	F["gold"] = 10
	_check(L.chance(G, 100, 0) == 0, "나라 곳간이 비면 가망이 없다")
	F["gold"] = 50000
	_crown(plain, 1395)   # 기록이 없는 보통 왕
	var yes := 0
	var no := 0
	for i in 60:
		home.erase("scar")
		ask = _again([home])
		var own: int = home["store"]["gold"]
		gold = F["gold"]
		n = L.cost(G, ask["cities"])
		L.answer(G, ask, "beg")
		if home["def"] == 520 and F["gold"] == gold - n and home["store"]["gold"] == own and L.asks(G).is_empty():
			yes += 1
		elif ask["begged"] and home.has("scar") and F["gold"] == gold and not L.options(G, ask).any(func(o): return o["id"] == "beg"):
			no += 1
	_check(yes > 0 and no > 0 and yes + no == 60, "들어주면 나라 곳간에서 나가고(%d) 거절하면 다시 고른다(%d)" % [yes, no])
	F.erase("mends")
	home.erase("scar")
	_crown("js10", 1505)
	var B = load("res://scripts/core/bonds.gd")
	var was: int = B.bond(G, "js10", G.hero)
	while L.beg(G, 1, 0)["ok"]:
		pass
	_check(B.bond(G, "js10", G.hero) == was - 8, "포악한 왕은 청한 사람을 미워한다")
	_crown("js04", 1430)
	w = {"id": "y", "k": "drought", "big": true, "f": "joseon", "at": G.t, "st": "hit", "cities": [home["id"]], "spread": 0, "left": 0, "soft": 0, "again": true, "ask": true}
	G.woes = [w]
	home["store"]["food"] = 0
	home["loy"] = 50
	var food: int = F["food"]
	_check(W.options(G, w)[0]["id"] == "beg", "재해를 겪은 성주는 곡식을 청할 수 있다")
	for i in 30:
		w.erase("begged")
		W.answer(G, w, "beg")
		if not w.has("begged"):
			break
	_check(F["food"] < food and home["loy"] == 60 and home["store"]["food"] == 0 and G.woes.is_empty(), "나라 곳간의 곡식으로 먹인다")

	# 컴퓨터 왕이 나머지 성을 성격대로 고친다
	var rest: Array = G.cities_of("joseon").filter(func(c): return not c.has("store")).slice(0, 20)
	var fixed := []
	for x in [["js04", 1430], ["js10", 1505]]:
		_crown(x[0], x[1])
		F["gold"] = 90000
		F.erase("mend_t")
		_wreck(rest)
		L.season(G)
		fixed.append(rest.filter(func(c): return c["def"] > 400).size())
	_check(fixed[0] >= 14 and fixed[1] <= 5, "왕의 성격대로 고쳐 준다 (어진 왕 %d곳, 포악한 왕 %d곳)" % fixed)

	print("RELIEF_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
