class_name FutureWindow
extends RefCounted
## 미래의 '앞날' 창: 위기, 기술, 달, 화성, 통일(연합), 점수를 여섯 쪽에 나누어 보여 주고 결재를 받는다.
## 창은 결재해도 닫히지 않고 그 자리에서 새로 그린다. 규칙은 scripts/core/future.gd, 설명은 docs/future.md.

const SIZE := Vector2(980, 540)
const GOOD := Color("9fd08a")
const BAD := Color("f0a48f")

static var last := "crisis"      # 마지막에 보던 쪽

var screen: CorpScreen
var c: Corp
var d: AcceptDialog
var head: Label
var note: Label
var body: VBoxContainer
var scroll: ScrollContainer
var tabs: Dictionary = {}
var ships := {}                  # 화성 쪽에서 고른 배의 수 {짐: 척}


## 창을 열고 닫힐 때까지 기다린다.
static func open(s: CorpScreen, tab: String = "") -> void:
	var w := FutureWindow.new()
	w.screen = s
	w.c = s.c
	if tab != "":
		last = tab
	w._build()
	await s.host._wait(w.d)


func _build() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	var group := ButtonGroup.new()
	for x in [["crisis", "위기"], ["tech", "기술"], ["moon", "달"], ["mars", "화성"], ["union", Future.union_def(c)["name"]], ["score", "점수"]]:
		var b := _btn(x[1], _show.bind(x[0]))
		b.custom_minimum_size = Vector2(92, 38)
		b.toggle_mode = true
		b.button_group = group
		tabs[x[0]] = b
		row.add_child(b)
	head = _label("", 15, UITheme.GOLD)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(head)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	note = _label("", 15, UITheme.GOLD)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(SIZE.x, 24)
	v.add_child(note)
	_show(last)
	d = screen.host._dialog("앞날 · %s" % c.date_str(), v, "닫기")


func _show(tab: String) -> void:
	if tab != last:
		scroll.scroll_vertical = 0
	last = tab
	tabs[tab].button_pressed = true
	head.text = "쓸 수 있는 돈 %s · 결재 %d/%d" % [Corp.money(c.means(c.firm())), c.ap, Corp.AP]
	for ch in body.get_children():
		body.remove_child(ch)
		ch.queue_free()
	call("_" + tab)


## 결재한 뒤: 결과를 적고 이 창과 뒤의 화면을 새로 그린다. 이야기나 물음이 생기면 창을 닫아 보여 준다.
func _act(r: Dictionary) -> void:
	note.text = Corp.josa(r["msg"])
	note.add_theme_color_override("font_color", UITheme.GOLD if r["ok"] else BAD)
	Sfx.play("stamp" if r["ok"] else "deny")
	if r["ok"]:
		c._log(r["msg"], "good")
	screen.refresh()
	if c.stories.is_empty() and c.prompts.is_empty():
		_show(last)
	else:
		d.hide()


# ───────────── 조각 ─────────────
func _label(t: String, fs: int, col: Color) -> Label:
	return screen._label(t, fs, col)

func _btn(t: String, cb: Callable, block: String = "") -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(150, 38)
	b.add_theme_font_size_override("font_size", 14)
	b.disabled = block != ""
	b.tooltip_text = Corp.josa(block)
	b.pressed.connect(cb)
	return b

func _wrap(t: String, col: Color = UITheme.MUTE, fs: int = 14) -> Label:
	var l := _label(Corp.josa(t), fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

## 0~full 막대. mark가 있으면 그 자리에 금을 긋는다.
func _gauge(v: float, full: float, col: Color, width: float, mark: float = -1.0) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(width, 14)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.draw.connect(func():
		var r := Rect2(Vector2.ZERO, g.size)
		g.draw_rect(r, Color("2a2119"))
		g.draw_rect(Rect2(0, 0, r.size.x * clampf(v / full, 0, 1), r.size.y), col)
		if mark > 0:
			g.draw_line(Vector2(r.size.x * mark / full, -2), Vector2(r.size.x * mark / full, r.size.y + 2), Color("f6e7c4"), 1.5)
		g.draw_rect(r, Color("4a3b2a"), false, 1.0))
	return g

## 한 칸: 왼쪽은 글과 막대, 오른쪽은 단추
func _card(title: String, right: Array) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("15100c"), Color("3a2f22"), 1, 4, 10))
	body.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	h.add_child(v)
	v.add_child(_label(title, 18, Color("f6e7c4")))
	if not right.is_empty():
		var rv := VBoxContainer.new()
		rv.alignment = BoxContainer.ALIGNMENT_CENTER
		rv.add_theme_constant_override("separation", 5)
		h.add_child(rv)
		for b in right:
			rv.add_child(b)
	return v

