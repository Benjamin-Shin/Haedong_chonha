extends SceneTree
## 효과음 시험: 파일이 다 있고 읽히는지, 코드가 부르는 소리가 목록에 있는지, 화면에서 알맞은 소리가 나는지.
## 실행: godot --headless --path . --script res://tests/sfx_test.gd

var bad := 0

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		bad += 1

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int = 3) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var Sfx = root.get_node("Sfx")
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	var ids: Array = []
	for g in Sfx.groups:
		for s in g["sounds"]:
			ids.append(s["id"])
			var st = Sfx._stream(s["id"])
			check(st != null and st.get_length() > 0.1, "파일 %s" % s["id"])
	# 화면 코드가 부르는 id가 모두 목록에 있어야 한다
	var re = RegEx.create_from_string("Sfx\\.play\\(\"(\\w+)\"")
	for m in re.search_all(FileAccess.get_file_as_string("res://scripts/ui/main.gd")):
		check(m.get_string(1) in ids, "main.gd의 %s" % m.get_string(1))
	for a in Sfx.HERO:
		check(Sfx.HERO[a] in ids, "주인공 행동 %s" % a)
	var act = RegEx.create_from_string("out\\.append\\(\\[\"(\\w+)\"")
	for m in act.search_all(FileAccess.get_file_as_string("res://scripts/core/game_state.gd")):
		check(Sfx.HERO.has(m.get_string(1)), "행동 %s에 소리가 있음" % m.get_string(1))
	check(AudioServer.get_bus_index("Effects") > 0 and AudioServer.get_bus_index("Music") > 0, "버스 둘")

	# 진짜 화면
	change_scene_to_file("res://scenes/main.tscn")
	await frames(5)
	var main = current_scene
	Game.new_game("silla", "four_kingdoms")
	Game.fixity = "silrok"
	main._ensure_map()
	main._enter_game()
	Game.stories.clear()
	await frames()
	var c: Dictionary = Game.controlled_cities()[0]
	main._on_city(c["id"])
	check(Sfx.last == "city", "성 고르기")
	await frames()
	Game.facs["silla"]["gold"] = 5000
	c["used"] = 0
	main._refresh()
	var want = {"개간": "farm", "상업": "market", "성벽": "wall", "훈련": "train", "출진": "horn"}
	for label in want:
		c["used"] = 0
		main.mode = ""
		main._refresh()
		await frames()
		for b in main.cmd_grid.get_children():
			if b.text.begins_with(label):
				check(not b.disabled, "%s 단추가 켜져 있음" % label)
				b.pressed.emit()
				break
		await frames()
		check(Sfx.last == want[label], "%s 단추 → %s (단추 소리에 묻히지 않음)" % [label, Sfx.last])
	main.mode = ""
	main._do("", "farm")
	check(Sfx.last == "deny", "먹히지 않은 명령")
	# 소리 설정 창: 여는 소리, 음량, 듣기 단추
	await frames()
	var vol: float = Sfx.volume
	main._on_sound()
	await frames()
	check(Sfx.last == "open", "창 열기")
	var dlg: AcceptDialog = main.ui.get_children().filter(func(n): return n is AcceptDialog).back()
	Sfx.set_volume(0.5)
	check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")) + 6.02) < 0.1, "음량 50%")
	Sfx.set_volume(vol)     # 창을 닫으면 저장되므로 원래 음량으로 되돌린다
	dlg.get_ok_button().pressed.emit()
	await frames()
	check(Sfx.last == "click", "단추")
	# 전투 순서
	for me in ["silla", "baekje", "goguryeo"]:
		for i in 60:
			var res = {"af": "silla", "df": "baekje"}
			res.merge(Battle.fight(Game, {"g": "", "tr": 9000, "train": 50, "tactic": ["front", "flood", "ambush", "lure"][i % 4]},
				{"g": "", "tr": 8000, "train": 50, "def": 200, "terrain": {"river": "한강"}}))
			var plan: Array = Sfx.battle_plan(res, me)
			var end: String = plan.back()[1]
			var good: bool = end == ("win" if res["win"] == (me == "silla") else "lose") if me != "goguryeo" else end in ["collapse", "turn"]
			if not good or not plan.all(func(x): return x[1] in ids):
				check(false, "전투 순서 %s %s" % [me, plan])
	# 통일, 군주의 죽음, 멸망
	Game.changed.emit()
	Game.unified = "silla"
	Game.changed.emit()
	check(Sfx.last == "unify", "통일")
	var r: String = Game.facs["silla"]["ruler"]
	Game.kill_gen(r, "시험")
	Game.changed.emit()
	check(Sfx.last == "death", "군주의 죽음")
	Game.over = true
	Game.changed.emit()
	check(Sfx.last == "gameover", "멸망")
	Sfx.last = ""
	Game.new_game("baekje", "four_kingdoms")
	check(Sfx.last == "", "새 게임은 조용함")
	print("효과음 시험 ", "통과" if bad == 0 else "실패 %d개" % bad)
	quit(1 if bad else 0)
