class_name BattleScene
extends Control
## 우리 성이 공격받았을 때의 전투 장면. 위는 전장 그림과 두 장수, 가운데는 전황도와 기록, 아래는 고를 수 있는 명령.
## 규칙은 모두 Defence에 있고 여기서는 보여 주고 고르게만 한다. 효과음은 Sfx 자동 로드가 있으면 낸다.

const STAGE_H := 0.46        # 화면 높이에서 전장 그림이 차지하는 몫
const LINE_WAIT := 0.55      # 기록 한 줄을 보여 주는 시간
const KEY_WAIT := 1.3        # 중요한 줄
const RED := Color("f0a48f")

signal _picked(id: String)

var d: Defence
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")
var stage: BattleStage
var field: BattleField
var log_box: RichTextLabel
var caption: Label
var prompt: Label
var sub: Label
var gen_row: HBoxContainer
var cards: HBoxContainer
var foe_card: Dictionary
var our_card: Dictionary
var gid := ""                # 싸움을 이끌 장수
var _hurry := false          # 전장을 누르면 이번 국면의 기록을 빨리 넘긴다


func _init(battle: Defence) -> void:
	d = battle
	gid = d.D["g"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


## 싸움이 끝나고 창을 닫을 때까지 진행한다.
func run() -> void:
	_sfx("horn")
	await _prepare()
	while not d.done:
		var id := await _ask_order()
		await _play(d.delegate() if id == "delegate" else d.act(id))
	await _show_result()


# ───────────── 화면 짜기 ─────────────
func _build() -> void:
	var back := ColorRect.new()
	back.color = Color("0d0a08")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	stage = BattleStage.new()
	stage.winter = Game.season() == 3
	stage.anchor_right = 1.0
	stage.anchor_bottom = STAGE_H
	stage.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_hurry = true)
	add_child(stage)

	var title := _label("%s 공방전" % d.tgt["name"], 34, Color("fff0cf"), true)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 14
	title.offset_bottom = 60
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var when := _label("%s · %s" % [Game.date_str(), Battle.terrain_text(d.D.get("terrain", {}))], 16, UITheme.GOLD)
	when.set_anchors_preset(Control.PRESET_TOP_WIDE)
	when.offset_top = 60
	when.offset_bottom = 84
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	when.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	when.add_theme_constant_override("outline_size", 6)
	add_child(when)

	foe_card = _side_card(false)
	our_card = _side_card(true)

	caption = _label("", 28, Color("fff0cf"), true)
	caption.anchor_right = 1.0
	caption.anchor_top = STAGE_H
	caption.anchor_bottom = STAGE_H
	caption.offset_top = -64
	caption.offset_bottom = -16
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(caption)

	var low := MarginContainer.new()
	low.anchor_top = STAGE_H
	low.anchor_right = 1.0
	low.anchor_bottom = 1.0
	for m in ["left", "right", "top", "bottom"]:
		low.add_theme_constant_override("margin_" + m, 14)
	add_child(low)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	low.add_child(col)

	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 12)
	col.add_child(mid)
	field = BattleField.new(d)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(field)
	var lp := PanelContainer.new()
	lp.custom_minimum_size = Vector2(430, 0)
	lp.add_theme_stylebox_override("panel", UITheme.box(Color("100c09"), Color("3a2f22"), 1, 3, 10))
	mid.add_child(lp)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 15)
	lp.add_child(log_box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	prompt = _label("", 21, UITheme.GOLD, true)
	head.add_child(prompt)
	sub = _label("", 15, UITheme.MUTE)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.clip_text = true
	head.add_child(sub)
	gen_row = HBoxContainer.new()
	gen_row.add_theme_constant_override("separation", 6)
	head.add_child(gen_row)

	cards = HBoxContainer.new()
	cards.custom_minimum_size = Vector2(0, 138)
	cards.add_theme_constant_override("separation", 10)
	col.add_child(cards)


func _label(text: String, px: int, col: Color, big: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	if big:
		l.add_theme_font_override("font", serif)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 8)
	return l


## 전장 그림 위 양쪽의 장수 카드: 초상화, 이름, 병력 막대 (우리 쪽은 성벽도)
func _side_card(ours: bool) -> Dictionary:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.07, 0.05, 0.04, 0.86), Game.color_of(d.tgt["f"] if ours else d.src["f"]), 2, 4, 10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = 1.0 if ours else 0.0
	p.anchor_right = p.anchor_left
	p.offset_left = -346 if ours else 16
	p.offset_right = -16 if ours else 346
	p.offset_top = 16
	add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	var pic := PortraitFrame.new("", Vector2(84, 105))
	row.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	row.add_child(v)
	var c := {"pic": pic, "ours": ours}
	c["side"] = _label("", 14, UITheme.MUTE)
	c["name"] = _label("", 21, UITheme.INK, true)
	c["stat"] = _label("", 14, UITheme.MUTE)
	c["tr"] = _label("", 17, UITheme.INK)
	for k in ["side", "name", "stat", "tr"]:
		v.add_child(c[k])
	c["bar"] = ProgressBar.new()
	c["bar"].custom_minimum_size = Vector2(0, 9)
	c["bar"].show_percentage = false
	v.add_child(c["bar"])
	if ours:
		c["wall"] = _label("", 14, UITheme.MUTE)
		v.add_child(c["wall"])
	return c


