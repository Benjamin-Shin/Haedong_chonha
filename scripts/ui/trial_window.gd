class_name TrialWindow
extends RefCounted
## 도전 모드의 화면: 시작 화면에서 여는 목록, 놀이 중 화면 위쪽의 진행 줄, 끝났을 때의 결과 창.
## 판정은 scripts/core/trials.gd, 설명은 docs/trials.md. host는 main.gd.

const NAMES := ["동메달", "은메달", "금메달"]
const COLS := ["c98a5a", "d5dbe2", "e8b64a"]
const W := 600.0


# ───────────── 목록 ─────────────
static func open(host: Node) -> void:
	var ls := Trials.list()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(270, 480)
	row.add_child(list)
	for d in ls:
		var m := int(Trials.rec(d["id"])["medal"])
		list.add_item(d["name"])
		if m > 0:
			list.set_item_text(list.item_count - 1, "%s · %s" % [d["name"], NAMES[m - 1]])
			list.set_item_custom_fg_color(list.item_count - 1, Color(COLS[m - 1]))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var body: RichTextLabel = host._text("")
	body.fit_content = false
	body.custom_minimum_size = Vector2(W, 390)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("line_separation", 4)
	right.add_child(body)
	var picked := [""]
	var go := Button.new()
	go.name = "start"
	go.text = "이 도전을 시작한다"
	go.custom_minimum_size = Vector2(0, 44)
	UITheme.accent(go)
	right.add_child(go)
	go.pressed.connect(func():
		picked[0] = ls[list.get_selected_items()[0]]["id"]
		go.get_window().hide())
	var kept := saved()
	if not kept.is_empty():
		var b := Button.new()
		b.name = "resume"
		b.text = "하던 도전 이어하기 · %s, %d년" % [Trials.def(kept["id"])["name"], kept["y"]]
		Art.set_icon(b, "save")
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(func():
			picked[0] = "resume"
			b.get_window().hide())
		right.add_child(b)
	var show := func(i: int):
		body.text = page(ls[i])
		body.scroll_to_line(0)
	list.item_selected.connect(show)
	list.select(0)
	show.call(0)
	Sfx.play("page")
	await host._wait(host._dialog("도전", row, "닫기"))
	if picked[0] == "resume":
		await resume(host, kept)
	elif picked[0] != "":
		if not kept.is_empty() and kept["on"] and await host._choose("도전", "하던 도전 「%s」이(가) 지워집니다. 새로 시작할까요?" % Trials.def(kept["id"])["name"], ["새로 시작한다", "취소"]) != 0:
			return
		await start(host, picked[0])


## 도전 하나의 소개를 BBCode로 적는다. 조각마다 옮겨서 넣는다 (feats_window.gd와 같은 까닭)
static func page(d: Dictionary) -> String:
	var r := Trials.rec(d["id"])
	var t := "[font_size=24][color=#f6e7c4]%s[/color][/font_size]\n[color=#b9aa92]%s[/color]\n\n%s\n\n" % [I18n.t(d["name"]), I18n.t(d["who"]), I18n.t(d["desc"])]
	t += "[color=#b9aa92]%s[/color]\n\n" % I18n.t("기한: %d년" % int(d["by"]))
	var ts := [d["goal_t"], d["silver_t"], d["gold_t"]]
	for i in 3:
		t += "[color=#%s]◆ %s[/color]  %s\n" % [COLS[i], I18n.t(NAMES[i]), I18n.t(ts[i])]
	if int(r["medal"]) > 0:
		t += "\n[color=#9fd08a]%s[/color]\n" % I18n.t("가장 좋은 기록: %s · %d년 · %s" % [NAMES[int(r["medal"]) - 1], int(r["y"]), r["who"]])
	if Trials.hint_open(d["id"]):
		t += "\n[color=#9fc5d8]%s[/color]  %s\n" % [I18n.t("도움말"), I18n.t(d["hint"])]
	t += "\n[color=#8f8370]%s[/color]" % I18n.t("난이도는 보통으로 정해져 있고 도중에 바꿀 수 없습니다. 하던 보통 판의 저장은 그대로 남습니다.")
	return t


