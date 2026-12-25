class_name TradeWindow
extends VBoxContainer
## 교역 창: 열어 둔 교역로마다 받아 올 것을 고르고, 새 길을 연다. 규칙은 scripts/core/trade.gd.
var main: Node
var pick := {"f": "", "from": "", "want": "gold"}


func _init(m: Node) -> void:
	main = m
	add_theme_constant_override("separation", 8)
	fill()


func fill() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var rs: Array = Game.trade["routes"]
	var vs: Array = Trade.worths(Game)
	var last: Dictionary = Game.trade["last"]
	add_child(main._text("항구나 국경의 성에서 떠나 해마다 봄에 저절로 벌어 옵니다. 다 합쳐 나라 수입의 4분의 1까지입니다." + (Josa.fix("\n지난봄에 들어온 것: %s" % Trade.yield_text(last, true)) if not last.is_empty() else "")))
	if rs.is_empty():
		add_child(main._text("[color=#b9aa92]아직 열린 교역로가 없습니다.[/color]"))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	for i in rs.size():
		box.add_child(_row(rs[i], vs[i]))
	if rs.size() > 3:
		var s := ScrollContainer.new()
		s.custom_minimum_size = Vector2(680, 300)
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.add_child(box)
		add_child(s)
	else:
		add_child(box)
	if Game.commands_nation():
		add_child(HSeparator.new())
		_new_route()


func _row(r: Dictionary, v: float) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var y := Trade.yield_of(r, v, (4 - int(r["lost"])) / 4.0)
	var state := "[color=#f0a48f]%s(으)로 막힘 · %d계절 뒤에 이어짐[/color]" % [r["why"], int(r["cut"]) - Game.t] if int(r["cut"]) > Game.t else ""
	box.add_child(main._text(Josa.fix("[b]%s → %s[/b] (%s) · %s\n보내는 것: %s · 봄에 들어올 것: %s%s" % [Game.cities[r["from"]]["name"], Game.cities[r["to"]]["name"], Game.fname(r["f"]),
		"바닷길" if Trade.by_sea(r["from"], r["to"]) else "뭍길", _names(Trade.cargo(Game, r["from"], r["to"])), Trade.yield_text(y, true), "\n" + state if state != "" else ""])))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var mine := Trade.mine(Game, r)
	var wo := _wants(r["want"], r["to"])
	wo.disabled = not mine
	wo.item_selected.connect(func(i):
		r["want"] = Trade.data()["wants"][i]["id"]
		fill.call_deferred())
	line.add_child(wo)
	var g := CheckBox.new()
	g.text = "남는 군량도 판다"
	g.tooltip_text = "해마다 군량 %d까지 싣고 가 금으로 바꾼다. 병사가 한 해 먹을 몫은 남긴다. 상대가 흉년이면 두 배로 받고 사이가 좋아진다" % Trade.GRAIN
	g.button_pressed = r.get("grain", false)
	g.disabled = not mine
	g.toggled.connect(func(on): r["grain"] = on)
	line.add_child(g)
	if Game.commands_nation():
		var b := Button.new()
		b.text = "길을 닫는다"
		b.pressed.connect(func():
			Trade.close(Game, r)
			main._refresh()
			fill.call_deferred())
		line.add_child(b)
	box.add_child(line)
	return box


static func _names(goods: Array) -> String:
	return ", ".join(goods.map(func(g): return I18n.t(g)))


## 받아 올 것의 목록. 닿는 땅에서 넉넉한 것에는 표시를 단다.
func _wants(now: String, to: String) -> OptionButton:
	var o := OptionButton.new()
	for w in Trade.data()["wants"]:
		o.add_item("받아 올 것: %s%s" % [w["name"], " · 이 땅에 넉넉함" if to != "" and Trade.land(to)["best"] == w["id"] else ""])
		o.set_item_tooltip(o.item_count - 1, w["desc"])
		if w["id"] == now:
			o.select(o.item_count - 1)
	return o


func _new_route() -> void:
	var ps: Array = Trade.partners(Game)
	add_child(main._section("새 교역로"))
	if ps.is_empty():
		add_child(main._text("교역 약속을 맺은 나라가 없습니다. 「외교」에서 교역을 맺으면 길을 열 수 있습니다."))
		return
	if not pick["f"] in ps:
		pick["f"] = ps[0]
		for f in ps:
			if Trade.block(Game, f) == "":
				pick["f"] = f
				break
	var fo := OptionButton.new()
	for f in ps:
		fo.add_item("%s · 열린 길 %d" % [Game.fname(f), Trade.with(Game, f).size()])
	fo.select(ps.find(pick["f"]))
	fo.item_selected.connect(func(i):
		pick["f"] = ps[i]
		fill.call_deferred())
	add_child(fo)
	var why := Trade.block(Game, pick["f"])
	if why != "":
		add_child(main._text(why))
		return
	var from: Array = Trade.ports(Game, pick["f"])
	if not from.any(func(c): return c["id"] == pick["from"]):
		pick["from"] = from[0]["id"]
	var co := OptionButton.new()
	for c in from:
		co.add_item("%s에서 떠난다 · 상업 %d · 빈자리 %d" % [c["name"], c["comm"], maxi(1, Trade.seats(Game, c) - Trade.used(Game, c["id"]))])
		if c["id"] == pick["from"]:
			co.select(co.item_count - 1)
	co.item_selected.connect(func(i):
		pick["from"] = from[i]["id"]
		fill.call_deferred())
	add_child(co)
	var to := Trade.landing(Game, pick["from"], pick["f"])
	var wo := _wants(pick["want"], to)
	wo.item_selected.connect(func(i):
		pick["want"] = Trade.data()["wants"][i]["id"]
		fill.call_deferred())
	add_child(wo)
	add_child(main._text(Josa.fix("닿는 곳: %s · 보내는 것: %s\n[color=#b9aa92]%s[/color]" % [Game.cities[to]["name"], _names(Trade.cargo(Game, pick["from"], to)), Trade.want_def(pick["want"])["desc"]])))
	if Trade.full(Game):
		add_child(main._text("[color=#f0a48f]지금 열린 길만으로 이미 상한에 닿았습니다. 길을 더 열면 벌이를 나누어 가질 뿐이니, 다른 것을 받아 올 때만 쓸모가 있습니다.[/color]"))
	var b := Button.new()
	b.text = "길을 연다 · 금 %d" % Trade.OPEN_COST
	b.disabled = Game.facs[Game.player]["gold"] < Trade.OPEN_COST
	b.pressed.connect(func():
		Trade.open(Game, pick["from"], pick["f"], pick["want"])
		Sfx.play("market")
		main._refresh()
		fill.call_deferred())
	add_child(b)
