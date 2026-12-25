class_name TalentWindow
extends HBoxContainer
## 나라별 인재 창: 왼쪽에서 나라를 고르면 아는 사람이 표로 나온다. 표의 제목을 누르면 그 값으로 줄을 세운다.
## 누구를 아는지는 scripts/core/renown.gd가 정한다. 이 창은 사람을 직접 세지 않는다.

signal leave(what: String, id: String)     # "people": 이 사람을 만나러, "map": 이 사람의 성으로

const ALL := "*"
const MAX_ROWS := 300                      # 조선은 신하가 수천이라 표에는 이만큼만 올린다
const KINDS := ["모두", "무관", "문관", "성주", "재야"]
const STATS := ["통솔", "무력", "지력", "정치", "매력"]
const COLS := ["이름", "나라", "관직", "있는 곳", "통솔", "무력", "지력", "정치", "매력", "합계", "충성"]
const WIDE := [170, 90, 170, 90, 56, 56, 56, 56, 56, 60, 60]
const TIP := "우리나라 사람은 모두 보입니다. 다른 나라 사람은 첩보로 사정을 알아낸 성에 있을 때만 보이고, 기한이 지나면 다시 가려집니다. 동맹과 속국의 성, 주인공이 머무는 성은 그냥 보입니다.\n\n왕과 널리 이름난 몇 사람은 첩보가 없어도 이름이 알려져 있습니다. 능력과 있는 곳은 알 수 없습니다.\n\n표의 제목을 누르면 그 값이 높은 순으로 늘어섭니다. 사람을 두 번 누르면 그 사람의 화면으로 갑니다."

var main: Node
var st: Dictionary                         # {f, kind, q, sort, id}: 창을 닫았다 열어도 남는다
var _fs: Array = []
var _book: Dictionary = {}
var _rows: Array = []                      # 지금 표에 오른 사람
var _hidden: Dictionary = {}               # 이름만 아는 사람의 id
var _lords: Dictionary = {}                # 성 id -> 성주의 id. 성주를 찾으려면 온 나라 사람을 훑어야 해서 한 번만 찾는다
var _nations := ItemList.new()
var _head := Label.new()
var _best := HBoxContainer.new()
var _kind := OptionButton.new()
var _search := LineEdit.new()
var _count := Label.new()
var _tree := Tree.new()
var _foot := HBoxContainer.new()


func _init(m: Node, state: Dictionary) -> void:
	main = m
	st = state
	st.merge({"f": Game.player, "kind": 0, "q": "", "sort": 9, "id": ""})
	_fs = Renown.nations(Game)
	if st["f"] != ALL and not st["f"] in _fs:
		st["f"] = _fs[0]
	_book = Renown.book(Game, _fs)
	add_theme_constant_override("separation", 14)
	_build()
	fill()


