extends SceneTree
## 가문으로 시작: 골라 둔 가문(고려·조선 평산 신씨, 조선 달성 서씨, 근대 여흥 민씨·전주 이씨)이 모든 인물 규모에서 목록에 나오고, 고르면 그 가문으로 판이 시작되는지 본다.
## 실행: godot --headless --path . --script res://tests/clan_start_test.gd
const CASES := [["goryeo", "goryeo", "pyeongsan_sin", "평산 신씨", ["신보", "신능길"], "신_평산"],
	["joseon", "joseon", "dalseong_seo", "달성 서씨", ["서침"], "서_달성"],
	["joseon", "joseon", "pyeongsan_sin", "평산 신씨", ["신효창"], "신_평산"],
	["modern", "joseon", "yeoheung_min", "여흥 민씨", ["민영환", "민긍호", "민영익", "민종식"], "민_여흥"],
	["modern", "joseon", "jeonju_lee", "전주 이씨", ["이명복 (왕)", "이하응", "이강", "이범진"], "이_전주"],
	["modern", "joseon", "jeonju_lee", "전주 이씨", ["이강년"], "이_전주"]]
var ok := true


func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	if not cond:
		ok = false
		printerr("실패: " + what)


func _buttons(n: Node, out: Array) -> Array:
	for c in n.get_children(true):
		if c is Button and c.is_visible_in_tree() and c.text != "":
			out.append(c)
		_buttons(c, out)
	return out


## 떠 있는 창에서 이 글로 시작하는 단추를 누른다. 창의 단추 글을 돌려준다.
func _press(m: Node, start: String) -> Array:
	for i in 4:
		await process_frame
	var labels: Array = []
	for d in m.ui.get_children():
		if d is AcceptDialog and d.visible:
			var hit: Button = null
			for b in _buttons(d, []):
				labels.append(b.text)
				if hit == null and b.text.begins_with(start):
					hit = b
			_check(hit != null, "「%s」 창에 %s 없음: %s" % [d.title, start, labels])
			(hit if hit != null else d.get_ok_button()).pressed.emit()
	return labels


func _run() -> void:
	for i in 10:
		await process_frame
	var m = current_scene
	var data = root.get_node("GameData")
	var game = root.get_node("Game")
	var bgm = root.get_node("Bgm")
	game.met_path = ""
	for c in CASES:
		for r in data.ROSTER:
			data.roster = r
			data.load_era(c[0])
			var got: Array = []
			var pick = func(): got.append(await m._pick_clan(c[1]))
			pick.call()
			await _press(m, c[3])
			var names: Array = await _press(m, c[4][0])
			for who in c[4]:
				_check(names.any(func(x): return x.begins_with(who)), "%s 규모 %s: 주인공 %s 없음" % [c[3], r, who])
			for i in 4:
				await process_frame
			if got.is_empty() or got[0].is_empty():
				_check(false, "%s 규모 %s: 고르지 못함" % [c[3], r])
				continue
			_check(got[0][0] == c[2], "%s: 다른 가문 %s" % [c[3], got[0]])
			game.new_game(c[1], c[0])
			game.start_clan(got[0][0], got[0][1])
			if m.map_view != null:
				m.map_view.visible = false   # 화면을 거치지 않고 시대를 갈아 끼우므로 지도는 그리지 않는다
			_check(game.lead == c[2] and game.hero == got[0][1] and game.player == c[1] and game._lives(game.hero), "%s 규모 %s: 시작하지 못함" % [c[3], r])
			_check(bgm.clan_keys(c[2])[0] == c[5], "%s의 곡 이름 %s" % [c[3], bgm.clan_keys(c[2])])
			for i in 40:
				if not game.over:
					game.end_turn()
					for f in game.pending_choices.duplicate():
						game.resolve_fork(f, 0)
			_check(game.over or game.line_head() != "", "%s 규모 %s: 열 해 뒤 주인공이 없음" % [c[3], r])
			print("%s 규모 %s: %s, %s, 위세 %d" % [c[3], r, game.date_str(), game.mode_label(), game.prestige(c[2])])
	print("CLAN_START_TEST ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
