class_name SkirmishScene
extends Control
## 직접 지휘하는 싸움의 화면. 왼쪽은 격자 전장(SkirmishBoard), 오른쪽은 부대 정보와 명령, 기록.
## 부대를 누르고, 갈 칸을 누르고, 할 일을 고른다. 오른쪽 단추나 ESC는 한 단계 취소. 취소할 것이 없을 때 ESC는 메뉴를 연다.

const PANEL_W := 340
const HELP := "부대를 누르면 갈 수 있는 칸이 파랗게 보입니다. 적을 바로 누르면 다가가 공격합니다. 오른쪽 단추는 취소."

const HELP_SEA := "배를 누르면 갈 수 있는 칸이 파랗게 보입니다. 여러 배로 같은 적을 에워싸면 더 세게 칩니다. 오른쪽 단추는 취소."

signal _said(kind: String, val: Variant)     # 플레이어의 입력: cell, cancel, menu, end, auto, skip, relief, retreat, start, close

var sk: Skirmish
var board: SkirmishBoard
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")
var turn_l: Label
var score_l: RichTextLabel
var card: HBoxContainer
var pic: PortraitFrame
var card_text: RichTextLabel
var menu: VBoxContainer
var log_box: RichTextLabel
var foot: GridContainer
var caption: Label
var banner: Label
var menu_open := Callable()  # ESC 메뉴를 열고 닫힐 때까지 기다린다 (main.gd가 넣는다)
var title := ""             # 해전의 이름. 비어 있으면 "○○ 공방전"
var auto := false            # 남은 싸움을 맡겼다
var _btn := {}
var _from: Dictionary = {}   # 고른 부대가 갈 수 있는 길 (마우스를 올린 칸까지 길을 그린다)
var _aim: Dictionary = {}    # 고르는 중인 공격 {u, act, art}: 마우스를 올린 적에 대한 예측을 보인다


func _init(s: Skirmish) -> void:
	sk = s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_said.emit("cancel", "esc")
		get_viewport().set_input_as_handled()


# ───────────── 흐름 ─────────────
## 싸움이 끝나고 창을 닫을 때까지 진행한다.
func run() -> void:
	for l in sk.opening:
		_log(l)
	await _deploy()
	await _banner("싸움 시작")
	while not sk.done:
		await _banner("%d차례 · %s" % [sk.turn, "우리 차례" if sk.side == sk.me else "적의 차례"])
		if sk.side == sk.me and not auto:
			await _my_turn()
		while not sk.done:
			var u = sk.next_auto(auto or sk.side != sk.me)
			if u == null:
				break
			await _auto_move(u)
		if not sk.done:
			await _play(sk.end_side())
	await _show_result()


## 싸움 전 배치: 우리 부대 둘을 차례로 누르거나 부대와 빈칸을 눌러 자리를 바꾼다.
func _deploy() -> void:
	if sk.role == "officer":
		board.zone_cells = []
		_say("%s의 부대를 맡았습니다. 나머지 부대는 성을 지키는 장수가 이끕니다." % Game.people[Game.hero]["name"])
	else:
		board.zone_cells = sk.deploy_zone()
		_say("노란 칸 안에서 배를 눌러 자리와 배의 종류를 바꿀 수 있습니다. 준비되면 싸움을 시작하십시오." if sk is Naval else "노란 칸 안에서 부대를 눌러 자리와 병종을 바꿀 수 있습니다. 준비되면 싸움을 시작하십시오.")
	_foot_state(false)
	while true:
		var items: Array = []
		if board.chosen != null and sk.role != "officer":
			for id in sk.kinds_for(board.chosen):
				var spec := Troops.spec(Game, id)
				items.append([("✓ " if id == board.chosen["spec"]["id"] else "") + I18n.t(spec["name"]), "kind", id, spec["desc"]])
		_menu([["싸움 시작", "start", null, ""], ["모두 맡긴다", "auto", null, "우리 부대도 컴퓨터가 움직인다"]] if items.is_empty() else items)
		var x: Array = await _said
		if x[0] == "start":
			break
		if x[0] == "auto":
			auto = true
			break
		if x[0] == "cancel":
			if board.chosen == null:
				await _esc(x)
			board.chosen = null
		if x[0] == "kind":
			sk.set_kind(board.chosen, x[1])
			_show_unit(board.chosen)
			Sfx.play("city")
		if x[0] == "cell":
			var p: Vector2i = x[1]
			var v = sk.unit_at(p)
			if v != null:
				_show_unit(v)
			if sk.role == "officer":
				continue
			if board.chosen == null:
				if v != null and v["side"] == sk.me:
					board.chosen = v
			elif p in board.zone_cells and (v == null or v["side"] == sk.me):
				var u: Dictionary = board.chosen
				if v != null:
					v["pos"] = u["pos"]
					board.place(v)
				u["pos"] = p
				board.place(u)
				board.chosen = null
				Sfx.play("city")
	for u in sk.units:
		u["home"] = u["pos"]
	board.zone_cells = []
	board.chosen = null
	_menu([])


