class_name I18n
extends Translation
## 다국어. 게임 안의 글은 늘 한국어로 만들고 저장하며, 화면에 나오기 직전에 여기서 고른 언어로 바꾼다.
## Label·Button·RichTextLabel·창 제목·풍선말은 고도가 스스로 이 번역기를 부른다. draw_string과 append_text로 그리는 글만 I18n.t()로 감싼다.
## 번역은 data/i18n/*.json에 있고, 없는 글은 한국어로 남는다. 쓰는 법은 docs/i18n.md.

const DIR := "res://data/i18n"
const LANGS := [["ko", "한국어"], ["en", "English"], ["ja", "日本語"], ["zh", "简体中文"]]
const MAX_DEPTH := 7
const TRIES := 24                     # 글 하나에 맞춰 보는 틀의 수
## 이어 붙인 글을 나누는 자리 (앞의 것부터 나눠 본다)
const SEPS := ["\n", "  ", " · ", " → ", "  對  ", " | ", ": ", ", ", " / ", "·", "/", " – ", "–"]
const SEP_CJK := {", ": "、", ": ": "："}
const JOSA_RE := {
	"을\\(를\\)": "(?:을|를|을\\(를\\))", "은\\(는\\)": "(?:은|는|은\\(는\\))", "이\\(가\\)": "(?:이|가|이\\(가\\))", "과\\(와\\)": "(?:과|와|과\\(와\\))",
	"\\(으\\)로": "(?:으로|로|\\(으\\)로)", "\\(이\\)": "(?:이|\\(이\\))?",   # 조사를 고르기 전의 글도 알아본다
}
const MARK_RE := "을\\(를\\)|은\\(는\\)|이\\(가\\)|과\\(와\\)|\\(으\\)로|\\(이\\)"

static var lang := "ko"
static var it: I18n = null
static var game: Node = null         # Game (Lang이 넣는다. 여기서 바로 부르면 시험 스크립트가 이 파일을 읽지 못한다)
static var corp: RefCounted = null:         # 지금 하는 현대·미래 판
	set(v):
		if v != corp and it != null:
			it.cache.clear()                # 업종 이름이 나라·사람 이름과 겹쳐 판에 따라 번역이 다르다
		corp = v

var exact := {}                       # 한국어 → 번역
var names := {}                       # 나라·도시 이름 → 번역 (끼워 넣는 말에서는 이것이 먼저)
var people := {}                      # 인물 이름 → 번역
var trades := {}                      # 업종 이름 → 번역 (현대·미래에서는 이것이 먼저: "조선"은 나라가 아니라 배 만드는 일)
var syllables := {}                   # 한글 한 글자 → 이름에 가장 많이 쓰인 한자
var surnames := {}                    # 성 → 번역 (en은 로마자, 나머지는 한자)
var tpls: Array = []                  # [무게, 원문, 번역, 줄바꿈 수, RegEx(처음 쓸 때 만든다), 자리 순서]
var index := {}                       # 두 글자 조각 → 틀 번호들
var cache := {}
var _tags: RegEx
var _paren: RegEx
var _sentence: RegEx


# ───────────── 바깥에서 쓰는 것 ─────────────

## 글을 고른 언어로. 고도가 스스로 번역하지 않는 곳(직접 그리는 글, 폭 재기)에서 쓴다.
static func t(text: String) -> String:
	return text if it == null else it.translate(text)


## 다른 말과 겹치는 짧은 말(본관 "정주", 성 "정(鄭)")을 무엇인지 밝혀 옮긴다. 번역은 "본관 정주"처럼 앞에 이름표를 붙여 적어 둔다.
static func tagged(tag: String, text: String) -> String:
	return text if it == null else it.exact.get(tag + " " + text, it.translate(text))


## 고른 언어로 본 이름에 찾는 말이 들어 있는가 (사람 찾기 칸에서 쓴다)
static func known(name: String, q: String) -> bool:
	if it == null or q == "":
		return false
	return it._word(name, false).to_lower().contains(q.to_lower())


## 미리 적어 두는 이름(성 없이)을 고른 언어의 글자로. 이름 칸에 그대로 보이므로 저장되는 이름도 이것이 된다.
static func given(name: String) -> String:
	return name if it == null else it.person("", name)


