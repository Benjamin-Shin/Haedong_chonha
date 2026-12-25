class_name HeirWindow
extends RefCounted
## 「후계」 창: 자녀와 네 점수, 후계자 정하기, 스승 붙이기, 함께 지내기, 달래기, 양자. 규칙은 scripts/core/heirs.gd, 설명은 docs/heirs.md.

const W := 450.0
const TIPS := ["태어난 순서와, 후계자로 세워졌는가", "다섯 능력치의 평균", "벼슬, 명성, 처가와 계파의 힘", "부모와 자녀가 서로를 믿는 마음"]
const KEYS := ["right", "able", "back", "trust"]


## 창을 열고, 한 일이 있으면 결과를 보인 뒤 다시 연다. host는 main.gd.
static func open(host: Node) -> void:
	var at := ""
	while Heirs.on(Game):
		var st := {"act": "", "who": at}
		await _show(host, st)
		at = st["who"]
		var said := ""
		match st["act"]:
			"": return
			"name": said = await _name(host, at)
			"school": said = await _school(host, at)
			"together": said = Heirs.together(Game, at)
			"task": said = Heirs.task(Game, at)
			"soothe": said = Heirs.soothe(Game, at)
			"branch":
				if await host._choose("분가", Josa.fix("%s에게 금 %d을(를) 주어 따로 집안을 세우게 합니다. 가까운 집안이 되지만, 그 자손까지 우리 가문을 떠나 뒤를 이을 수 없습니다." % [Game.people[at]["name"], Heirs.BRANCH_COST]), ["그만둔다", "분가시킨다"]) == 1:
					said = Heirs.branch(Game, at)
			"bar":
				if await host._choose("후계에서 빼기", Josa.fix("%s을(를) 후계에서 뺍니다. 원망이 깊어지고, 자리가 넘어갈 때 갈라서기 쉽습니다." % Game.people[at]["name"]), ["그만둔다", "뺀다"]) == 1:
					said = Heirs.bar(Game, at)
			"unbar": said = Heirs.unbar(Game, at)
			"adopt": said = await _adopt(host)
		if said != "":
			await host._message("후계", said)


static func _line(host: Node, text: String) -> Label:
	var l: Label = host._hint(text)
	l.custom_minimum_size = Vector2(W, 0)
	return l


static func _show(host: Node, st: Dictionary) -> void:
	var kids := Heirs.kids(Game, Game.hero)
	var ls := Heirs.rivals(Game, Game.hero)
	var next := Heirs.choose(Game, Game.hero)
	var ids: Array = ls.map(func(r): return r["id"])
	for g in kids:
		if not g["id"] in ids:
			ids.append(g["id"])
	var dlg := [null]
	var act := func(what: String) -> void:
		st["act"] = what
		dlg[0].hide()

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var head := "아직 뒤를 이을 어른이 된 자손이 없습니다."
	if next != "":
		head = "%s의 뒤는 %s이(가) 잇습니다." % [Game.people[Game.hero]["name"], Game.people[next]["name"]]
	box.add_child(host._section(head))
	box.add_child(_line(host, "세워 둔 후계자가 뒤를 잇고, 정하지 않으면 네 점수의 합이 가장 큰 사람이 잇습니다. 합이 비슷하고 사이가 나쁘면 밀려난 형제가 갈라서기 쉽습니다."))
	if Heirs.on(Game) and kids.is_empty():
		var b := Button.new()
		b.text = "양자를 들인다 · 금 %d" % Heirs.ADOPT_COST
		b.disabled = not Heirs.can_adopt(Game)
		b.tooltip_text = "자녀가 없고 서른 살이 넘으면 친척 아이를 양자로 들일 수 있다"
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func(): act.call("adopt"))
		box.add_child(b)
	if not ids.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		box.add_child(row)
		var list := ItemList.new()
		list.custom_minimum_size = Vector2(380, 400)
		row.add_child(list)
		var right := VBoxContainer.new()
		right.custom_minimum_size = Vector2(W, 0)
		right.add_theme_constant_override("separation", 6)
		row.add_child(right)
		for id in ids:
			var g: Dictionary = Game.people[id]
			var r: Array = ls.filter(func(x): return x["id"] == id)
			var t := "%s · %s" % [I18n.t(g["name"]), I18n.t("%d세" % Game.age(g))]
			if not r.is_empty():
				t += " · " + I18n.t("합 %d" % r[0]["sum"])
			if id == Heirs.named(Game):
				t += "  ◆ " + I18n.t("후계자")
			elif Heirs.can_school(Game, id):
				t += " · " + I18n.t("스승을 붙일 수 있음")
			list.add_item(t)
			if id == next:
				list.set_item_custom_fg_color(list.item_count - 1, UITheme.GOLD)
		var show := func(i: int) -> void:
			st["who"] = ids[i]
			_detail(host, right, ids[i], ls, act)
		list.item_selected.connect(show)
		var at := maxi(0, ids.find(st["who"]))
		list.select(at)
		list.ensure_current_is_visible()
		show.call(at)
	dlg[0] = host._dialog("후계", box, "닫기")
	await host._wait(dlg[0])


