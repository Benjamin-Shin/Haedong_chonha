extends SceneTree
## 업적 시험: 목록의 조건이 자료와 맞는지, 얻기, 난이도, 창작마당, 저장, 시대 넘기기, 현대·미래, 화면 (docs/achievements.md).
## 실행: godot --headless --path . --script res://tests/feats_test.gd
## 폴더를 주면 화면도 저장: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/feats_test.gd -- /tmp/shots

var bad := 0
var main: Node
var G: Node
var D: Node
var Feats: GDScript          # 자동 로드가 준비된 뒤에 읽는다
var Win: GDScript
var Corp: GDScript
var Future: GDScript
var Diff: GDScript

class Errors extends Logger:
	var seen: Array = []
	func _log_error(_fn: String, file: String, line: int, code: String, why: String, _edit: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type != Logger.ERROR_TYPE_WARNING and (type == Logger.ERROR_TYPE_SCRIPT or code.contains("업적") or why.contains("업적")):
			seen.append("%s:%d %s" % [file, line, why if why != "" else code])

var errors := Errors.new()

func _initialize() -> void:
	OS.add_logger(errors)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _frames(n: int = 5) -> void:
	for i in n:
		await process_frame

func _snap(name: String) -> void:
	var a = OS.get_cmdline_user_args()
	if a.size() > 0 and DisplayServer.get_name() != "headless":
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0].path_join("feats_%s.png" % name))

func _open() -> AcceptDialog:
	var ds: Array = main.ui.get_children().filter(func(d): return d is AcceptDialog and d.visible and not d.is_queued_for_deletion())
	return ds.back() if not ds.is_empty() else null

func _texts(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l): return l.text) + n.find_children("*", "RichTextLabel", true, false).map(func(l): return l.text))

func _wipe() -> void:
	Feats._got = {}
	Feats.news.clear()

func _to(y: int) -> void:
	G.t = (y - G.start_year) * 4

func _year_of(id: String) -> int:
	return int(Feats.got().get(id, {}).get("y", 0))

