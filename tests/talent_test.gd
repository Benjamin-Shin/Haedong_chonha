extends SceneTree
## 재야의 유랑과 컴퓨터의 등용, 이웃 성 수소문, 왕에게 인재 청하기.
## 실행: godot --headless --path . --script res://tests/talent_test.gd
var bad := 0
var G
var T
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  실패: ", what)

func _lord(cid: String = "sabeol") -> Dictionary:
	G.new_game("silla")
	G.start_clan("silla_kim", "s02")
	var g: Dictionary = G.pv(G.people["s02"])
	g["st"] = "act"; g["f"] = "silla"; g["off"] = 2; g["c"] = cid; g["d"] = 700; g["merit"] = 60; g["infl"] = 40
	G.cities[cid]["lord"] = "s02"
	G.sync_fief()
	return g

func _free(n: int, cid: String) -> Array:
	var out: Array = G.gens_of("silla").filter(func(g): return g["id"] != G.hero and T._may_leave(G, g)).slice(0, n)
	for g in out:
		g["st"] = "free"; g["c"] = cid
	return out

func _run() -> void:
	G = root.get_node("Game")
	G.met_path = ""
	T = load("res://scripts/core/talent.gd")
	var D = root.get_node("GameData")
	D.roster = 3
	seed(7)
	# 유랑: 이웃 성으로만, 주인공은 두고, 기록은 한 계절에 한 줄
	var h := _lord()
	var cap: String = G.capital("silla")
	var men := _free(12, cap)
	_check(men.size() == 12, "재야로 만들 사람이 모자람")
	h["st"] = "free"
	G.sync_fief()
	var lines: int = G.log_lines.size()
	T._wander(G, T._staff(G))
	var moved: Array = men.filter(func(g): return g["c"] != cap)
	_check(moved.size() > 0 and moved.size() < 12, "일부만 옮겨 가야 함: %d" % moved.size())
	_check(moved.all(func(g): return g["c"] in D.adj[cap]), "이웃이 아닌 성으로 감")
	_check(h["c"] == "sabeol", "주인공이 저절로 떠남")
	_check(G.log_lines.size() - lines <= 1, "유랑 기록이 여러 줄")
	T.ai_hire(G, "silla")
	for i in 400:
		T.ai_hire(G, "silla")
	_check(h["st"] == "free", "재야인 주인공을 컴퓨터가 멋대로 등용함")
	_check(men.filter(func(g): return G.cities[g["c"]]["f"] == "silla").all(func(g): return g["st"] == "act"), "컴퓨터가 재야를 등용하지 않음")
	# 주인공 성의 재야는 컴퓨터가 데려가지 않는다
	h = _lord()
	men = _free(3, "sabeol")
	for i in 40:
		T.ai_hire(G, "silla")
	_check(men.all(func(g): return g["st"] == "free"), "주인공 성의 재야를 컴퓨터가 등용함")
	# 벼슬을 버리는 사람: 왕족·사건 인물·성주는 남고, 붐비는 성에서만
	var before: Dictionary = {}
	for g in G.gens_of("silla"):
		before[g["id"]] = [g["royal"], g["c"]]
	T._resign(G, T._staff(G), true)
	for id in before:
		if G.people[id]["st"] == "free":
			_check(not before[id][0] and not T._in_history(id) and id != "s02", "떠나면 안 되는 사람이 떠남: " + id)
	# 수소문
	h = _lord()
	var c: Dictionary = G.cities["sabeol"]
	c["store"]["gold"] = 1000
	_check(T.seekable(G, c).is_empty(), "재야가 없는데 찾음")
	var near: String = D.adj["sabeol"][0]
	var one: Dictionary = _free(1, near)[0]
	var got: Array = T.seekable(G, c)
	_check(got.size() == 1 and got[0]["step"] == 1, "이웃 성의 재야를 찾지 못함")
	_check(T.seek_chance(G, c, one, 2) < T.seek_chance(G, c, one, 1), "멀수록 가망이 낮아야 함")
	var n := 0
	while one["c"] != "sabeol" and n < 60:
		n += 1
		c["used"] = 0
		_check(T.cmd_seek(G, c, one["id"]) != "" and c["used"] == 1, "수소문이 명령을 쓰지 않음")
	_check(one["c"] == "sabeol" and one["st"] == "free" and c["store"]["gold"] == 1000 - 50 * n, "수소문 결과나 값이 틀림")
	c["used"] = 9
	_check(T.cmd_seek(G, c, one["id"]) == "", "명령을 다 쓰고도 수소문함")
	for i in 30:
		T._wander(G, {})
	_check(one["c"] == "sabeol", "불러온 사람이 바로 떠남")
	G.t += T.STAY
	for i in 30:
		T._wander(G, {})
	_check(one["c"] != "sabeol" or not T._staying(G, one), "머무는 기한이 끝나지 않음")
	# 왕에게 청하기
	h = _lord()
	_check(T.eligible(G) and T.wait(G) == 0, "성주가 청할 수 없음")
	for g in G.gens_in("sabeol", "silla"):
		if g != h:
			g["c"] = cap
	var kind: String = "mil" if T.spare(G, "mil").size() > 0 else "civ"
	var p0: int = T.weigh(G, kind)["sum"]
	load("res://scripts/core/bonds.gd").add(G, G.facs["silla"]["ruler"], "s02", 60)
	_check(T.weigh(G, kind)["sum"] > p0, "왕과 가까워도 가망이 그대로")
	h["merit"] = 0
	var p1: int = T.weigh(G, kind)["sum"]
	h["merit"] = 60
	_check(T.weigh(G, kind)["sum"] > p1, "공적이 가망을 올리지 않음")
	var staff = T._staff(G)
	n = 0
	while G.gens_in("sabeol", "silla").size() == 1 and n < 40:
		n += 1
		var said = T.ask(G, kind)
		_check(said != "", "청에 답이 없음")
		if n == 1 or G.gens_in("sabeol", "silla").size() > 1:
			print(said, "\n")
		_check(T.wait(G) > 0 and T.ask(G, kind) == "", "쉬지 않고 다시 청함")
		if G.gens_in("sabeol", "silla").size() == 1:
			G.t += T.WAIT_NO
	_check(G.gens_in("sabeol", "silla").size() > 1 and G.max_act(G.cities["sabeol"]) > 1, "사람이 오지 않음")
	_check(G.governor("sabeol") == "s02", "새로 온 사람이 성주가 됨")
	var after = T._staff(G)
	for id in staff:
		_check(int(after.get(id, 0)) >= mini(staff[id], 1), "다른 성을 비워 버림: " + id)
	G.t += T.WAIT_YES
	_check(T.wait(G) == 0, "쉬는 기한이 끝나지 않음")
	for g in G.gens_of("silla"):
		if g["c"] != "sabeol":
			g["royal"] = true
	_check(T.weigh(G, kind)["sum"] == 0, "보낼 사람이 없는데 가망이 있음")
	T.ask(G, kind)
	h["c"] = cap
	_check(not T.eligible(G), "도읍의 벼슬아치가 성주처럼 청함")
	# 스무 해를 흘려도 재야가 마르지도 넘치지도 않는다
	_lord()
	var seen := 0
	for i in 80:
		await G.end_turn()
		G.pending_choices.clear(); G.stories.clear(); G.reports.clear(); G.recall = {}
		seen += G.people.values().filter(func(g): return g["st"] == "free").size()
	print("재야 평균 %.1f명" % (seen / 80.0))
	_check(seen > 80, "재야가 거의 없음")
	print("재야와 인재 요청 시험: ", "통과" if bad == 0 else "실패 %d건" % bad)
	quit(1 if bad else 0)
