extends RefCounted
## 창작마당 창: 꾸러미를 보고, 켜고 끄고, 주고받고, 시험 판을 돌린다. 찾기와 검사는 scripts/core/mods.gd, 설명은 docs/mods.md.
## 창은 host(main.gd)의 것을 빌린다.

const W := 860.0
const NOTE := "꾸러미는 다른 플레이어가 만든 것입니다. 게임이 말하는 역사가 아니며, 화면과 연표에 「창작」으로 표시됩니다."

## 놀이 중에 난 오류를 모은다 (시험 판)
class Errors extends Logger:
	var seen: Array = []
	func _log_error(_fn: String, file: String, line: int, code: String, why: String, _edit: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		var t := "%s:%d %s" % [file.get_file(), line, why if why != "" else code]
		if type == Logger.ERROR_TYPE_SCRIPT and seen.size() < 20 and not t in seen:
			seen.append.call_deferred(t)


static func open(host: Node) -> void:
	Mods.scan()
	Art.forget_files()
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(W, 0)
	box.add_theme_constant_override("separation", 10)
	var note := _hint(NOTE)
	note.custom_minimum_size.x = W      # 폭을 모르면 한 글자씩 접힌 높이로 창이 길어진다
	box.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(W, 470)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "packs"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	box.add_child(row)
	var d: AcceptDialog = host._dialog("창작마당", box, "닫기")
	var again := func():
		Mods.scan()
		Art.forget_files()
		_fill(host, d, list)
	_button(row, "압축 파일 넣기", func(): _ask_zip(host, d, again), "받은 꾸러미(.zip)를 고릅니다. 이 창에 끌어다 놓아도 됩니다.")
	_button(row, "새 꾸러미 만들기", func():
		var dir := Mods.make_new()
		again.call()
		if dir == "":
			_say(host, d, "꾸러미 폴더에 쓰지 못했습니다")
		else:
			OS.shell_open(dir), "빈 꾸러미 폴더를 만들어 엽니다. 만드는 법은 본보기 꾸러미를 보면 쉽습니다.")
	_button(row, "꾸러미 폴더 열기", func():
		DirAccess.make_dir_recursive_absolute(Mods.MINE)
		OS.shell_open(ProjectSettings.globalize_path(Mods.MINE)))
	_button(row, "다시 읽기", again, "파일을 고친 뒤에 누르면 다시 검사합니다.")
	var drop := func(files: PackedStringArray):
		for f in files:
			if f.get_extension().to_lower() == "zip":
				await _add(host, d, f, again)
	host.get_window().files_dropped.connect(drop)
	d.files_dropped.connect(drop)
	_fill(host, d, list)
	await host._wait(d)
	host.get_window().files_dropped.disconnect(drop)
	Bgm.scan()
	Bgm.refresh()
	if I18n.lang != "ko":
		I18n.set_lang(I18n.lang)     # 꾸러미의 번역을 더하거나 뺀다


static func _fill(host: Node, d: Window, list: Control) -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if Mods.packs.is_empty():
		list.add_child(_hint("아직 꾸러미가 없습니다. 받은 압축 파일을 넣거나 새 꾸러미를 만드십시오."))
	for p in Mods.packs:
		list.add_child(_card(host, d, list, p))
	for c in Mods.clashes():
		list.add_child(_hint("「%s」와(과) 「%s」이(가) 같은 것을 바꿉니다. 나중에 켠 「%s」이(가) 이깁니다." % [c["a"].info["name"], c["b"].info["name"], c["b"].info["name"]], Color("f0c48f")))


static func _card(host: Node, d: Window, list: Control, p: ModCheck) -> Control:
	var pp := PanelContainer.new()
	pp.name = p.id if p.id.is_valid_identifier() else "bad"
	pp.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.06, 0.045, 0.88), Color("6a5434") if Mods.is_on(p.id) and p.ok() else Color("4a3a28"), 1, 4, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	pp.add_child(row)
	if p.cover != "" and p.ok():
		var pic := TextureRect.new()
		pic.texture = Art.picture(p.cover)
		pic.custom_minimum_size = Vector2(120, 90)
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.clip_contents = true
		row.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	row.add_child(v)
	if not p.ok():
		v.add_child(_title(host, p.info.get("name", p.id)))
		v.add_child(_hint("고칠 곳이 있어 켤 수 없습니다.", Color("f0a48f")))
		for e in p.errors.slice(0, 6):
			v.add_child(_hint("· " + _why(e)))
		if p.errors.size() > 6:
			v.add_child(_hint("이 밖에 %d곳" % (p.errors.size() - 6)))
		return pp
	var head := HBoxContainer.new()
	v.add_child(head)
	var name := _title(host, p.info["name"])
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var cb := CheckButton.new()
	cb.name = "on"
	cb.text = "켬" if Mods.is_on(p.id) else "끔"
	cb.button_pressed = Mods.is_on(p.id)
	cb.toggled.connect(func(yes):
		Mods.set_on(p.id, yes)
		_fill.call_deferred(host, d, list))
	head.add_child(cb)
	v.add_child(_hint("만든 사람 %s · %s판" % [p.info["author"], p.info["version"]]))
	if p.info["desc"] != "":
		v.add_child(_hint(p.info["desc"], Color("f1e8d8")))
	v.add_child(_hint(_what(p)))
	for w in p.warns.slice(0, 3):
		v.add_child(_hint("· " + _why(w), Color("f0c48f")))
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 8)
	v.add_child(acts)
	if p.has_story():
		_button(acts, "시험 판", func(): await trial(host, d, p), "컴퓨터끼리 그 시대를 돌려 사건이 일어나는지, 오류가 없는지 봅니다.", 14)
	_button(acts, "압축 파일로 내보내기", func(): _save_zip(host, d, p), "다른 사람에게 줄 수 있는 파일 하나로 만듭니다.", 14)
	if Mods.on.find(p.id) >= 0 and Mods.on.find(p.id) < Mods.on.size() - 1:
		_button(acts, "우선순위 높이기", func():
			Mods.lift(p.id)
			_fill.call_deferred(host, d, list), "같은 것을 바꾸는 꾸러미가 여럿일 때 이 꾸러미가 이기게 합니다.", 14)
	return pp