## 이번 계절에 할 수 없는 까닭 (결재가 없거나 이미 한 일)
func _busy(key: String, cost: float) -> String:
	if c.ap <= 0:
		return "이번 계절의 결재를 다 썼다"
	if Future.used(c, key):
		return "이번 계절에 이미 한 일이다"
	if cost > c.means(c.firm()):
		return "돈이 모자란다"
	return ""


# ───────────── 위기 ─────────────
func _crisis() -> void:
	body.add_child(_wrap("흰 금(40)을 넘으면 회사를 해치기 시작하고, 85를 넘으면 온 나라의 시장이 무너집니다. 2050년에 세 위기를 결산합니다."))
	for x in Future.data()["crises"]:
		var id: String = x["id"]
		var v: float = c.fut["crisis"][id]
		var cost := Future.CRISIS_COST * c.scale()
		var col := GOOD if v < Future.PAIN else (Color("e8b64a") if v < 70 else Color("d8604a"))
		var card := _card("%s  %d" % [x["name"], roundi(v)], [_btn("낮추기 · %s" % Corp.money(cost), func(): _act(Future.act_crisis(c, id)), _busy("crisis_" + id, cost))])
		card.add_child(_gauge(v, 100, col, 520, Future.PAIN))
		card.add_child(_wrap("해마다 +%.1f. %s." % [Future.growth(c, id), x["effect"]]))
		var slow: Array = Future.SLOW[id].map(func(t): return Future.tech_def(t)["name"] + (" (끝냄)" if Future.done(c, t) else ""))
		card.add_child(_wrap("%s. 결재 1에 %d쯤 내려갑니다. 늦추는 기술: %s" % [x["act"], roundi(Future.relief(c)), ", ".join(slow)]))


# ───────────── 기술 ─────────────
func _tech() -> void:
	body.add_child(_wrap("기술 하나에 한 계절 한 번 연구합니다. 끝낸 기술 %d / %d" % [c.fut["done"].size(), Future.data()["techs"].size()]))
	var ts: Array = Future.data()["techs"].duplicate()
	# 지금 할 수 있는 것, 기다리는 것, 끝낸 것의 차례
	var order := func(t): return 2 if Future.done(c, t["id"]) else (0 if Future.tech_block(c, t["id"]) == "" else 1)
	for k in 3:
		for t in ts.filter(func(x): return order.call(x) == k):
			var id: String = t["id"]
			var block := Future.tech_block(c, id)
			var cost := Future.tech_cost(c, id)
			var part: float = c.fut["tech"].get(id, 0.0) / float(t["steps"])
			var right: Array = []
			if k == 0:
				right = [_btn("연구 · %s" % Corp.money(cost), func(): _act(Future.act_tech(c, id)), _busy("tech_" + id, cost))]
			elif k == 1:
				right = [_label(block, 14, UITheme.MUTE)]
			var card := _card(t["name"] + (" · 끝냄" if k == 2 else (" · %d%%" % roundi(part * 100) if part > 0 else "")), right)
			if k == 0:
				card.add_child(_gauge(part, 1.0, Color("8fb7d8"), 520))
			card.add_child(_wrap("%s %s." % [t["desc"], t["effect"]], UITheme.INK if k == 0 else UITheme.MUTE))
			if k < 2:
				var mine := c.businesses(c.firm())
				card.add_child(_wrap("도움이 되는 사업: %s%s" % [", ".join(t["inds"].map(func(i): return c.iname(i) + (" (하는 중)" if i in mine else ""))), " · 한 번에 %d%%씩" % roundi(Future.tech_step(c, id) / t["steps"] * 100) if k == 0 else ""]))