static func _detail(host: Node, right: VBoxContainer, id: String, ls: Array, act: Callable) -> void:
	for c in right.get_children():
		right.remove_child(c)
		c.queue_free()
	var g: Dictionary = Game.people[id]
	var n := Game.age(g)
	right.add_child(host._section("%s · %d세" % [g["name"], n]))
	var about: Array = ["딸" if g.get("gender", "m") == "f" else "아들"]
	if g["father"] != Game.hero:
		about = ["자손"]
	if g.get("adopt", false):
		about.append("양자")
	about.append("가상 인물" if g.get("fic", false) else "기록에 남은 인물")
	right.add_child(_line(host, " · ".join(about)))
	var st: Array = []
	for i in 5:
		st.append("%s %d" % [Bonds.STATS[i], g["s"][i]])
	right.add_child(_line(host, " · ".join(st)))
	if g.has("temper"):
		right.add_child(_line(host, "성격 「%s」 · %s" % Heirs.TEMPERS[g["temper"]]))
	var sc: Dictionary = g.get("school", {})
	if not sc.is_empty() and not sc["done"]:
		right.add_child(_line(host, "%s에게 %s을(를) 배우는 중. 열여섯 살에 %d 오른다." % [Game.people[sc["by"]]["name"] if Game.people.has(sc["by"]) else "스승", Bonds.STATS[int(sc["kind"])], Heirs.gain(int(sc["v"]))]))
	var r: Array = ls.filter(func(x): return x["id"] == id)
	if not r.is_empty():
		for i in 4:
			var bar: Control = host._stat("", I18n.tagged("점수", Heirs.SCORES[i]), str(r[0][KEYS[i]]), r[0][KEYS[i]] / 100.0, UITheme.GOLD)
			bar.tooltip_text = TIPS[i]
			right.add_child(bar)
	elif Heirs.is_out(Game, id):
		right.add_child(_line(host, "후계에서 빠져 있습니다."))
	elif g.get("barred", false):
		right.add_child(_line(host, "역적의 자손이라 길이 막혀 있습니다. 억울함을 풀면 다시 후보가 됩니다."))
	elif n < Heirs.ADULT:
		right.add_child(_line(host, "스무 살이 되면 후보가 됩니다."))
	if Heirs.passed(Game, id):
		var w: Array = ls.filter(func(x): return x["id"] == Heirs.named(Game))
		if not w.is_empty():
			right.add_child(_line(host, "지금 자리가 넘어가면 갈라설 가망 %d%%" % roundi(Heirs.split_chance(Game, r[0], w[0]) * 100)))
	var acts := HFlowContainer.new()
	right.add_child(acts)
	var button := func(text: String, what: String, on: bool, tip: String) -> void:
		var b := Button.new()
		b.text = text
		b.disabled = not on
		b.tooltip_text = tip
		b.pressed.connect(func(): act.call(what))
		acts.add_child(b)
	if not r.is_empty() and Heirs.named(Game) != id:
		button.call("후계자로 세운다", "name", Heirs.can_name(Game, id), "명분이 %d 오르고, 밀려난 형제의 마음이 멀어진다. 한 번 세우면 %d년 뒤부터 바꿀 수 있다" % [Heirs.NAMED, Heirs.CHANGE_WAIT])
	if Heirs.can_school(Game, id):
		button.call("스승을 붙인다", "school", true, "아이마다 한 번 고른다. 할 일을 쓰지 않는다")
	if g["father"] == Game.hero and n >= Heirs.SCHOOL[0]:
		button.call("함께 지낸다", "together", Heirs.can_spend(Game, id), "이번 계절의 할 일을 한 번 쓴다. 서로의 신임이 오른다. 자녀마다 한 해에 한 번")
		if n >= Heirs.ADULT:
			button.call("일을 맡긴다", "task", Heirs.can_task(Game, id), "이번 계절의 할 일을 한 번 쓴다. 능력치 하나와 명성이 오른다. 자녀마다 한 해에 한 번")
	if Heirs.passed(Game, id):
		if not Heirs.calm(Game, id):
			button.call("달랜다 · 금 %d" % Heirs.SOOTHE_COST, "soothe", Heirs.can_pay(Game, Heirs.SOOTHE_COST), "살림과 일거리를 떼어 준다. 갈라설 가망이 크게 준다")
		if Heirs.can_part(Game, g):
			button.call("분가시킨다 · 금 %d" % Heirs.BRANCH_COST, "branch", Heirs.can_branch(Game, id), "좋게 내보내 가까운 집안으로 삼는다")
	if not r.is_empty():
		button.call("후계에서 뺀다", "bar", true, "원망이 깊게 남는다")
	elif Heirs.is_out(Game, id):
		button.call("다시 후계에 넣는다", "unbar", true, "")