## 도전의 저장 칸에 든 판 {id, y, on, corp}. 없으면 {}
static func saved() -> Dictionary:
	if FileAccess.file_exists(Trials.CORP_SAVE):
		var g := Corp.new()
		if g.load_game(Trials.CORP_SAVE) and not Trials.def(g.trial.get("id", "")).is_empty():
			return {"id": g.trial["id"], "y": g.year(), "on": g.trial["on"], "corp": true}
	if FileAccess.file_exists(Trials.SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(Trials.SAVE))
		if d is Dictionary and not Trials.def(d.get("trial", {}).get("id", "")).is_empty():
			return {"id": d["trial"]["id"], "y": int(d["start_year"]) + int(d["t"]) / 4, "on": d["trial"]["on"], "corp": false}
	return {}


# ───────────── 시작과 이어하기 ─────────────
static func start(host: Node, id: String) -> void:
	for p in [Trials.SAVE, Trials.CORP_SAVE]:
		# 브라우저는 파일을 뒤늦게 옮겨 담으므로, 그 사이에 지우면 저장이 어긋날 수 있다. 맛보기판은 아래에서 덮어쓴다
		if FileAccess.file_exists(p) and not Taster.on():
			DirAccess.remove_absolute(p)
	var d := Trials.def(id)
	host.sel_era = d["era"]
	if d["start"]["mode"] == "corp":
		Corp.use_world("", d["era"])
		CorpScreen.open(host, Trials.start_corp(id))
	else:
		GameData.load_era(d["era"])
		host._ensure_map()     # 기다리는 동안 앞 시대의 지도로 그리지 않게
		var wait: AcceptDialog = host._dialog("도전", host._text("「%s」을(를) 준비하고 있습니다..." % d["name"]))
		wait.get_ok_button().visible = false
		await host.get_tree().process_frame
		await host.get_tree().process_frame
		await Trials.start(Game, id)
		if Taster.on():
			Game.save_game()
		wait.hide()
		wait.queue_free()
		host._ensure_map()
		host._enter_game()
	await host._message("도전 · %s" % d["name"], "%s.\n%s\n\n목표: %s.\n화면 위쪽의 도전 줄을 누르면 메달의 조건을 볼 수 있습니다." % [d["who"], d["desc"], d["goal_t"]])
	if d["start"]["mode"] != "corp":
		await host._after_events()


static func resume(host: Node, kept: Dictionary) -> void:
	var era: String = Trials.def(kept["id"])["era"]
	if kept["corp"]:
		var info := Corp.saved_info(Trials.CORP_SAVE)
		host.sel_era = info["stage"]
		Corp.use_world(info["variant"], info["stage"])
		var g := Corp.new()
		if g.load_game(Trials.CORP_SAVE):
			CorpScreen.open(host, g)
			return
		Corp.use_world("", info["stage"])
	elif Game.load_game(Trials.SAVE):
		host.sel_era = Game.era_id
		host._ensure_map()
		host._enter_game()
		await host._after_events()
		return
	host.sel_era = era
	await host._message("이어하기", "저장된 도전을 읽지 못했습니다.")