func _run() -> void:
	await _frames(10)
	main = current_scene
	G = root.get_node("Game")
	D = root.get_node("GameData")
	Feats = load("res://scripts/core/feats.gd")
	Win = load("res://scripts/ui/feats_window.gd")
	Corp = load("res://scripts/core/corp.gd")
	Future = load("res://scripts/core/future.gd")
	Diff = load("res://scripts/core/difficulty.gd")
	Feats.path = ""          # 시험은 기록장 파일을 건드리지 않는다
	_wipe()
	_data()
	_old()
	_clan()
	_corp()
	await _screens()
	_check(errors.seen.is_empty(), "스크립트 오류 없음 %s" % [errors.seen.slice(0, 5)])
	print("FEATS_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad else 0)


## 목록이 60개이고, 조건에 적은 갈림길·원정·성·사람이 그 시대의 자료에 있다
func _data() -> void:
	var ids := {}
	var wrong: Array = []
	for d in Feats.list():
		ids[d["id"]] = true
		if not d["era"] in [Feats.COMMON] + Feats.CORP_ERAS:
			D.load_era(d["era"])
			var src := ""
			for f in ["forks", "life_events", "forced_events"]:
				src += FileAccess.get_file_as_string("res://data/%s/%s.json" % [D.era_def(d["era"])["dir"] if D.era_def(d["era"]).has("dir") else _dir(d["era"]), f])
			var w: Dictionary = d["when"]
			for k in ["fork", "pick"]:
				if w.has(k) and not src.contains('"%s"' % w[k].get_slice(":", 0)):
					wrong.append([d["id"], w[k]])
			for id in w.get("repelled", []):
				if not src.contains('"%s"' % id):
					wrong.append([d["id"], id])
			for id in w.get("hold", []):
				if D.city_def(id).is_empty():
					wrong.append([d["id"], id])
			for k in ["alive", "hero"]:
				if w.has(k) and D.pack_def(d["era"], "people", w[k]).is_empty():
					wrong.append([d["id"], w[k]])
			for f in w.get("nation", []):
				if not f in D.faction_ids():
					wrong.append([d["id"], f])
	_check(ids.size() == 61 and Feats.list().size() == 61, "업적 61개, 겹치는 id 없음")
	_check(D.eras.all(func(e): return Feats.of_era(e["id"]).size() == 6) and Feats.of_era("common").size() == 19, "시대마다 6개, 공통 19개")
	_check(wrong.is_empty(), "조건의 id가 자료에 있다 %s" % [wrong])

func _dir(era: String) -> String:
	return "era_four" if era == "four_kingdoms" else "era_" + era


func _old() -> void:
	G.new_game("gaya", "four_kingdoms")
	for d in Feats.list():      # 모르는 조건이 있으면 오류로 잡힌다
		if not d["era"] in Feats.CORP_ERAS:
			for k in d["when"]:
				Feats._one(G, k, d["when"][k])
	Feats.check(G)
	_check(not G.feats.has("gaya_600"), "551년에는 얻지 않는다")
	_to(600)
	D.mods = [{"id": "x"}]
	Feats.check(G)
	_check(G.feats.is_empty(), "창작마당 이야기를 켠 판에서는 얻지 않는다")
	D.mods = []
	G.skipping = true
	Feats.check(G)
	_check(G.feats.is_empty(), "역사를 흘려보내는 동안에는 얻지 않는다")
	G.skipping = false
	Diff.put_all(G, "story")
	Feats.check(G)
	_check(_year_of("gaya_600") == 600 and Feats.got()["gaya_600"]["lv"] == 0 and Feats.got()["gaya_600"]["who"] == "가야", "가야로 600년: 해, 나라, 난이도를 적는다")
	_check(Feats.news.size() == Feats.got().size(), "알릴 것이 쌓인다")
	var n: int = Feats.news.size()
	Feats.check(G)
	_check(Feats.news.size() == n, "한 판에서 두 번 알리지 않는다")
	# 다른 판
	G.new_game("gaya", "four_kingdoms")
	_check(G.feats.is_empty(), "새 판은 빈 채로 시작한다")
	_to(610)
	Feats.news.clear()
	Diff.begin(G, {"fight": "hard", "wealth": "hard"})
	Feats.check(G)
	_check(G.feats.has("gaya_600") and Feats.got()["gaya_600"]["lv"] == 1 and Feats.news[0]["up"], "더 어려운 난이도로 다시 얻으면 표시가 바뀐다")
	G.new_game("gaya", "four_kingdoms")
	_to(620)
	Feats.news.clear()
	Diff.begin(G, {"fight": "story"})
	Feats.check(G)
	_check(G.feats.has("gaya_600") and _year_of("gaya_600") == 610 and Feats.news.is_empty(), "더 쉬운 난이도로는 기록이 바뀌지 않는다")
	# 통일
	for id in D.map["peninsula"]:
		G.cities[id]["f"] = "gaya"
	G.check_unify()
	Feats.check(G)
	_check(G.feats.has("unify_four"), "통일")
	# 갈림길: 직접 고른 것과 저절로 흐른 것
	G.new_game("baekje", "four_kingdoms")
	var fk: Dictionary = D.forks["forks"].filter(func(f): return f["id"] == "gwansan_554")[0]
	G.pending_choices = [fk]
	G.resolve_fork(fk, 1)
	_check(G.feats.has("seong_lives") and G.facts.has("pick:gwansan_554:alt"), "갈림길을 고르면 바로 얻는다")
	# 저장과 시대 넘기기
	var keep: PackedByteArray = FileAccess.get_file_as_bytes(G.SAVE_PATH) if FileAccess.file_exists(G.SAVE_PATH) else PackedByteArray()
	G.save_game()
	G.feats = {}
	G.load_game()
	_check(G.feats.has("seong_lives"), "이 판의 업적이 저장된다")
	if keep.is_empty():
		DirAccess.remove_absolute(G.SAVE_PATH)
	else:
		FileAccess.open(G.SAVE_PATH, FileAccess.WRITE).store_buffer(keep)
	G.t = 600
	G.era_end = "year"
	G.advance_era()
	Feats.check(G)
	_check(G.feats.has("seong_lives") and G.feats.has("eras_1"), "시대를 넘어도 이 판의 업적이 남고, 시대를 건너를 얻는다")
	G.new_game("goryeo", "goryeo")
	G.outcomes["khitan_1018"] = "pushed"
	Feats.check(G)
	_check(not G.feats.has("guju_1018"), "성을 빼앗긴 원정은 물리친 것이 아니다")
	G.outcomes["khitan_1018"] = "repelled"
	Feats.check(G)
	_check(G.feats.has("guju_1018"), "귀주의 바람")


func _clan() -> void:
	G.new_game("joseon", "joseon")
	var h: String = G.found_clan("돌", "slave", "hanseong")
	G.start_clan(G.people[h]["clan"], h)
	Feats.check(G)
	_check(not G.feats.has("slave_minister"), "노예로 시작")
	G.people[h]["st"] = "act"
	G.people[h]["off"] = 4
	Feats.check(G)
	_check(G.feats.has("slave_minister") and not G.feats.has("minister"), "노비에서 재상까지. 열 해가 안 된 재상은 따로 세지 않는다")
	_to(G.start_year + 100)
	Feats.check(G)
	_check(G.feats.has("clan_100") and G.feats.has("minister") and not G.feats.has("clan_300") and Feats.got()["clan_100"]["who"] == G.people[h]["name"], "100년 가문, 주인공의 이름")
	_check(not G.feats.has("hard_100"), "보통 난이도로는 모진 세월을 얻지 않는다")


func _corp() -> void:
	Corp.use_world("")
	var c = Corp.new()
	c.new_game({"name": "시험상회", "surname": "김", "given": "하나", "origin": "mill", "city": "daegu"}, 1)
	for d in Feats.list():
		if d["era"] == "contemporary":
			for k in d["when"]:
				Feats._one_corp(c, k, d["when"][k])
	var f: Dictionary = c.firm()
	for s in 4:
		c.t = (1997 - c.start_year) * 4 + s
		f["debt"] = 5.0 if s == 2 else 0.0
		f["policy"] = 0.0
		Feats.check_corp(c)
	c.t += 1
	f["debt"] = 0.0
	Feats.check_corp(c)
	_check(not c.feats.has("corp_clear_1997"), "1997년에 한 계절이라도 빚이 있으면 안 된다")
	c.t = (1997 - c.start_year) * 4 + 2
	Feats.check_corp(c)
	c.t += 2
	Feats.check_corp(c)
	_check(c.feats.has("corp_clear_1997") and Feats.got()["corp_clear_1997"]["lv"] == 1, "빚 없는 회사. 현대의 난이도도 적는다")
	_check("feats" in Corp.SAVED, "기업 저장에 담긴다")
	c.t = (2029 - c.start_year) * 4 + 3
	c.over = ""
	c.prompts.clear()
	c.end_turn()
	_check(c.over != "end" or c.feats.has("corp_2029"), "현대의 끝 (%s)" % c.over)
	c.over = ""
	c.prompts.clear()
	c.enter_future()
	for d in Feats.list():
		if d["era"] == "future":
			for k in d["when"]:
				Feats._one_corp(c, k, d["when"][k])
	c.fut["won"].append("mars")
	Feats.check_corp(c)
	_check(c.feats.has("two_stars") and c.feats.has("corp_clear_1997"), "두 별의 가문. 현대의 업적도 이 판에 남는다")
	var n: int = Feats.got().size()
	c.over = "bankrupt"
	c.fut["won"].append("union")
	Feats.check_corp(c)
	_check(Feats.got().size() == n, "부도난 뒤에는 얻지 않는다")
	Corp.use_world("")


func _screens() -> void:
	main._show_title()
	await _frames(10)
	await _snap("title")
	main._on_title_menu()
	await _frames()
	var b: Array = _open().find_children("*", "Button", true, false).filter(func(x): return x.text == "업적")
	_check(b.size() == 1, "시작 화면의 업적 단추")
	b[0].pressed.emit()
	await _frames()
	_check(_open() != null and _open().title == "업적", "업적 창")
	var list: ItemList = _open().find_children("*", "ItemList", true, false)[0]
	list.select(0)
	list.item_selected.emit(0)
	await _frames()
	_check(_texts(_open()).contains("100년 가문") and _texts(_open()).contains("난이도 보통"), "얻은 업적과 난이도가 보인다")
	await _snap("window")
	_check(Win.page("joseon").contains("숨은 업적") and not Win.page("joseon").contains("사도세자"), "숨은 업적은 내용을 가린다")
	_open().hide()
	await _frames()
	_open().hide()     # 업적을 닫으면 시작 화면의 메뉴로 돌아온다
	await _frames()
	_wipe()
	G.new_game("gaya", "four_kingdoms")
	G.stories.clear()
	main.sel_era = "four_kingdoms"
	main._ensure_map()
	main._enter_game()
	_to(600)
	Feats.check(G)
	for x in ["short", "mid", "long"]:
		load("res://scripts/core/goals.gd").later(G, x)   # 나라의 목표를 묻는 창이 뜨지 않게
	main._after_events()
	await _frames()
	var notes: Node = main.ui.get_node_or_null("FeatNotes")
	_check(notes != null and _texts(notes).contains("562년을 넘어서") and Feats.news.is_empty(), "화면 아래에 한 줄로 알린다")
	await _snap("note")
	var Ending: GDScript = load("res://scripts/ui/ending_window.gd")
	Ending.show(main, load("res://scripts/core/epilogue.gd").build(G, "year"), "다음")
	await _frames()
	_check(_texts(_open()).contains("이 판에서 얻은 업적"), "결산 창에 이 판의 업적")
	await _snap("ending")
	_open().hide()
	await _frames()
	if notes != null:
		for i in 10:
			notes._process(1.0)
		await _frames()
	_check(main.ui.get_node_or_null("FeatNotes") == null, "알림은 저절로 사라진다")