func _refresh_cards() -> void:
	for c in [foe_card, our_card]:
		var id: String = gid if c["ours"] else d.A["g"]
		var f: String = d.tgt["f"] if c["ours"] else d.src["f"]
		c["side"].text = "%s · %s" % [Game.fname(f), "지키는 쪽" if c["ours"] else "치는 쪽"]
		c["name"].text = Game.people[id]["name"] if id != "" else "이끄는 장수 없음"
		var s: Array = Battle.stats_of(Game, id)
		c["stat"].text = "통솔 %d · 무력 %d · 지력 %d" % [s[0], s[1], s[2]]
		c["pic"].visible = id != ""
		if id != "":
			c["pic"].set_portrait(Game.portrait(id), Game.color_of(f))
		var tr: float = field.dt if c["ours"] else field.at
		c["tr"].text = "병력 %d" % roundi(tr)
		c["bar"].max_value = maxf(1.0, maxf(d.D["tr"], field.want_dt) if c["ours"] else float(d.A["tr"]))
		c["bar"].value = tr
		if c["ours"]:
			c["wall"].text = "성벽 %d · 훈련 %d" % [roundi(field.def), d.D["train"]]


func _process(_dt: float) -> void:
	_refresh_cards()


# ───────────── 고르기 ─────────────
func _prepare() -> void:
	var sc := d.scout()
	_log("%s의 군사 %d명이 %s에서 쳐들어왔다." % [Game.fname(d.src["f"]), d.A["tr"], d.src["name"]], true)
	_log("척후: " + sc["text"], sc["known"])
	caption.text = "적군이 몰려온다"
	match d.role:
		"officer":
			prompt.text = "어떤 대비를 건의할까?"
			sub.text = "성을 지키는 장수는 %s. 건의가 받아들여질 확률 %d%%" % [Game.people[gid]["name"] if gid != "" else "없음", roundi(d.advice_chance() * 100)]
		_:
			prompt.text = "어떻게 맞을까?"
			sub.text = "이끌 장수를 고르고 대비를 정하십시오"
	while true:
		_fill_generals()
		_fill_cards(d.stances(gid), "농성하며 모든 것을 장수에게 맡긴다")
		var id: String = await _picked
		if id.begins_with("gen:"):
			gid = id.substr(4)
			continue
		_clear(gen_row)
		d.begin(gid, "hold" if id == "delegate" else id)
		# 앞장선 장수가 정해졌다 (officer는 원래 장수 그대로)
		gid = d.D["g"]
		field.sally = d.stance in ["river", "pass", "raid"]
		await _play(d.st["rounds"].duplicate())
		field.sally = not d.st["walls"]
		if id == "delegate":
			await _play(d.delegate())
		return


func _fill_generals() -> void:
	_clear(gen_row)
	if d.role == "officer":
		return
	for g in d.generals().slice(0, 5):
		var b := Button.new()
		b.text = "%s  통%d 무%d 지%d" % [g["name"], g["s"][0], g["s"][1], g["s"][2]]
		b.toggle_mode = true
		b.button_pressed = g["id"] == gid
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func(): _picked.emit("gen:" + g["id"]))
		gen_row.add_child(b)


func _ask_order() -> String:
	field.sally = not d.st["walls"]     # 유인에 넘어가 성 밖에 나와 있다
	prompt.text = "%s 국면, 무엇을 할까?" % ["첫째", "둘째", "마지막"][d.phase]
	sub.text = "세 국면을 버티면 성을 지킨다. 적 병력이 처음의 30% 아래로 떨어지면 적이 무너진다."
	_fill_cards(d.orders(), "남은 싸움을 장수에게 맡긴다")
	var id: String = await _picked
	field.sally = id in ["sortie", "van"] or not d.st["walls"]
	return id


