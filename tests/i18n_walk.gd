extends SceneTree
## 화면 없이 게임을 몇 계절 돌리며 화면에 나온 글을 모아, 아직 한국어로 남은 것을 적는다.
## 실행: godot --headless --path . --script res://tests/i18n_walk.gd -- en 12 joseon
var seen := {}
var main

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is Label or c is Button or c is RichTextLabel:
			seen[c.text] = true
		if c is Control and c.tooltip_text != "":
			seen[c.tooltip_text] = true
		if c is Window:
			seen[c.title] = true
		_collect(c)

func _look() -> void:
	await process_frame
	_collect(main.ui)
	for c in main.ui.get_children():
		if c is AcceptDialog:
			c.hide()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var lang: String = a[0] if a.size() > 0 else "en"
	var turns := int(a[1]) if a.size() > 1 else 8
	var era: String = a[2] if a.size() > 2 else "four_kingdoms"
	for i in 3:
		await process_frame
	main = current_scene
	var G = root.get_node("Game")
	var D = root.get_node("GameData")
	seed(5)
	for e in D.eras:
		main.sel_era = e["id"]
		for m in ["clan", "nation"]:
			main.sel_mode = m
			main._show_title()
			await _look()
	D.load_era(era) if D.has_method("load_era") else null
	for mode in ["clan", "nation"]:
		G.met_path = ""
		var f = D.factions.filter(func(x): return x.get("playable", false))[0]["id"]
		G.new_game(f, era)
		if mode == "clan":
			for p in G.people.values():
				if p["f"] == f and p["st"] == "act" and p["clan"] != null and str(p["clan"]) != "" and p["id"] != G.facs[f]["ruler"]:
					G.start_clan(p["clan"], p["id"])
					break
		main._ensure_map()
		main._enter_game()
		await _look()
		for t in turns:
			for sel in ["", G.capital(G.player)] + G.cities.keys().slice(t, t + 1):
				main.selected = sel
				main._refresh()
				await _look()
			for fn in ["_on_chronicle", "_on_family", "_on_encyclopedia", "_on_help", "_on_diplomacy", "_on_sound", "_on_campaign"]:
				if t == turns - 1 and main.has_method(fn):
					main.call(fn)
					await _look()
			G.stories.clear()
			G.end_turn()
		for l in G.log_lines:
			seen[l["t"]] = true
	I18n.set_lang(lang)
	var t0 := Time.get_ticks_msec()
	var bad := 0
	var slow := []
	for s in seen:
		var u := Time.get_ticks_usec()
		var r := I18n.t(s)
		slow.append([Time.get_ticks_usec() - u, s.left(60)])
		if I18n.has_hangul(r):
			bad += 1
			print("남음 ", s.c_escape(), "  =>  ", r.c_escape() if r != s else "=")
		elif a.size() > 3:
			print("됨 ", s.c_escape(), "  =>  ", r.c_escape())
	slow.sort_custom(func(x, y): return x[0] > y[0])
	print("글 %d개, 남은 글 %d개, %d ms, 가장 느린 것 %s" % [seen.size(), bad, Time.get_ticks_msec() - t0, slow.slice(0, 5)])
	quit()
