extends SceneTree
## 주인공의 벼슬·성·머무는 곳이 바뀌면 사건 장면이 한 번, 한 장면으로 나오는지 본다.
## 실행: godot --headless --path . --script res://tests/posting_test.gd
var bad := 0
var G
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

## 거칠부를 사벌에 둔 새 판. lord면 그 성의 성주, 아니면 다른 사람이 성주
func _setup(off: int, lord: bool) -> Dictionary:
	G.new_game("silla")
	var g: Dictionary = G.pv(G.people["s02"])
	G.start_clan(g["clan"], "s02")
	g["st"] = "act"; g["f"] = "silla"; g["c"] = "sabeol"; g["off"] = off; g["merit"] = 0; g["d"] = 700; g["bone"] = "진골"
	var other: String = G.gens_of("silla").filter(func(o): return o["id"] != "s02" and G.facs["silla"]["ruler"] != o["id"])[0]["id"]
	G.people[other]["c"] = "sabeol"
	G.cities["sabeol"]["lord"] = "s02" if lord else other
	G.stories.clear()
	Posting.seen(G)
	return g

func _text(st: Dictionary) -> String:
	return "" if st.is_empty() else st["title"] + "\n" + st["lines"][0]["text"]

func _has(st: Dictionary, words: Array, what: String) -> void:
	var t := _text(st)
	for w in words:
		_check(w in t, "%s: '%s'이 없음\n%s" % [what, w, t])
	_check(not "(으)로" in t and not "이(가)" in t and not "을(를)" in t and not "은(는)" in t, what + ": 조사가 남음\n" + t)
	_check(Posting.take(G).is_empty(), what + ": 같은 일을 두 번 알림")

func _run() -> void:
	G = root.get_node("Game")
	G.met_path = ""
	seed(11)
	var cap := ""
	# 승진과 함께 도읍으로 옮긴다: 벼슬과 이동이 한 장면에
	var g := _setup(2, false)
	cap = G.cities[G.capital("silla")]["name"]
	_check(Posting.take(G).is_empty(), "바뀐 것이 없는데 알림")
	g["merit"] = 60
	Court.promote(G, g)
	var st := Posting.take(G)
	print(_text(st), "\n")
	_has(st, ["오르다", "벼슬:", "머무는 성: 사벌 → [b]%s" % cap, "도읍에서 일하는 자리"], "승진")
	# 왕의 부름에 응한다
	g = _setup(4, true)
	Court.season(G)
	Court.answer(G, "go")
	st = Posting.take(G)
	print(_text(st), "\n")
	_has(st, ["사벌 → [b]" + cap, "맡은 성: 사벌 → [b]없음", "직접 명령할 수 없습니다"], "부름")
	# 사양하면 벼슬만 바뀐다
	g = _setup(4, true)
	Court.season(G)
	Court.answer(G, "stay")
	_check(not "머무는 성" in _text(Posting.take(G)), "사양했는데 옮겼다고 함")
	# 상납을 끊어 쫓겨난다
	g = _setup(2, true)
	Posting.note(G, "s02", "봄 세금을(를) 왕에게 바치지 않았다.")
	Court.replace_lord(G, "sabeol")
	_has(Posting.take(G), ["봄 세금을 왕에게", "맡은 성: 사벌 → [b]없음"], "상납")
	# 성주가 된다 (까닭이 적히지 않아도 알린다)
	g = _setup(2, false)
	G.cities["sabeol"]["lord"] = "s02"
	_has(Posting.take(G), ["사벌의 성주가 되다", "맡은 성: 없음 → [b]사벌", "직접 명령할 수 있습니다"], "성주 임명")
	# 스스로 고른 이동은 알리지 않고, 다른 사람 일도 알리지 않는다
	g = _setup(2, false)
	G.hero_ap = 2
	G.hero_act("leave")
	G.hero_act("wander")
	_check(Posting.take(G).is_empty(), "스스로 옮긴 것을 알림")
	g = _setup(2, false)
	var o: Dictionary = G.pv(G.people[G.cities["sabeol"]["lord"]])
	o["off"] = 1; o["merit"] = 999
	Court.promote(G, o)
	_check(Posting.take(G).is_empty(), "남의 승진을 알림")
	# 성이 함락되어 달아나거나 나라를 옮긴다
	for i in 20:
		g = _setup(2, true)
		G.cities["sabeol"]["f"] = "baekje"
		G._take_captives(G.cities["sabeol"], "baekje", "silla")
		if g["c"] != "sabeol" or g["f"] != "silla":
			_has(Posting.take(G), ["사벌이 함락되어"], "함락")
	# 주인공이 죽으면 새 주인공의 자리를 알린다
	g = _setup(2, true)
	G.kill_gen("s02", "병으로 세상을 떠났다")
	G.follow_line()
	if not G.over:
		st = Posting.take(G)
		print(_text(st), "\n")
		_has(st, ["거칠부, 병으로 세상을 떠났다", "새 주인공"], "대물림")
	# 저장하고 불러오면 이미 알린 것으로 친다
	g = _setup(2, true)
	G.save_game()
	_check(G.load_game() and Posting.take(G).is_empty(), "불러온 뒤 다시 알림")
	# 나라 모드에서는 나오지 않는다
	G.new_game("silla")
	await G.end_turn()
	_check(Posting.take(G).is_empty(), "나라 모드에서 알림")
	# 여러 해: 너무 잦지 않은지 본다
	var years := 0
	var kinds := {}
	for r in 12:
		G.new_game(["silla", "baekje", "goguryeo"][r % 3])
		var who: Array = G.gens_of(G.player).filter(func(p): return p["clan"] != null and G.facs[G.player]["ruler"] != p["id"] and p["d"] > 580)
		var h: Dictionary = who[r % who.size()]
		G.start_clan(h["clan"], h["id"])
		for i in 100:
			await G.end_turn()
			while not G.pending_choices.is_empty():
				G.resolve_fork(G.pending_choices[0], 0)
			for id in [G.hero_actions().map(func(a): return a[0]).has("duty")]:
				if id: G.hero_act("duty")
			G.stories.clear()
			st = Posting.take(G)
			if not st.is_empty():
				kinds[st["title"]] = kinds.get(st["title"], 0) + 1
				_check(st["lines"][0]["text"].length() < 400, "글이 너무 김: " + st["lines"][0]["text"])
			if not G.recall.is_empty():
				Court.answer(G, "go")
				st = Posting.take(G)
				if not st.is_empty():
					kinds["(부름) " + st["title"]] = kinds.get("(부름) " + st["title"], 0) + 1
			if G.over:
				break
		years += G.year() - 551
	var n := 0
	for k in kinds:
		n += kinds[k]
		print("  %d  %s" % [kinds[k], k])
	print("%d년에 %d번" % [years, n])
	_check(n > 0 and n < years, "알림이 해마다 한 번보다 잦음")
	print("자리 알림 시험 " + ("통과" if bad == 0 else "실패 %d" % bad))
	quit(1 if bad > 0 else 0)
