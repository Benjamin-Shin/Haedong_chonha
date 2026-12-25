extends SceneTree
## 첩보 시험: 무엇이 보이는가, 지력 높은 사람이 있으면 어려워짐, 성공과 실패, 기한, 주인이 바뀔 때, 저장, 건의와 외교에 새지 않음, 화면.
## 실행: godot --headless --path . --script res://tests/spy_test.gd
## 화면도 찍기: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/spy_test.gd -- shot [en]

var bad := 0
var main

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	for i in 6:
		await process_frame
	if "shot" in OS.get_cmdline_user_args():
		await create_timer(0.4).timeout
		root.get_texture().get_image().save_png("user://spy_%s.png" % name)

func _close() -> void:
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.hide()
	for i in 4:
		await process_frame

## 화면에 지금 적힌 글을 모두 모은다
func _words(n: Node) -> String:
	var out := ""
	for x in n.find_children("*", "", true, false):
		if x.is_queued_for_deletion():
			continue
		if x is Label or x is RichTextLabel or x is Button:
			out += x.text + "\n"
		if x is OptionButton:
			for i in x.item_count:
				out += x.get_item_text(i) + "\n"
	return out

func _run() -> void:
	seed(5)
	await process_frame
	await process_frame
	main = current_scene
	var Game = root.get_node("Game")
	var Data = root.get_node("GameData")
	var S = load("res://scripts/core/spy.gd")
	var C = load("res://scripts/core/campaign.gd")
	Game.met_path = ""
	if "en" in OS.get_cmdline_user_args():
		load("res://scripts/core/i18n.gd").set_lang("en")
	Game.new_game("baekje", "four_kingdoms")
	Game.stories.clear()
	main.sel_era = "four_kingdoms"
	main._ensure_map()
	main._enter_game()
	var me := "baekje"

	# 1. 무엇이 보이는가
	var cid := ""
	var src := ""
	for c in Game.cities_of(me):
		for o in Game.neighbors(c["id"]):
			if o["f"] != me and not Game.allied(me, o["f"]) and cid == "":
				cid = o["id"]; src = c["id"]
	var c: Dictionary = Game.cities[cid]
	_check(S.sees(Game, src) and not S.sees(Game, cid), "우리 성은 보이고 남의 성은 가려진다")
	Game.ally[Game.key(me, c["f"])] = true
	_check(S.sees(Game, cid), "동맹의 성은 보인다")
	Game.ally.erase(Game.key(me, c["f"]))
	Game.lords[c["f"]] = {"to": me, "since": 551}
	_check(S.sees(Game, cid), "속국의 성은 보인다")
	Game.lords = {me: {"to": c["f"], "since": 551}}
	_check(not S.sees(Game, cid), "종주국의 성은 가려진다")
	Game.lords = {}

	# 2. 지력이 높은 사람이 있으면 어렵다
	for g in Game.gens_in(cid, c["f"]):
		g["s"][2] = 40
	var men: Array = S.agents(Game)
	var spy: Dictionary = men[0]
	_check(not men.is_empty() and men.all(func(g): return g["f"] == me and g["id"] != Game.facs[me]["ruler"]), "왕이 아닌 우리 신하를 보낸다")
	var last := 101
	if Game.gens_in(cid, c["f"]).is_empty():
		var o: Dictionary = Game.gens_of(c["f"]).filter(func(g): return g["st"] == "act")[0]
		o["c"] = cid
	var w: Dictionary = Game.gens_in(cid, c["f"])[0]
	for v in [40, 65, 80, 95]:
		w["s"][2] = v
		var p: int = S.chance(Game, spy, cid)
		_check(p < last, "지력 %d인 사람이 있으면 가망 %d%%" % [v, p])
		last = p
	w["s"][2] = 95
	var p95: int = S.chance(Game, spy, cid)
	w["s"][2] = 90
	_check(S.chance(Game, spy, cid) == p95, "가망으로 정확한 지력을 알 수 없다")
	Game.diff["dip"] = "hard"
	_check(S.chance(Game, spy, cid) == maxi(5, p95 - 10), "난이도가 가망에 든다")
	Game.diff.erase("dip")

	# 3. 가려진 화면에 수와 사람이 새지 않는다
	c["tr"] = 17770; c["pop"] = 456780; c["def"] = 377; c["train"] = 59; w["name"] = "숨은이"
	main.selected = cid
	main._refresh()
	await _snap("hidden")
	var t: String = _words(main.side_box) + _words(main.side_low)
	_check(not "1.8만" in t and not "45.7만" in t and not "377" in t and not "숨은이" in t and "첩보" in t, "성 화면")
	main._attack_dialog(src, cid)
	await _snap("attack_hidden")
	t = _words(main.ui)
	_check("승산을 알 수 없음" in t and not "17770" in t and not "숨은이" in t and not "(성공" in t, "출진 창")
	await _close()
	main._on_diplomacy()
	await _snap("diplomacy")
	t = _words(main.ui)
	_check("소문" in t and not main.map_view._fmt(Game.total_troops(c["f"])) in t, "외교 창")
	await _close()
	var r1: float = S.ratio(Game, c["f"])
	c["tr"] += 300
	_check(r1 == S.ratio(Game, c["f"]), "가망으로 나라의 병력을 셈할 수 없다")

	# 4. 보내기: 고르는 창, 실패, 성공
	main._on_spy(cid)
	await _snap("pick")
	await _close()
	var F: Dictionary = Game.facs[me]
	F["gold"] = 5000
	var won := 0
	var caught := 0
	var n := 0
	for i in 300:
		Game.intel.clear()
		for g in Game.gens_of(me):
			g.erase("spy_t"); g.erase("held_t")
		F["gold"] = 5000
		var rel: int = Game.get_rel(me, c["f"])
		var res: Dictionary = S.send(Game, cid, spy["id"])
		n += 1
		if F["gold"] != 5000 - S.COST or res["ok"] != S.sees(Game, cid) or S.block(Game, cid) == "":
			_check(false, "보낸 뒤의 셈")
		if res["ok"]:
			won += 1
		elif spy.has("held_t"):
			caught += 1
			if Game.get_rel(me, c["f"]) != maxi(-100, rel + S.ANGER) or S.agents(Game).has(spy):
				_check(false, "붙잡힌 뒤의 셈")
		Game.set_rel(me, c["f"], 0)
	_check(absf(won * 100.0 / n - S.chance(Game, spy, cid)) < 10, "가망 %d%%, 실제 %d%%" % [S.chance(Game, spy, cid), won * 100 / n])
	_check(absf(caught / float(n - won) - S.CAUGHT) < 0.12, "실패한 이의 절반쯤 붙잡힌다")
	Game.intel.clear()
	spy.erase("spy_t"); spy.erase("held_t")
	F["gold"] = 50
	_check(S.block(Game, cid) != "" and S.send(Game, cid, spy["id"]).is_empty(), "금이 없으면 못 보낸다")
	F["gold"] = 5000

	# 5. 알아낸 뒤
	S.reveal(Game, cid, S.LAST)
	main._refresh()
	await _snap("seen")
	t = _words(main.side_box) + _words(main.side_low)
	_check("1.8만" in t and "숨은이" in t and "알아낸 사정" in t, "알아낸 성은 모두 보인다")
	main._attack_dialog(src, cid)
	await _snap("attack_seen")
	_check("승산 " in _words(main.ui), "승산이 나온다")
	await _close()
	Game.t += S.LAST - 1
	_check(S.sees(Game, cid) and S.left(Game, cid) == 1, "마지막 계절까지 보인다")
	Game.t += 1
	_check(not S.sees(Game, cid), "기한이 지나면 가려진다")
	S.reveal(Game, cid, S.LAST)
	var was: String = c["f"]
	c["f"] = Data.faction_ids().filter(func(f): return f != was and f != me and not Game.allied(me, f) and Game.facs[f]["alive"])[0]
	_check(not S.sees(Game, cid), "주인이 바뀌면 가려진다")
	c["f"] = was

	# 6. 저장
	Game.save_game()
	Game.intel = {}
	Game.load_game()
	c = Game.cities[cid]
	_check(S.sees(Game, cid) and Game.intel[cid]["until"] is int, "저장하고 불러와도 남는다")

	# 7. 쳐 본 성은 그 계절 동안 보인다
	Game.intel.clear()
	c["tr"] = 200000
	Game.cities[src]["tr"] = 5000
	Game.battle_ui = Callable()   # 창을 띄우지 않고 자동으로 치른다
	var res: Dictionary = await Game.attack(Game.cities[src], c, "", 1000)
	_check(not res["win"] and S.left(Game, cid) == 1, "쳐 본 성")
	Game.intel.clear()

	# 8. 벼슬아치 주인공: 스스로 가고 재산을 쓴다. 출전 건의에 새지 않는다
	Game.new_game("silla", "four_kingdoms")
	var ruler: String = Game.facs["silla"]["ruler"]
	var h: Dictionary = Game.gens_of("silla").filter(func(g): return g["id"] != ruler and g["clan"] != null and str(g["clan"]) != "")[0]
	Game.start_clan(str(h["clan"]), h["id"])
	Game.pv(h)
	h["off"] = 2; h["d"] = 3000; h["c"] = Game.capital("silla"); h["gold"] = 300
	for x in Game.cities_of("silla"):
		if x.get("lord", "") == h["id"]:
			x.erase("lord")
	_check(S.agents(Game) == [h] and S.purse(Game) == h, "벼슬아치는 스스로 간다")
	var rs: Array = C.routes(Game)
	rs = rs.filter(func(r): return not r["known"])   # 동맹인 백제의 성은 보인다
	_check(not rs.is_empty() and rs.all(func(r): return r["odds"] == 0.5), "모르는 성의 승산")
	var r: Dictionary = rs[0]
	var n0: int = r["n"]
	Game.cities[r["tgt"]]["tr"] += 100
	_check(C.routes(Game).any(func(x): return x["src"] == r["src"] and x["tgt"] == r["tgt"] and x["n"] == n0), "모으는 군사로 병력이 새지 않는다")
	main._ensure_map()
	main._enter_game()
	Game.stories.clear()
	main._on_campaign()
	await _snap("campaign")
	_check("병력과 승산을 모름" in _words(main.ui) and not "승산 50%" in _words(main.ui), "출전 건의 창")
	await _close()
	S.reveal(Game, r["tgt"], 4)
	_check(C.routes(Game).any(func(x): return x["tgt"] == r["tgt"] and x["known"]), "알아내면 승산이 나온다")
	Game.intel.clear()
	h["st"] = "free"
	h["c"] = r["tgt"]
	_check(S.sees(Game, r["tgt"]) and S.block(Game, cid) != "", "재야는 머무는 성만 본다")
	await _prowl(Game, Data, S)
	print("SPY_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)


## 우리 성에 오는 첩자: 가망, 들킨 때와 들키지 않은 때, 처분, 창, 저장
func _prowl(Game, Data, S) -> void:
	var P = load("res://scripts/core/prowl.gd")
	Game.new_game("baekje", "four_kingdoms")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	var me := "baekje"
	Game.ally.clear()
	for f in Data.faction_ids():
		if f != me:
			Game.set_rel(me, f, -10)
	var ways: Array = P.targets(Game)
	_check(not ways.is_empty() and ways.all(func(x): return Game.cities[x["c"]]["f"] == me and x["f"] != me), "첩자가 올 수 있는 길")
	var way: Dictionary = ways[0]
	Game.set_rel(me, way["f"], 50)
	_check(not P.targets(Game).any(func(x): return x["f"] == way["f"]), "사이가 좋은 나라는 보내지 않는다")
	Game.set_rel(me, way["f"], -10)
	var g: Dictionary = P.agents(Game, way["f"])[0]
	var w: Dictionary = Game.gens_of(me).filter(func(x): return x["st"] == "act")[0]
	for x in Game.gens_in(way["c"], me):
		x["s"][2] = 30
	w["c"] = way["c"]
	w["s"][2] = 40
	var low: int = P.chance(Game, g, way["c"])
	w["s"][2] = 95
	var high: int = P.chance(Game, g, way["c"])
	_check(high < low, "지력이 높은 사람이 지키면 가망 %d%%에서 %d%%" % [low, high])
	var seen := {"ok": 0, "fled": 0, "caught": 0}
	for i in 400:
		Game.prowl = P.fresh()
		Game.log_lines.clear()
		P.come(Game, way["f"], way["c"], g["id"])
		var k: String = Game.prowl["ask"].get("k", "ok")
		seen[k] += 1
		if (k == "ok") != P.eyes(Game, way["f"], way["c"]) or (k == "ok") != Game.log_lines.is_empty():
			_check(false, "들키지 않으면 모르고, 들키면 안다")
		if k == "fled" and (Game.fname(way["f"]) in P.story(Game) or g["name"] in P.story(Game)):
			_check(false, "달아난 첩자의 나라가 샌다")
	_check(absf(seen["ok"] / 4.0 - high) < 8 and seen["fled"] > 100 and seen["caught"] > 100, "다녀간 결과 %s" % seen)

	# 처분
	var F: Dictionary = Game.facs[me]
	var ask := {"k": "caught", "c": way["c"], "w": w["id"], "f": way["f"], "who": g["id"], "home": g["c"]}
	Game.facs[way["f"]]["gold"] = 1000
	for id in ["free", "sell", "grill"]:
		Game.set_rel(me, way["f"], 0)
		Game.intel.clear()
		F["gold"] = 1000
		Game.prowl["ask"] = ask.duplicate()
		var said: String = P.answer(Game, id)
		var d := {"free": P.FREED, "sell": P.SOLD, "grill": P.GRILLED}
		_check(said != "" and Game.prowl["ask"].is_empty() and Game.get_rel(me, way["f"]) == d[id]
			and F["gold"] == (1000 + P.RANSOM if id == "sell" else 1000) and S.sees(Game, g["c"]) == (id == "grill"), said)
	Game.facs[way["f"]]["gold"] = 0
	Game.prowl["ask"] = ask.duplicate()
	_check(P.options(Game).filter(func(o): return o["ok"]).size() == 2, "금이 없는 나라에서는 몸값을 받지 못한다")

	# 창
	Game.facs[way["f"]]["gold"] = 1000
	main._show_prowl()
	await _snap("caught")
	var t := _words(main.ui)
	_check(g["name"] in t and "캐묻는다" in t and "몸값" in t, "붙잡은 첩자의 창")
	await _close()
	await _close()
	Game.prowl["ask"] = ask.duplicate()
	Game.prowl["ask"]["k"] = "fled"
	main._show_prowl()
	await _snap("fled")
	t = _words(main.ui)
	_check("놓쳤다" in t and Game.prowl["ask"].is_empty(), "달아난 첩자의 창")
	await _close()

	# 저장, 쉬는 동안, 답하지 않고 넘길 때
	Game.prowl["ask"] = ask.duplicate()
	Game.prowl["eyes"][way["c"]] = {"f": way["f"], "until": Game.t + 4}
	Game.save_game()
	Game.prowl = P.fresh()
	Game.load_game()
	_check(Game.prowl["ask"]["k"] == "caught" and P.eyes(Game, way["f"], way["c"]) and Game.prowl["t"] is int, "저장하고 불러와도 남는다")
	Game.t += 4
	_check(not P.eyes(Game, way["f"], way["c"]), "기한이 지나면 엿본 것이 쓸모없다")
	P.season(Game)
	_check(Game.prowl["ask"].is_empty(), "답하지 않고 넘기면 나라에서 처분한다")
	var came := 0
	Game.t = 40
	Game.prowl = P.fresh()
	for i in 400:
		Game.t += 1
		var was: int = Game.prowl["t"]
		P.season(Game)
		Game.prowl["ask"] = {}
		if Game.prowl["t"] != was:
			came += 1
			if was > 0 and Game.t - was < P.REST:
				_check(false, "쉬는 동안에 왔다")
	_check(came > 20 and came < 60, "백 해에 %d번 온다" % came)

	# 왕이 아닌 주인공: 왕이 처분하고, 그 성에 있으면 창으로 듣는다
	var h: Dictionary = Game.gens_of(me).filter(func(x): return x["st"] == "act" and x["id"] != Game.facs[me]["ruler"] and str(x["clan"]) != "")[0]
	Game.start_clan(str(h["clan"]), h["id"])
	h = Game.people[h["id"]]
	for i in 200:
		Game.prowl = P.fresh()
		P.come(Game, way["f"], h["c"], g["id"])
		if not Game.prowl["ask"].is_empty():
			_check(false, "왕이 처분하지 않았다")
		if not P.eyes(Game, way["f"], h["c"]) and Game.prowl["news"] == "":
			_check(false, "주인공에게 알리지 않았다")
	_check(true, "왕이 처분한다")