static func set_lang(id: String) -> void:
	if not LANGS.any(func(l): return l[0] == id):
		id = "ko"
	if it != null:
		TranslationServer.remove_translation(it)
		it = null
	lang = id
	if id != "ko":
		it = I18n.new()
		it.locale = id
		it._load(id)
		TranslationServer.add_translation(it)
	TranslationServer.set_locale(id)
	UITheme.apply_lang(id)


static func testing() -> bool:
	return DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("--script") or OS.get_cmdline_args().has("-s")


## 처음 켰을 때의 언어: 컴퓨터의 언어를 따른다. 시험(--script)과 화면 없는 실행은 늘 한국어.
static func system_lang() -> String:
	if testing():
		return "ko"
	var l := OS.get_locale_language()
	return l if LANGS.any(func(x): return x[0] == l) else "en"


static func has_hangul(s: String) -> bool:
	return hangul(s, 1) > 0


## 한글이 몇 자 있는가 (stop자를 넘기면 그만 센다)
static func hangul(s: String, stop: int = 1 << 30) -> int:
	var n := 0
	for i in s.length():
		var u := s.unicode_at(i)
		if u >= 0xAC00 and u <= 0xD7A3:
			n += 1
			if n >= stop:
				break
	return n


func _get_message(src: StringName, _context: StringName) -> StringName:
	var s := String(src)
	var r := translate(s)
	return &"" if r == s else StringName(r)


# ───────────── 읽기 ─────────────

func _load(id: String) -> void:
	_tags = RegEx.create_from_string("\\[/?(?:b|i|u|s|color|url|font|font_size|center|right|left|indent|img|bgcolor|outline_size|outline_color)(?:=[^\\]]*)?\\]")
	_paren = RegEx.create_from_string("^(.*?)([\\(「『\"'‘“])([^\\(\\)「」『』\"'‘’“”]+)([\\)」』\"'’”])(.*)$")
	_sentence = RegEx.create_from_string("(?<=[.!?…])[ ]+")
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(f)))
			if d is Dictionary:
				_add_file(d, id, f)
	for p in Mods.live():
		_add_mod(p, id)
	for i in tpls.size():
		_index(i)


## 켠 꾸러미의 번역. 게임이 이미 옮긴 글은 바꾸지 않는다
func _add_mod(p: ModCheck, id: String) -> void:
	var who := {}
	for e in p.story.get("eras", {}):
		for x in p.story["eras"][e]["people"]:
			who[x["name"]] = true
	var d: Dictionary = p.langs.get(id, {})
	for k in d:
		if who.has(k):
			people[k] = d[k]
		add(k, d[k])


func _add_file(d: Dictionary, id: String, file: String) -> void:
	var col: int = d.get("_langs", ["en", "ja", "zh"]).find(id)
	if col < 0:
		return
	for k in d:
		if k.begins_with("_") or not d[k] is Array or col >= d[k].size() or str(d[k][col]) == "":
			continue
		var v: String = d[k][col]
		match file:
			"places.json": names[k] = v
			"people.json", "people_foreign.json": people[k] = v
			"industries.json": trades[k] = v
			"syllables.json": syllables[k] = v
			"surnames.json": surnames[k] = v
			_: add(k, v)


## 번역 하나를 넣는다. %s·{city}·조사 표시가 있으면 틀이 된다.
func add(k: String, v: String) -> void:
	var a := _trim(k)
	var b := _trim(v)
	k = a[1]
	v = b[1]
	if not exact.has(k):
		exact[k] = v
	if "%" in k or "{" in k or "(를)" in k or "(는)" in k or "(가)" in k or "(와)" in k or "(으)" in k or "(이)" in k:
		tpls.append([0, k, v, k.count("\n"), null, []])


## 틀을 찾기 쉽게, 그 틀에 꼭 들어 있는 글자 조각 가운데 드문 것 하나로 묶어 둔다.
func _index(i: int) -> void:
	var lit: String = _spec_re().sub(tpls[i][1], "\u0001", true)
	lit = _mark_re().sub(lit, "\u0001", true)
	var best := ""
	var best_n := 1 << 30
	var weight := 0
	for part in lit.split("\u0001", false):
		weight += part.length() + hangul(part)
		for j in part.length():
			var u := part.unicode_at(j)
			if u < 0xAC00 or u > 0xD7A3:
				continue
			var g := part.substr(j, 2)
			var two := g.length() == 2 and hangul(g) == 2
			if not two:
				g = part[j]
			var n: int = index[g].size() if index.has(g) else 0
			if not two:
				n += 40
			if n < best_n:
				best_n = n
				best = g
	tpls[i][0] = weight
	if best == "":
		return
	if not index.has(best):
		index[best] = []
	index[best].append(i)


