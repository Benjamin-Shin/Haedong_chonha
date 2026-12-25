extends SceneTree
## 위쪽 줄 시험: 시대, 언어, 처지, 긴 이름과 큰 수, 겹친 원정군에서도 단추의 아이콘이 남고 턴 종료가 화면 안에 있는지. 주인공과 성의 수치가 옆 패널에 보이는지.
## 실행: godot --headless --path . --script res://tests/top_bar_test.gd [-- 언어]      (언어를 빼면 네 언어 모두)
##       xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/top_bar_test.gd -- ko /tmp/shots   (PNG도 저장)

const ERAS := ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]
var bad := 0
var n := 0
var dir := ""
var main
var G
var D
var seen := {}

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		bad += 1
		print("FAIL ", what)

func _frames(k: int = 4) -> void:
	for i in k:
		await process_frame

func _snap(name: String) -> void:
	if dir == "":
		return
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [dir, name, I18n.lang])

func _shut() -> void:
	for k in 8:
		for x in main.ui.get_children():
			if x is AcceptDialog and x.visible:
				x.hide()
		await process_frame

## 같은 화면을 다시 그려도 줄의 모양이 바뀌지 않아야 한다
func _shape(bar: Control) -> Array:
	return bar.get_children().map(func(b): return [b.position.round(), b.size.round(), b.text if b is Button else ""])

## 줄 안의 단추를 모두 살핀다. icons는 아이콘이 있어야 하는 단추의 수. 미래의 「앞날」은 그림이 아직 없어 글로만 남는다
func _bar(bar: Control, end: Button, icons: int, what: String) -> void:
	await _frames()
	what = "%s %s" % [I18n.lang, what]
	var wide: float = root.get_visible_rect().size.x
	var pics := 0
	var x := -1.0
	for b in bar.get_children():
		if not b.visible:
			continue
		_check(b.position.x >= x - 0.5, "%s: 칸이 겹친다 %s" % [what, b])
		x = b.position.x + b.size.x
		if b is Button:
			pics += int(b.icon != null)
			_check(b.text != "" or b.icon != null and b.tooltip_text != "", what + ": 이름을 알 수 없는 단추")
	_check(pics == icons, "%s: 아이콘 %d개 (있어야 할 것 %d)" % [what, pics, icons])
	_check(end.text != "" and end.get_global_rect().end.x <= wide, "%s: 마지막 단추가 화면 밖 %s" % [what, end.get_global_rect()])
	_check(bar.get_parent().size.y <= 62, "%s: 줄이 높다 %s" % [what, bar.get_parent().size.y])
	var bare: bool = bar.get_children().any(func(b): return b is Button and b.text == "")
	seen["%s 글 뗌" % I18n.lang] = seen.get("%s 글 뗌" % I18n.lang, 0) + int(bare)
	if bare:
		print("  글을 뗀 줄: ", what)

func _main_bar(what: String) -> void:
	var bar: Control = main.top_res.get_parent()
	await _bar(bar, main.end_btn, main.top_btns.size() + 1, what)
	var was := _shape(bar)
	for i in 2:
		main._refresh()
		await _frames()
		_check(_shape(bar) == was, "%s %s: 다시 그리면 줄이 바뀐다" % [I18n.lang, what])

func _side_has(words: Array, what: String) -> void:
	var ls: Array = main.side_box.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text)
	for w in words:
		_check(str(w) in ls, "%s: 옆 패널에 %s이(가) 없다" % [what, w])

func _enter() -> void:
	main.selected = ""
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	await _shut()

