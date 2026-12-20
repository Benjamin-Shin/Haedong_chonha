extends Node2D
## 메인 화면: 시작 화면(세력 선택), 상단 바, 오른쪽 도시 패널, 기록, 각종 대화 상자.
## 화면 요소는 코드로 만든다. 디자인을 확정하면 .tscn 씬으로 옮겨도 된다.

const PANEL_W := 380
const INK := Color("f1e8d8")
const MUTE := Color("b9aa92")
const ACC := Color("e0573a")
const GOLD := Color("e8b64a")

@onready var map_view: Node2D = $MapView
@onready var camera: Camera2D = $Camera2D

var ui: Control
var title_screen: Control
var hud: Control
var top_info: Label
var info: RichTextLabel
var cmd_grid: GridContainer
var log_box: RichTextLabel
var end_btn: Button
var dip_btn: Button
var selected = ""
var mode = ""           # "" | "attack" | "move"
var mode_src = ""
var busy = false
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")


func _ready() -> void:
	GameData.load_era()
	map_view.setup(camera)
	map_view.city_clicked.connect(_on_city)
	map_view.empty_clicked.connect(func():
		if mode == "":
			selected = ""
			_refresh())
	Game.changed.connect(_refresh)
	_build_ui()
	camera.position = Vector2(560, 380)
	camera.zoom = Vector2(1.2, 1.2)
	_show_title()


# ───────────── 화면 구성 ─────────────
func _build_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	var top = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 52
	top.add_theme_stylebox_override("panel", _box(Color("221b14")))
	hud.add_child(top)
	var bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	top_info = Label.new()
	top_info.add_theme_font_size_override("font_size", 17)
	top_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(top_info)
	for b in [["자동 내정", _on_auto], ["외교", _on_diplomacy], ["연표", _on_chronicle], ["저장", _on_save], ["턴 종료", _on_end_turn]]:
		var btn = Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(84, 40)
		btn.pressed.connect(b[1])
		bar.add_child(btn)
		if b[0] == "턴 종료":
			end_btn = btn
			btn.add_theme_color_override("font_color", Color.WHITE)
			btn.add_theme_stylebox_override("normal", _box(ACC, 6))
		if b[0] == "외교":
			dip_btn = btn

	var side = PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_W
	side.offset_top = 52
	side.add_theme_stylebox_override("panel", _box(Color("221b14")))
	hud.add_child(side)
	var col = VBoxContainer.new()
	side.add_child(col)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var inner = VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_override("bold_font", serif)
	inner.add_child(info)
	cmd_grid = GridContainer.new()
	cmd_grid.columns = 3
	inner.add_child(cmd_grid)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.custom_minimum_size = Vector2(0, 180)
	log_box.scroll_following = true
	col.add_child(log_box)

	title_screen = PanelContainer.new()
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.add_theme_stylebox_override("panel", _box(Color(0.08, 0.066, 0.05, 0.9)))
	ui.add_child(title_screen)


func _box(c: Color, radius: int = 0) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	return s


