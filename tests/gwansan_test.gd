extends SceneTree
## 관산성(554년) 갈림길: 글에 적힌 성왕의 생사와 실제 상태가 늘 같은지, 위덕왕이 뒤를 잇는지 본다.
## 실행: godot --headless --path . --script res://tests/gwansan_test.gd -- 20   (경우마다 돌릴 판 수)
var bad := 0
var G

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

## 554년 가을까지 흘려보낸다. 다른 갈림길은 역사대로 고르고, 관산성 갈림길이 오면 pick번을 고른다 (물어봤으면 true).
func _play(pick: int) -> bool:
	var asked := false
	while not G.over and (G.year() < 554 or G.season() < 2):
		G.stories.clear()
		G.end_turn()
		for fk in G.pending_choices.duplicate():
			if fk["id"] == "gwansan_554":
				asked = true
				var intro: Array = G.stories.filter(func(s): return s["id"] == "gwansan_554_intro")
				_check(intro.size() == 1 and not _text(intro[0]).contains("목을 베"), "고르기 전 글이 결말을 말함")
				G.stories.clear()
				G.resolve_fork(fk, pick)
			else:
				G.resolve_fork(fk, 0)
	return asked

func _text(s: Dictionary) -> String:
	return s["title"] + " " + " ".join(s["lines"].map(func(l): return l["text"]))

## 결과 글과 성왕의 상태가 맞는지 보고, "전사"/"생존"/"없음"을 돌려준다
func _outcome(label: String) -> String:
	var res: Array = G.stories.filter(func(s): return s["id"] == "gwansan_554_result")
	if res.is_empty():
		# 맡은 나라가 554년 가을 전에 망하면 판이 거기서 끝난다 (예: 1성으로 시작하는 가야)
		if G.over and not G.fired.has("gwansan_554"):
			print("  (%s: %s에 판이 끝남)" % [label, G.date_str()])
			return "없음"
		_check(G.facts.has("lost:gwansan_554"), label + ": 결과 글도 사라진 역사도 없음")
		return "없음"
	var t := _text(res[0])
	var dead: bool = G.people["b01"]["st"] == "dead"
	_check(dead == t.contains("목을 베었다"), label + ": 글과 생사가 다름 / " + t)
	_check(dead != t.contains("살아 돌아오다"), label + ": 글과 생사가 다름 / " + t)
	if dead and G.people["b02"]["st"] == "act" and G.people["b02"]["f"] == "baekje":
		_check(G.facs["baekje"]["ruler"] == "b02", label + ": 위덕왕이 아니라 %s이(가) 이음" % G.facs["baekje"]["ruler"])
		_check(t.contains("위덕왕이다"), label + ": 계승 글이 없음")
		_check(not G.people.values().any(func(g): return g.get("fic", false) and g["father"] == "b01"), label + ": 아들이 있는데 가상 후손이 생김")
	return "전사" if dead else "생존"

func _run() -> void:
	G = root.get_node("Game")
	var GameData = root.get_node("GameData")
	var runs := 20
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		runs = int(args[0])
	seed(554)
	# 1. 다른 나라를 맡았을 때: 실록이면 반드시 전사, 연의·천하면 가끔 산다
	for fx in ["silrok", "yeonui", "cheonha"]:
		for f in ["goguryeo", "silla", "gaya"]:
			var n := {"전사": 0, "생존": 0, "없음": 0}
			for i in runs:
				G.new_game(f, "four_kingdoms")
				G.fixity = fx
				_check(not _play(0), "%s인데 관산성을 물어봄" % f)
				n[_outcome("%s %s" % [fx, f])] += 1
			print("%s · %s: %s" % [fx, f, n])
			if fx == "silrok":
				_check(n["생존"] == 0, "실록인데 성왕이 살아남음")
	# 2. 백제를 맡으면 고른 대로 된다
	for pick in [0, 1]:
		for i in 5:
			G.new_game("baekje", "four_kingdoms")
			var asked := _play(pick)
			var o := _outcome("백제 %d" % pick)
			_check(o == "없음" or (asked and o == ["전사", "생존"][pick]), "백제 선택 %d인데 %s" % [pick, o])
	# 3. 가문 모드에서 성왕이 주인공이면, 죽은 뒤 바로 부여창을 맡고 왕위도 잇는다
	G.new_game("baekje", "four_kingdoms")
	G.start_clan("buyeo", "b01")
	if _play(0):
		_outcome("가문")
		_check(G.hero == "b02" and G.hero_is_ruler() and G.lead == "buyeo", "주인공이 부여창으로 이어지지 않음: %s" % G.hero)
		_check(G.people["b02"]["father"] == "b01" and G.people["b02"]["clan"] == "buyeo", "가계가 끊김")
	else:
		_check(false, "성왕이 주인공인데 묻지 않음")
	# 4. 신라와 동맹이 이어졌으면 싸움이 없다
	G.new_game("goguryeo", "four_kingdoms")
	G.t = (554 - G.start_year) * 4 + 1
	G.ally[G.key("baekje", "silla")] = true
	G.t += 1
	G.stories.clear()
	G._run_forks()
	_check(G.year() == 554 and G.season() == 2 and _outcome("동맹") == "없음" and G.people["b01"]["st"] == "act", "동맹인데 관산성 싸움이 남")
	# 5. 모든 시대: 갈림길이 부르는 소개 글이 있어야 한다
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon"]:
		GameData.load_era(era)
		for fk in GameData.forks["forks"]:
			_check(not fk.has("script") or GameData.scripts.has(fk["script"]), "%s: 글 %s 없음" % [era, fk.get("script", "")])
	print("관산성 테스트 ", "통과" if bad == 0 else "실패 %d" % bad)
	quit(0 if bad == 0 else 1)
