extends RefCounted
## 역사 배경 창: 사건이 실제로는 어떻게 일어났는지 앞선 사정, 벌어진 일, 그 뒤, 엇갈리는 기록을 보여 준다.
## 글은 data/<시대>/backgrounds.json, 규칙은 docs/backgrounds.md. 사건 창 위에 겹쳐 뜨고, 닫으면 사건 창으로 돌아간다.

const BUTTON := "역사 배경"
const SECTIONS := [["before", "앞선 사정"], ["event", "벌어진 일"], ["after", "그 뒤"], ["debate", "기록과 해석"]]
const HEAD := "[color=#e8b64a]%s[/color]\n"


## host는 main.gd (백과의 인물 글을 빌려 쓴다), parent는 이 창을 띄운 창, id는 배경 글 id.
## outcome은 이 판의 결말 ("history", "alt", "none", "repelled" 등). 아직 모르면 "".
static func open(host: Node, parent: Node, id: String, outcome: String = "") -> AcceptDialog:
	var d = AcceptDialog.new()
	d.title = "역사 배경 · 실제로 있었던 일"
	d.ok_button_text = "닫기"
	var body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.selection_enabled = true
	body.custom_minimum_size = Vector2(760, 500)
	body.add_theme_constant_override("line_separation", 5)
	body.text = page(host, id, outcome)
	d.add_child(body)
	# 사람을 누르면 같은 창에서 백과 글로, "돌아가기"를 누르면 보던 배경 글로 바뀐다
	var now = [id]
	body.meta_clicked.connect(func(meta):
		var a: PackedStringArray = str(meta).split(":", true, 1)
		match a[0]:
			"see":
				# 다른 사건의 글로 가면 이 판의 결말은 알 수 없다. 처음 글로 돌아오면 다시 보인다
				now[0] = a[1]
				body.text = page(host, a[1], outcome if a[1] == id else "")
			"back":
				body.text = page(host, now[0], outcome if now[0] == id else "")
			"who":
				body.text = _person(host, _of_era(a[1]))
			"kin":
				body.text = _person(host, a[1])
		body.scroll_to_line(0))
	parent.add_child(d)
	d.visibility_changed.connect(func():
		if not d.visible:
			d.queue_free())
	Sfx.play("page")
	d.popup_centered()
	return d


## 배경 글 하나를 BBCode로 만든다.
static func page(host: Node, id: String, outcome: String) -> String:
	var b: Dictionary = GameData.backgrounds[id]
	var t := "[font_size=24][color=#f6e7c4]%s[/color][/font_size]\n" % b["title"]
	t += _notice(b, outcome)
	for s in SECTIONS:
		if b.has(s[0]):
			t += "\n" + HEAD % s[1] + "\n\n".join(b[s[0]]) + "\n"
	if b.has("game"):
		t += "\n" + HEAD % "게임에서 다르게 한 점" + b["game"] + "\n"
	var who: Array = b.get("people", []).map(func(pid): return _name(pid))
	if not who.is_empty():
		t += "\n" + HEAD % "이 일에 나오는 사람" + "  ".join(who) + "\n"
	var see: Array = b.get("see", []).map(func(o): return "[url=see:%s][color=#9fc5d8]%s[/color][/url]" % [o, GameData.backgrounds[o]["title"]])
	if not see.is_empty():
		t += "\n" + HEAD % "이어지는 이야기" + "\n".join(see) + "\n"
	t += "\n" + HEAD % "사료" + host._enc_sources(b["sources"])
	return t


## 이 판이 실제 역사와 같은지 다른지 글머리에 알린다.
static func _notice(b: Dictionary, outcome: String) -> String:
	if outcome == "":
		return "[color=#b9aa92]실제 역사의 기록입니다. 게임 속 전개와 다를 수 있습니다.[/color]\n"
	if outcome in b.get("real", []):
		return "[color=#9fc59a]이 판에서도 실제 역사와 같은 결말이 났습니다.[/color]\n"
	return "[color=#f0a48f]이 판의 역사는 실제와 다르게 흘렀습니다. 아래는 실제 역사의 기록입니다.[/color]\n"


## 지금 시대의 인물 id를 족보 id로. 족보에 없으면 "".
static func _of_era(pid: String) -> String:
	return GameData.genealogy().place(GameData.era_id, pid)


static func _name(pid: String) -> String:
	var nm: String = GameData.pack_def(GameData.era_id, "people", pid).get("name", "")
	if _of_era(pid) == "":
		return nm
	return "[url=who:%s][color=#e8c987]%s[/color][/url]" % [pid, nm]


## 백과의 인물 글. 이 창에서는 족보 창으로 넘어가지 않으므로 그 단추는 뺀다.
static func _person(host: Node, id: String) -> String:
	var key: String = host._met_of(id)
	var t: String = host._enc_stranger(id) if key == "" else host._enc_person(Game.met[key])
	var tree := RegEx.create_from_string("\\s*\\[url=tree:.*?\\[/url\\]")
	return "[url=back:][color=#9fc5d8]◀ 역사 배경으로 돌아가기[/color][/url]\n\n" + tree.sub(t, "", true)