static var _spec: RegEx
static var _mark: RegEx

## 끼워 넣는 자리: %s %d %+d %.1f %% {이름} {이름:꼴}
static func _spec_re() -> RegEx:
	if _spec == null:
		_spec = RegEx.create_from_string("%[-+0-9.]*[sdf]|%%|\\{\\w+(?::\\w+)?\\}")
	return _spec


static func _mark_re() -> RegEx:
	if _mark == null:
		_mark = RegEx.create_from_string(MARK_RE)
	return _mark


static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if ch in "\\.^$|?*+()[]{}/-" else ch
	return out


func _regex(tp: Array, long: bool = false) -> RegEx:
	if long:
		return RegEx.create_from_string(_regex(tp).get_pattern().replace("(.*?)", "(.*)").replace("(.+?)", "(.+)"))
	if tp[4] != null:
		return tp[4]
	var k: String = tp[1]
	var fmt := "%s" in k or "%d" in k or _spec_re().search(k) != null and "%" in k
	var out := "(?s)^" if "\n" in k else "^"      # 여러 줄 틀은 끼워 넣는 말도 여러 줄일 수 있다
	var at := 0
	var order: Array = []
	for m in _spec_re().search_all(k):
		out += _escape(k.substr(at, m.get_start() - at))
		at = m.get_end()
		var g := m.get_string()
		if g == "%%":
			out += "%"
		elif g.begins_with("{"):
			out += "(.+?)"
			order.append(g.substr(1, g.length() - 2))
		elif g.ends_with("s"):
			out += "(.*?)"
			order.append(str(order.size()))
		else:
			out += "([-+−]?[0-9][0-9,.]*)"
			order.append(str(order.size()))
	out += _escape(k.substr(at)) + "$"
	if fmt:
		out = out.replace("%%", "%")
	for j in JOSA_RE:
		out = out.replace(j, JOSA_RE[j])
	tp[4] = RegEx.create_from_string(out)
	tp[5] = order
	return tp[4]


# ───────────── 옮기기 ─────────────

func translate(s: String) -> String:
	if cache.has(s):
		return cache[s]
	if not has_hangul(s):
		return s
	var r := _tr(s, 0, false)
	if not "\n" in s and hangul(r) * 5 >= hangul(s) * 2:
		r = s                      # 반쯤 옮긴 글은 읽을 수 없으니 한국어 그대로 둔다
	if cache.size() > 20000:
		cache.clear()
	cache[s] = r
	return r


## 앞뒤의 빈칸과 구분 기호를 떼어 [앞, 알맹이, 뒤]로.
static func _trim(s: String) -> Array:
	var a := 0
	var b := s.length()
	while a < b and s[a] in " 　\n\t·,:":
		a += 1
	while b > a and s[b - 1] in " 　\n\t·,:":
		b -= 1
	return [s.left(a), s.substr(a, b - a), s.substr(b)]


## arg는 다른 글 속에 끼워 넣은 말인가. 그때는 "금"이 돈이 아니라 나라 이름이다.
func _tr(src: String, depth: int, arg: bool) -> String:
	var cut := _trim(src)
	var s: String = cut[1]
	if not has_hangul(s):
		return src
	var key := ("\u0002" if arg else "\u0003") + s
	if cache.has(key):
		return cut[0] + cache[key] + cut[2]
	var r := _word(s, arg)
	if r == "":
		r = _sentence_like(s, depth, arg)
	if depth <= 1 or r != s:
		cache[key] = r
	return _pre(cut[0]) + r + _pre(cut[2])


func _pre(s: String) -> String:
	return SEP_CJK.get(s, s) if locale != "en" else s


## 통째로 아는 말. 없으면 "".
func _word(s: String, arg: bool) -> String:
	if corp != null and trades.has(s):
		return trades[s]
	if arg and names.has(s):
		return names[s]
	if exact.has(s) and not "%" in s:
		return exact[s]
	if names.has(s):
		return names[s]
	if people.has(s):
		return people[s]
	if s.ends_with(".") and exact.has(s.trim_suffix(".")) and not "%" in s:      # 마침표 없이 적어 둔 말
		return exact[s.trim_suffix(".")] + ("." if locale == "en" else "。")
	return _invented(s, arg)


