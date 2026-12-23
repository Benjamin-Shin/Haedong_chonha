extends HBoxContainer
## 족보 창의 내용. 성씨 → 본관 → 가계도를 차례로 고르고, 이름을 누르면 opened로 그 사람의 id를 알린다.
## 맨 앞의 "이번 판의 가문"은 이 세계에서 태어난 자녀까지 담은, 우리 세력 가문의 가계도다.

signal opened(id: String)

const FOLD_OVER := 300            # 한 본관에 이보다 많으면 줄기를 접어 두고 뿌리만 보인다
const FIND_MAX := 200
const GOLD := Color("e8c987")
const DIM := Color("a2978a")
const HEAD := Color("e8b64a")
const OURS := "이번 판"

var book: RefCounted              # genealogy.gd
var ours: Array = []              # [{name, desc, rows: [[이름줄, 깊이, 색, 족보 id]]}]
var met: Callable                 # 족보 id -> 만난 사람인가

var _search := LineEdit.new()
var _surnames := ItemList.new()
var _bons := ItemList.new()
var _tree := Tree.new()
var _hint := Label.new()
var _s_keys: Array = []
var _b_keys: Array = []
var _items: Dictionary = {}       # 족보 id -> 지금 보이는 TreeItem


func _init(genealogy: RefCounted, our_clans: Array, is_met: Callable) -> void:
	book = genealogy
	ours = our_clans
	met = is_met
	add_theme_constant_override("separation", 12)
	var left := VBoxContainer.new()
	add_child(left)
	_search.placeholder_text = "이름·한자로 사람 찾기"
	_search.clear_button_enabled = true
	left.add_child(_search)
	var lists := HBoxContainer.new()
	lists.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(lists)
	_surnames.custom_minimum_size = Vector2(190, 480)
	_bons.custom_minimum_size = Vector2(170, 480)
	lists.add_child(_surnames)
	lists.add_child(_bons)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	_hint.add_theme_color_override("font_color", DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(500, 0)
	right.add_child(_hint)
	_tree.custom_minimum_size = Vector2(500, 450)
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	right.add_child(_tree)
	if not ours.is_empty():
		_s_keys.append(OURS)
		_surnames.add_item("이번 판의 가문")
	for s in book.surnames():
		_s_keys.append(s)
		_surnames.add_item("%s  %d명" % [book.surname_label(s), book.size_of(s)])
	_surnames.item_selected.connect(func(i): _pick_surname(i, 0))
	_bons.item_selected.connect(_pick_bon)
	_search.text_changed.connect(_find)
	_tree.item_mouse_selected.connect(func(_pos, button):
		if button == MOUSE_BUTTON_LEFT:
			_press(_tree.get_selected()))
	_tree.item_activated.connect(func(): _press(_tree.get_selected()))
	_surnames.select(0)
	_pick_surname(0, 0)


## 이 사람이 있는 성씨·본관을 열고 그 자리로 간다.
func go(id: String) -> void:
	var p: Dictionary = book.people.get(id, {})
	if p.is_empty():
		return
	var i: int = _s_keys.find(p["s"])
	_surnames.select(i)
	_surnames.ensure_current_is_visible()
	_pick_surname(i, book.bons(p["s"]).find(p["b"]))
	_bons.ensure_current_is_visible()
	var it: TreeItem = _items[id]
	var up: TreeItem = it
	while up != null:
		up.collapsed = false
		up = up.get_parent()
	it.set_custom_bg_color(0, Color(HEAD, 0.28))
	it.select(0)
	_scroll_to.call_deferred(it)


func _scroll_to(it: TreeItem) -> void:
	if is_instance_valid(it):
		_tree.scroll_to_item(it, true)


func _pick_surname(i: int, bon: int) -> void:
	_bons.clear()
	_b_keys.clear()
	if _s_keys[i] == OURS:
		for c in ours:
			_b_keys.append(c)
			_bons.add_item(c["name"])
	else:
		for b in book.bons(_s_keys[i]):
			_b_keys.append(b)
			_bons.add_item("%s  %d명" % [book.bon_label(_s_keys[i], b), book.clans[_s_keys[i]][b]["count"]])
	_bons.select(bon)
	_pick_bon(bon)


func _pick_bon(i: int) -> void:
	_clear()
	var s = _s_keys[_surnames.get_selected_items()[0]]
	if s == OURS:
		_show_ours(_b_keys[i])
		return
	var b: String = _b_keys[i]
	var c: Dictionary = book.clans[s][b]
	_hint.text = "이름을 누르면 인물 백과로 갑니다. 금빛은 만난 인물입니다. 기록된 부모·자녀 관계만 이었습니다."
	var fold: bool = c["count"] > FOLD_OVER
	for id in c["roots"]:
		_branch(id, _tree.get_root(), fold)
	if not c["alone"].is_empty():
		var g: TreeItem = _tree.create_item(_tree.get_root())
		g.set_text(0, "가족 기록이 없는 사람 %d명" % c["alone"].size())
		g.set_custom_color(0, HEAD)
		for id in c["alone"]:
			_add(id, g)
		g.collapsed = fold and not c["roots"].is_empty()


func _clear() -> void:
	_tree.clear()
	_items.clear()
	_tree.create_item()


func _add(id: String, parent: TreeItem, more: String = "") -> TreeItem:
	var p: Dictionary = book.people[id]
	var it: TreeItem = _tree.create_item(parent)
	var y: String = book.years(id)
	it.set_text(0, p["n"] + (" (%s)" % p["h"] if p["h"] != "" else "") + ("  " + y if y != "" else "") + more)
	it.set_custom_color(0, GOLD if met.call(id) else DIM)
	it.set_metadata(0, id)
	_items[id] = it
	return it


## 줄기 하나를 넣고 자손 수를 돌려준다.
func _branch(id: String, parent: TreeItem, fold: bool) -> int:
	var it := _add(id, parent)
	var n := 0
	for c in book.sons.get(id, []):
		n += 1 + _branch(c, it, false)
	if parent == _tree.get_root():
		if n > 0:
			it.set_text(0, it.get_text(0) + "  · 자손 %d명" % n)
		var sib: Array = book.people[id]["sib"]
		if not sib.is_empty():
			it.set_text(0, it.get_text(0) + "  · 형제 " + ", ".join(sib.map(func(x): return book.people[x]["n"])))
		it.collapsed = fold
	return n


func _show_ours(c: Dictionary) -> void:
	_hint.text = "%s\n★ 군주, † 고인, 흐린 이름은 이 세계에서 태어난 가상의 후손입니다." % c["desc"]
	var at: Array = [_tree.get_root()]
	for r in c["rows"]:
		at.resize(r[1] + 1)
		var it: TreeItem = _tree.create_item(at[r[1]])
		it.set_text(0, r[0])
		it.set_custom_color(0, r[2])
		it.set_metadata(0, r[3])
		at.append(it)


func _find(q: String) -> void:
	q = q.strip_edges()
	if q == "":
		_pick_bon(_bons.get_selected_items()[0])
		return
	_clear()
	var hits: Array = book.find(q, FIND_MAX)
	_hint.text = "찾은 사람이 없습니다." if hits.is_empty() else "%d명%s. 누르면 족보에서 그 사람의 자리로 갑니다." % [hits.size(), "까지만 보입니다" if hits.size() == FIND_MAX else ""]
	for id in hits:
		var clan: String = book.clan_name(id)
		_add(id, _tree.get_root(), "  · " + (clan if clan != "" else "성씨 기록 없음"))


func _press(it: TreeItem) -> void:
	if it == null or it.get_metadata(0) == null or it.get_metadata(0) == "":
		return
	var id: String = it.get_metadata(0)
	if _search.text.strip_edges() != "":
		_search.text = ""             # 글자를 코드로 바꾸면 text_changed가 나지 않는다
		go(id)
	else:
		opened.emit(id)
