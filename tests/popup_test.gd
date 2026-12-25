extends SceneTree
## 선택 창 확인: 선택지가 길거나 많아도 창과 단추가 화면 밖으로 나가지 않고, 누른 번호가 그대로 돌아온다.
## 실행: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/popup_test.gd -- /tmp/shots   (폴더를 주면 PNG도 저장)

var bad := 0

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(name: String, list: bool, text: String, opts: Array) -> void:
	var main = current_scene
	var got = [-9]
	var ask = func():
		if list:
			got[0] = await main._pick_list(name, text, opts)
		else:
			got[0] = await main._choose(name, text, opts)
	ask.call()
	for i in 5:
		await process_frame
	var d: AcceptDialog = null
	for c in main.ui.get_children():
		if c is AcceptDialog and c.visible:
			d = c
	var view: Vector2 = main.ui.get_viewport_rect().size
	var r := Rect2(d.position, d.size)
	var last: Button = null
	var clipped := 0
	for b in d.find_children("*", "Button", true, false):
		if b.text == str(opts[-1]):
			last = b
		if b.visible and (b.get_global_rect().position.x < 0 or b.get_global_rect().end.x > d.size.x):
			clipped += 1
	var ok: bool = Rect2(Vector2.ZERO, view).encloses(r.grow_side(SIDE_TOP, 34)) and clipped == 0 and last != null
	var args = OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join("popup_%s.png" % name.replace(" ", "_")))
	if last != null:
		last.pressed.emit()
	for i in 3:
		await process_frame
	ok = ok and got[0] == opts.size() - 1
	print("%s %s: 창 %s / 화면 %s, 잘린 단추 %d, 고른 번호 %d" % ["OK  " if ok else "FAIL", name, r, view, clipped, got[0]])
	if not ok:
		bad += 1

func _run() -> void:
	for i in 5:
		await process_frame
	var G = root.get_node("Game")
	await _check("왕에게 바칠 몫", false, "봄 세금과 가을 추수 가운데 얼마를 왕에게 바칠까요?", ["더 바친다 (70%)", "규정대로 (50%)", "덜 바친다 (30%)", "바치지 않는다"].map(func(t): return "%s · %s" % [t, "역심을 의심받아 성을 빼앗기고 도읍으로 불려 갈 수 있다"]))
	await _check("짧은 선택", false, "포로를 어떻게 할까요?", ["처형", "풀어 준다", "등용 (50%)"])
	await _check("아주 긴 선택지", false, "어느 길을 가시겠습니까?", ["짧은 길", "신라와 당의 연합군이 백제를 무너뜨린 뒤 고구려까지 치려 하자 요동의 성들을 굳게 지키며 때를 기다린다 (역사대로)"])
	await _check("긴 설명", false, "\n\n".join(range(20).map(func(i): return "%d째 줄. 재야에 묻혀 지내던 사람으로, 여러 성을 떠돌며 이름을 얻었고 병법과 농사에 두루 밝다고 전한다." % i)), ["그만둔다", "그래도 공격"])
	await _check("많은 인물", false, "누구를 불러 볼까요?", range(14).map(func(i): return "인물 %d (50%%) · 재야에 묻혀 지내던 사람으로, 여러 성을 떠돌며 이름을 얻었고 병법과 농사에 두루 밝다고 전한다." % i))
	await _check("많은 목록", true, "어느 가문의 이야기를 쓸까요?", range(30).map(func(i): return "가문 %d · 2명 · 연개소문 가문. 일본서기에는 이리(伊梨)씨로 적힌다" % i))
	print("POPUP_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