## 지어낸 사람의 이름: 성 + 이름 한두 글자.
func _invented(s: String, arg: bool) -> String:
	var n := s.length()
	if arg and locale == "en" and n <= 2 and surnames.has(s):
		return surnames[s]           # "%s씨 가문"에 끼운 성
	if arg and n == 1 and surnames.has(s):
		return surnames[s]
	if game == null or n < 2 or n > 12:
		return ""
	if hangul(s) != n:
		for l in [2, 1]:            # 김Minho처럼 이름만 다른 글자로 지은 사람
			if surnames.has(s.left(l)) and not has_hangul(s.substr(l)) and _in_play(s):
				return surnames[s.left(l)] + (" " if locale == "en" else "") + s.substr(l).strip_edges()
		return ""
	if n > 5:
		return ""
	for l in [2, 1]:
		if n - l < 1 or n - l > 2 or not surnames.has(s.left(l)):
			continue
		var given := s.substr(l)
		var made := true
		for ch in given:
			made = made and (ch in game.GIVEN_A or ch in game.GIVEN_B or ch in game.GIVEN_F)
		if made and given.length() == 2 or _in_play(s):
			return person(s.left(l), given)
	if _in_play(s):
		return person("", s)
	return ""


## 이번 판에 그런 이름의 사람이 있는가 (플레이어가 지은 이름)
func _in_play(s: String) -> bool:
	for id in game.people:
		var g: Dictionary = game.people[id]
		if g.get("name", "") == s or g.get("spouse", "") == s:
			return true
	if corp != null:
		for id in corp.people:
			if corp.people[id]["name"] == s:
				return true
	return false


func person(sur: String, given: String) -> String:
	if locale == "en":
		var g := romanize(given)
		return (surnames.get(sur, "") + " " + g).strip_edges()
	var out: String = surnames.get(sur, "")
	for ch in given:
		out += syllables.get(ch, ch)
	return out


const RR_L := ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
const RR_V := ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
const RR_T := ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]

## 국어의 로마자 표기법. 사람 이름은 글자 사이의 소리 바뀜을 적지 않는다.
static func romanize(s: String) -> String:
	var out := ""
	for ch in s:
		var u := ch.unicode_at(0)
		if u < 0xAC00 or u > 0xD7A3:
			out += ch
			continue
		u -= 0xAC00
		out += RR_L[u / 588] + RR_V[(u % 588) / 28] + RR_T[u % 28]
	return out.left(1).to_upper() + out.substr(1)


## 틀에 맞춰 보고, 안 되면 나눠서 옮긴다. 한글이 가장 적게 남는 쪽을 고른다.
func _sentence_like(s: String, depth: int, arg: bool) -> String:
	if depth >= MAX_DEPTH:
		return s
	var best := s
	var left := hangul(s)
	var cand := {}
	var lines := s.count("\n")
	for i in s.length():
		for g in [s.substr(i, 2), s[i]]:
			if index.has(g):
				for k in index[g]:
					if tpls[k][3] <= lines and tpls[k][0] <= s.length() * 2:
						cand[k] = true
	var order: Array = cand.keys()
	order.sort_custom(func(a, b): return tpls[a][0] > tpls[b][0] if tpls[a][0] != tpls[b][0] else a < b)
	var tried := 0
	for k in order:
		var tp: Array = tpls[k]
		var m := _regex(tp).search(s)
		if m == null:
			continue
		if tp[0] < 10 and _spans(m):
			continue
		tried += 1
		var r := _fill(tp, m, depth)
		var h := hangul(r)
		if h > 0 and tp[5].size() > 1:      # "알렉세이 …이 러시아에": 앞말을 너무 짧게 끊었으면 길게도 끊어 본다
			var long := _fill(tp, _regex(tp, true).search(s), depth)
			if hangul(long) < h:
				r = long
				h = hangul(long)
		if h < left:
			best = r
			left = h
		if left == 0 or tried >= TRIES:
			break
	if left == 0:
		return best
	var sp := _split(s, depth, arg)
	return sp if hangul(sp) < left else best


