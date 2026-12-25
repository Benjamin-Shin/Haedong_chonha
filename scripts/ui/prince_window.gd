class_name PrinceWindow
extends RefCounted
## 「왕위 다툼」 창: 왕자들의 네 점수, 편들기, 힘 보태기, 왕에게 말하기. 규칙은 scripts/core/princes.gd, 설명은 docs/princes.md.

const TIPS := ["태어난 순서와, 왕의 뒤를 이을 사람으로 세워졌는가", "다섯 능력치의 평균", "벼슬, 명성, 계파의 힘과 편드는 사람들", "왕과 서로를 믿는 마음"]


static func open(host: Node) -> void:
	var at := ""
	while Princes.live(Game):
		var st := {"act": "", "who": at}
		await _show(host, st)
		at = st["who"]
		var said := ""
		match st["act"]:
			"": return
			"side":
				var ask := "왕위에 나섭니다. 지면 벼슬을 잃거나 멀리 쫓겨날 수 있습니다." if at == Game.hero else Josa.fix("%s의 편에 섭니다. 이기면 공신이 되고, 지면 벼슬을 잃을 수 있습니다." % Game.people[at]["name"])
				if Princes.side(Game) != "":
					ask += " 뜻을 바꾸면 명성을 %d 잃습니다." % Princes.TURN_FAME
				if await host._choose("왕위 다툼", ask, ["그만둔다", "나선다" if at == Game.hero else "편에 선다"]) == 1:
					said = Princes.take_side(Game, at)
			"quit":
				if await host._choose("왕위 다툼", "이 일에서 손을 뗍니다. 명성을 %d 잃습니다." % Princes.TURN_FAME, ["그만둔다", "손을 뗀다"]) == 1:
					said = Princes.take_side(Game, "")
			"help": said = Princes.help(Game)
			"plead": said = Princes.plead(Game)
		if said != "":
			await host._message("왕위 다툼", said)


static func _show(host: Node, st: Dictionary) -> void:
	var ls := Princes.list(Game)
	var ids: Array = ls.map(func(r): return r["id"])
	var mine := Princes.side(Game)
	var king: Dictionary = Game.people[Game.facs[Game.people[Game.hero]["f"]]["ruler"]]
	var dlg := [null]
	var act := func(what: String) -> void:
		st["act"] = what
		dlg[0].hide()

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(host._section("%s %d세 · 뒤를 두고 %d명이 다툽니다" % [king["name"], Game.age(king), ls.size()]))
	box.add_child(HeirWindow._line(host, "왕이 세상을 떠날 때 네 점수의 합과 약간의 운으로 새 왕이 정해집니다. 합이 비슷하면 궁중에 난이 나기 쉽습니다. 어느 편에도 서지 않으면 얻는 것도 잃는 것도 없습니다."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(380, 360)
	row.add_child(list)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(HeirWindow.W, 0)
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	for r in ls:
		var g: Dictionary = Game.people[r["id"]]
		var t := "%s · %s · %s" % [I18n.t(g["name"]), I18n.t("%d세" % Game.age(g)), I18n.t("합 %d" % r["sum"])]
		if r["id"] == mine:
			t += "  ◆ " + I18n.t("나" if mine == Game.hero else "우리 편")
		list.add_item(t)
		if r["id"] == mine:
			list.set_item_custom_fg_color(list.item_count - 1, UITheme.GOLD)
	var show := func(i: int) -> void:
		st["who"] = ids[i]
		_detail(host, right, ls[i], act)
	list.item_selected.connect(show)
	var at := maxi(0, ids.find(st["who"]))
	list.select(at)
	show.call(at)
	dlg[0] = host._dialog("왕위 다툼", box, "닫기")
	await host._wait(dlg[0])


static func _detail(host: Node, right: VBoxContainer, r: Dictionary, act: Callable) -> void:
	for c in right.get_children():
		right.remove_child(c)
		c.queue_free()
	var id: String = r["id"]
	var g: Dictionary = Game.people[id]
	var king: String = Game.facs[Game.people[Game.hero]["f"]]["ruler"]
	right.add_child(host._section("%s · %d세" % [g["name"], Game.age(g)]))
	var about: Array = ["왕의 딸" if g.get("gender", "m") == "f" else "왕의 아들"] if g["father"] == king else ["왕족"]
	if r["named"]:
		about.append("왕의 뒤를 이을 사람으로 세워져 있다")
	about.append("가상 인물" if g.get("fic", false) else "기록에 남은 인물")
	right.add_child(HeirWindow._line(host, " · ".join(about)))
	if g["st"] == "wait":
		right.add_child(HeirWindow._line(host, "아직 어려 조정에 나오지 않았습니다. 왕이 일찍 세상을 떠나면 다툼에 들지 못합니다."))
	if g.has("temper"):
		right.add_child(HeirWindow._line(host, "성격 「%s」" % Heirs.TEMPERS[g["temper"]][0]))
	for i in 4:
		var k: String = HeirWindow.KEYS[i]
		var bar: Control = host._stat("", I18n.tagged("점수", Heirs.SCORES[i]), str(r[k]), r[k] / 100.0, UITheme.GOLD)
		bar.tooltip_text = TIPS[i]
		right.add_child(bar)
	if id != Game.hero:
		right.add_child(HeirWindow._line(host, "나를 따르는 마음 %d · %s" % [Bonds.bond(Game, id, Game.hero), Bonds.label(Bonds.bond(Game, id, Game.hero))]))
	var acts := HFlowContainer.new()
	right.add_child(acts)
	var button := func(text: String, what: String, on: bool, tip: String) -> void:
		var b := Button.new()
		b.text = text
		b.disabled = not on
		b.tooltip_text = tip
		b.pressed.connect(func(): act.call(what))
		acts.add_child(b)
	var self_run: bool = id == Game.hero
	if Princes.side(Game) != id:
		button.call("왕위에 나선다" if self_run else "이 사람의 편에 선다", "side", Princes.can_side(Game, id),
			"이번 계절의 할 일을 한 번 쓴다. 다른 왕자들과는 멀어진다")
	else:
		button.call("사람을 모은다 · 금 %d" % Princes.HELP_COST, "help", Princes.can_help(Game), "이번 계절의 할 일을 한 번 쓴다. 지지가 %d 오른다. 한 해에 한 번, 모두 %d까지" % [Princes.HELP, Princes.HELP_MAX])
		button.call("왕을 가까이 모신다" if self_run else "왕에게 좋게 말한다", "plead", Princes.can_plead(Game), "이번 계절의 할 일을 한 번 쓴다. 신임이 오른다. 한 해에 한 번")
		button.call("손을 뗀다", "quit", true, "명성을 %d 잃는다" % Princes.TURN_FAME)