## 우리 부대를 하나씩 움직인다. 차례를 끝내거나 맡기거나 싸움이 끝나면 돌아간다.
func _my_turn() -> void:
	_say(HELP_SEA if sk is Naval else HELP)
	while not sk.done and not sk.ready_units().is_empty():
		_foot_state(true)
		_menu([])
		var x: Array = await _said
		match x[0]:
			"cancel":
				await _esc(x)
			"end":
				for u in sk.ready_units():
					sk.wait(u)
			"auto":
				auto = true
				_foot_state(false)
				return
			"skip":
				sk.finish_auto()
				for u in sk.units:
					board.place(u)
				board.redraw_ground()
				for t in sk.log_lines.slice(-6):
					_log(t)
				return
			"relief":
				var t := sk.call_relief()
				_log(t)
				_say(t)
				Sfx.play("march")
			"retreat":
				if await _confirm("군사를 거두어 물러날까요?" if sk.me == "a" or sk is Naval else "성을 버리고 이웃 성으로 물러날까요? 군사 85%와 장수들이 빠져나갑니다."):
					await _play(sk.retreat())
			"cell":
				var u = sk.unit_at(x[1])
				if u == null:
					_show_cell(x[1])
				else:
					_show_unit(u)
					if sk.mine(u) and not u["acted"] and u["side"] == sk.side:
						if u["stun"]:
							_say("%s은(는) 혼란에 빠져 이번 차례에 움직일 수 없습니다." % u["name"])
							sk.wait(u)
						else:
							await _command(u)
	_foot_state(false)


## 취소할 것이 없는데 ESC를 눌렀으면 메뉴를 연다 (오른쪽 단추는 그냥 넘긴다).
func _esc(x: Array) -> void:
	if x[1] == "esc" and menu_open.is_valid():
		await menu_open.call()


## 부대 하나를 고른 뒤: 칸 고르기 → 할 일 고르기 → 대상 고르기. 취소하면 앞 단계로 돌아간다.
func _command(u: Dictionary) -> void:
	_foot_state(false)
	Sfx.play("city")
	board.chosen = u
	var home: Vector2i = u["pos"]
	while true:
		# 1. 어디로
		u["pos"] = home
		board.place(u)
		var from := sk.reach(u)
		var stops := sk.stops(u, from)
		_from = from
		board.clear_marks()
		board.move_cells = stops
		board.hit_cells = _threat(u, stops)
		_menu([["제자리에서", "stay", null, "움직이지 않고 할 일을 고른다"], ["취소", "cancel", null, ""]])
		var x: Array = await _said
		var to := home
		var quick = null
		if x[0] == "cancel":
			board.clear_marks()
			board.chosen = null
			_menu([])
			return
		elif x[0] == "cell":
			var v = sk.unit_at(x[1])
			if v != null and v["side"] == u["side"] and v != u and sk.mine(v) and not v["acted"]:
				board.clear_marks()
				_show_unit(v)
				if not v["stun"]:
					await _command(v)
				return
			if x[1] in stops:
				to = x[1]
			elif x[1] in board.hit_cells:
				to = _best_spot(u, stops, x[1])
				quick = x[1]
			else:
				continue
		elif x[0] != "stay":
			continue
		board.clear_marks()
		_menu([])
		if to != home:
			Sfx.play("march")
			await board.walk(u, sk.path_to(from, to))
			u["pos"] = to
			board.place(u)
		# 2. 무엇을
		var ev = await _choose_act(u, quick)
		if ev == null:
			continue
		board.clear_marks()
		board.chosen = null
		_aim = {}
		_menu([])
		u["moved"] = true
		await _play(ev)
		if not sk.done:
			await _play(sk.after_move())
		return