## 검사기의 알림 "자리: 까닭"에서 까닭만 고른 언어로 옮긴다
static func _why(e: String) -> String:
	var i := e.find(": ")
	var head := e.left(i + 2) if i > 0 and not I18n.has_hangul(e.left(i)) else ""
	return head + I18n.t(Josa.fix(e.substr(head.length())))


## 무엇이 들었는가: "이야기 · 조선 · 인물 1 · 사건 1"
static func _what(p: ModCheck) -> String:
	var bits: Array = []
	var n := {"people": 0, "events": 0}
	for e in p.story.get("eras", {}):
		for k in n:
			n[k] += p.story["eras"][e][k].size()
	for e in p.info["eras"]:
		bits.append(I18n.t(GameData.era_def(e).get("name", e)))
	if not p.story.get("start", {}).is_empty():
		bits.append(I18n.t("시작 판도"))
	for x in [["인물 %d명", n["people"]], ["사건 %d개", n["events"]], ["그림 %d장", p.pics.size()], ["곡 %d개", p.songs.size()]]:
		if x[1] > 0:
			bits.append(I18n.t(x[0] % x[1]))
	if not p.langs.is_empty():
		bits.append(I18n.t("번역 %s" % ", ".join(p.langs.keys())))
	return " · ".join(bits)


# ───────────── 주고받기 ─────────────
static func _ask_zip(host: Node, d: Window, again: Callable) -> void:
	var fd := _files(d, FileDialog.FILE_MODE_OPEN_FILE)
	fd.file_selected.connect(func(f): _add(host, d, f, again))


static func _add(host: Node, d: Window, f: String, again: Callable) -> void:
	var why := Mods.add_zip(f)
	if why == Mods.EXISTS:
		if not await _sure(d, "같은 번호의 꾸러미가 이미 있습니다. 새것으로 바꿀까요? 그 폴더에서 고친 것은 사라집니다."):
			return
		why = Mods.add_zip(f, true)
	again.call()
	_say(host, d, "꾸러미를 넣었습니다. 목록에서 켜면 됩니다." if why == "" else I18n.t("꾸러미를 넣지 못했습니다.") + "\n" + "\n".join(Array(why.split("\n")).map(_why)))


static func _save_zip(host: Node, d: Window, p: ModCheck) -> void:
	var fd := _files(d, FileDialog.FILE_MODE_SAVE_FILE)
	fd.current_file = p.id + ".zip"
	fd.file_selected.connect(func(f: String):
		var out := f if f.get_extension().to_lower() == "zip" else f + ".zip"
		_say(host, d, "압축 파일을 만들었습니다." if Mods.pack_zip(p, out) else "압축 파일을 만들지 못했습니다."))


static func _files(d: Window, mode: FileDialog.FileMode) -> FileDialog:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.file_mode = mode
	fd.filters = ["*.zip"]
	fd.min_size = Vector2i(800, 520)
	d.add_child(fd)
	fd.popup_centered()
	return fd


# ───────────── 시험 판 ─────────────
## 이 꾸러미만 넣고 컴퓨터끼리 마지막 사건 뒤까지 돌려 본다. 시작 화면에서만 부르므로 하던 판은 없다.
static func trial(host: Node, d: Window, p: ModCheck) -> void:
	var stop := [false]
	var t := AcceptDialog.new()
	t.title = "시험 판"
	t.ok_button_text = "그만두기"
	var l := Label.new()
	l.custom_minimum_size = Vector2(420, 60)
	t.add_child(l)
	d.add_child(t)
	t.confirmed.connect(func(): stop[0] = true)
	t.canceled.connect(func(): stop[0] = true)
	t.popup_centered()
	host.map_view.visible = false      # 시작 화면 뒤의 지도는 다른 시대의 것이라 시험 판의 성을 그리지 못한다
	var r := await run_trial(p, func(era: String, y: int) -> bool:
		l.text = "%s %d년까지 돌려 보았습니다." % [era, y]
		await host.get_tree().process_frame
		return not stop[0])
	host.map_view.visible = true
	t.hide()
	t.queue_free()
	GameData.load_era(host.sel_era)
	_say(host, d, report(r))


