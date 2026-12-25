class_name TechWindow
extends VBoxContainer
## 기술 창: 이 시대의 여섯 가지를 보고, 하나를 골라 맡길 사람을 정한다. 규칙은 scripts/core/tech.gd.
## 나라를 명령하면 곧바로 시작하고, 벼슬아치면 왕에게 건의하고, 그 밖에는 보기만 한다.
var main: Node
var pick := ""
var who := ""


func _init(m: Node) -> void:
	main = m
	add_theme_constant_override("separation", 8)
	custom_minimum_size.x = 820
	var ids: Array = Tech.of_era(GameData.era_id).map(func(x): return x["id"])
	pick = Game.tech["now"] if Game.tech["now"] in ids else ids[0]
	if Game.tech["now"] == "" and not Tech.open(Game).is_empty():
		pick = Tech.open(Game)[0]["id"]
	fill()


func fill() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	add_child(main._text("한 번에 하나씩 연구합니다. 익힌 기술은 도읍에서 이웃 고을로 해마다 퍼지고, 다음 시대까지 이어집니다."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	var group := ButtonGroup.new()
	for x in Tech.of_era(GameData.era_id):
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = x["id"] == pick
		b.text = "%s\n%s" % [I18n.t(x["name"]), I18n.t(state(x))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(270, 52)
		b.pressed.connect(func():
			pick = x["id"]
			who = ""
			fill.call_deferred())
		left.add_child(b)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_show(Tech.def(pick), right)
	var old: Array = Tech.data()["techs"].filter(func(x): return Tech._old(Game, x) and int(Game.tech["own"].get(x["id"], 0)) != 0)
	if not old.is_empty():
		add_child(main._text(Josa.fix("앞 시대에서 이어 온 기술: %s" % ", ".join(old.map(func(x): return I18n.t(x["name"]))))))


## 목록에 붙는 짧은 말
static func state(x: Dictionary) -> String:
	var T: Dictionary = Game.tech
	if T["own"].has(x["id"]):
		if T["at"].has(x["id"]):
			return "퍼지는 중 · 성 %d/%d" % [T["at"][x["id"]].filter(func(c): return Game.cities[c]["f"] == Game.player).size(), Game.cities_of(Game.player).size()]
		return "익힘"
	if T["now"] == x["id"]:
		return "연구하는 중 · %d계절 남음" % Tech.left(Game, x, T["who"])
	if Game.player in x.get("no", []):
		return "우리가 쓸 수 없음"
	if T["part"].has(x["id"]):
		return "멈춘 연구"
	return "아직 모름"


func _show(x: Dictionary, box: Control) -> void:
	var T: Dictionary = Game.tech
	box.add_child(main._section(x["name"]))
	box.add_child(main._text(x["story"]))
	box.add_child(main._text("[b]%s[/b]%s" % [I18n.t(x["effect"]), "\n[color=#f0a48f]%s[/color]" % I18n.t(x["cost"]) if x.has("cost") else ""]))
	if T["own"].has(x["id"]) or Game.player in x.get("no", []):
		return
	var having: Array = GameData.faction_ids().filter(func(f): return f != Game.player and Game.facs[f]["alive"] and Tech.has(Game, f, x["id"]))
	if not having.is_empty():
		var tail := "" if Tech.teacher(Game, x["id"]) != "" else "\n" + I18n.t("교역이나 동맹, 왕실 혼인을 맺으면 두 배로 빨리 배웁니다.")
		box.add_child(main._text(Josa.fix("이미 가진 나라: %s%s" % [", ".join(having.slice(0, 5).map(func(f): return I18n.t(Game.fname(f)))), tail])))
	var rule: bool = Game.commands_nation()
	var ask := Tech.can_ask(Game)
	var now: bool = T["now"] == x["id"]
	var team: Array = Tech.scholars(Game, x) if rule else ([Game.people[Game.hero]] if ask else [])
	if now and not rule:
		team = [Game.people[T["who"]]] if Game.people.has(T["who"]) else []
	if who == "" or not team.any(func(g): return g["id"] == who):
		who = T["who"] if now and team.any(func(g): return g["id"] == T["who"]) else (team[0]["id"] if not team.is_empty() else "")
	if rule and not team.is_empty():
		var o := OptionButton.new()
		var star := Tech.expert(Game, x, Game.player)
		for g in team:
			o.add_item("맡길 사람: %s · 지력 %d%s" % [I18n.t(g["name"]), g["s"][2], " · " + I18n.t("이 기술의 이름난 이") if g["id"] == star else ""])
			if g["id"] == who:
				o.select(o.item_count - 1)
		o.item_selected.connect(func(i):
			who = team[i]["id"]
			fill.call_deferred())
		box.add_child(o)
	var sp := Tech.speed(Game, x, who)
	box.add_child(main._text("[color=#b9aa92]%s[/color]\n[b]%s[/b]" % [" · ".join(sp["rows"].map(func(r): return I18n.t(Josa.fix(r[0])) + (" ×%.2f" % r[1]))), I18n.t("%d계절 걸립니다." % Tech.left(Game, x, who))]))
	if now and (not rule or who == T["who"]):
		return
	if not rule and not ask:
		box.add_child(main._text("[color=#b9aa92]무엇을 연구할지는 왕이 정합니다. 벼슬아치면 왕에게 건의할 수 있습니다.[/color]"))
		return
	var why := Tech.block(Game, x["id"])
	var b := Button.new()
	if rule:
		b.text = "이 사람에게 맡긴다" if now else ("연구를 시작한다 · 금 %d" % Tech.COST if not T["paid"].has(x["id"]) else "연구를 다시 시작한다")
	else:
		var w := Tech.ask_wait(Game)
		b.text = "왕에게 건의한다 · 가망 %d%%" % Tech.ask_odds(Game, x["id"]) if w == 0 else "왕에게 건의한다 · %d계절 뒤" % w
		b.disabled = w > 0
	b.disabled = b.disabled or why != ""
	b.pressed.connect(_go)
	box.add_child(b)
	if why != "":
		box.add_child(main._text("[color=#f0a48f]%s[/color]" % I18n.t(Josa.fix(why))))
	elif T["now"] != "" and not now:
		box.add_child(main._text(Josa.fix("[color=#b9aa92]하던 %s 연구는 멈추고, 쌓은 것은 남습니다.[/color]" % Tech.def(T["now"])["name"])))


func _go() -> void:
	Sfx.play("page")
	if Game.commands_nation():
		Tech.start(Game, pick, who)
	else:
		await main._message("연구 건의", Tech.ask(Game, pick))
	main._refresh()
	fill()
