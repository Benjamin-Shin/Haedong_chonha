extends SceneTree
## 직접 지휘하는 싸움의 화면 확인: 실제 화면에서 싸움을 열어 단추와 칸을 눌러 보고 PNG로 저장한다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/skirmish_shot.gd -- /tmp/shots defend   (defend | attack | officer)

var dir := "user://"
var kind := "defend"
var main
var sc
var result = null

func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		kind = args[1]
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join(kind + "_" + name + ".png"))

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _find():
	for c in main.ui.get_children():
		if c.has_signal("_said"):
			return c
	return null

func _press(say: String, val = null) -> bool:
	for b in sc.menu.get_children():
		if b.get_meta("say") == say and (val == null or b.get_meta("val") == val):
			b.pressed.emit()
			return true
	return false

func _click(p: Vector2i) -> void:
	var e = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = sc.board.center(Vector2(p))
	sc.board._gui_input(e)

## 우리가 부대를 고를 차례가 올 때까지 기다린다. 싸움이 끝나 닫기 단추가 나오면 false
func _my_turn() -> bool:
	while true:
		await process_frame
		if not sc._btn["end"].disabled:
			return true
		for b in sc.menu.get_children():
			if b.get_meta("say") == "close":
				return false
	return false

func _start_attack(Game, src, tgt, gid, tac) -> void:
	result = await Game.attack(src, tgt, gid, int(src["tr"] * 0.9), tac)

func _run() -> void:
	var Game = root.get_node("Game")
	await _frames(5)
	main = current_scene
	Game.new_game("goguryeo")
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	var home: Dictionary = Game.cities["pyeongyang"]
	var foe: Dictionary = Game.neighbors("pyeongyang").filter(func(o): return not root.get_node("GameData").terrain(o["id"], "pyeongyang").is_empty())[0]
	foe["f"] = "baekje"
	for g in Game.gens_of("baekje").slice(0, 4):
		g["c"] = foe["id"]
	for g in Game.gens_of("goguryeo").slice(0, 5):
		g["c"] = "pyeongyang"
	main.busy = true
	Game.t = {"defend": 0, "attack": 2, "officer": 3}[kind]
	if kind == "attack":
		home["tr"] = 26000
		foe["tr"] = 9000
		foe["def"] = 420
		_start_attack(Game, home, foe, Game.best_gen("pyeongyang", "goguryeo"), "front")
	else:
		foe["tr"] = 24000
		home["tr"] = 11000
		if kind == "officer":
			Game.mode = "clan"
			var gov: String = Game.governor("pyeongyang")
			for g in Game.gens_in("pyeongyang", "goguryeo"):
				if g["id"] != gov and g["id"] != Game.best_gen("pyeongyang", "goguryeo"):
					Game.hero = g["id"]
					Game.lead = g["clan"] if g["clan"] != null else ""
		_start_attack(Game, foe, home, Game.best_gen(foe["id"], "baekje"), "front")
	await _frames(10)
	await _snap("0_ask")
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.custom_action.emit("0")
	await _frames(10)
	sc = _find()
	sc.board.speed = 8.0
	await _snap("1_deploy")
	_press("start")
	var acted := {}
	while await _my_turn():
		var s = sc.sk
		if s.turn >= 4:
			sc.board.speed = 4.0
			sc._btn["skip"].pressed.emit()
			continue
		while not s.done and s.turn < 4 and not sc._btn["end"].disabled:
			var u = s.ready_units()[0]
			var pl = s.plan(u)
			if OS.has_environment("SHOT_TRACE"):
				print(s.turn, " ", u["name"], u["pos"], "→", pl["to"], " ", pl["act"])
			_click(u["pos"])
			await _frames(3)
			if not acted.has("move"):
				acted["move"] = true
				await _snap("2_move")
			if u["stun"]:
				await _my_turn()
				continue
			if pl["to"] == u["pos"]:
				_press("stay")
			else:
				_click(pl["to"])
			while sc.menu.get_child_count() == 0:
				await process_frame
			await _frames(2)
			var say: String = {"strike": "strike", "gate": "strike", "duel": "duel", "wait": "wait"}.get(pl["act"], "art:" + str(pl.get("art")))
			acted[say] = true
			if not _press("menu", say):
				print("실패: 할 일 단추가 없다 ", say)
				_press("menu", "wait")
				say = "wait"
			await _frames(2)
			if say != "wait":
				_click(pl["at"] if pl["act"] == "gate" else pl["v"]["pos"])
				await _frames(3)
				if not acted.has("aim"):
					acted["aim"] = true
					await _snap("3_aim")
				_press("go")
				if not acted.has("hit"):
					acted["hit"] = true
					await _frames(4)
					await _snap("4_hit")
			if not await _my_turn():
				break
	print(kind, " 해 본 일 ", acted.keys(), " · ", sc.sk.reason)
	await _frames(5)
	await _snap("5_result")
	_press("close")
	await _frames(5)
	if _find() != null or result == null:
		print("실패: 싸움이 닫히지 않았다")
	else:
		print("  ", home["name"], " 주인 ", Game.fname(home["f"]), " ", home["tr"], " · ", foe["name"], " 주인 ", Game.fname(foe["f"]), " ", foe["tr"])
	quit()