## {events: [{name, state}], errors, stopped}. state는 "yes"(일어남) | "no"(조건이 맞지 않아 지나감) | "wait"(거기까지 가지 않음)
## step(시대 이름, 해)은 한 해마다 부르고, false를 돌려주면 그만둔다.
static func run_trial(p: ModCheck, step: Callable) -> Dictionary:
	var out := {"events": [], "errors": [], "stopped": false}
	var log := Errors.new()
	OS.add_logger(log)
	var keep := [Game.met_path, Game.met.duplicate(true), GameData.roster]
	Game.met_path = ""
	GameData.roster = 1
	GameData.variant = ""
	for era in p.story["eras"]:
		var evs: Array = p.story["eras"][era]["events"]
		if evs.is_empty() and p.story["eras"][era]["people"].is_empty() and p.story["start"].get("era", "") != era:
			continue
		GameData.mods = [p.snapshot()]
		var who := ""
		GameData.load_era(era)
		for f in GameData.factions:
			if f["playable"]:
				who = f["id"]
				break
		Game.new_game(who, era)
		var last: int = evs.reduce(func(m, e): return maxi(m, int(e["year"])), Game.start_year) + 5
		while Game.year() < mini(last, int(GameData.era["end_year"])) and not Game.over and not out["stopped"]:
			await Game.skip_to(Game.year() + 1)
			if not await step.call(GameData.era["name"], Game.year()):
				out["stopped"] = true
		for e in evs:
			out["events"].append({"name": e.get("chron", e["id"]), "year": int(e["year"]), "state": "yes" if str(Game.fired.get(e["id"], "")) == "mod" else ("no" if Game.fired.has(e["id"]) else "wait")})
		if out["stopped"]:
			break
	Game.close()
	GameData.mods = []
	Game.met_path = keep[0]
	Game.met = keep[1]
	GameData.roster = keep[2]
	OS.remove_logger(log)
	await Engine.get_main_loop().process_frame
	out["errors"] = log.seen.duplicate()
	return out


static func report(r: Dictionary) -> String:
	var t := ""
	if not r["errors"].is_empty():
		t += I18n.t("오류가 %d가지 났습니다." % r["errors"].size()) + "\n" + "\n".join(r["errors"].slice(0, 5)) + "\n\n"
	elif r["stopped"]:
		t += I18n.t("끝까지 돌리지 않았습니다.") + "\n\n"
	else:
		t += I18n.t("오류 없이 끝까지 돌았습니다.") + "\n\n"
	for e in r["events"].slice(0, 20):
		t += "%s · %s\n" % [I18n.t("%d년" % e["year"]) + " " + I18n.t(e["name"]), I18n.t({"yes": "일어났습니다", "no": "조건이 맞지 않아 지나갔습니다", "wait": "그때까지 가지 않았습니다"}[e["state"]])]
	if r["events"].any(func(e): return e["state"] == "no"):
		t += "\n" + I18n.t("시험 판은 판마다 조금씩 다릅니다. 늘 지나가면 needs와 requires_facts를 살펴보십시오.")
	return t.strip_edges()


# ───────────── 작은 것들 ─────────────
static func _title(host: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", host.serif)
	l.add_theme_font_size_override("font_size", 21)
	l.add_theme_color_override("font_color", UITheme.GOLD)
	return l


## 꾸러미의 글을 그대로 보이므로 꾸밈 표시를 읽지 않는 Label만 쓴다
static func _hint(text: String, col: Color = UITheme.MUTE) -> Label:
	var l := Label.new()
	l.text = Josa.fix(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", col)
	return l


static func _button(to: Control, text: String, act: Callable, tip: String = "", px: int = 16) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", px)
	b.pressed.connect(act)
	to.add_child(b)


static func _say(_host: Node, d: Window, text: String) -> void:
	var m := AcceptDialog.new()
	m.title = "창작마당"
	m.ok_button_text = "닫기"
	var l := _hint(text, Color("f1e8d8"))
	l.custom_minimum_size = Vector2(560, 0)
	m.add_child(l)
	d.add_child(m)
	m.visibility_changed.connect(func():
		if not m.visible:
			m.queue_free())
	m.popup_centered()


static func _sure(d: Window, text: String) -> bool:
	var m := ConfirmationDialog.new()
	m.title = "창작마당"
	m.ok_button_text = "바꾸기"
	m.cancel_button_text = "취소"
	var l := _hint(text, Color("f1e8d8"))
	l.custom_minimum_size = Vector2(480, 0)
	m.add_child(l)
	d.add_child(m)
	var yes := [false]
	m.confirmed.connect(func(): yes[0] = true)
	m.popup_centered()
	await m.visibility_changed
	await d.get_tree().process_frame
	m.queue_free()
	return yes[0]
