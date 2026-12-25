extends SceneTree
## 해전 화면 확인: 역사 속 해전을 열어 배치, 싸움, 결과를 PNG로 저장한다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/naval_shot.gd -- /tmp/shots hansan_1592 [언어]

var dir := "user://"
var id := "hansan_1592"
var main
var sc


func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() > 0: dir = args[0]
	if args.size() > 1: id = args[1]
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred(args[2] if args.size() > 2 else "")


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir.path_join("sea_%s_%s.png" % [id, name]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _find():
	for c in main.ui.get_children():
		if c.has_signal("_said"):
			return c
	return null


func _run(lang: String) -> void:
	var Game = root.get_node("Game")
	var GD = root.get_node("GameData")
	await _frames(5)
	main = current_scene
	if lang != "": load("res://scripts/core/i18n.gd").set_lang(lang)
	var b: Dictionary = GD.ships["battles"][id]
	var me: String = b["d"]["f"] if b["for"] == "d" else b["a"]["f"]
	Game.new_game({"taebong": "silla", "wa": "goryeo"}.get(me, me), b["era"])
	Game.start_year = int(id.get_slice("_", 1))
	Game.player = "goryeo" if id.begins_with("hakata") else me
	for sd in ["a", "d"]:
		for p in b[sd]["gens"]:
			if Game.people.has(p): Game.people[p]["st"] = "act"
	Game.stories.clear()
	main._ensure_map()
	main._enter_game()
	main.busy = true
	Game.sea_queue = [{"sea": id, "fk": {"id": "x"}, "opt": {"effects": [], "chron": "시험"}, "event": true}]
	Game.run_sea()
	await _frames(12)
	await _snap("0_ask")
	for d in main.ui.get_children():
		if d is AcceptDialog and d.visible:
			d.custom_action.emit("0")
	await _frames(12)
	sc = _find()
	sc.board.speed = 6.0
	await _snap("1_deploy")
	sc._said.emit("auto", null)
	var shot := 2
	var seen := 0
	while not sc.sk.done:
		await process_frame
		if sc.sk.turn > seen and sc.sk.turn in [2, 3, 5]:
			seen = sc.sk.turn
			await _frames(8)
			await _snap("%d_turn%d" % [shot, seen])
			shot += 1
	await _frames(40)
	await _snap("9_result")
	print(id, " ", sc.sk.reason, " ", sc.sk.turn)
	quit()
