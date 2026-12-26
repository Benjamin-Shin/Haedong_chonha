extends SceneTree
## 징병 시험: 안 되는 까닭이 맞게 나오는지, 까닭이 없을 때는 정말 징병되는지, 화면에 보이는지.
## 실행: godot --headless --path . --script res://tests/recruit_test.gd

var bad := 0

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
		_texts(ch, out)
	return out

func _shown(main: Node, cid: String) -> String:
	main.selected = cid
	main._refresh()
	return "\n".join(_texts(main.hud, []))

func _run() -> void:
	for i in 10:
		await process_frame
	var main = current_scene
	var Game = root.get_node("Game")
	Game.met_path = ""

	# 고려: 왕이 다른 성에 있어 주인공이 개경의 성주가 된 경우
	Game.new_game("goryeo", "goryeo")
	var cap: String = Game.capital("goryeo")
	var king: String = Game.facs["goryeo"]["ruler"]
	var g: Dictionary = Game.gens_in(cap, "goryeo").filter(func(x): return x["clan"] != null and x["id"] != king)[0]
	Game.start_clan(str(g["clan"]), g["id"])
	Game.stories.clear()
	g["gold"] = 3000
	main._ensure_map()
	main._enter_game()
	_check("명령을 내릴 수 없습니다" in _shown(main, cap), "왕이 있는 도읍에서는 명령할 수 없는 까닭을 보인다")
	Game.people[king]["c"] = Game.cities_of("goryeo").filter(func(x): return x["id"] != cap)[0]["id"]
	Game.cities[cap]["lord"] = g["id"]
	Game.sync_fief()
	var c: Dictionary = Game.cities[cap]
	_check(c.has("store") and Game.recruit_block(c).is_empty(), "성주가 되면 성 창고가 열리고 징병할 수 있다")
	_check("1천 명 금 100" in _shown(main, cap), "할 수 있을 때는 드는 금을 보인다")

	c["store"]["gold"] = 60
	var b: Array = Game.recruit_block(c)
	_check(b.size() == 2 and b[0] == "금 부족" and "성 창고" in b[1] and "재산" in b[1], "성 창고의 금이 모자라면 재산이 많아도 안 된다")
	_check(Game.cmd_recruit(c, 1000) == "", "그때는 정말 징병되지 않는다")
	var said := _shown(main, cap)
	var btn: Button = main.spots["cmd:recruit"]
	_check("징병\n금 부족" in said and btn.disabled and btn.tooltip_text == b[1], "단추에 짧은 까닭이, 풍선말에 자세한 까닭이 보인다")

	c["store"]["gold"] = 1000
	c["used"] = Game.max_act(c)
	_check(Game.recruit_block(c)[0] == "명령 다 씀", "명령을 다 쓴 경우")
	c["used"] = 0
	c["pop"] = 6000
	_check(Game.recruit_block(c)[0] == "인구 부족", "인구가 모자란 경우")
	c["pop"] = 6700
	_check(Game.recruit_block(c).is_empty() and Game.cmd_recruit(c, 1000) != "", "인구 6,700명이면 천 명을 뽑는다")

	print("RECRUIT_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)