func _build() -> void:
	_nations.custom_minimum_size = Vector2(270, 0)
	_nations.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_nations.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_nations.add_item(I18n.t("아는 사람 모두"))
	for f in _fs:
		var n := Renown.scope(Game, f)
		_nations.add_item("%s  %s" % [I18n.t(Game.fname(f)), I18n.t("성 %d" % n[1] if n[0] == n[1] else "성 %d · 아는 성 %d" % [n[1], n[0]])])
		_nations.set_item_custom_fg_color(-1, Game.color_of(f).lightened(0.4))
	_nations.select(_fs.find(st["f"]) + 1)
	_nations.item_selected.connect(func(i):
		st["f"] = ALL if i == 0 else _fs[i - 1]
		st["id"] = ""
		fill())
	add_child(_nations)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_head.add_theme_color_override("font_color", UITheme.GOLD)
	_head.add_theme_font_size_override("font_size", 17)
	top.add_child(_head)
	top.add_child(InfoDot.new(TIP))
	right.add_child(top)
	_best.add_theme_constant_override("separation", 8)
	right.add_child(_best)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	right.add_child(line)
	for k in KINDS:
		_kind.add_item(k)
	_kind.select(st["kind"])
	_kind.item_selected.connect(func(i):
		st["kind"] = i
		fill())
	line.add_child(_kind)
	_search.placeholder_text = "이름·관직·성 찾기"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.x = 240
	_search.text = st["q"]
	_search.text_changed.connect(func(q):
		st["q"] = q
		_table())
	line.add_child(_search)
	_count.add_theme_color_override("font_color", UITheme.MUTE)
	_count.add_theme_font_size_override("font_size", 14)
	line.add_child(_count)
	_tree.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tree.custom_minimum_size = Vector2(970, 330)
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.columns = COLS.size()
	_tree.column_titles_visible = true
	_tree.add_theme_font_size_override("font_size", 14)
	_tree.add_theme_font_size_override("title_button_font_size", 14)
	for i in COLS.size():
		_tree.set_column_custom_minimum_width(i, WIDE[i])
		_tree.set_column_expand(i, i < 4)
		_tree.set_column_expand_ratio(i, 2 if i in [0, 2] else 1)
		_tree.set_column_clip_content(i, true)
		_tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i < 4 else HORIZONTAL_ALIGNMENT_CENTER)
	_tree.column_title_clicked.connect(func(i, button):
		if button == MOUSE_BUTTON_LEFT:
			st["sort"] = i
			_table())
	_tree.item_selected.connect(func():
		st["id"] = _tree.get_selected().get_metadata(0)
		_detail())
	_tree.item_activated.connect(func():
		if _reachable(st["id"]):
			leave.emit("people", st["id"]))
	right.add_child(_tree)
	_foot.add_theme_constant_override("separation", 12)
	_foot.custom_minimum_size.y = 84
	right.add_child(_foot)


## 나라나 갈래를 바꾸면 처음부터 다시 그린다
func fill() -> void:
	var fs: Array = _fs if st["f"] == ALL else [st["f"]]
	_hidden.clear()
	for f in fs:
		for g in _book[f]["named"]:
			_hidden[g["id"]] = true
	if st["f"] == ALL:
		_head.text = "여러 나라의 아는 사람"
	else:
		var n := Renown.scope(Game, st["f"])
		var who: String = Game.ruler_name(st["f"])
		_head.text = "%s · 군주 %s" % [Game.fname(st["f"]), who] if n[0] == n[1] else "%s · 군주 %s · 성 %d곳 가운데 %d곳의 사정을 압니다" % [Game.fname(st["f"]), who, n[1], n[0]]
	# 한 나라만 볼 때는 나라 칸이 모두 같으니 접는다
	_tree.set_column_expand(1, st["f"] == ALL)
	_tree.set_column_custom_minimum_width(1, WIDE[1] if st["f"] == ALL else 1)
	if st["f"] != ALL and st["sort"] == 1:
		st["sort"] = 9
	_table()


func _people() -> Array:
	var out: Array = []
	for f in (_fs if st["f"] == ALL else [st["f"]]):
		out.append_array(_book[f]["known"])
	match int(st["kind"]):
		1: return out.filter(func(g): return g["st"] == "act" and Offices.track(g) == "mil")
		2: return out.filter(func(g): return g["st"] == "act" and Offices.track(g) == "civ")
		3: return out.filter(func(g): return _is_lord(g))
		4: return out.filter(func(g): return g["st"] == "free")
	return out


func _table() -> void:
	var who := _people()
	_show_best(who)
	var q: String = st["q"].strip_edges()
	if q != "":
		who = who.filter(func(g): return _hit(g, q))
	var by := {}
	for g in who:
		by[g["id"]] = _key(g, st["sort"])
	var up: bool = st["sort"] < 4 and st["sort"] != 2      # 이름, 나라, 있는 곳은 가나다순
	who.sort_custom(func(a, b):
		var x = by[a["id"]]
		var y = by[b["id"]]
		if x != y:
			return x < y if up else x > y
		var s := Renown.total(a) - Renown.total(b)
		return s > 0 if s != 0 else a["id"] < b["id"])
	var n := who.size()
	who = who.slice(0, MAX_ROWS)
	# 이름만 아는 사람은 어떻게 늘어세워도 맨 아래에 둔다. 자리로 능력을 짐작할 수 없다
	var named: Array = []
	if int(st["kind"]) == 0:
		for f in (_fs if st["f"] == ALL else [st["f"]]):
			named.append_array(_book[f]["named"].filter(func(g): return q == "" or g["name"].contains(q) or I18n.known(g["name"], q)))
	_rows = who + named
	for i in COLS.size():
		_tree.set_column_title(i, "" if i == 1 and st["f"] != ALL else I18n.t(COLS[i]) + ((" ▲" if up else " ▼") if i == st["sort"] else ""))
	_tree.clear()
	var top := _tree.create_item()
	var on: TreeItem = null
	for g in _rows:
		var it := _tree.create_item(top)
		_row(it, g)
		if g["id"] == st["id"]:
			on = it
	_count.text = "%d명" % n if n <= MAX_ROWS else "%d명 가운데 %d명까지 보입니다" % [n, MAX_ROWS]
	if on == null:
		st["id"] = ""
	else:
		on.select(0)
		_tree.scroll_to_item(on)
	_detail()