static func _name(host: Node, id: String) -> String:
	if Heirs.named(Game) != "":
		var ask := "후계자를 %s에서 %s(으)로 바꿉니다. 명성을 %d 잃고, 밀려난 사람의 마음이 크게 멀어집니다." % [Game.people[Heirs.named(Game)]["name"], Game.people[id]["name"], Heirs.CHANGE_FAME]
		if await host._choose("후계자", Josa.fix(ask), ["그만둔다", "바꾼다"]) != 1:
			return ""
	return Heirs.name_heir(Game, id)


static func _school(host: Node, id: String) -> String:
	var k: int = await host._pick_list("스승", "%s에게 무엇을 가르칠까요? 아이마다 한 번만 고릅니다." % Game.people[id]["name"],
		range(5).map(func(i): return "%s · 지금 %d · 많으면 +%d" % [Bonds.STATS[i], Game.people[id]["s"][i], Heirs.gain(int(Heirs.teachers(Game, i)[0]["s"][i]))]))
	if k < 0:
		return ""
	var ts := Heirs.teachers(Game, k)
	var j: int = await host._pick_list("스승", "누구에게 배우게 할까요? 집안 사람은 그냥 가르치고, 밖의 사람에게는 금 %d을(를) 드립니다." % Heirs.FEE,
		ts.map(func(g): return "%s · %s %d · +%d%s" % [g["name"], Bonds.STATS[k], g["s"][k], Heirs.gain(int(g["s"][k])), "" if Heirs.fee(Game, g["id"]) == 0 else " · 금 %d" % Heirs.FEE]))
	if j < 0:
		return ""
	var said := Heirs.school(Game, id, k, ts[j]["id"])
	return said if said != "" else "금이 모자랍니다."


static func _adopt(host: Node) -> String:
	var ls := Heirs.adoptees(Game)
	var opts: Array = ls.map(func(g): return "%s · %d세 · 능력 %d" % [g["name"], Game.age(g), g["s"].reduce(func(m, v): return m + v, 0) / 5])
	opts.append("먼 친족의 아이를 찾는다 · 일곱 살에서 열세 살")
	var i: int = await host._pick_list("양자", "누구를 양자로 맞을까요? 금 %d이(가) 듭니다." % Heirs.ADOPT_COST, opts)
	return "" if i < 0 else Heirs.adopt(Game, "" if i == ls.size() else ls[i]["id"])
