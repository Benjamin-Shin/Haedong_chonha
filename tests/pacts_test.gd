extends SceneTree
## 외교 시험: 조약과 기한, 신의, 줄어드는 친선, 찾아오는 사신, 원군, 역사 속 원정, 사행, 저장, 시대 넘기기.
var Game
var P
var bad := 0

func _check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  실패 ", what)
	bad += 0 if ok else 1

func _initialize() -> void:
	await process_frame
	Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	P = load("res://scripts/core/pacts.gd")
	seed(7)
	Game.new_game("goguryeo", "four_kingdoms")
	var me := "goguryeo"
	# 친선은 되풀이하면 절반씩
	var a: int = P.gift_gain(Game, "baekje")
	Game.facs[me]["gold"] = 5000
	Game.diplomacy("baekje", "gift")
	_check(absi(P.gift_gain(Game, "baekje") * 2 - a) <= 1, "친선 효과가 절반으로 준다")
	_check(P.reasons(Game, me, "baekje").any(func(r): return r[0] == "예물" and r[1] == a), "까닭에 예물이 적힌다")
	Game.t += 8
	_check(P.gift_gain(Game, "baekje") == a, "두 해 지나면 잊힌다")
	Game.t -= 8
	_check(P.reasons(Game, me, "baekje").reduce(func(s, r): return s + r[1], 0) == Game.get_rel(me, "baekje"), "까닭의 합이 관계다")
	# 약속
	Game.set_rel(me, "silla", 100)
	Game.dip_used = false
	for i in 40:
		if P.has(Game, me, "silla", "truce"):
			break
		Game.dip_used = false
		Game.set_rel(me, "silla", 100)
		Game.diplomacy("silla", "truce")
	_check(P.has(Game, me, "silla", "truce") and Game.no_strike(me, "silla") and not Game.bonded(me, "silla"), "불가침을 맺는다")
	_check(P.list(Game, me, "silla") == ["불가침 5년 남음"], "남은 기한 %s" % [P.list(Game, me, "silla")])
	Game.t += 20
	P._expire(Game)
	_check(not Game.no_strike(me, "silla") and P.trust(Game, me) == P.TRUST + 5, "기한이 다하고 신의가 오른다")
	P.sign_pact(Game, me, "silla", "ally")
	_check(Game.allied(me, "silla"), "동맹")
	P.struck(Game, me, "silla")
	_check(not Game.allied(me, "silla") and P.trust(Game, me) == P.TRUST - 25, "동맹을 치면 깨지고 신의가 떨어진다")
	Game.dip["trust"][me] = 10
	_check(P.chance(Game, me, "silla", "trade")["why"] != "", "신의가 낮으면 맺지 않는다")
	Game.dip["trust"][me] = 60
	# 동맹의 원군
	var tgt: Dictionary = {}
	for c in Game.cities_of(me):
		if Game.neighbors(c["id"]).any(func(o): return o["f"] == "silla"):
			tgt = c
	if tgt.is_empty():
		tgt = Game.neighbors(Game.cities_of("silla")[0]["id"])[0]
		tgt["f"] = me
	for c in Game.cities_of("silla"):
		c["tr"] = 12000
	P.sign_pact(Game, me, "silla", "ally")
	_check(Game.aid_total(Game.aid_for(tgt, "china")) > 0, "동맹이 원군을 보낸다")
	# 사신
	for k in ["truce", "trade", "ally", "marriage", "grain", "protect", "demand"]:
		for id in ["yes", "more", "no"]:
			var ask := {"f": "baekje", "k": k, "who": ""}
			var q: Dictionary = P.question(Game, ask)
			if q["opts"].any(func(o): return o["id"] == id):
				Game.facs[me]["food"] = 50000; Game.facs[me]["gold"] = 5000
				_check(P.answer(Game, ask, id) != "" and Game.dip["ask"].is_empty(), "사신 %s %s" % [k, id])
	# 저장
	P.sign_pact(Game, me, "wa", "trade")
	var had: String = JSON.stringify(Game.dip)
	Game.save_game(); Game.load_game()
	_check(P.has(Game, me, "wa", "trade") and JSON.stringify(JSON.parse_string(had)) == JSON.stringify(JSON.parse_string(JSON.stringify(Game.dip))), "저장하고 읽는다")
	Game.set_rel(me, "wa", 20)
	Game.t = 4 * 5
	P.sign_pact(Game, "wa", "liang", "trade")
	var gold: int = Game.facs["liang"]["gold"]
	P._spring(Game)
	_check(Game.facs["liang"]["gold"] > gold, "컴퓨터 나라끼리도 봄마다 교역으로 번다")
	# 역사 속 원정
	var ev: Dictionary = GameData.forced_events.filter(func(e): return e["id"] == "sui_campaign_598")[0]
	Game.set_rel(me, "china", 100); Game.dip["trust"][me] = 90
	Game.fixity = "silrok"
	var cut: Dictionary = P.temper(Game, ev)
	_check(cut["army"] < ev["army"] and cut["army"] >= ev["army"] * 0.8, "실록: 줄기만 한다 %d → %d" % [ev["army"], cut["army"]])
	Game.fixity = "cheonha"
	var gone := 0
	for i in 50:
		gone += 1 if P.temper(Game, ev).is_empty() else 0
	_check(gone > 20, "천하: 막을 수 있다 (50번에 %d번)" % gone)
	Game.outcomes.clear(); Game.dip["late"].clear()
	Game.fixity = "yeonui"
	var y: Dictionary = P.temper(Game, ev)
	_check(y.is_empty() and Game.dip["late"].size() == 1 or not y.is_empty() and y["army"] < ev["army"], "연의: 늦추거나 줄인다 (이어진 사건 %s)" % P._chained(ev["id"]))
	Game.dip["late"] = [{"id": ev["id"], "t": Game.t}]
	_check(P.due(Game).size() == 1 and Game.dip["late"].is_empty(), "미룬 원정이 돌아온다")
	Game.set_rel(me, "china", -80)
	_check(P.temper(Game, ev) == ev, "사이가 나쁘면 그대로")
	# 소문: 한 해 앞서
	Game.fired.clear()
	Game.t = (598 - Game.start_year - 1) * 4 + 1
	P._rumor(Game)
	_check(not Game.dip["rumor"].is_empty() or Game._invasion_targets("china", me).is_empty(), "한 해 앞서 소문이 난다")
	# 시대 넘기기
	var old: Dictionary = {"trust": {me: 77}, "pacts": {Game.key(me, "silla"): {"trade": 50}}}
	Game.t = 0; Game.dip = P.fresh()
	P.carry(Game, old, 30, func(f): return f)
	_check(P.trust(Game, me) == 77 and P.has(Game, me, "silla", "trade") and not P.has(Game, me, "wa", "trade"), "시대를 넘어 남는다")
	# 사행
	seed(3)
	Game.new_game("silla", "four_kingdoms")
	Game.mode = "clan"
	for g in Game.gens_of("silla"):
		if Game.facs["silla"]["ruler"] != g["id"]:
			Game.hero = g["id"]
			Game.pv(g)["off"] = 2
			if P.can_go(Game):
				break
	_check(P.can_go(Game), "벼슬아치는 사신을 청할 수 있다")
	var ms: Array = P.missions(Game)
	_check(not ms.is_empty() and P.go(Game, ms[0]) != "" and P.go_wait(Game) > 0, "사행을 다녀온다")
	# 스무 해 저절로: 오류 없이 돌고 사신이 온다
	seed(11)
	Game.new_game("baekje", "four_kingdoms")
	var visits := 0
	for i in 80:
		await Game.end_turn()
		if not Game.dip["ask"].is_empty():
			visits += 1
			P.answer(Game, Game.dip["ask"], "yes" if P.question(Game, Game.dip["ask"])["opts"][0]["ok"] else "no")
		for fk in Game.pending_choices.duplicate():
			Game.resolve_fork(fk, 0)
		Game.woes.map(func(w): w.erase("ask"))
		if Game.over:
			break
	_check(visits >= 1 and visits <= 20, "스무 해에 사신 %d번" % visits)
	print("PACTS_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