func _old_eras() -> void:
	for e in ERAS:
		D.load_era(e)
		var f: String = D.factions.filter(func(x): return x["playable"])[0]["id"]
		G.new_game(f, e)
		await _enter()
		await _main_bar(e + " 나라")
		var king: String = G.facs[f]["ruler"]
		var cands: Array = G.people.values().filter(func(p): return p["f"] == f and p["st"] == "act" and p["clan"] != null and p["id"] != king)
		cands.sort_custom(func(a, b): return a["name"].length() > b["name"].length())
		var lords: Array = cands.filter(func(p): return G.governor(p["c"]) == p["id"])
		var who := {"벼슬아치": cands[0]["id"] if not cands.is_empty() else "", "성주": lords[0]["id"] if not lords.is_empty() else "", "왕": king if G.people[king]["clan"] != null else ""}
		for role in who:
			var id: String = who[role]
			if id == "":
				continue
			G.new_game(f, e)
			G.start_clan(G.people[id]["clan"], id)
			await _enter()
			await _main_bar("%s %s" % [e, role])
			var g: Dictionary = G.pv(G.people[G.hero])
			_side_has(["명성", str(g["fame"]), "가문 위세", str(G.prestige(G.lead)), "이어 온 해", "재산", str(g["gold"])], e + " " + role)
			await _snap("%s_%s" % [e, role])
			if G.fief().is_empty():
				continue
			G.fief()["store"]["gold"] = 1234567
			G.fief()["store"]["food"] = 7654321
			main.selected = G.fief()["id"]
			main._refresh()
			await _frames()
			_side_has(["성 창고", "1234567", "7654321"], e + " 성")
			_check(main.side_box.size.x <= main.PANEL_W, "%s %s 성: 옆 패널이 넓어졌다 %s" % [I18n.lang, e, main.side_box.size.x])
			await _snap("%s_%s_성" % [e, role])
		# 남의 성에는 창고 칸이 뜨지 않는다
		main.selected = G.cities.values().filter(func(c): return c["f"] != G.player)[0]["id"]
		main._refresh()
		_check(main.side_box.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion() and l.text in ["성 창고", "나라 창고"]).is_empty(), e + ": 남의 성에 창고 칸")
		await _snap(e + "_남의성")
		main.selected = ""
		# 가장 긴 경우: 왕, 큰 수, 원정군 둘, 진행 중
		G.facs[G.player]["gold"] = 9999999
		G.facs[G.player]["food"] = 9999999
		var ph := {"name": "거란의 세 번째 침입", "army": 100000, "waves": 12, "target": ""}
		G.phases.assign([ph, ph])
		main._refresh()
		await _main_bar(e + " 가장 긴 줄")
		await _snap(e + "_긴줄")
		main.busy = true
		main._refresh()
		await _main_bar(e + " 가장 긴 줄, 진행 중")
		main.busy = false
		G.phases.clear()
		G.facs[G.player]["gold"] = 1000
		G.facs[G.player]["food"] = 1000
		main._refresh()
		await _main_bar(e + " 다시 짧은 줄")
		_check(I18n.lang != "ko" or main.top_btns.all(func(x): return x[0].text != "") and not main.top_btns[0][0].tooltip_text.begins_with("자동 내정\n"), e + ": 자리가 나면 글이 돌아온다")

func _corp() -> void:
	var Corp = load("res://scripts/core/corp.gd")
	Corp.save_path = "user://save_top_bar_test.save"
	var Screen = load("res://scripts/ui/corp_screen.gd")
	for e in ["contemporary", "future"]:
		main.sel_era = e
		main._show_title()
		Screen.found(main, load("res://scripts/core/future.gd").data()["origins"][3] if e == "future" else Corp.origins()[0])
		await _frames()
		for k in 2:
			for x in main.ui.get_children():
				if x is AcceptDialog and x.visible:
					x.confirmed.emit()
					x.hide()
			await _frames(6)
		await _shut()
		var s = main.ui.get_children().filter(func(x): return x.has_method("_side_firm") and not x.is_queued_for_deletion())[-1]
		for big in [false, true]:
			if big:
				s.c.firm()["name"] = "해동천하무역상사그룹"
				s.c.firm()["cash"] = 9876543.0
				s.c.firm()["debt"] = 8765432.0
			s.refresh()
			await _bar(s.chips.get_parent(), s.end_btn, 9, "%s %s" % [e, "긴 이름" if big else "보통"])
			await _snap("%s_%d" % [e, int(big)])

func _run() -> void:
	await _frames(5)
	main = current_scene
	G = root.get_node("Game")
	D = root.get_node("GameData")
	var a := OS.get_cmdline_user_args()
	if a.size() > 1:
		dir = a[1]
		DirAccess.make_dir_recursive_absolute(dir)
	var keep: Variant = FileAccess.get_file_as_bytes(G.SAVE_PATH) if FileAccess.file_exists(G.SAVE_PATH) else null
	for l in [a[0]] if a.size() > 0 else ["ko", "en", "ja", "zh"]:
		I18n.set_lang(l)
		await _old_eras()
		await _corp()
	if keep != null:
		FileAccess.open(G.SAVE_PATH, FileAccess.WRITE).store_buffer(keep)
	print("TOP_BAR_TEST ", "OK" if bad == 0 else "FAIL %d" % bad, " / ", n, " ", seen)
	quit(0 if bad == 0 else 1)
