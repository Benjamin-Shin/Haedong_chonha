extends SceneTree
## 방어전 화면 확인: 실제 턴 안에서 공격을 받아 전투 장면을 끝까지 눌러 보고 PNG로 저장한다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/defence_shot.gd -- /tmp/shots command   (command 또는 officer)

var dir := "user://"
var kinds := ["command", "officer"]
var main

func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		kinds = [args[1]]
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join(name + ".png"))

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _scene():
	for c in main.ui.get_children():
		if c.has_signal("_picked"):
			return c
	return null

func _buttons(sc) -> Array:
	return sc.cards.get_children().map(func(b): return b.get_meta("order"))

func _press(sc, id: String) -> void:
	for b in sc.cards.get_children():
		if b.get_meta("order") == id:
			b.pressed.emit()

## 카드가 다시 나올 때까지 기다린다. mid가 있으면 싸우는 도중을 찍는다
func _until_cards(sc, mid: String = "") -> void:
	var n := 0
	while sc.cards.get_child_count() == 0:
		await process_frame
		n += 1
		if n == 25 and mid != "":
			await _snap(mid)
			sc._hurry = true

func _run() -> void:
	var Game = root.get_node("Game")
	await _frames(5)
	main = current_scene
	for kind in kinds:
		Game.new_game("goguryeo")
		Game.stories.clear()
		main._ensure_map()
		main._enter_game()
		var tgt: Dictionary = Game.cities["pyeongyang"]
		var src: Dictionary = {}
		for o in Game.neighbors("pyeongyang"):
			if o["f"] == "goguryeo" and src.is_empty():
				src = o
		src["f"] = "baekje"
		src["tr"] = 22000
		var foe: Dictionary = Game.gens_of("baekje")[0]
		foe["c"] = src["id"]
		tgt["tr"] = 11000
		if kind == "officer":
			Game.mode = "clan"
			var gov: String = Game.governor("pyeongyang")
			for g in Game.gens_of("goguryeo"):
				if g["id"] != gov and g["id"] != Game.best_gen("pyeongyang", "goguryeo") and g["id"] != Game.facs["goguryeo"]["ruler"]:
					g["c"] = "pyeongyang"
					Game.hero = g["id"]
					Game.lead = g["clan"] if g["clan"] != null else ""
			for g in Game.gens_in("pyeongyang", "goguryeo"):
				if g["id"] == Game.facs["goguryeo"]["ruler"]:
					g["off"] = 5
			Game.t = 3
		else:
			# 카드가 가장 많은 경우: 일기토까지 고를 수 있게
			Game.people[Game.best_gen("pyeongyang", "goguryeo")]["s"][1] = 88
		main.busy = true
		var tac: String = Battle.tactics_for(Game, foe["id"], root.get_node("GameData").terrain(src["id"], tgt["id"]))[-1]
		Game.attack(src, tgt, foe["id"], 20000, tac)
		await _frames(20)
		var sc = _scene()
		print(kind, " 몫 ", sc.d.role, " · 전술 ", tac, " · 대비 ", _buttons(sc))
		await _snap(kind + "_1_prepare")
		var ids := _buttons(sc)
		_press(sc, "river" if "river" in ids else ("raid" if "raid" in ids else "hold"))
		await _until_cards(sc, kind + "_2_open")
		while not "close" in _buttons(sc):
			ids = _buttons(sc)
			print("  명령 ", ids)
			await _frames(10)
			await _snap("%s_3_order%d" % [kind, sc.d.phase])
			for want in ["ruse", "relief", "van", "advise", "hold"]:
				if want in ids:
					_press(sc, want)
					break
			await _until_cards(sc, "%s_4_fight%d" % [kind, sc.d.phase])
		await _frames(30)
		await _snap(kind + "_5_result")
		_press(sc, "close")
		await _frames(5)
		if _scene() != null:
			print("실패: 전투 장면이 닫히지 않았다")
		main.busy = false
		print("  결과: ", tgt["name"], " 주인 ", Game.fname(tgt["f"]), " 병력 ", tgt["tr"])
	quit()