func _hit(g: Dictionary, q: String) -> bool:
	for w in [g["name"], _post(g), Game.cities[g["c"]]["name"] if Game.cities.has(g["c"]) else ""]:
		if w.contains(q) or I18n.t(w).containsn(q):
			return true
	return I18n.known(g["name"], q)


func _key(g: Dictionary, i: int) -> Variant:
	match i:
		0: return I18n.t(g["name"])
		1: return I18n.t(_nation(g))
		2: return _rank(g)
		3: return I18n.t(_place(g))
		9: return Renown.total(g)
		10: return int(Game.pv(g)["loy"]) if g["st"] == "act" else -1
	return int(g["s"][i - 4])


func _rank(g: Dictionary) -> int:
	if g["st"] != "act":
		return -1
	return 9 if Game.facs[g["f"]]["ruler"] == g["id"] else int(Game.pv(g)["off"]) * 2 + (1 if _is_lord(g) else 0)


## Court.is_lord와 같은 뜻이다
func _is_lord(g: Dictionary) -> bool:
	var cid: String = g["c"]
	if g["st"] != "act" or not Game.cities.has(cid) or Game.cities[cid]["f"] != g["f"]:
		return false
	if not _lords.has(cid):
		_lords[cid] = Game.governor(cid) if Game.capital(g["f"]) != cid else ""
	return _lords[cid] == g["id"]


## Offices.post와 같은 이름을 돌려준다
func _post(g: Dictionary) -> String:
	if g["st"] != "act":
		return "재야"
	if Game.facs[g["f"]]["ruler"] == g["id"]:
		return "군주"
	if _is_lord(g):
		return "%s %s" % [Game.cities[g["c"]]["name"], Offices.governor_title(g["f"], g["c"], Offices.track(g), Game.year())]
	return Offices.court_post(g["f"], Offices.track(g), Game.pv(g)["off"], Game.year())


## 재야는 머무는 땅의 나라로 적는다
static func _nation(g: Dictionary) -> String:
	return Game.fname(g["f"] if g["st"] == "act" else Game.cities[g["c"]]["f"])


static func _place(g: Dictionary) -> String:
	return Game.cities[g["c"]]["name"] if Game.cities.has(g["c"]) else ""


func _row(it: TreeItem, g: Dictionary) -> void:
	var dark: bool = _hidden.has(g["id"])
	it.set_metadata(0, g["id"])
	it.set_text(0, I18n.t(g["name"]))
	it.set_custom_color(0, UITheme.MUTE if dark else Color("f6e7c4"))
	it.set_text(1, I18n.t(_nation(g)) if st["f"] == ALL else "")
	it.set_custom_color(1, Game.color_of(g["f"] if g["st"] == "act" else Game.cities[g["c"]]["f"]).lightened(0.4))
	it.set_text(2, I18n.t("군주") if dark and Game.facs[g["f"]]["ruler"] == g["id"] else ("?" if dark else I18n.t(_post(g))))
	it.set_text(3, "?" if dark else I18n.t(_place(g)))
	for i in range(4, COLS.size()):
		it.set_text_alignment(i, HORIZONTAL_ALIGNMENT_CENTER)
		if dark:
			it.set_text(i, "?")
			it.set_custom_color(i, UITheme.MUTE)
			continue
		var v: int = _key(g, i)
		it.set_text(i, str(v) if v >= 0 else "-")
		var hi: int = [85, 380, 95][maxi(0, i - 8)]
		var mid: int = [65, 300, 60][maxi(0, i - 8)]
		it.set_custom_color(i, UITheme.GOLD if v >= hi else (Color("e9dcc0") if v >= mid else (Color("f0a48f") if i == 10 and v >= 0 else UITheme.MUTE)))
	for i in 4:
		it.set_tooltip_text(i, it.get_text(i))