# ───────────── 달 ─────────────
func _moon() -> void:
	var why := Future.moon_block(c)
	if why != "":
		body.add_child(_wrap(why + ".", BAD))
	var income := Future.moon_income(c, c.me)
	body.add_child(_wrap("우리 기지 %d단계 · 계절마다 %s · 화성에 한 번에 보낼 수 있는 배 %d척 (세 단계마다 하나 늘어남)" % [Future.moon_levels(c, c.me), Corp.money(income), Future.slots(c)]))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	body.add_child(h)
	h.add_child(_globe("moon", Color("b9b4a8"), 330))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	h.add_child(list)
	var outer := body
	body = list   # 칸을 오른쪽 줄에 쌓는다
	var i := 0
	for x in Future.data()["sites"]:
		i += 1
		var id: String = x["id"]
		var s: Dictionary = c.fut["sites"].get(id, {})
		var right: Array = []
		var own := "빈 자리"
		if s.is_empty() or s["firm"] == c.me:
			var cost := Future.moon_cost(c, id)
			if not s.is_empty():
				own = "우리 기지 %d단계" % s["lv"]
			if s.is_empty() or s["lv"] < Future.moon_max(c):
				right = [_btn("%s · %s" % ["세우기" if s.is_empty() else "키우기", Corp.money(cost)], func(): _act(Future.act_moon(c, id)), why if why != "" else (Future.land_block(c, id) if Future.land_block(c, id) != "" else _busy("moon_" + id, cost)))]
		else:
			own = "%s 기지 %d단계%s" % [c.firm(s["firm"])["name"], s["lv"], " · 함께 씀" if s.get("share", false) else ""]
			var cost := Future.deal_cost(c, id)
			if not s.get("share", false):
				var low: String = "영향력이 %d 있어야 한다" % Future.SHARE_INFL if c.firm()["infl"] < Future.SHARE_INFL else ""
				right.append(_btn("함께 쓰기 · 성공 %d%%" % roundi(Future.deal_chance(c, id, false) * 100), func(): _act(Future.act_deal(c, id, false)), why if why != "" else (low if low != "" else _busy("deal_" + id, 0))))
			right.append(_btn("사들이기 %s · %d%%" % [Corp.money(cost), roundi(Future.deal_chance(c, id, true) * 100)], func(): _act(Future.act_deal(c, id, true)), why if why != "" else _busy("deal_" + id, cost)))
		var card := _card("%d. %s · %s" % [i, x["name"], own], right)
		card.add_child(_wrap("%s %s" % [x["desc"], x["perk"]]))
	body = outer

## 별 하나와 그 위의 자리. 그림(ui/globe_moon, ui/globe_mars)이 있으면 쓰고 없으면 둥글게 칠한다.
func _globe(kind: String, col: Color, size: float) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(size, size)
	var pic := Art.tex("ui/globe_" + kind)
	var font: Font = screen.host.serif
	g.draw.connect(func():
		var mid := Vector2(size, size) / 2.0
		if pic != null:
			g.draw_texture_rect(pic, Rect2(Vector2.ZERO, Vector2(size, size)), false)
		else:
			for k in 8:
				g.draw_circle(mid + Vector2(-k, -k) * 2.0, size * (0.48 - k * 0.012), col.darkened(0.45 - k * 0.055))
		if kind != "moon":
			return
		var i := 0
		for x in Future.data()["sites"]:
			i += 1
			var s: Dictionary = c.fut["sites"].get(x["id"], {})
			var p := Vector2(x["x"], x["y"]) * size
			var fill := Color("2a2119") if s.is_empty() else Color(c.firm(s["firm"])["color"])
			g.draw_circle(p, 15, Color("15100c"))
			g.draw_circle(p, 13, fill)
			if not s.is_empty() and s["firm"] == c.me:
				g.draw_arc(p, 16, 0, TAU, 32, UITheme.GOLD, 2.0, true)
			g.draw_string(font, p + Vector2(-13, 6), str(i), HORIZONTAL_ALIGNMENT_CENTER, 26, 16, Color("f6e7c4")))
	return g


# ───────────── 화성 ─────────────
func _mars() -> void:
	var m: Dictionary = c.fut["mars"]
	var why := Future.mars_block(c)
	if why != "":
		body.add_child(_wrap(why + ".", BAD))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	body.add_child(h)
	h.add_child(_globe("mars", Color("c4603a"), 170))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	v.add_child(_label("사람 %d명 / %d명" % [m["people"], Future.CITY_PEOPLE], 20, Color("f6e7c4")))
	v.add_child(_gauge(m["people"], Future.CITY_PEOPLE, Color("e8b64a"), 520))
	v.add_child(_wrap("네 살림이 모두 100이고 사람이 %d명을 넘으면 스스로 살아가는 도시가 되어 이깁니다. 지금 살림으로는 %d명까지 먹여 살립니다." % [Future.CITY_PEOPLE, int(Future.weakest(c) * 100)]))
	var wait := Future.next_window(c)
	if c.year() >= Future.MARS_YEAR:
		v.add_child(_wrap("지금 문이 열려 있습니다! 이번 계절에 %d척을 더 보낼 수 있습니다." % Future.slots_left(c) if wait == 0 else "화성으로 가는 문은 %d계절 뒤에 열립니다." % wait, GOOD if wait == 0 else UITheme.INK))
	for s in m["ships"]:
		v.add_child(_wrap("가는 중: %s %d · %d계절 뒤에 닿음" % [Future.sys_name(s["kind"]), roundi(s["load"]), s["at"] - c.t], Color("8fb7d8")))
	var shut: String = why if why != "" else ("문이 닫혀 있다" if wait > 0 else ("이번에 보낼 배를 다 보냈다" if Future.slots_left(c) <= 0 else ""))
	for x in [{"id": "people", "name": "사람", "desc": "한 척에 %d명" % roundi(Future.ship_load(c, "people"))}] + Future.data()["systems"]:
		var id: String = x["id"]
		var right: Array = []
		var most := maxi(1, Future.slots_left(c))
		var n := clampi(ships.get(id, 1), 1, most)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		for step in [-1, 1]:
			var b := _btn("−" if step < 0 else "+", func():
				ships[id] = clampi(n + step, 1, most)
				_show("mars"), shut if shut != "" else ("더 바꿀 수 없다" if clampi(n + step, 1, most) == n else ""))
			b.custom_minimum_size = Vector2(36, 38)
			row.add_child(b)
		var cost := Future.SHIP_COST * c.scale() * n
		row.add_child(_btn("배 %d척 보내기 · %s" % [n, Corp.money(cost)], func(): _act(Future.act_launch(c, id, n)), shut if shut != "" else _busy("ship_" + id, cost)))
		right.append(row)
		if id != "people":
			var wc := Future.WORK_COST * c.scale()
			var no: String = "화성에 아직 사람이 없다" if m["people"] <= 0 else ("더 키울 수 없다" if m[id] >= 130 else _busy("work_" + id, wc))
			right.append(_btn("화성에서 키우기 +%.1f · %s" % [Future.work_gain(c, id), Corp.money(wc)], func(): _act(Future.act_work(c, id)), no))
		var card := _card(x["name"] + ("  %d" % roundi(m[id]) if id != "people" else ""), right)
		if id != "people":
			card.add_child(_gauge(m[id], 130, GOOD if m[id] >= Future.FULL else Color("c4603a"), 420, Future.FULL))
			card.add_child(_wrap("%s. 배 한 척에 +%d" % [x["desc"], roundi(Future.ship_load(c, id))]))
		else:
			card.add_child(_wrap(x["desc"]))