func _show_title() -> void:
	hud.visible = false
	title_screen.visible = true
	for ch in title_screen.get_children():
		ch.queue_free()
	var center = CenterContainer.new()
	title_screen.add_child(center)
	var v = VBoxContainer.new()
	v.custom_minimum_size = Vector2(760, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var t = Label.new()
	t.text = "해동천하"
	t.add_theme_font_override("font", serif)
	t.add_theme_font_size_override("font_size", 64)
	v.add_child(t)
	var sub = Label.new()
	sub.text = "551년 · 한강을 둘러싼 사국. 한반도 세력 하나를 골라 역사를 다시 쓰세요."
	sub.add_theme_color_override("font_color", GOLD)
	v.add_child(sub)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for f in GameData.factions:
		if not f["playable"]:
			continue
		var b = Button.new()
		b.text = "%s  (난이도 %s)\n%s" % [f["name"], f["difficulty"], f["desc"]]
		b.custom_minimum_size = Vector2(370, 84)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var st = _box(Color("221b14"), 8)
		st.border_width_left = 6
		st.border_color = Color(f["color"])
		b.add_theme_stylebox_override("normal", st)
		b.pressed.connect(_start.bind(f["id"]))
		grid.add_child(b)
	var note = Label.new()
	note.text = "중국·일본·북방 세력은 컴퓨터가 맡습니다."
	note.add_theme_color_override("font_color", MUTE)
	v.add_child(note)
	if FileAccess.file_exists(Game.SAVE_PATH):
		var lb = Button.new()
		lb.text = "저장된 게임 이어하기"
		lb.pressed.connect(func():
			if Game.load_game():
				_enter_game())
		v.add_child(lb)


func _start(fid: String) -> void:
	Game.new_game(fid)
	_enter_game()
	await _show_stories()
	await _message("%s의 군주가 되었습니다" % Game.fname(fid),
		"%d년 봄. 도시를 눌러 내정·군사·인사 명령을 내리고, 위쪽 버튼으로 외교와 연표를 봅니다.\n실존 인물은 역사 속 시기에 맞춰 등장하고 세상을 떠납니다. 한반도의 성을 모두 차지하면 통일입니다." % Game.start_year)


func _enter_game() -> void:
	title_screen.visible = false
	hud.visible = true
	selected = ""
	var cap: String = Game.capital(Game.player)
	camera.zoom = Vector2(1.8, 1.8)
	map_view.focus(cap)
	_refresh()


# ───────────── 갱신 ─────────────
func _refresh() -> void:
	if Game.facs.is_empty():
		return
	var F: Dictionary = Game.facs[Game.player]
	top_info.text = "%s   %s   %s   금 %d   군량 %d   병력 %s   도시 %d" % [
		F["name"], Game.date_str(), ("%s 통일 시대" % Game.fname(Game.unified)) if Game.unified != "" else "사국시대",
		F["gold"], F["food"], map_view._fmt(Game.total_troops(Game.player)), Game.cities_of(Game.player).size()]
	for ph in Game.phases:
		top_info.text += "   ⚔ %s: 원정군 %s, %d계절 남음" % [ph["name"], map_view._fmt(ph["army"]), ph["waves"]]
	dip_btn.disabled = Game.dip_used or busy
	end_btn.disabled = busy
	end_btn.text = "진행 중…" if busy else "턴 종료"
	map_view.selected = selected
	map_view.targets = _targets()
	map_view.queue_redraw()
	_refresh_side()
	var lines = PackedStringArray()
	for l in Game.log_lines.slice(-60):
		var c = {"good": "e8b64a", "bad": "f0a48f", "info": "9fd0ff"}.get(l["k"], "b9aa92")
		lines.append("[color=#%s]%s[/color]" % [c, l["t"]])
	log_box.text = "\n".join(lines)


func _refresh_side() -> void:
	for ch in cmd_grid.get_children():
		ch.queue_free()
	if selected == "":
		var t = "[font_size=24][b]%s[/b][/font_size]\n군주 %s\n\n[color=#b9aa92]지도에서 도시를 누르세요. 도시마다 계절당 명령 횟수는 머무는 장수 수(최대 3)입니다.[/color]\n\n" % [Game.fname(Game.player), Game.ruler_name(Game.player)]
		for c in Game.cities_of(Game.player):
			t += "%s  병력 %s  민심 %d  명령 %d/%d\n" % [c["name"], map_view._fmt(c["tr"]), c["loy"], maxi(0, Game.max_act(c) - c["used"]), Game.max_act(c)]
		info.text = t
		return
	var c: Dictionary = Game.cities[selected]
	var mine: bool = c["f"] == Game.player
	var t = "[font_size=24][b]%s[/b][/font_size]  [color=%s]%s[/color]\n" % [c["name"], Game.color_of(c["f"]).to_html(false), Game.fname(c["f"])]
	t += "병력 %s · 훈련 %d · 민심 %d\n농업 %d · 상업 %d · 성벽 %d · 인구 %s\n" % [map_view._fmt(c["tr"]), c["train"], c["loy"], c["agri"], c["comm"], c["def"], map_view._fmt(c["pop"])]
	t += "[color=#b9aa92]인접: %s[/color]\n" % ", ".join(GameData.adj[selected].map(func(id): return Game.cities[id]["name"]))
	if mine:
		t += "\n[color=#e8b64a]명령 %d/%d[/color]" % [maxi(0, Game.max_act(c) - c["used"]), Game.max_act(c)]
	else:
		t += "\n관계 %d%s" % [Game.get_rel(Game.player, c["f"]), " (동맹)" if Game.allied(Game.player, c["f"]) else ""]
	var gs = Game.gens_in(selected, c["f"])
	t += "\n\n[b]장수 %d명[/b]\n" % gs.size()
	for g in gs:
		t += "[img=36x45]%s[/img] " % Game.portrait(g["id"])
		t += "%s%s  [color=#b9aa92]통%d 무%d 지%d 정%d 매%d[/color]\n" % [g["name"], " ★" if Game.facs[g["f"]]["ruler"] == g["id"] else "", g["s"][0], g["s"][1], g["s"][2], g["s"][3], g["s"][4]]
	var fr = Game.free_in(selected)
	if not fr.is_empty():
		t += "\n[b]재야[/b]\n" + "\n".join(fr.map(func(g): return g["name"]))
	info.text = t
	if not mine:
		return
	var can: bool = c["used"] < Game.max_act(c) and not busy
	var F: Dictionary = Game.facs[Game.player]
	var foes: bool = GameData.adj[selected].any(func(id): return Game.cities[id]["f"] != Game.player)
	var friends: bool = GameData.adj[selected].any(func(id): return Game.cities[id]["f"] == Game.player)
	_cmd("개간\n금 80", can and F["gold"] >= 80, func(): _do(Game.cmd_dev(c, "agri")))
	_cmd("상업\n금 80", can and F["gold"] >= 80, func(): _do(Game.cmd_dev(c, "comm")))
	_cmd("성벽\n금 100", can and F["gold"] >= 100, func(): _do(Game.cmd_dev(c, "def")))
	_cmd("구휼\n군량 500", can and F["food"] >= 500, func(): _do(Game.cmd_relief(c)))
	_cmd("징병\n천 명당 금 100", can and Game.recruit_max(c) >= 1000, _on_recruit)
	_cmd("훈련\n무료", can and c["train"] < 100, func(): _do(Game.cmd_train(c)))
	_cmd("출진", can and foes and c["tr"] >= 1000, func(): _set_mode("attack"))
	_cmd("이동", can and friends, func(): _set_mode("move"))
	_cmd("등용\n재야 %d명" % fr.size(), can and not fr.is_empty(), _on_hire)


func _cmd(label: String, enabled: bool, cb: Callable) -> void:
	var b = Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(112, 52)
	b.disabled = not enabled
	b.pressed.connect(cb)
	cmd_grid.add_child(b)


func _do(result: String) -> void:
	if result != "":
		Game.add_log(result, "good")
	_refresh()


# ───────────── 지도 클릭과 대상 선택 ─────────────
func _targets() -> Array:
	if mode == "":
		return []
	return GameData.adj[mode_src].filter(func(id):
		return Game.cities[id]["f"] != Game.player if mode == "attack" else Game.cities[id]["f"] == Game.player)


func _set_mode(m: String) -> void:
	mode = m
	mode_src = selected
	Game.add_log("%s: %s 도시를 지도에서 고르세요. (빈 곳을 누르면 취소)" % [Game.cities[selected]["name"], "공격할" if m == "attack" else "옮겨 갈"], "info")
	_refresh()


func _on_city(id: String) -> void:
	if busy:
		return
	if mode != "":
		var tg = _targets()
		var m = mode
		var src = mode_src
		mode = ""
		if id in tg:
			if m == "attack":
				await _attack_dialog(src, id)
			else:
				await _move_dialog(src, id)
		_refresh()
		return
	selected = id
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and mode != "":
		mode = ""
		_refresh()


# ───────────── 대화 상자 ─────────────
func _dialog(title: String, body: Control, ok_text: String = "확인", cancel_text: String = "") -> AcceptDialog:
	var d: AcceptDialog = ConfirmationDialog.new() if cancel_text != "" else AcceptDialog.new()
	d.title = title
	d.ok_button_text = ok_text
	if cancel_text != "":
		(d as ConfirmationDialog).cancel_button_text = cancel_text
	d.add_child(body)
	d.min_size = Vector2i(520, 0)
	ui.add_child(d)
	d.popup_centered()
	return d


## 확인을 누르면 true, 닫거나 취소하면 false.
func _wait(d: AcceptDialog) -> bool:
	var result = [false]
	d.confirmed.connect(func(): result[0] = true)
	await d.visibility_changed
	d.queue_free()
	return result[0]


func _text(t: String) -> RichTextLabel:
	var r = RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(500, 0)
	r.text = t
	return r


func _message(title: String, text: String) -> void:
	await _wait(_dialog(title, _text(text)))


## 여러 선택지 중 하나를 고른다. 고른 번호(0부터), 닫으면 -1.
func _choose(title: String, text: String, options: Array) -> int:
	var d = AcceptDialog.new()
	d.title = title
	d.add_child(_text(text))
	d.get_ok_button().visible = false
	var picked = [-1]
	for i in options.size():
		d.add_button(options[i], false, str(i))
	d.custom_action.connect(func(a):
		picked[0] = int(str(a))
		d.hide())
	d.min_size = Vector2i(520, 0)
	ui.add_child(d)
	d.popup_centered()
	await d.visibility_changed
	d.queue_free()
	return picked[0]


func _slider(min_v: int, max_v: int, value: int, step: int, label_fn: Callable) -> Array:
	var box = VBoxContainer.new()
	var s = HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(480, 28)
	var l = Label.new()
	var upd = func(_v = 0): l.text = label_fn.call(int(s.value))
	s.value_changed.connect(upd)
	upd.call()
	box.add_child(s)
	box.add_child(l)
	return [box, s]


func _on_recruit() -> void:
	var c: Dictionary = Game.cities[selected]
	var mx = Game.recruit_max(c)
	var sl = _slider(1000, mx, mini(3000, mx), 1000, func(v): return "%d명 · 금 %d · 민심 -%d" % [v, v / 10, roundi(v / 1000.0 * 1.5)])
	if await _wait(_dialog("%s 징병" % c["name"], sl[0], "징병", "취소")):
		_do(Game.cmd_recruit(c, int(sl[1].value)))


func _on_hire() -> void:
	var c: Dictionary = Game.cities[selected]
	var fr = Game.free_in(selected)
	var opts: Array = fr.map(func(g): return "%s (%d%%)" % [g["name"], Game.recruit_chance(Game.player, g)])
	var text = "\n\n".join(fr.map(func(g): return "[b]%s[/b] %s" % [g["name"], g["bio"]]))
	var i = await _choose("재야 인물 등용", text, opts)
	if i >= 0:
		_do(Game.cmd_hire(c, fr[i]["id"]))


func _attack_dialog(src_id: String, tgt_id: String) -> void:
	var src: Dictionary = Game.cities[src_id]
	var tgt: Dictionary = Game.cities[tgt_id]
	if Game.allied(Game.player, tgt["f"]):
		if await _choose("동맹국 공격", "%s는 동맹국입니다. 공격하면 동맹이 깨집니다." % Game.fname(tgt["f"]), ["그만둔다", "그래도 공격"]) != 1:
			return
	var gs = Game.gens_in(src_id, Game.player)
	var box = VBoxContainer.new()
	var dg = Game.best_gen(tgt_id, tgt["f"])
	box.add_child(_text("수비: %s · 병력 %d · 성벽 %d · 훈련 %d%s" % [Game.fname(tgt["f"]), tgt["tr"], tgt["def"], tgt["train"], (" · 장수 " + Game.people[dg]["name"]) if dg != "" else ""]))
	var ob = OptionButton.new()
	for g in gs:
		ob.add_item("%s (통%d 무%d 지%d)" % [g["name"], g["s"][0], g["s"][1], g["s"][2]])
	ob.add_item("장수 없이")
	box.add_child(ob)
	var odds_l = Label.new()
	odds_l.add_theme_color_override("font_color", GOLD)
	var gid_of = func() -> String: return gs[ob.selected]["id"] if ob.selected < gs.size() else ""
	var sl = _slider(1000, src["tr"], maxi(1000, int(src["tr"] * 0.8 / 500) * 500), 500, func(v): return "%d명 출진 · 성에 %d명 남음 · 군량 %d" % [v, src["tr"] - v, roundi(v / 20.0)])
	var upd = func(_v = 0):
		var p = Battle.odds(Game, {"g": gid_of.call(), "tr": int(sl[1].value), "train": src["train"]},
			{"g": dg, "tr": tgt["tr"], "train": tgt["train"], "def": tgt["def"]}, 60)
		odds_l.text = "예상 승산 %d%%" % roundi(p * 100)
	sl[1].value_changed.connect(upd)
	ob.item_selected.connect(upd)
	upd.call()
	box.add_child(sl[0])
	box.add_child(odds_l)
	if not await _wait(_dialog("%s → %s 출진" % [src["name"], tgt["name"]], box, "출진", "취소")):
		return
	busy = true
	var res = Game.attack(src, tgt, gid_of.call(), int(sl[1].value))
	await _show_battle(res)
	for gid in res["captives"]:
		var g: Dictionary = Game.people[gid]
		var is_ruler: bool = Game.facs[res["df"]]["alive"] and Game.facs[res["df"]]["ruler"] == gid
		var opts = ["처형", "풀어 준다"]
		if not is_ruler:
			opts.append("등용 (%d%%)" % Game.recruit_chance(Game.player, g))
		var i = await _choose("포로: " + g["name"], "%s\n\n%s의 %s를 사로잡았습니다." % [g["bio"], Game.fname(res["df"]), "군주" if is_ruler else "장수"], opts)
		Game.add_log(Game.resolve_captive(gid, res["df"], ["kill", "free", "hire"][i if i >= 0 else 1]), "good")
	busy = false
	await _after_events()


func _move_dialog(src_id: String, dst_id: String) -> void:
	var src: Dictionary = Game.cities[src_id]
	var dst: Dictionary = Game.cities[dst_id]
	var box = VBoxContainer.new()
	var checks: Array = []
	for g in Game.gens_in(src_id, Game.player):
		var cb = CheckBox.new()
		cb.text = g["name"]
		cb.set_meta("gid", g["id"])
		box.add_child(cb)
		checks.append(cb)
	var sl = _slider(0, src["tr"], int(src["tr"] / 2 / 500) * 500, 500, func(v): return "병력 %d명 이동" % v)
	box.add_child(sl[0])
	if await _wait(_dialog("%s → %s 이동" % [src["name"], dst["name"]], box, "이동", "취소")):
		var gids: Array = checks.filter(func(cb): return cb.button_pressed).map(func(cb): return cb.get_meta("gid"))
		if int(sl[1].value) > 0 or not gids.is_empty():
			_do(Game.cmd_move(src, dst, int(sl[1].value), gids))


func _show_battle(res: Dictionary) -> void:
	var A: Dictionary = res["A"]
	var D: Dictionary = res["D"]
	var t = "[b]%s[/b] %s %d명  對  [b]%s[/b] %s %d명\n\n" % [Game.fname(res["af"]), Game.people[A["g"]]["name"] if A["g"] != "" else "장수 없음", A["tr"],
		Game.fname(res["df"]), Game.people[D["g"]]["name"] if D["g"] != "" else "장수 없음", D["tr"]]
	for r in res["rounds"]:
		t += ("[color=#e8b64a]%s[/color]\n" if r["key"] else "%s\n") % r["text"]
	t += "\n[b]%s[/b]" % (("%s가 %s을(를) 함락했다!" % [Game.fname(res["af"]), Game.cities[res["tgt"]]["name"]]) if res["win"] else "공격군이 물러났다.")
	await _message(Game.cities[res["tgt"]]["name"] + " 공방전", t)


# ───────────── 상단 버튼 ─────────────
func _on_auto() -> void:
	if not busy:
		Game.auto_develop()


func _on_save() -> void:
	Game.add_log("게임을 저장했다." if Game.save_game() else "저장하지 못했다.", "good")
	_refresh()


func _on_end_turn() -> void:
	if busy or Game.over:
		return
	busy = true
	mode = ""
	_refresh()
	await get_tree().process_frame
	Game.end_turn()
	for res in Game.reports:
		await _show_battle(res)
	busy = false
	await _after_events()
	Game.save_game()
	_refresh()


## 턴이나 전투 뒤에 생긴 일(분기점 선택, 통일, 멸망)을 차례로 보여 준다.
func _after_events() -> void:
	await _show_stories()
	while not Game.pending_choices.is_empty():
		var fk: Dictionary = Game.pending_choices[0]
		var opts: Array = [fk["history"]["label"] + " (역사대로)"]
		for a in fk["alts"]:
			opts.append(a["label"])
		var i = await _choose("역사의 분기점 · %d년" % int(fk["year"]), "실제 역사에서는 이렇게 흘러갔습니다: %s.\n어느 길을 가시겠습니까?" % fk["history"]["label"], opts)
		Game.resolve_fork(fk, maxi(i, 0))
		await _show_stories()
	if Game.unified != "" and not Game.fired.has("_unify_shown"):
		Game.fired["_unify_shown"] = true
		await _message("한반도 통일", "%d년, %s가 한반도의 모든 성을 차지했습니다.\n통일 이후의 시대는 다음 단계에서 이어집니다." % [Game.year(), Game.fname(Game.unified)])
	if Game.over:
		await _message("나라가 무너졌다", "%s, %s의 마지막 성이 함락되었습니다." % [Game.date_str(), Game.fname(Game.player)])
		_show_title()
	_refresh()


# ───────────── 사건 설명 화면 ─────────────
## 쌓인 사건 스크립트를 차례로 보여 준다. 장면마다 초상화·이름·대사, [다음]과 [건너뛰기].
func _show_stories() -> void:
	while not Game.stories.is_empty():
		var st: Dictionary = Game.stories.pop_front()
		await _story_dialog(st)


func _story_dialog(st: Dictionary) -> void:
	var d = AcceptDialog.new()
	d.title = "%s · %s" % [st["date"], st["title"]]
	d.min_size = Vector2i(720, 300)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var pic = TextureRect.new()
	pic.custom_minimum_size = Vector2(150, 188)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(pic)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var who = Label.new()
	who.add_theme_font_override("font", serif)
	who.add_theme_font_size_override("font_size", 22)
	who.add_theme_color_override("font_color", GOLD)
	col.add_child(who)
	var body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.custom_minimum_size = Vector2(520, 150)
	body.add_theme_font_size_override("normal_font_size", 18)
	col.add_child(body)
	var page = Label.new()
	page.add_theme_color_override("font_color", MUTE)
	col.add_child(page)
	row.add_child(col)
	d.add_child(row)
	d.ok_button_text = "다음 ▶"
	d.add_button("건너뛰기", true, "skip")
	var lines: Array = st["lines"]
	var idx = [0]
	var show_line = func():
		var l: Dictionary = lines[idx[0]]
		var narr: bool = l["name"] == ""
		who.text = "" if narr else l["name"]
		pic.visible = not narr
		if not narr:
			pic.texture = load(l["portrait"])
		body.text = ("[i]%s[/i]" if narr else "“%s”") % l["text"]
		page.text = "%d / %d" % [idx[0] + 1, lines.size()]
		d.ok_button_text = "닫기" if idx[0] == lines.size() - 1 else "다음 ▶"
	show_line.call()
	d.dialog_hide_on_ok = false
	d.confirmed.connect(func():
		idx[0] += 1
		if idx[0] >= lines.size():
			d.hide()
		else:
			show_line.call())
	d.custom_action.connect(func(_a): d.hide())
	ui.add_child(d)
	d.popup_centered()
	await d.visibility_changed
	d.queue_free()


func _on_diplomacy() -> void:
	if busy or Game.dip_used:
		return
	var others: Array = GameData.faction_ids().filter(func(f): return f != Game.player and Game.facs[f]["alive"])
	var box = VBoxContainer.new()
	var t = ""
	for f in others:
		t += "%s  관계 %d%s  · %d성 · 병력 %s\n" % [Game.fname(f), Game.get_rel(Game.player, f), " (동맹)" if Game.allied(Game.player, f) else "", Game.cities_of(f).size(), map_view._fmt(Game.total_troops(f))]
	box.add_child(_text(t))
	var fo = OptionButton.new()
	for f in others:
		fo.add_item(Game.fname(f))
	var ao = OptionButton.new()
	var acts = [["gift", "친선 (금 200)"], ["ally", "동맹 제안"], ["break", "동맹 파기"], ["surrender", "항복 권고"]]
	for a in acts:
		ao.add_item(a[1])
	box.add_child(fo)
	box.add_child(ao)
	if await _wait(_dialog("외교 (한 계절에 한 번)", box, "실행", "닫기")):
		var msg = Game.diplomacy(others[fo.selected], acts[ao.selected][0])
		await _message("외교 결과", msg)
		await _after_events()


func _on_chronicle() -> void:
	var t = ""
	for i in range(Game.chron.size() - 1, -1, -1):
		var e: Dictionary = Game.chron[i]
		var c = {"fork": "f0a48f", "turn": "e8b64a"}.get(e["k"], "f1e8d8")
		t += "[color=#b9aa92]%s[/color]  [color=#%s]%s[/color]\n" % [e["d"], c, e["t"]]
	var r = _text("[color=#b9aa92]붉은 줄은 실제 역사와 갈라진 순간, 금빛 줄은 큰 전환점입니다.[/color]\n\n" + t)
	r.fit_content = false
	r.custom_minimum_size = Vector2(620, 480)
	await _wait(_dialog("연표 · 내가 쓴 역사", r))
