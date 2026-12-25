class_name HouseWindow
extends RefCounted
## 「가문」 창: 세도 순위, 우리와의 사이와 그 까닭, 혼담·화해·후원·가풍. 규칙은 scripts/core/houses.gd, 설명은 docs/houses.md.

const W := 450.0
const SHOW := 30       # 순위에 보이는 집안. 그 아래는 우리와 얽힌 집안만
const WED_SHOW := 15


## 창을 열고, 한 일이 있으면 결과를 보인 뒤 다시 연다. host는 main.gd.
static func open(host: Node) -> void:
	var at := ""
	while true:
		var st := {"act": "", "house": at}
		await _show(host, st)
		at = st["house"]
		match st["act"]:
			"": return
			"wed": await _wed_with(host, at)
			"peace":
				var ask := "금 %d을(를) 들여 화해를 청합니다. 받아들일 가망은 %d%%이고, 물리치면 예물의 절반이 듭니다. 한 해에 한 번만 청할 수 있습니다." % [Houses.peace_cost(Game, at), Houses.peace_chance(Game, at)]
				if await host._choose("화해", Josa.fix(ask), ["그만둔다", "화해를 청한다"]) == 1:
					await host._message("화해", Houses.peace(Game, at))
			"patron":
				var other := Houses.patron_foe(Game, at)
				var text := "벼슬길에 오르기 전에는 해마다 금 40과 명성 2를, 하급 관리가 되면 해마다 공적 4를 거들어 줍니다. 중급 관리가 되면 끝납니다."
				if other != "":
					text += "\n\n그 대신 이 집안과 겨루는 %s과(와) 사이가 20 나빠집니다." % Houses.name_of(Game, other)
				if await host._choose("후원", Josa.fix(text), ["그만둔다", "후원을 받는다"]) == 1:
					await host._message("후원", Houses.take_patron(Game, at))
			"way":
				var ks: Array = Houses.WAYS.keys()
				var i: int = await host._pick_list("가풍", "대를 이어 지킬 가풍을 하나 고릅니다. 한 번 고르면 바꿀 수 없고, 큰일을 이룰수록 3단계까지 자랍니다.",
					ks.map(func(k): return "%s · %s" % [Houses.WAYS[k][0], Houses.WAYS[k][1]]))
				if i >= 0:
					await host._message("가풍", Houses.pick_way(Game, ks[i]))
		if Game.over:
			return


static func _show(host: Node, st: Dictionary) -> void:
	var ls := Houses.list(Game, Game.player)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var dlg := [null]
	var act := func(what: String) -> void:
		st["act"] = what
		dlg[0].hide()

	# 우리 가문
	var place := Houses.place(Game, ls)
	var head := "우리 가문이 왕실입니다. 신하 집안들의 순위입니다." if place == 0 and Houses.royal(Game, Game.player) == Game.lead else \
		"%s · 세도 %d위 (%d집안 가운데)" % [Houses.name_of(Game, Game.lead), place, ls.size()]
	box.add_child(host._section(head))
	box.add_child(_way_row(host, act))
	if Houses.patron(Game) != "":
		box.add_child(_line(host, "후원 가문: %s" % Houses.name_of(Game, Houses.patron(Game))))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(430, 380)
	row.add_child(list)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(W, 0)
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)

	# 순위에 든 집안과, 이 나라에는 없어도 사이가 남은 집안
	var ids: Array = []
	var king := Houses.royal(Game, Game.player)
	if king != "" and king != Game.lead:
		ids.append(king)
		list.add_item("%s · 왕실" % I18n.t(Houses.name_of(Game, king)))
	for i in ls.size():
		var h: String = ls[i]["id"]
		if i >= SHOW and h != Game.lead and Houses.ours(Game, h) == 0:
			continue
		ids.append(h)
		var t := "%d. %s · %d" % [i + 1, I18n.t(Houses.name_of(Game, h)), ls[i]["power"]]
		if h != Game.lead:
			t += " · " + I18n.t(Houses.label(Houses.ours(Game, h)))
		list.add_item(t)
		if h == Game.lead:
			list.set_item_custom_fg_color(list.item_count - 1, UITheme.GOLD)
		elif Houses.foe(Game, h):
			list.set_item_text(list.item_count - 1, "%s  ◆ %s" % [t, I18n.t("맞수")])
			list.set_item_custom_fg_color(list.item_count - 1, Color("e58a6e"))
	var show := func(i: int) -> void:
		st["house"] = ids[i]
		_detail(host, right, ids[i], ls, act)
	list.item_selected.connect(show)
	if not ids.is_empty():
		var foes: Array = Game.houses.get("foes", [])
		var at := maxi(0, ids.find(st["house"] if st["house"] != "" or foes.is_empty() else foes[0]))   # 처음에는 맞수를 먼저 보인다
		list.select(at)
		list.ensure_current_is_visible()
		show.call(at)
	dlg[0] = host._dialog("%s의 가문들" % Game.fname(Game.player), box, "닫기")
	await host._wait(dlg[0])


## 폭을 정한 글. 폭이 없으면 한 글자씩 꺾여 창이 길어진다
static func _line(host: Node, text: String) -> Label:
	var l: Label = host._hint(text)
	l.custom_minimum_size = Vector2(W, 0)
	return l


static func _way_row(host: Node, act: Callable) -> Control:
	var w: Dictionary = Game.houses.get("way", {})
	var lv := Houses.way_level(Game)
	var pts := Houses.way_pts(Game)
	var next := "" if lv >= 3 else " · 다음 단계까지 %d" % (Houses.WAY_NEED[lv] - pts)
	if Houses.can_pick_way(Game):
		var b := Button.new()
		b.text = "가풍을 고른다"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func(): act.call("way"))
		return b
	if w.get("kind", "") == "":
		return _line(host, "가풍은 아직 없습니다. 대신을 내거나 혼인을 맺거나 순위 1위에 오르거나 가문을 오래 이으면 자랍니다.%s" % next)
	var d: Array = Houses.WAYS[w["kind"]]
	var l: Label = _line(host, "가풍 「%s」 %d단계%s. %s" % [d[0], lv, next, d[1]])
	return l