# ───────────── 통일·연합 ─────────────
func _union() -> void:
	var u := Future.union_def(c)
	var f := c.firm()
	var now: int = c.fut["union"]["stage"]
	var mood: float = c.fut["mood"]
	body.add_child(_wrap("다섯 걸음을 모두 이루면 이깁니다. 우리 평판 %d · 영향력 %d · 유착 %d" % [roundi(f["rep"]), roundi(f["infl"]), roundi(f["dirt"])]))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(_label("올해의 분위기 %d" % roundi(mood), 15, UITheme.INK))
	h.add_child(_gauge(mood, 100, GOOD if mood >= 50 else Color("e8b64a"), 300))
	body.add_child(h)
	for i in u["stages"].size():
		var s: Dictionary = u["stages"][i]
		var right: Array = []
		var tag := " · 이룸" if i < now else ""
		if i == now:
			var block := Future.union_block(c)
			var cost := Future.union_cost(c)
			tag = " · %d/%d" % [c.fut["union"]["pt"], Future.UNION_NEED[i]]
			right = [_btn("힘을 보탠다 · %s · %d%%" % [Corp.money(cost), roundi(Future.union_chance(c) * 100)], func(): _act(Future.act_union(c)), block if block != "" else _busy("union", cost))]
			if block != "":
				right.append(_label(block, 13, BAD))
		var card := _card("%d. %s%s" % [i + 1, s["name"], tag], right)
		if i == now:
			card.add_child(_gauge(c.fut["union"]["pt"], Future.UNION_NEED[i], Color("8fb7d8"), 420))
		card.add_child(_wrap(s["desc"], UITheme.INK if i == now else UITheme.MUTE))
		if i >= now:
			var cs: Array = s["open"].keys().map(func(x): return c.city_def(x)["name"])
			card.add_child(_wrap("%d년부터 · 평판 %d, 영향력 %d%s" % [int(s["from"]), int(s["rep"]), int(s["infl"]), " · 열리는 도시: " + ", ".join(cs) if not cs.is_empty() else ""]))


# ───────────── 점수 ─────────────
func _score() -> void:
	var r := Future.result(c)
	body.add_child(_wrap("이기지 못한 채 %d년이 끝나면 이 점수로 결산합니다. 지금 끝난다면 %d점, '%s'입니다." % [c.end_year, r["sum"], r["title"]]))
	var why := ["끝낸 기술의 수, 우리 사업의 품질, 화성의 살림", "재계 순위, 영향력, 달 기지, %s의 걸음" % Future.union_def(c)["name"], "쌓은 명성 %d과(와) 평판 %d. 위기를 낮추고, 먼저 가고, 어려운 쪽을 고를 때 오른다" % [roundi(c.fut["fame"]), roundi(c.firm()["rep"])]]
	for i in 3:
		var card := _card("%s  %d / 100" % [["기술", "영향력", "가문 명성"][i], r["scores"][i]], [])
		card.add_child(_gauge(r["scores"][i], 100, UITheme.GOLD, 620))
		card.add_child(_wrap(why[i]))