# ───────────── 진행 줄 ─────────────
## 화면 위쪽, 옆 패널의 왼쪽에 붙는 도전 줄. 도전이 아니면 숨는다. 해마다 update를 부른다.
class Strip extends Button:
	var host: Node
	var game

	func _init(h: Node, g, panel_w: float) -> void:
		host = h
		game = g
		name = "TrialStrip"
		set_anchors_preset(Control.PRESET_TOP_RIGHT)
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		offset_right = -panel_w - 12.0
		offset_left = offset_right
		offset_top = 66
		custom_minimum_size = Vector2(0, 36)
		add_theme_font_size_override("font_size", 15)
		add_theme_color_override("font_color", UITheme.GOLD)
		tooltip_text = "메달의 조건을 본다"
		pressed.connect(func():
			if not host.busy and GameMenu.can_open(host):
				host._wait(host._dialog("도전 · %s" % Trials.def(game.trial["id"])["name"], TrialWindow._board(host, game), "닫기")))
		update()

	func update() -> void:
		visible = Trials.live(game)
		if visible:
			var d := Trials.def(game.trial["id"])
			text = "도전 「%s」 · %s · %d년 남음" % [d["name"], d["goal_t"], Trials.years_left(game)]


## 메달마다 조건과 지금 형편을 적은 글
static func _board(host: Node, game) -> RichTextLabel:
	var d := Trials.def(game.trial["id"])
	var t := ""
	var keys := ["goal", "silver", "gold"]
	for i in 3:
		var when: Dictionary = d[keys[i]]
		var now: Array = ["9fd08a", "지금 채웠다"] if Trials.ok(game, when) else (["f0a48f", "놓쳤다"] if Trials.missed(game, when) else ["b9aa92", "아직"])
		t += "[color=#%s]◆ %s[/color]  %s  [color=#%s]%s[/color]\n" % [COLS[i], I18n.t(NAMES[i]), I18n.t(d[keys[i] + "_t"]), now[0], I18n.t(now[1])]
	if d["type"] == "hold":
		t += "\n[color=#b9aa92]%s[/color]" % I18n.t("%d년이 되면 그때의 형편으로 메달이 정해집니다." % int(d["by"]))
	else:
		t += "\n[color=#b9aa92]%s[/color]" % I18n.t("%d년이 가기 전에 목표를 이루는 순간 메달이 정해집니다." % int(d["by"]))
	return host._text(t)


# ───────────── 결과 ─────────────
## 도전이 막 끝났으면 결과를 알린다. 시작 화면으로 나가야 하면 "title", 다시 하려면 도전의 id, 아니면 "".
static func result(host: Node, game) -> String:
	if game.trial.is_empty() or game.trial["told"]:
		return ""
	game.trial["told"] = true
	var d := Trials.def(game.trial["id"])
	var m := int(game.trial["medal"])
	var text := ""
	if m > 0:
		text = "[color=#%s]%s[/color]\n\n" % [COLS[m - 1], I18n.t("%s을(를) 얻었습니다." % NAMES[m - 1])] + I18n.t("%d년, 도전 「%s」을(를) 이루었습니다." % [int(game.trial["y"]), d["name"]])
		if m < 3:
			text += "\n[color=#b9aa92]%s  %s[/color]" % [I18n.t("다음 메달의 조건"), I18n.t([d["silver_t"], d["gold_t"]][m - 1])]
	else:
		text = I18n.t("%d년, 도전 「%s」을(를) 이루지 못했습니다." % [int(game.trial["y"]), d["name"]]) + "\n[color=#b9aa92]%s  %s[/color]" % [I18n.t("목표"), I18n.t(d["goal_t"])]
		if Trials.hint_open(d["id"]):
			text += "\n\n[color=#9fc5d8]%s[/color] %s" % [I18n.t("도움말"), I18n.t(d["hint"])]
	Sfx.play("unify" if m > 0 else "story")
	var over: bool = game.over != "" if game is Corp else game.over
	if over:
		await host._choose("도전 · %s" % d["name"], text, ["다음"])
		return ""
	if Taster.on():
		return await TasterScreen.ask(host, d["name"], text)
	match await host._choose("도전 · %s" % d["name"], text, ["보통 판으로 이어서 한다", "처음부터 다시 도전한다", "시작 화면으로"]):
		1:
			return d["id"]
		2:
			game.save_game()
			return "title"
	return ""