## 짧은 틀이 여러 토막에 걸쳐 맞았는가: "%d년 %s"가 "551년 봄 · 사국시대"를 통째로 먹지 않게 한다.
static func _spans(m: RegExMatch) -> bool:
	for i in range(1, m.get_group_count() + 1):
		for sep in [" · ", "\n", ". ", "  "]:
			if sep in m.get_string(i):
				return true
	return false


func _fill(tp: Array, m: RegExMatch, depth: int) -> String:
	var out: String = tp[2]
	for i in tp[5].size():
		var raw := m.get_string(i + 1)
		var v := _tr(raw, depth + 1, true)
		out = out.replace("{%s}" % tp[5][i], v)
		var x := out.find("{%s*" % tp[5][i])       # {0*10}k: 만·억처럼 단위가 다른 수를 곱해 맞춘다
		if x >= 0:
			var y := out.find("}", x)
			var num := raw.replace(",", "").to_float() * out.substr(x, y - x).get_slice("*", 1).to_float()
			var unit := out.substr(y + 1)
			if num >= 1000.0 and unit.begins_with("M"):
				num /= 1000.0
				unit = "B" + unit.substr(1)
			out = out.left(x) + String.num(num, 1).trim_suffix(".0") + unit
		var p := out.find("{%s|" % tp[5][i])       # {0|city|cities}: 하나일 때와 여럿일 때
		while p >= 0:
			var e := out.find("}", p)
			if e < 0:
				break
			var f := out.substr(p, e - p).split("|")
			out = out.substr(0, p) + (f[1] if raw in ["1", "+1", "-1"] else f[f.size() - 1]) + out.substr(e + 1)
			p = out.find("{%s|" % tp[5][i])
	return out


## 문장 하나. 반쯤 옮겨지면 한국어 그대로 둔다.
func _whole(s: String, depth: int, arg: bool) -> String:
	var r := _tr(s, depth + 1, arg)
	return s if hangul(r) * 5 >= hangul(s) * 2 else r


func _split(s: String, depth: int, arg: bool) -> String:
	# 굵은 글씨 같은 태그
	var tags := _tags.search_all(s)
	if not tags.is_empty() and not "\n" in s:
		var out := ""
		var at := 0
		for m in tags:
			out += _tr(s.substr(at, m.get_start() - at), depth + 1, arg) + m.get_string()
			at = m.get_end()
		return out + _tr(s.substr(at), depth + 1, arg)
	# 문장
	if not "\n" in s:
		var cuts := _sentence.search_all(s)
		if not cuts.is_empty():
			var out := ""
			var at := 0
			for m in cuts:
				var one := _whole(s.substr(at, m.get_start() - at), depth, arg)
				out += one + ("" if locale != "en" and not has_hangul(one) else " ")
				at = m.get_end()
			return out + _whole(s.substr(at), depth, arg)
	# "민영환, 을사늑약에 항거해 자결했다." 사람과 그 끝
	var who := s.get_slice(", ", 0)
	if s.ends_with(".") and s.count(", ") == 1 and people.has(who):
		var what := _word(s.get_slice(", ", 1), false)
		if what != "":
			return people[who] + {"en": " ", "ja": "、"}.get(locale, "") + what
	for sep in SEPS:
		if sep in s:
			var parts: Array = []
			for p in s.split(sep):
				parts.append(_whole(p, depth, arg) if sep == "\n" else _tr(p, depth + 1, arg))
			return _pre(sep).join(parts)
	var q := _paren.search(s)
	if q != null and (q.get_string(1) != "" or q.get_string(5) != "" or q.get_string(3) != s):
		return _tr(q.get_string(1), depth + 1, true) + q.get_string(2) + _tr(q.get_string(3), depth + 1, true) + q.get_string(4) + _tr(q.get_string(5), depth + 1, true)
	# "하급 관리 이재면": 직위와 이름
	var gap := s.rfind(" ")
	if gap > 0:
		var role := _word(s.left(gap), false)
		var name := _word(s.substr(gap + 1), true)
		if role != "" and name != "":
			return role + " " + name
	# 낱말마다 모두 알 때만 띄어쓰기로 나눈다
	if " " in s and s.count(" ") <= 5:
		var words: Array = []
		for w in s.split(" "):
			var x := _tr(w, depth + 1, true)
			if has_hangul(x):
				return s
			words.append(x)
		return " ".join(words)
	return s
