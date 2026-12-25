extends SceneTree
## 왕의 성격과 곳간 시험: 기록과 해, 가상의 왕, 바칠 규정, 궁궐 살림, 고집의 세 가지 답, 묵은 곡식, 저장, 화면.
## 실행: godot --headless --path . --script res://tests/kings_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/kings_test.gd -- shot

var bad := 0
var G
var R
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
		if ch is Control and ch.tooltip_text != "":
			out.append(ch.tooltip_text)   # (i)에 담긴 설명
		_texts(ch, out)
	return out

func _snap(name: String) -> void:
	if not "shot" in OS.get_cmdline_user_args():
		return
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://kings_%s.png" % name)

## 이 사람을 왕으로 앉히고 해를 맞춘다
func _crown(f: String, id: String, y: int) -> void:
	G.t = (y - G.start_year) * 4
	G.people[id]["st"] = "act"
	G.people[id]["f"] = f
	G.facs[f]["ruler"] = id

func _data() -> void:
	var D = root.get_node("GameData")
	var ids := {}
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon"]:
		G.new_game({"four_kingdoms": "baekje", "north_south": "silla"}.get(era, era), era)
		for k in R.data()["kings"]:
			if G.people.has(k["id"]) and G.people[k["id"]]["name"] == k["name"]:
				ids[k["name"]] = era
	for k in R.data()["kings"]:
		_check(ids.has(k["name"]) and R.data()["kinds"].has(k["kind"]) and not k["sources"].is_empty(), "%s: 인물이 있고 성격과 출처가 있다" % k["name"])