## 옮긴 뒤 닿을 수 있는 적과 성문의 칸
func _threat(u: Dictionary, stops: Array) -> Array:
	var out: Array = []
	for p in stops:
		for v in sk.targets(u, p):
			if not v["pos"] in out:
				out.append(v["pos"])
		for g in sk.gate_targets(u, p):
			if not g in out:
				out.append(g)
	return out


## 적을 바로 눌렀을 때 설 자리: 덜 다치는 칸
func _best_spot(u: Dictionary, stops: Array, at: Vector2i) -> Vector2i:
	var best: Vector2i = u["pos"]
	var bs := 1e9
	for p in stops:
		if not sk.can_hit(u, p, at):
			continue
		var v = sk.unit_at(at)
		var s := Skirmish.dist(p, u["pos"]) * 0.01
		if v != null:
			var fc := sk.forecast(u, v, p)
			s += fc["take"] - fc["deal"]
		if s < bs:
			bs = s
			best = p
	return best


## 할 일과 대상을 고른다. 일어난 일을 돌려주고, 취소하면 null. quick = 이미 누른 적의 칸
func _choose_act(u: Dictionary, quick) -> Variant:
	while true:
		var foes := sk.targets(u, u["pos"])
		var gates := sk.gate_targets(u, u["pos"])
		var cells: Array = foes.map(func(v): return v["pos"]) + gates
		var duels := sk.duel_targets(u, u["pos"])
		var act := ""
		var art := ""
		if quick != null:
			act = "strike"
		else:
			board.clear_marks()
			board.hit_cells = cells
			_aim = {"u": u, "act": "strike"}
			var items: Array = []
			if not cells.is_empty():
				items.append(["공격", "menu", "strike", "적이나 성문을 친다"])
			if not duels.is_empty():
				items.append(["일기토", "menu", "duel", "이웃한 적장과 겨룬다. 진 부대는 병력 35%를 잃고, 장수가 죽기도 한다"])
			for a in sk.arts_of(u):
				if not sk.art_targets(u, a, u["pos"]).is_empty():
					items.append(["%s (책략치 %d)" % [Skirmish.ARTS[a]["name"], Skirmish.ARTS[a]["cost"]], "menu", "art:" + a, Skirmish.ARTS[a]["desc"]])
			items.append(["대기", "menu", "wait", "이 부대의 차례를 마친다"])
			items.append(["취소", "cancel", null, ""])
			_menu(items)
			var x: Array = await _said
			if x[0] == "cancel":
				_aim = {}
				return null
			if x[0] == "cell" and x[1] in cells:
				act = "strike"
				quick = x[1]
			elif x[0] == "menu":
				act = x[1]
			else:
				continue
		if act == "wait":
			sk.wait(u)
			return []
		if act.begins_with("art:"):
			art = act.substr(4)
			act = "art"
			cells = sk.art_targets(u, art, u["pos"]).map(func(v): return v["pos"])
		elif act == "duel":
			cells = duels.map(func(v): return v["pos"])
		_aim = {"u": u, "act": act, "art": art}
		board.clear_marks()
		if act == "art":
			board.art_cells = cells
		else:
			board.hit_cells = cells
		var at = quick
		quick = null
		# 대상이 정해졌으면 예측을 보여 주고 한 번 더 확인한다
		while true:
			var items: Array = []
			if at != null:
				_preview(at)
				items.append(["실행", "go", null, ""])
			else:
				_say("대상을 고르십시오.")
			items.append(["취소", "cancel", null, ""])
			_menu(items)
			var x: Array = await _said
			if x[0] == "cancel":
				break
			if x[0] == "cell" and x[1] in cells and x[1] != at:
				at = x[1]
			elif at != null and (x[0] == "go" or (x[0] == "cell" and x[1] == at)):
				var v = sk.unit_at(at)
				match act:
					"strike": return sk.strike(u, v) if v != null else sk.strike_gate(u, at)
					"duel": return sk.fight_duel(u, v)
					"art": return sk.cast(u, art, v)
	return null