## 명령 카드. 마지막 카드는 언제나 맡기기.
func _fill_cards(list: Array, skip_text: String) -> void:
	_clear(cards)
	for o in list:
		cards.add_child(_card(o["id"], o["name"], o["desc"], ("성공 %d%%" % roundi(o["chance"] * 100)) if o["chance"] >= 0.0 else ""))
	var k := _card("delegate", "맡긴다", skip_text + ".", "")
	k.modulate = Color(1, 1, 1, 0.8)
	cards.add_child(k)


func _card(id: String, head: String, desc: String, chance: String) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("order", id)
	b.pressed.connect(func(): _picked.emit(id))
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 10)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var h := _label(head, 18, Color("f6e7c4"), true)
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(h)
	if chance != "":
		v.add_child(_label(chance, 14, UITheme.GOLD))
	var t := _label(desc, 13, UITheme.MUTE)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	return b


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


# ───────────── 보여 주기 ─────────────
## 기록을 한 줄씩 넘기며 병력 막대·전황도·그림 효과를 맞춘다.
func _play(lines: Array) -> void:
	_clear(cards)
	_hurry = false
	prompt.text = "싸움이 벌어지고 있다"
	sub.text = "전장을 누르면 빨리 넘깁니다"
	for l in lines:
		field.want_at = l["at"]
		field.want_dt = l["dt"]
		field.want_def = l["def"]
		_log(l["text"], l["key"])
		_effect(l["text"], l["key"])
		var left := KEY_WAIT if l["key"] else LINE_WAIT
		while left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time() * (8.0 if _hurry else 1.0)
	field.volley = 0.0


func _log(text: String, key: bool) -> void:
	log_box.append_text(("[color=#e8b64a]%s[/color]\n" if key else "%s\n") % text)


## 기록 문구에 맞는 그림 효과와 소리
func _effect(text: String, key: bool) -> void:
	if key:
		caption.text = text
	var hit := func(words: Array) -> bool: return words.any(func(w): return text.contains(w))
	stage.night = 1.0 if hit.call(["야습", "야간 도하"]) else 0.0
	field.volley = 1.0
	if hit.call(["일기토!"]):
		stage.flash = 1.0
		stage.shake = 1.0
		_sfx("duel")
	elif hit.call(["수공 성공"]):
		stage.flood = 1.0
		stage.shake = 0.6
		_sfx("flood")
	elif hit.call(["화공", "불화살", "불길", "태웠다"]):
		stage.fire = 1.0
		_sfx("fire")
	elif hit.call(["매복", "복병", "도하", "물가"]):
		stage.arrows(60)
		_sfx("arrows")
	elif hit.call(["구원군", "떠났다"]):
		_sfx("march")
	elif hit.call(["쏟아져", "앞장서", "앞장섰"]):
		stage.shake = 0.5
		_sfx("clash")
	elif not key:
		stage.arrows(26)
		stage.shake = maxf(stage.shake, 0.25)
		if text.begins_with("1합") or text.begins_with("5합"):
			_sfx("clash")


func _show_result() -> void:
	var r := d.result()
	var kept: bool = not r["win"]
	var lost_a := roundi(d.A["tr"] - r["at"])
	caption.add_theme_font_size_override("font_size", 44)
	caption.offset_top = -92
	if kept:
		caption.text = "성을 지켜 냈다"
		prompt.text = "적군이 무너져 달아났다" if r["rout"] else "적군이 물러났다"
	elif r["retreat"] != "":
		caption.text = "성을 내주고 물러났다"
		prompt.text = "장수들이 %s(으)로 빠져나갔다" % Game.cities[r["retreat"]]["name"]
	else:
		caption.text = "성이 함락되었다"
		caption.add_theme_color_override("font_color", RED)
		prompt.text = "성벽 위에 적의 깃발이 올랐다"
		stage.fire = 1.0
	stage.settle = true
	sub.text = "적 손실 %d명" % lost_a
	if r["retreat"] == "":
		sub.text += " · 우리 손실 %d명" % roundi(d.D["tr"] + d.relief_total - r["dt"])
	if d.relief_total > 0:
		sub.text += " · 구원군 %d명" % d.relief_total
	_sfx("win" if kept else "lose")
	_clear(cards)
	var b := Button.new()
	b.text = "닫기"
	b.set_meta("order", "close")
	b.custom_minimum_size = Vector2(260, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", serif)
	b.add_theme_font_size_override("font_size", 20)
	UITheme.accent(b)
	b.pressed.connect(func(): _picked.emit("close"))
	cards.add_child(b)
	await _picked


func _sfx(id: String) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s != null:
		s.play(id)