static func _detail(host: Node, right: VBoxContainer, h: String, ls: Array, act: Callable) -> void:
	for c in right.get_children():
		right.remove_child(c)
		c.queue_free()
	right.add_child(host._section(Houses.name_of(Game, h)))
	var men: Array = Game.people.values().filter(func(g): return g["f"] == Game.player and g["st"] == "act" and Houses.of(Game, g) == h) if h != Game.lead else \
		Game.people.values().filter(func(g): return g["clan"] == Game.lead and g["st"] in ["act", "free", "civ"])
	var lords := Houses.lords(Game, Game.player)
	men.sort_custom(func(a, b): return Houses.weight(Game, a, lords.has(a["id"])) > Houses.weight(Game, b, lords.has(b["id"])))
	var who := ", ".join(men.slice(0, 6).map(func(g): return "%s(%s)" % [I18n.t(g["name"]), I18n.t(Offices.label(Game, g) if g["st"] == "act" else Game.role(g))]))
	if men.size() > 6:
		who += I18n.t(" 외 %d명" % (men.size() - 6))
	right.add_child(_line(host, who))
	if h == Game.lead:
		var ss := Houses.singles(Game)
		if not ss.is_empty():
			right.add_child(_line(host, "혼인할 나이가 된 사람: %s" % ", ".join(ss.slice(0, 8).map(func(g): return I18n.t(g["name"])))))
		return
	var v := Houses.ours(Game, h)
	right.add_child(host._stat("", "우리와의 사이 · " + Houses.label(v), "%+d" % v if v != 0 else "0", absi(v) / 100.0, Color("e58a6e") if v < 0 else UITheme.GOLD))
	if Houses.kin(Game, h):
		right.add_child(_line(host, "사돈입니다. 서로 모함하지 않습니다."))
	if v <= Houses.DEEP:
		right.add_child(_line(host, "원한이 깊어 저절로 옅어지지 않습니다. 화해하거나 혼인하기 전에는 자손에게 이어집니다."))
	for w in Houses.why(Game, h):
		right.add_child(_line(host, "%d년 · %s %+d" % [int(w[0]), I18n.t(w[1]), int(w[2])]))
	var acts := HFlowContainer.new()
	right.add_child(acts)
	var button := func(text: String, what: String, on: bool, tip: String) -> void:
		var b := Button.new()
		b.text = text
		b.disabled = not on
		b.tooltip_text = tip
		b.pressed.connect(func(): act.call(what))
		acts.add_child(b)
	var ss := Houses.singles(Game)
	button.call("혼담을 넣는다 · 금 %d" % Houses.WED_COST, "wed", not ss.is_empty() and Houses.can_wed(Game, ss[0]["id"]),
		"우리 가문의 혼인하지 않은 사람과 이 집안을 맺는다. 이번 계절의 할 일을 한 번 쓴다" if not ss.is_empty() else "혼인할 나이의 사람이 없다")
	if v < Houses.PEACE_ASK:
		button.call("화해를 청한다 · 금 %d" % Houses.peace_cost(Game, h), "peace", Houses.can_peace(Game, h), "한 해에 한 번 청할 수 있다")
	if Houses.low(Game) and Houses.patron(Game) == "" and ls.any(func(r): return r["id"] == h):
		button.call("후원을 청한다", "patron", true, "신분이 낮은 동안 뒤를 봐줄 집안을 하나 고른다")


# ───────────── 혼담 ─────────────
## 우리 가문 사람 pid의 짝을 집안 가운데서 고른다 (주인공의 할 일 「혼인」).
static func wed(host: Node, pid: String) -> void:
	var all := Houses.matches(Game, pid)
	var ms: Array = range(all.size()).filter(func(i): return i < WED_SHOW or Houses.ours(Game, all[i]["id"]) != 0).map(func(i): return all[i])
	var opts: Array = ["집안을 가리지 않고 구한다 · 반드시 이루어짐"]
	for m in ms:
		opts.append("%s%s · 가망 %d%% · 사이 %+d" % [I18n.t(Houses.name_of(Game, m["id"])), " · " + I18n.t("왕실") if m["royal"] else "", m["chance"], m["gain"]])
	var i: int = await host._pick_list("혼담", "%s의 짝을 어느 집안에서 구할까요? 금 %d이(가) 듭니다. 혼인하면 두 집안은 사돈이 되어 서로 모함하지 않습니다." % [Game.people[pid]["name"], Houses.WED_COST], opts)
	if i >= 0:
		await host._message("혼담", Houses.propose(Game, pid, "" if i == 0 else ms[i - 1]["id"]))


## 이 집안과 맺을 우리 가문 사람을 고른다.
static func _wed_with(host: Node, h: String) -> void:
	var ss := Houses.singles(Game)
	var chance := func(g: Dictionary) -> int:
		for m in Houses.matches(Game, g["id"]):
			if m["id"] == h:
				return m["chance"]
		return 0
	var i: int = await host._pick_list("혼담", "%s에 누구의 혼담을 넣을까요?" % Houses.name_of(Game, h),
		ss.map(func(g): return "%s · %d세 · 가망 %d%%" % [g["name"], Game.age(g), chance.call(g)]))
	if i >= 0:
		await host._message("혼담", Houses.propose(Game, ss[i]["id"], h))