func _auto_move(u: Dictionary) -> void:
	var pl := sk.plan(u)
	if pl["to"] != u["pos"]:
		board.chosen = u
		await board.walk(u, pl["path"])
	var ev := sk.perform(pl)
	board.place(u)
	await _play(ev)
	board.chosen = null


func _play(ev: Array) -> void:
	for e in ev:
		if e["k"] == "duel":
			await _duel_cut(e)
	await board.play(ev, func(t):
		_log(t)
		_say(t), func(id): Sfx.play(id))
	_refresh_top()


# ───────────── 화면 짜기 ─────────────
func _build() -> void:
	var back := ColorRect.new()
	back.color = Color("14100c")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	board = SkirmishBoard.new(sk)
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.offset_right = -PANEL_W
	board.offset_bottom = -44
	board.cell_pressed.connect(func(p): _said.emit("cell", p))
	board.cancelled.connect(func(): _said.emit("cancel", null))
	board.cell_hovered.connect(_on_hover)
	add_child(board)

	caption = _label("", 17, Color("fff0cf"))
	caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -44
	caption.offset_left = 16
	caption.offset_right = -PANEL_W - 10
	caption.clip_text = true
	add_child(caption)

	banner = _label("", 46, Color("fff0cf"), true)
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.offset_right = -PANEL_W
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.modulate.a = 0.0
	add_child(banner)

	var side := PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_W
	var sb := UITheme.box(Color("15100c"), UITheme.GOLD.darkened(0.5), 0, 0, 12)
	sb.border_width_left = 2
	side.add_theme_stylebox_override("panel", sb)
	add_child(side)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	side.add_child(col)
	col.add_child(_label(title if title != "" else "%s 공방전" % sk.tgt["name"], 25, Color("f6e7c4"), true))
	turn_l = _label("", 15, UITheme.GOLD)
	turn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 지형 설명이 길면 옆 판이 화면 밖으로 밀려난다
	turn_l.custom_minimum_size = Vector2(PANEL_W - 40, 0)
	col.add_child(turn_l)
	score_l = RichTextLabel.new()
	score_l.bbcode_enabled = true
	score_l.fit_content = true
	col.add_child(score_l)
	col.add_child(HSeparator.new())
	card = HBoxContainer.new()
	card.custom_minimum_size = Vector2(0, 124)
	card.add_theme_constant_override("separation", 10)
	col.add_child(card)
	pic = PortraitFrame.new("", Vector2(84, 105))
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_child(pic)
	card_text = RichTextLabel.new()
	card_text.bbcode_enabled = true
	card_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_text.add_theme_font_size_override("normal_font_size", 14)
	card_text.add_theme_font_size_override("bold_font_size", 19)
	card.add_child(card_text)
	menu = VBoxContainer.new()
	menu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_theme_constant_override("separation", 5)
	col.add_child(menu)
	log_box = RichTextLabel.new()
	log_box.custom_minimum_size = Vector2(0, 112)
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 13)
	log_box.add_theme_color_override("default_color", UITheme.MUTE)
	col.add_child(log_box)
	foot = GridContainer.new()
	foot.columns = 2
	foot.add_theme_constant_override("h_separation", 6)
	foot.add_theme_constant_override("v_separation", 6)
	col.add_child(foot)
	for b in [["end", "차례 끝내기", "남은 부대는 제자리에서 쉰다"], ["relief", "구원 요청", "이웃 성에 군사를 청한다. 한 번만 할 수 있다"],
			["auto", "맡긴다", "남은 싸움은 우리 부대도 컴퓨터가 움직인다"], ["skip", "결과만 보기", "남은 싸움을 컴퓨터가 바로 끝낸다"],
			["retreat", "물러난다", ""], ["speed", "빠르기 ×1", "움직임을 보여 주는 빠르기"]]:
		var btn := Button.new()
		btn.text = b[1]
		btn.tooltip_text = b[2]
		Art.set_icon(btn, {"end": "end_turn", "relief": "signal", "skip": "result"}.get(b[0], b[0]), 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.add_theme_font_size_override("font_size", 14)
		var id: String = b[0]
		if id == "speed":
			btn.pressed.connect(func():
				board.speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[board.speed]
				btn.text = "빠르기 ×%d" % int(board.speed))
		else:
			btn.pressed.connect(func(): _said.emit(id, null))
		foot.add_child(btn)
		_btn[id] = btn
	UITheme.accent(_btn["end"])
	_show_unit(sk.leader(sk.me))
	_refresh_top()


func _label(text: String, px: int, col: Color, big: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	if big:
		l.add_theme_font_override("font", serif)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 10)
	return l


func _refresh_top() -> void:
	turn_l.text = "%d / %d차례 · %s" % [mini(sk.turn, sk.turns), sk.turns, sk.sea_text() if sk is Naval else Battle.terrain_text(sk.field)]
	if sk.weather != "clear":
		turn_l.text += "\n%s: %s" % [sk.weather_def()["name"], sk.weather_def()["desc"]]
	var goal := "%d차례를 버티거나 적의 대장 부대를 무너뜨리면 이긴다." % Skirmish.TURNS
	if sk.me == "a":
		goal = "%d차례 안에 본성을 밟거나 적을 모두 무너뜨리면 이긴다." % Skirmish.TURNS
	if sk is Naval:
		goal = "%d차례 안에 적의 대장선을 가라앉히거나 함대를 흩어 놓으면 이긴다." % sk.turns if sk.me == "a" else "%d차례를 막아 내거나 적의 대장선을 가라앉히면 이긴다." % sk.turns
	score_l.text = "[color=#%s]%s %d명[/color]  對  [color=#%s]%s %d명[/color]\n[color=#b9aa92]%s[/color]" % [
		Game.color_of(sk.src["f"]).lightened(0.3).to_html(false), Game.fname(sk.src["f"]), roundi(sk.troops("a")),
		Game.color_of(sk.tgt["f"]).lightened(0.3).to_html(false), Game.fname(sk.tgt["f"]), roundi(sk.troops("d")), goal]


## 아래쪽 단추: 우리가 부대를 고를 때만 누를 수 있다
func _foot_state(on: bool) -> void:
	for id in _btn:
		if id != "speed":
			_btn[id].disabled = not on
	if on:
		_btn["relief"].disabled = sk.helper().is_empty()
		_btn["retreat"].disabled = not sk.can_retreat()


func _show_unit(u: Dictionary) -> void:
	pic.visible = u["gid"] != ""
	if u["gid"] != "":
		pic.set_portrait(Game.portrait(u["gid"]), Game.color_of(u["f"]))
	var t := "[b]%s[/b]\n%s %s%s\n병력 %d / %d\n통솔 %d · 무력 %d · 지력 %d" % [u["name"], Game.fname(u["f"]), u["spec"]["name"],
		(" · 대장선" if sk is Naval else " · 대장") if u["lead"] else "", roundi(u["tr"]), roundi(u["max"]), u["s"][0], u["s"][1], u["s"][2]]
	if u["gid"] != "":
		t += "\n책략치 %d / %d" % [u["mp"], u["mp_max"]]
	t += "\n[color=#d8c79f]%s[/color]" % u["spec"]["desc"]
	card_text.text = t + "\n[color=#b9aa92]%s[/color]" % _terrain_line(u["pos"])


func _show_cell(p: Vector2i) -> void:
	pic.visible = false
	card_text.text = _terrain_line(p)


func _terrain_line(p: Vector2i) -> String:
	var t: Dictionary = Skirmish.TERRAIN[sk.terrain_at(p)]
	var s := "%s · 방어 %+d%%" % [t["name"], roundi((t["def"] - 1.0) * 100)]
	if t["foot"] >= Skirmish.BLOCK:
		s = "%s · 지나갈 수 없다" % t["name"]
	elif sk.terrain_at(p) == "current":
		s = "물살 · 차례마다 한 칸 밀린다. 물살을 타고 치면 %d%% 세고, 거스르면 그만큼 약하다" % roundi(Naval.FLOW * 100)
	elif sk.terrain_at(p) in Skirmish.HIGH:
		s += " · 활이 한 칸 더 나간다"
	if sk.gate_closed(p):
		s += " · 성문 %d / %d" % [roundi(sk.gates[p]), roundi(sk.gate_max)]
	return s


func _on_hover(p: Vector2i) -> void:
	if not sk.inside(p):
		return
	board.path = sk.path_to(_from, p) if p in board.move_cells else []
	if not _aim.is_empty() and (p in board.hit_cells or p in board.art_cells):
		_preview(p)
		return
	var v = sk.unit_at(p)
	if v != null:
		_show_unit(v)


## 고른 행동을 이 칸에 했을 때의 예측
func _preview(p: Vector2i) -> void:
	var u: Dictionary = _aim["u"]
	var v = sk.unit_at(p)
	if v == null:
		_show_cell(p)
		_say("성문을 치면 약 %d (남은 단단함 %d)" % [roundi(sk.gate_damage(u)), roundi(sk.gates.get(p, 0.0))])
		return
	_show_unit(v)
	match _aim["act"]:
		"strike":
			var fc := sk.forecast(u, v, u["pos"])
			if sk is Naval and sk.ring(u, v) > 0:
				card_text.text += "\n[color=#9fd08a]에워싸기 +%d%%[/color]" % roundi(sk.ring(u, v) * Naval.RING * 100)
			_say("%s 공격: 적 약 %d명 손실 · %s" % [v["name"], roundi(fc["deal"]), "반격으로 우리 약 %d명 손실" % roundi(fc["take"]) if fc["take"] > 0.0 else "반격 없음"])
		"duel":
			_say("%s과(와) 일기토: 이길 확률 %d%% (무력 %d 대 %d)" % [v["name"], roundi(Skirmish.duel_chance(u, v) * 100), u["s"][1], v["s"][1]])
		"art":
			var a: String = _aim["art"]
			var n := sk.art_amount(u, a, v)
			_say("%s: 성공 %d%%%s" % [Skirmish.ARTS[a]["name"], roundi(sk.art_chance(u, a, v) * 100),
				"" if a == "confuse" else (" · 병력 %d명 회복" % roundi(n) if a == "rally" else " · 적 약 %d명 손실" % roundi(n))])


## 고르는 단추의 아이콘. 책략은 그 책략의 그림(화계 fire, 수계 water …)
func _menu_icon(it: Array) -> String:
	if it[1] == "menu":
		return str(it[2]).trim_prefix("art:")
	return {"start": "horn", "auto": "auto", "stay": "wait"}.get(it[1], "")


## items: [글, 보낼 신호, 값, 설명]
func _menu(items: Array) -> void:
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.tooltip_text = it[3]
		Art.set_icon(b, _menu_icon(it))
		b.custom_minimum_size = Vector2(0, 38)
		b.set_meta("say", it[1])
		b.set_meta("val", it[2])
		if it[1] in ["start", "go", "close"]:
			UITheme.accent(b)
		b.pressed.connect(func(): _said.emit(it[1], it[2]))
		menu.add_child(b)


func _confirm(text: String) -> bool:
	_foot_state(false)
	_say(text)
	_menu([["그렇게 한다", "go", null, ""], ["취소", "cancel", null, ""]])
	while true:
		var x: Array = await _said
		if x[0] in ["go", "cancel"]:
			_menu([])
			return x[0] == "go"
	return false


func _say(t: String) -> void:
	caption.text = Josa.fix(t)


func _log(t: String) -> void:
	log_box.append_text(I18n.t(t) + "\n")


func _banner(t: String) -> void:
	_refresh_top()
	banner.text = t
	var tw := create_tween().set_speed_scale(board.speed)
	tw.tween_property(banner, "modulate:a", 1.0, 0.15)
	tw.tween_interval(0.45)
	tw.tween_property(banner, "modulate:a", 0.0, 0.2)
	await tw.finished


## 일기토 장면: 두 장수의 초상화가 맞부딪친다
func _duel_cut(e: Dictionary) -> void:
	Sfx.play("duel")
	var cut := ColorRect.new()
	cut.color = Color(0.05, 0.03, 0.02, 0.88)
	cut.anchor_top = 0.28
	cut.anchor_bottom = 0.72
	cut.anchor_right = 1.0
	cut.offset_right = -PANEL_W
	cut.clip_contents = true
	add_child(cut)
	var w := size.x - PANEL_W
	var h := size.y * 0.44
	var faces: Array = []
	for i in 2:
		var u: Dictionary = [e["u"], e["v"]][i]
		var f := PortraitFrame.new(Game.portrait(u["gid"]), Vector2(h * 0.62, h * 0.78))
		f.accent = Game.color_of(u["f"])
		f.position = Vector2(-h if i == 0 else w + h * 0.4, h * 0.04)
		var n := _label("%s  무력 %d" % [u["name"], u["s"][1]], 22, Color("fff0cf"), true)
		n.position = Vector2(0, h * 0.8)
		f.add_child(n)
		cut.add_child(f)
		faces.append(f)
	var tw := create_tween().set_speed_scale(minf(board.speed, 2.0))
	tw.tween_property(faces[0], "position:x", w * 0.5 - h * 0.72, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(faces[1], "position:x", w * 0.5 + h * 0.1, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	for i in 3:
		tw.tween_property(cut, "color", Color(0.6, 0.5, 0.4, 0.9), 0.05)
		tw.tween_property(cut, "color", Color(0.05, 0.03, 0.02, 0.88), 0.18)
	var loser: Control = faces[1] if e["win"] == e["u"] else faces[0]
	tw.tween_property(loser, "modulate", Color(0.35, 0.3, 0.3, 0.7), 0.25)
	tw.parallel().tween_property(loser, "position:y", h * 0.16, 0.25)
	tw.tween_interval(0.6)
	await tw.finished
	cut.queue_free()


func _show_result() -> void:
	board.clear_marks()
	_foot_state(false)
	_refresh_top()
	var won: bool = sk.win == (sk.me == "a")
	Sfx.play("win" if won else "lose")
	var head := "승리" if won else ("후퇴" if sk.retreated != "" else "패배")
	banner.text = head
	banner.add_theme_font_size_override("font_size", 84)
	banner.add_theme_color_override("font_color", Color("ffe08a") if won else Color("f0a48f"))
	banner.modulate.a = 1.0
	_say(sk.reason + ".")
	pic.visible = false
	var r := sk.result()
	var t := "[b]%s[/b]\n%s.\n공격군 손실 %d명\n" % [head, sk.reason, roundi(sk.A["tr"] - r["at"])]
	if sk is Naval:
		t = "[b]%s[/b]\n%s.\n공격 함대 손실 %d명\n막는 함대 손실 %d명" % [head, sk.reason, roundi(sk.A["tr"] - r["at"]), roundi(sk.D["tr"] - r["dt"])]
	elif sk.retreated == "":
		t += "수비군 손실 %d명" % roundi(sk.D["tr"] + sk.relief_total - r["dt"])
	card_text.text = t
	_menu([["닫기", "close", null, ""]])
	while (await _said)[0] != "close":
		pass