## 능력마다 으뜸인 사람. 누르면 표에서 그 사람을 고르고 그 능력으로 늘어세운다
func _show_best(who: Array) -> void:
	for c in _best.get_children():
		_best.remove_child(c)
		c.queue_free()
	for i in STATS.size():
		var top := {}
		for g in who:
			if top.is_empty() or g["s"][i] > top["s"][i] or g["s"][i] == top["s"][i] and Renown.total(g) > Renown.total(top):
				top = g
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 74)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 14)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.disabled = top.is_empty()
		b.text = I18n.t(STATS[i]) + "\n" + ("?" if top.is_empty() else "%s %d" % [I18n.t(top["name"]), top["s"][i]])
		if not top.is_empty():
			b.icon = Art.picture(Game.portrait(top["id"]))
			b.expand_icon = true                  # 큰 원본 크기로 창이 넓어지지 않게 한다
			b.add_theme_constant_override("icon_max_width", 44)
			b.add_theme_constant_override("h_separation", 8)
			b.tooltip_text = b.text.replace("\n", " · ")
			var id: String = top["id"]
			b.pressed.connect(func():
				st["id"] = id
				st["sort"] = 4 + i
				st["q"] = ""
				_search.text = ""
				_table.call_deferred())
		_best.add_child(b)


## 그 사람의 화면으로 갈 수 있는가: 능력과 있는 곳을 아는 남
func _reachable(id: String) -> bool:
	return id != "" and not _hidden.has(id) and id != Bonds.me(Game) and Bonds.me(Game) != "" and Game.cities.has(Game.people[id]["c"])


## 표 아래: 고른 사람
func _detail() -> void:
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	var id: String = st["id"]
	if id == "":
		_foot.add_child(_note("표에서 사람을 고르십시오." if not _rows.is_empty() else ("찾은 사람이 없습니다." if st["q"].strip_edges() != "" or st["kind"] > 0 else "아는 사람이 없습니다. 지도에서 그 나라의 성을 눌러 첩보를 보내십시오.")))
		return
	var g: Dictionary = Game.people[id]
	if _hidden.has(id):
		_foot.add_child(PortraitFrame.new(Game.portrait(id), Vector2(60, 75), Game.color_of(g["f"])))
		_foot.add_child(_note("%s은(는) 소문으로 이름만 압니다. 능력과 있는 곳은 그 사람이 있는 성에 첩보를 보내야 알 수 있습니다." % g["name"]))
		return
	var card: Control = main._gen_card(Game.pv(g))
	card.custom_minimum_size.x = 340
	_foot.add_child(card)
	var more := "%s · %s · %d세" % [Game.role(g), _place(g), Game.age(g)]
	if Travel.on(g) and g["f"] == Game.player:
		more = "%s · %s(으)로 길을 가는 중 · %d세" % [Game.role(g), Game.cities[g["trip"]["to"]]["name"], Game.age(g)]
	_foot.add_child(_note(more))
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_foot.add_child(box)
	for x in [["이 사람 보기", "people", _reachable(id)], ["지도에서 성 보기", "map", Game.cities.has(g["c"])]]:
		var b := Button.new()
		b.text = x[0]
		b.disabled = not x[2]
		b.pressed.connect(func(): leave.emit(x[1], id))
		box.add_child(b)


func _note(text: String) -> Label:
	var l: Label = main._hint(text)
	l.add_theme_font_size_override("font_size", 14)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.custom_minimum_size.x = 320              # 폭이 없으면 글자마다 줄을 바꿔 창이 길어진다
	return l