func _run() -> void:
	for i in 10:
		await process_frame
	main = current_scene
	G = root.get_node("Game")
	G.met_path = ""
	R = load("res://scripts/core/royal.gd")
	_data()

	# 해를 따라 달라지는 기록
	G.new_game("joseon", "joseon")
	_crown("joseon", "js10", 1495)
	_check(R.kind(G, "joseon") == "normal", "연산군은 처음에는 보통이다")
	G.t = (1499 - G.start_year) * 4
	_check(R.kind(G, "joseon") == "lavish", "1498년부터 사치스럽다")
	G.t = (1505 - G.start_year) * 4
	_check(R.kind(G, "joseon") == "tyrant", "1504년부터 포악하다")
	var inner: Dictionary = G.cities_of("joseon").filter(func(c): return not G.on_border(c))[0]
	_check(is_equal_approx(G.tribute_rule(inner), 0.7), "포악한 왕은 안쪽 성에서 70%를 걷는다")
	_crown("joseon", "js04", 1430)
	_check(is_equal_approx(G.tribute_rule(inner), 0.4), "어진 왕은 40%를 걷는다")
	G.hero = "js10"
	_crown("joseon", "js10", 1505)
	_check(R.kind(G, "joseon") == "normal", "주인공이 왕이면 성격이 없다")
	G.hero = ""

	# 가상의 왕: 늘 같은 성격, 능력이 높을수록 어질다
	var good := 0
	var evil := 0
	for i in 400:
		var hi := {"id": "fx%d" % i, "name": "가상", "s": [50, 50, 50, 90, 90]}
		var lo := {"id": "fx%d" % i, "name": "가상", "s": [50, 50, 50, 25, 25]}
		good += 1 if R._born(hi) in ["kind", "frugal"] else 0
		evil += 1 if R._born(lo) in ["lavish", "tyrant"] else 0
		if R._born(hi) != R._born(hi.duplicate(true)):
			_check(false, "같은 사람의 성격이 흔들린다")
	_check(good > 200 and evil > 200, "재주가 좋은 왕은 어질거나 검소하고(%d/400), 모자란 왕은 사치하거나 포악하기 쉽다(%d/400)" % [good, evil])

	# 궁궐 살림과 고집
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	var F: Dictionary = G.facs["joseon"]
	F["gold"] = 50000; F["food"] = 50000
	F.erase("whim_t")
	var inc: Dictionary = R.income(G, "joseon")
	R.season(G)
	_check(F["gold"] == 50000 - roundi(inc["gold"] * 0.1), "봄에 궁궐 살림으로 수입의 10%가 나간다")
	_check(F.has("whim") and F["whim"]["gold"] == roundi(inc["gold"] * 0.5), "포악한 왕은 두 해 몫(수입의 절반)을 쓰려 한다")
	_check(R.options(G).size() == 3, "세 가지로 답할 수 있다")

	# 저장하고 불러와도 고집이 남는다
	G.save_game()
	G.load_game()
	F = G.facs["joseon"]
	_check(F.has("whim") and R.options(G).size() == 3 and "금 %d" % roundi(inc["gold"] * 0.5) in R.options(G)[0][1], "저장한 고집을 이어서 묻는다")
	main._ensure_map()
	main._enter_game()

	# 창으로 묻고, 고른 대로 된다
	main._show_whim()
	for i in 5:
		await process_frame
	var said := "\n".join(_texts(root, []))
	_check("왕의 뜻대로 한다" in said and "곳간을 열지 않는다" in said, "창에 고를 거리가 나온다")
	await _snap("whim")
	for w in root.find_children("*", "AcceptDialog", true, false):
		w.queue_free()
	await process_frame

	var w: Dictionary = F["whim"].duplicate()
	var gold: int = F["gold"]
	var loy: int = inner["loy"]
	inner = G.cities[inner["id"]]
	loy = inner["loy"]
	R.answer(G, "let")
	_check(F["gold"] == gold - int(w["gold"]) and inner["loy"] == loy - 3 and not F.has("whim"), "뜻대로 두면 금이 나가고 민심이 내린다")
	F["whim"] = w.duplicate()
	gold = F["gold"]
	var man: Dictionary = R.voice(G)
	man["loy"] = 80
	R.answer(G, "lock")
	_check(F["gold"] == gold and man["loy"] == 74, "곳간을 잠그면 금은 그대로고 신하의 충성이 내린다")
	var heard := 0
	var ignored := 0
	for i in 200:
		F["whim"] = w.duplicate()
		F["gold"] = 50000
		man = R.voice(G)
		man["loy"] = 80
		R.answer(G, "calm")
		if man["loy"] == 80 and F["gold"] == 50000 - roundi(int(w["gold"]) * 0.35):
			heard += 1
		elif man["loy"] == 60 and F["gold"] == 50000 - int(w["gold"]):
			ignored += 1
	_check(heard > 0 and ignored > 0 and heard + ignored == 200, "말리면 듣거나(%d) 벌한다(%d)" % [heard, ignored])
	F["whim"] = w.duplicate()
	G.facs["joseon"]["ruler"] = "js04"
	F["gold"] = 50000
	R.answer(G, "let")
	_check(F["gold"] == 50000, "그사이 왕이 바뀌면 고집은 없던 일이 된다")

	# 묵은 곡식: 두 해 치까지는 그대로, 넘으면 30%
	G.t = (1430 - G.start_year) * 4 + 2
	inc = R.income(G, "joseon")
	F["gold"] = inc["gold"] * 2; F["food"] = inc["food"] * 2
	R.season(G)
	_check(F["gold"] == inc["gold"] * 2 and F["food"] == inc["food"] * 2, "두 해 치까지는 축나지 않는다")
	F["food"] = inc["food"] * 3; F["gold"] = inc["gold"] * 3
	R.season(G)
	_check(absi(F["food"] - roundi(inc["food"] * 2.7)) <= 1 and absi(F["gold"] - roundi(inc["gold"] * 2.7)) <= 1, "넘은 몫의 30%가 축난다")
	G.t = 2
	F["food"] = inc["food"] * 3
	R.season(G)
	_check(F["food"] == inc["food"] * 3, "첫 해에는 축나지 않는다")
	gold = F["gold"]
	_check(R.spend(G, "joseon", 99999999, 5) == [gold, 5] and F["gold"] == 0, "있는 만큼만 나간다")

	# 화면: 성격과 기록
	_crown("joseon", "js04", 1430)
	main.selected = ""
	main._refresh()
	said = "\n".join(_texts(main.hud, []))
	_check("어진 왕" in said and "1423년" in said, "나라 화면에 성격과 기록이 나온다")
	await _snap("nation")

	# 성주: 왕이 바뀌면 규정이 달라진 것을 알린다
	G.new_game("joseon", "joseon")
	var king: String = G.facs["joseon"]["ruler"]
	var g: Dictionary = G.gens_of("joseon").filter(func(x): return x["clan"] != null and x["id"] != king)[0]
	G.start_clan(str(g["clan"]), g["id"])
	g["c"] = inner["id"]
	inner = G.cities[inner["id"]]
	inner["lord"] = g["id"]
	G.sync_fief()
	var n: int = G.log_lines.size()
	_crown("joseon", "js10", 1505)
	G._note_edge(inner)
	_check(G.log_lines.size() == n + 1 and "70%" in G.log_lines[-1]["t"], "왕이 바뀌면 규정을 알린다: " + G.log_lines[-1]["t"])
	F = G.facs["joseon"]
	F["gold"] = 30000
	F.erase("whim_t")
	R.season(G)
	main.selected = inner["id"]
	main._refresh()
	said = "\n".join(_texts(main.hud, []))
	_check("포악한 왕" in said and "규정대로 (70%)" in said, "성주의 성 화면에 왕의 성격과 70%가 나온다")
	await _snap("fief")
	_check(not F.has("whim") and F["gold"] < 25000, "컴퓨터가 다스리는 나라에서는 묻지 않고 왕의 뜻대로 된다 (남은 금 %d)" % F["gold"])

	print("KINGS_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
