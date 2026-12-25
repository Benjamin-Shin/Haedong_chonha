extends SceneTree
## 도전의 어려움을 재는 도구: godot --headless --path . --script res://tests/trials_probe.gd -- <도전 id> <몇 판> [씨앗] [갈림길마다 고를 번호. 예: 0,0,1] [throne(왕위 다툼에 나선다) | social(교류를 먼저 한다)]
## 옛 시대의 나라는 컴퓨터가 대신 다스리고, 주인공은 단순한 규칙으로 움직인다. 사람보다 못 두는 것을 감안해 읽는다.

var picks: Array = []
var how := ""

func _init() -> void:
	await process_frame
	var G = root.get_node("Game")
	var T = load("res://scripts/core/trials.gd")
	var a := OS.get_cmdline_user_args()
	var id: String = a[0]
	var d: Dictionary = T.def(id)
	var s0 := int(a[2]) if a.size() > 2 else 1
	picks = Array(a[3].split(",")).map(func(x): return int(x)) if a.size() > 3 else []
	how = a[4] if a.size() > 4 else ""
	for i in int(a[1]):
		seed(s0 + i)
		if d["start"]["mode"] == "corp":
			_corp(T, d, s0 + i)
		else:
			await _old(G, T, d)
	quit()


func _corp(T, d: Dictionary, sd: int) -> void:
	var C = load("res://scripts/core/corp.gd")
	C.use_world("", d["era"])
	var c = T.start_corp(d["id"])
	c.rng.seed = sd
	var bot = load("res://tests/corp_test.gd").new()
	var far = load("res://tests/future_test.gd").new()
	while T.live(c):
		while not c.prompts.is_empty():
			c.resolve(0)
		c.stories.clear()
		c.births.clear()
		if c.stage == "future":
			far.plan(c, "mars")
		bot._play_turn(c, true)
		c.end_turn()
	bot.free()
	far.free()
	print("RUN %s 메달 %d · %d년 · 재계 %d위 · 빚 %d · 끝 %s" % [d["id"], c.trial["medal"], c.year(), c.rank(c.me), c.debt(c.firm()), c.over])


func _old(G, T, d: Dictionary) -> void:
	await T.start(G, d["id"])
	var k := 0
	var n0: int = G.cities_of(G.player).size()
	var AI = load("res://scripts/core/ai.gd")
	while T.live(G):
		if G.commands_nation():
			AI.run(G, G.player)
		if G.hero != "":
			_hero(G)
		await G.end_turn()
		G.reports.clear()
		while not G.pending_choices.is_empty():
			var fk: Dictionary = G.pending_choices[0]
			var i: int = picks[k] if k < picks.size() else 0
			if fk.has("person"):
				k += 1
			G.resolve_fork(fk, mini(i, fk["alts"].size()))
		await G.run_sea()
		G.stories.clear()
		T.check(G)
		if how == "log" and G.t % 20 == 0:
			var h2: Dictionary = G.people.get(G.hero, {})
			print("  %d %s %d세 %s %s 벼슬%d 공%d 금%d" % [G.year(), h2.get("name"), G.age(h2), h2.get("st"), h2.get("cls"), h2.get("off"), h2.get("merit"), h2.get("gold")], " · ", G.trial["heads"], "세대 · ", load("res://scripts/core/affairs.gd").goal(G))
	var h: Dictionary = G.people.get(G.hero, {})
	print("RUN %s 메달 %d · %d년 · 성 %d→%d · 주인공 %s 벼슬 %d 재산 %d 위세 %d 세대 %d · %s" % [d["id"], G.trial["medal"], G.year(), n0, G.cities_of(G.player).size(),
		h.get("name", "-"), h.get("off", 0), h.get("gold", 0), G.prestige(G.lead) if G.hero != "" else 0, G.trial["heads"], G.trial["marks"].keys() + G.facts.keys().filter(func(x): return x.begins_with("lss") or x.begins_with("bw"))])


func _hero(G) -> void:
	var A = load("res://scripts/core/affairs.gd")
	var P = load("res://scripts/core/princes.gd")
	# 찾아온 일은 큰일부터, 목숨을 걸지 않는 첫 답으로 맡는다
	var cards: Array = G.affairs["cards"].duplicate()
	cards.sort_custom(func(x, y): return A.def(x["id"]).has("big") and not A.def(y["id"]).has("big"))
	for c in cards:
		var os: Array = A.def(c["id"]).get("opts", [])
		for i in os.size():
			if not os[i].get("risk", false) and A.answer(G, c, i) != "":
				break
	if how == "throne":
		if P.side(G) != G.hero:
			P.take_side(G, G.hero)
		P.help(G)
		P.plead(G)
	for i in 3:
		if G.hero_ap <= 0:
			return
		var can: Array = G.hero_actions().filter(func(x): return x[3]).map(func(x): return x[0])
		for w in (["socialize", "faction"] if how == "social" else []) + ["freedom", "flee", "child", "serve", "enlist", "become_merchant", "donate", "duty", "trade", "craft", "farm", "teach", "labor", "train"]:
			if w in can:
				var said: String = G.hero_act(w)
				if how == "trace" and G.year() < 1410:
					print("    ", G.date_str(), " ", w, " ", said, " 금", G.people[G.hero]["gold"])
				break
