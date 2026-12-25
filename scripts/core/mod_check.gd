class_name ModCheck
extends RefCounted
## 꾸러미(창작마당) 하나를 읽고 검사한다. 모르는 사람이 만든 자료이므로 아무것도 믿지 않는다. 규칙과 형식은 docs/mods.md.
## 잘못이 하나라도 있으면 그 꾸러미는 통째로 쓰지 않는다. 게임에 넣을 자료는 story에 빠진 칸까지 채워 담는다.

const ID := "^[a-z][a-z0-9_]{2,31}$"
const MAX_TOTAL := 200 * 1024 * 1024
const MAX_FILES := 2000
const MAX_JSON := 2 * 1024 * 1024
const MAX_PIC := 5 * 1024 * 1024
const MAX_SIDE := 2048
const MAX_SONG := 40 * 1024 * 1024
const PICS := ["webp", "png"]
const SONGS := ["ogg", "mp3"]
## 첫 자리에 둘 수 있는 파일과 폴더
const FILES := ["mod.json", "people.json", "events.json", "start.json"]
const FOLDERS := {"portraits": PICS, "events": PICS, "music": SONGS, "lang": ["json"]}
## 운영체제가 몰래 남기는 파일
const JUNK := ["thumbs.db", "desktop.ini", ".ds_store", ".gdignore"]

const STATS := ["lead", "war", "int", "pol", "cha"]
## 칸의 뜻: [갈래, 꼭 있어야 하는가, 가장 작은 값(글은 0), 가장 큰 값(글은 글자 수)]
const EFFECTS := {
	"live_on": {"person": ["person", true], "to": ["int", true, 0, 2100]},
	"kill_people": {"people": ["people", true], "why": ["text", false, 0, 80]},
	"move_people": {"people": ["people", true], "to": ["faction", true]},
	"make_ruler": {"person": ["person", true], "faction": ["faction", true], "kill_prev": ["bool", false], "why": ["text", false, 0, 80]},
	"gain": {"person": ["person", true], "merit": ["int", false, -1000, 1000], "fame": ["int", false, -1000, 1000], "infl": ["int", false, -1000, 1000],
		"gold": ["int", false, -100000, 100000], "off": ["int", false, 0, 4]},
	"gold": {"faction": ["faction", true], "add": ["int", true, -100000, 100000]},
	"loyalty": {"faction": ["faction", true], "add": ["int", true, -100, 100]},
	"city_loyalty": {"city": ["city", true], "max": ["int", true, 0, 100]},
	"grow": {"faction": ["faction", true], "cities": ["cities", false], "agri": ["int", false, 0, 500], "comm": ["int", false, 0, 500], "def": ["int", false, 0, 500]},
	"calamity": {"faction": ["faction", true], "cities": ["cities", false], "spare_capital": ["bool", false], "loyalty": ["int", false, -100, 100],
		"troops": ["num", false, 0, 1], "pop": ["num", false, 0.2, 1], "agri": ["num", false, 0.2, 1], "food": ["num", false, 0, 1], "gold": ["num", false, 0, 1],
		"woe": ["woe", false], "at": ["city", false]},
	"transfer_city": {"city": ["city", true], "from": ["faction", true], "to": ["faction", true]},
	"cede": {"cities": ["cities", true], "from": ["faction", true], "to": ["faction", true]},
	"revolt": {"cities": ["cities", true], "from": ["faction", true], "to": ["faction", true]},
	"capital": {"faction": ["faction", true], "city": ["city", true]},
	"annex": {"faction": ["faction", true], "to": ["faction", true]},
	"relation": {"a": ["faction", true], "b": ["faction", true], "set": ["int", false, -100, 100], "add": ["int", false, -200, 200]},
	"break_alliance": {"a": ["faction", true], "b": ["faction", true]},
	"break_peace": {"a": ["faction", true], "b": ["faction", true]},
	"fact": {"name": ["new_fact", true]},
	"invasion": {"id": ["own", true], "name": ["text", true, 1, 40], "attacker": ["faction", true], "target": ["faction", true], "army": ["int", true, 1000, 500000],
		"waves": ["int", true, 1, 12], "attrition": ["num", true, 0.1, 1], "train": ["int", true, 10, 100], "generals": ["people", false], "withdraw": ["bool", false], "script": ["own", false]},
}
## 사건의 조건(needs)에 쓰는 낱말 (Game._cond)
const NEEDS := {"player_is": "factions", "player_not": "factions", "alive": "factions", "alive_any": "factions", "dead": "factions", "leads": "faction",
	"border": "two_factions", "person_in": "person_faction", "person_not_in": "person_faction", "person_gone": "people", "ruler_is": "faction_person",
	"facts": "facts", "no_facts": "facts", "holds": "faction_cities", "holds_any": "faction_cities", "owner": "city_factions", "owner_not": "city_factions", "outcome": "outcomes"}
const EVENT := {"id": ["own", true], "era": ["era", false], "year": ["int", true, 0, 2100], "season": ["int", true, 0, 3], "needs": ["needs", true], "type": ["kind", false],
	"effects": ["effects", false], "chron": ["text", false, 1, 200], "script": ["own", false], "requires_facts": ["facts", false], "blocked_by_facts": ["facts", false],
	"lost": ["text", false, 1, 200], "replaces": ["events", false]}
const SCRIPT := {"id": ["own", true], "era": ["era", false], "title": ["marked", true, 1, 60], "lines": ["lines", true], "art": ["art", false], "sources": ["texts", false], "when": ["when", false]}
const PERSON := {"id": ["word", true], "era": ["era", false], "name": ["text", true, 1, 20], "gender": ["gender", true], "clan": ["clan", false], "father": ["person", false],
	"faction": ["faction", true], "home": ["city", true], "stats": ["stats", true], "appear": ["int", true, 1, 2100], "death": ["int", true, 1, 2200],
	"royal": ["bool", false], "bio": ["text", false, 0, 400], "sources": ["texts", false]}
const CLAN := {"id": ["own", true], "era": ["era", false], "name": ["text", true, 1, 20], "surname": ["text", true, 1, 4], "desc": ["text", false, 0, 120], "sources": ["texts", false]}
const FACTION := {"id": ["word", true], "name": ["text", true, 1, 12], "desc": ["text", false, 0, 120], "color": ["color", true], "capital": ["city", true],
	"gold": ["int", true, 0, 100000], "food": ["int", true, 0, 1000000], "aggression": ["num", false, 0, 1]}
const START := {"era": ["era", false], "name": ["text", true, 1, 40], "desc": ["text", true, 1, 300], "owners": ["owners", false], "factions": ["dicts", false],
	"relations": ["dicts", false], "vassals": ["dicts", false], "rulers": ["faction_person", false]}
const RELATION := {"a": ["faction", true], "b": ["faction", true], "value": ["int", true, -100, 100], "allied": ["bool", false]}
const VASSAL := {"vassal": ["faction", true], "to": ["faction", true]}
const INFO := {"id": ["word", true], "name": ["text", true, 1, 40], "author": ["text", true, 1, 40], "version": ["text", true, 1, 12], "desc": ["text", false, 0, 300],
	"eras": ["texts", false], "game": ["text", false, 0, 20]}
## 자연재해로 이어지는 calamity (docs/woes.md)
const WOE := {"k": ["woe_kind", true], "hurt": ["bool", false]}
const WOES := ["drought", "flood", "typhoon", "locust", "plague", "quake", "ash"]
## 글에 쓸 수 있는 자리표시 (Game.fill_text). took은 원정이 끝난 글에만
const MARK := {"year": "", "player": "", "f": "faction", "ruler": "faction", "city": "city", "owner": "city", "took": ""}

static var _books: Dictionary = {}   # 시대 id → 시대 팩에 있는 것들 (book)

var dir := ""
var id := ""
var info: Dictionary = {}
var errors: Array = []               # 켤 수 없는 까닭
var warns: Array = []                # 켤 수는 있지만 알아 둘 것
var story: Dictionary = {}           # {start, eras: {시대: {people, clans, events, scripts}}}. 이야기가 없으면 {}
var pics: Dictionary = {}            # "portraits/js04" → 파일
var songs: Dictionary = {}           # 파일 이름 → 파일
var langs: Dictionary = {}           # 언어 → {원문: 번역}
var cover := ""
var size := 0
var at := ""                         # 지금 보는 자리 (알림에 붙인다)
var _era := ""
var _own: Dictionary = {}            # 시대 → {people, clans, factions}
var _facts: Dictionary = {}          # 이 꾸러미가 만드는 사실
var _id_re := RegEx.create_from_string("^[a-z][a-z0-9_]{2,63}$")
var _word_re := RegEx.create_from_string("^[A-Za-z0-9_]{1,64}$")
var _mark_re := RegEx.create_from_string("\\{([^{}]*)\\}")


static func run(path: String) -> ModCheck:
	var c := ModCheck.new()
	c.dir = path
	c.id = path.get_file()
	c._run()
	return c


func ok() -> bool:
	return errors.is_empty()


## 게임에 넣고 저장에도 남기는 것 (GameData.mods의 한 칸). JSON으로 저장했다 읽어도 같다.
func snapshot() -> Dictionary:
	return {"id": id, "name": info["name"], "version": info["version"], "author": info["author"], "start": story.get("start", {}), "eras": story.get("eras", {})}.duplicate(true)


func has_story() -> bool:
	return not story.is_empty()


func _bad(what: String) -> void:
	if errors.size() < 30:       # 같은 잘못이 수백 줄이면 읽을 수 없다
		errors.append("%s: %s" % [at, what] if at != "" else what)


func _run() -> void:
	at = ""
	if not _files():
		return
	at = "mod.json"
	if not FileAccess.file_exists(dir.path_join("mod.json")):
		at = ""
		_bad("mod.json이 없습니다")
		return
	var d = _json("mod.json")
	if d == null:
		return
	if not _fields(d, INFO):
		return
	if RegEx.create_from_string(ID).search(d["id"]) == null:
		_bad("id는 영문 소문자로 시작하고 소문자, 숫자, 밑줄로 3자에서 32자까지 적습니다")
		return
	id = d["id"]
	info = {"id": id, "name": d["name"], "author": d["author"], "version": d["version"], "desc": d.get("desc", ""), "eras": d.get("eras", [])}
	for e in info["eras"]:
		if not _eras().has(e):
			_bad("없는 시대입니다: %s" % e)
	if not ok():
		return
	_lang()
	_story()


# ───────────── 파일 ─────────────
## 폴더에 든 파일이 모두 아는 것인지 보고, 그림과 곡의 자리를 적어 둔다.
func _files() -> bool:
	var da := DirAccess.open(dir)
	if da == null:
		_bad("폴더를 열 수 없습니다")
		return false
	da.include_hidden = true
	var n := 0
	for f in da.get_files():
		if f.to_lower() in JUNK or f.to_lower().begins_with("readme"):
			continue
		n += 1
		at = f
		if da.is_link(f):
			_bad("다른 곳을 가리키는 링크는 쓸 수 없습니다")
		elif f in FILES:
			_weigh(f, MAX_JSON)
		elif f.get_basename() == "cover" and f.get_extension() in PICS:
			if _picture(f):
				cover = dir.path_join(f)
		else:
			_bad("쓸 수 없는 파일입니다")
	for sub in da.get_directories():
		at = sub + "/"
		if da.is_link(sub):
			_bad("다른 곳을 가리키는 링크는 쓸 수 없습니다")
			continue
		if not FOLDERS.has(sub):
			_bad("쓸 수 없는 폴더입니다")
			continue
		var sd := DirAccess.open(dir.path_join(sub))
		if sd == null:
			_bad("폴더를 열 수 없습니다")
			continue
		sd.include_hidden = true
		if not sd.get_directories().is_empty():
			_bad("폴더 안에 폴더를 둘 수 없습니다")
		for f in sd.get_files():
			if f.to_lower() in JUNK:
				continue
			n += 1
			if n > MAX_FILES:
				break
			var rel := sub + "/" + f
			at = rel
			var ext := f.get_extension().to_lower()
			if sd.is_link(f):
				_bad("다른 곳을 가리키는 링크는 쓸 수 없습니다")
			elif not ext in FOLDERS[sub]:
				_bad("쓸 수 없는 파일입니다")
			elif sub == "music":
				if _weigh(rel, MAX_SONG) and _starts(rel, ["OggS"] if ext == "ogg" else ["ID3", "\u00ff"]):
					songs[f] = dir.path_join(rel)
			elif sub == "lang":
				_weigh(rel, MAX_JSON)
			elif _picture(rel):
				pics[sub + "/" + f.get_basename()] = dir.path_join(rel)
	at = ""
	if n > MAX_FILES:
		_bad("파일이 너무 많습니다 (%d개까지)" % MAX_FILES)
	if size > MAX_TOTAL:
		_bad("꾸러미가 너무 큽니다 (%dMB까지)" % (MAX_TOTAL / 1024 / 1024))
	return ok()


func _weigh(rel: String, most: int) -> bool:
	var f := FileAccess.open(dir.path_join(rel), FileAccess.READ)
	if f == null:
		_bad("파일을 열 수 없습니다")
		return false
	size += f.get_length()
	if f.get_length() > most:
		_bad("파일이 너무 큽니다 (%dMB까지)" % (most / 1024 / 1024))
		return false
	return true


## 파일의 첫머리가 이름에 적힌 갈래와 맞는가
func _starts(rel: String, heads: Array) -> bool:
	var b := FileAccess.open(dir.path_join(rel), FileAccess.READ).get_buffer(4)
	for h in heads:
		if (h == "\u00ff" and b.size() > 1 and b[0] == 0xFF and (b[1] & 0xE0) == 0xE0) or (h != "\u00ff" and b.slice(0, h.length()) == h.to_ascii_buffer()):
			return true
	_bad("이름과 속이 다른 파일입니다")
	return false


## 그림을 펴 보기 전에 첫머리에서 갈래와 크기를 읽는다. 아주 큰 그림을 작은 파일로 눌러 담은 것을 막는다.
func _picture(rel: String) -> bool:
	if not _weigh(rel, MAX_PIC):
		return false
	var s := pic_size(FileAccess.open(dir.path_join(rel), FileAccess.READ).get_buffer(32), rel.get_extension().to_lower())
	if s == Vector2i.ZERO:
		_bad("그림을 읽을 수 없습니다")
		return false
	if maxi(s.x, s.y) > MAX_SIDE:
		_bad("그림이 너무 큽니다 (한 변 %d픽셀까지)" % MAX_SIDE)
		return false
	return true


static func pic_size(b: PackedByteArray, ext: String) -> Vector2i:
	if b.size() < 30:
		return Vector2i.ZERO
	if ext == "png":
		if b.slice(0, 8) != PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]):
			return Vector2i.ZERO
		if b[16] > 0 or b[17] > 0 or b[20] > 0 or b[21] > 0:
			return Vector2i(1 << 16, 1 << 16)
		return Vector2i(b[18] << 8 | b[19], b[22] << 8 | b[23])
	if b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WEBP":
		return Vector2i.ZERO
	match b.slice(12, 16).get_string_from_ascii():
		"VP8 ":
			return Vector2i((b[27] << 8 | b[26]) & 0x3FFF, (b[29] << 8 | b[28]) & 0x3FFF)
		"VP8L":
			var v := b.decode_u32(21)
			return Vector2i((v & 0x3FFF) + 1, (v >> 14 & 0x3FFF) + 1)
		"VP8X":
			return Vector2i((b[26] << 16 | b[25] << 8 | b[24]) + 1, (b[29] << 16 | b[28] << 8 | b[27]) + 1)
	return Vector2i.ZERO


## 꾸러미의 JSON. 읽지 못하면 줄 번호를 알리고 null
func _json(rel: String) -> Variant:
	var j := JSON.new()
	var text := FileAccess.get_file_as_string(dir.path_join(rel)).trim_prefix("\uFEFF")   # 메모장이 붙이는 표시
	if j.parse(text) != OK:
		_bad("%d번째 줄에서 JSON을 읽지 못했습니다 (%s)" % [j.get_error_line() + 1, j.get_error_message()])
		return null
	if not j.data is Dictionary:
		_bad("가장 바깥은 { }여야 합니다")
		return null
	return j.data


func _lang() -> void:
	if not DirAccess.dir_exists_absolute(dir.path_join("lang")):
		return
	for f in DirAccess.get_files_at(dir.path_join("lang")):
		if f.to_lower() in JUNK:
			continue
		at = "lang/" + f
		var l := f.get_basename()
		if not l in ["en", "ja", "zh"]:
			_bad("번역은 en, ja, zh만 읽습니다")
			continue
		var d = _json("lang/" + f)
		if d == null:
			continue
		for k in d:
			if not k.begins_with("_") and _text(k, 1, 600, ANY) and _text(d[k], 0, 1200, ANY):
				if not langs.has(l):
					langs[l] = {}
				langs[l][k] = d[k]


# ───────────── 이야기 ─────────────
func _story() -> void:
	at = ""
	var ppl: Dictionary = {}
	var evs: Dictionary = {}
	var st: Dictionary = {}
	for f in ["people.json", "events.json", "start.json"]:
		if FileAccess.file_exists(dir.path_join(f)):
			at = f
			var d = _json(f)
			if d == null:
				return
			match f:
				"people.json": ppl = d
				"events.json": evs = d
				_: st = d
	if ppl.is_empty() and evs.is_empty() and st.is_empty():
		for k in pics:
			if k.begins_with("portraits/") and info["eras"].is_empty():
				at = "mod.json"
				warns.append("%s: %s" % [at, "초상화가 어느 시대의 것인지 eras에 적으면 번호가 같은 다른 시대 사람과 섞이지 않습니다"])
				break
		return
	at = "mod.json"
	if info["eras"].is_empty():
		_bad("이야기 꾸러미는 eras에 시대를 적어야 합니다")
		return
	for e in info["eras"]:
		if _eras()[e].get("kind", "") == "corp":
			_bad("현대와 미래에는 아직 이야기를 더할 수 없습니다")
			return
		_own[e] = {"people": {}, "clans": {}, "factions": {}}
	var out := {"start": {}, "eras": {}}
	for e in info["eras"]:
		out["eras"][e] = {"people": [], "clans": [], "events": [], "scripts": []}
	at = "people.json"
	_only(ppl, ["people", "clans"])
	at = "events.json"
	_only(evs, ["events", "scripts"])
	at = "start.json"
	if not st.is_empty():
		_start_first(st)
	# 서로 가리킬 수 있으므로 번호부터 모은다
	for x in _each(ppl, "people.json", "clans", CLAN):
		var c: Dictionary = {"desc": "", "sources": []}.merged(x, true)
		out["eras"][_era]["clans"].append(c)
	for x in _list(ppl, "people.json", "people"):
		_era = _era_of(x)
		if x.get("id") is String:
			_own[_era]["people"][x["id"]] = {}
	for x in _list(evs, "events.json", "events"):
		for ef in (x["effects"] if x.get("effects") is Array else []):
			if ef is Dictionary and ef.get("type", "") is String and ef.get("type", "") == "fact" and ef.get("name") is String:
				_facts[ef["name"]] = true
	_people(ppl, out)
	if not st.is_empty():
		out["start"] = _start(st)
	_events(evs, out)
	if ok():
		story = out


## 목록 하나를 차례로 검사해 멀쩡한 것만 돌려주며, 번호를 _own에 적는다.
func _each(d: Dictionary, file: String, key: String, spec: Dictionary) -> Array:
	var out: Array = []
	for x in _list(d, file, key):
		_era = _era_of(x)
		at = "%s %s" % [file, x.get("id", "?")]
		if not _fields(x, spec):
			continue
		if _own[_era][key].has(x["id"]):
			_bad("같은 번호가 두 번 나옵니다")
			continue
		_own[_era][key][x["id"]] = x
		out.append(x)
	return out


func _list(d: Dictionary, file: String, key: String) -> Array:
	at = file
	var v = d.get(key, [])
	if not v is Array:
		_bad("%s은(는) 목록 [ ]이어야 합니다" % key)
		return []
	if v.size() > 1000:
		_bad("%s이(가) 너무 많습니다 (1000개까지)" % key)
		return []
	return v.filter(func(x):
		if not x is Dictionary:
			_bad("%s의 한 칸이 { }가 아닙니다" % key)
			return false
		for k in x.keys():
			if str(k).begins_with("_"):     # 설명을 적는 칸
				x.erase(k)
		return true)


func _only(d: Dictionary, keys: Array) -> void:
	for k in d:
		if not k in keys and not k.begins_with("_"):
			_bad("모르는 칸입니다: %s" % k)


## 이 칸의 시대. 적지 않았으면 mod.json의 첫 시대
func _era_of(x: Dictionary) -> String:
	var e = x.get("era", info["eras"][0])
	return e if e is String and e in info["eras"] else info["eras"][0]


func _people(d: Dictionary, out: Dictionary) -> void:
	var seen := {}
	for x in _list(d, "people.json", "people"):
		_era = _era_of(x)
		at = "people.json %s" % str(x.get("id", "?"))
		var b := book(_era)
		var base: Dictionary = b["people"].get(x.get("id", ""), {})
		var p: Dictionary = x
		if not base.is_empty():
			# 있던 인물을 고친다: 적은 칸만 바뀌고 나머지는 그대로
			if not _fields(x, PERSON, true):
				continue
			p = base.duplicate(true)
			p.erase("tier")
			for k in x:
				if k != "era":
					p[k] = x[k]
		else:
			if not _fields(x, PERSON):
				continue
			if not _mine(x["id"]):
				continue
			p = {"clan": null, "father": null, "ruler": false, "royal": false, "unnamed": false, "historical_violent_death": null, "portrait": null,
				"sources": [], "bio": "", "approx_years": false}.merged(x, true)
			p["new"] = true
		if seen.has(_era + p["id"]):
			_bad("같은 번호가 두 번 나옵니다")
			continue
		seen[_era + p["id"]] = true
		p.erase("era")
		if int(p["appear"]) >= int(p["death"]):
			_bad("death는 appear보다 뒤여야 합니다")
			continue
		if int(p["appear"]) > int(b["end"]) or int(p["death"]) <= int(b["start"]):
			_bad("%s에 살지 않는 사람입니다 (%d년부터 %d년까지)" % [_eras()[_era]["name"], int(b["start"]), int(b["end"])])
			continue
		_own[_era]["people"][p["id"]] = p
		out["eras"][_era]["people"].append(p)


func _events(d: Dictionary, out: Dictionary) -> void:
	var scripts := {}
	var texts: Array = []
	for x in _list(d, "events.json", "scripts"):
		_era = _era_of(x)
		at = "events.json %s" % str(x.get("id", "?"))
		if _fields(x, SCRIPT):
			for i in x["lines"].size():
				if x["lines"][i].has("when") and x["lines"][i]["when"].is_empty():
					x["lines"][i].erase("when")
			scripts[_era + x["id"]] = true
			x.erase("era")
			texts.append([_era, x])
	var seen := {}
	var used := {}
	for x in _list(d, "events.json", "events"):
		_era = _era_of(x)
		at = "events.json %s" % str(x.get("id", "?"))
		if not _fields(x, EVENT):
			continue
		if seen.has(x["id"]):
			_bad("같은 번호가 두 번 나옵니다")
			continue
		seen[x["id"]] = true
		var b := book(_era)
		if int(x["year"]) < int(b["start"]) or int(x["year"]) > int(b["end"]) or (int(x["year"]) == int(b["start"]) and int(x["season"]) == 0):
			_bad("%s 안의 때가 아닙니다 (%d년 여름부터 %d년까지)" % [_eras()[_era]["name"], int(b["start"]), int(b["end"])])
		x["type"] = "effects" if x.has("effects") else "story"
		if x["type"] == "effects" and not x.has("chron"):
			_bad("효과가 있는 사건은 연표에 남길 chron을 적어야 합니다")
		if x["type"] == "story" and not x.has("script"):
			_bad("effects나 script가 있어야 합니다")
		for s in ([x["script"]] if x.has("script") else []):
			used[_era + s] = true
			if not scripts.has(_era + s):
				_bad("scripts에 없는 글입니다: %s" % s)
		for ef in x.get("effects", []):
			if ef["type"] == "invasion":
				ef["script"] = ef.get("script", ef["id"])
				ef["generals"] = ef.get("generals", [])
				for suf in ["_start", "_end", "_none"]:
					used[_era + ef["script"] + suf] = true
		x.erase("era")
		out["eras"][_era]["events"].append(x)
	for t in texts:
		at = "events.json %s" % t[1]["id"]
		if not used.has(t[0] + t[1]["id"]):
			warns.append("%s: %s" % [at, "이 글을 부르는 사건이 없습니다"])
		out["eras"][t[0]]["scripts"].append(t[1])


# ───────────── 시작 판도 ─────────────
## 새 세력의 번호는 인물보다 먼저 알아야 한다
func _start_first(d: Dictionary) -> void:
	_era = _era_of(d)
	for f in (d["factions"] if d.get("factions") is Array else []):
		if f is Dictionary and f.get("id") is String:
			_own[_era]["factions"][f["id"]] = f


func _start(d: Dictionary) -> Dictionary:
	at = "start.json"
	_era = _era_of(d)
	for k in d.keys():
		if k.begins_with("_"):
			d.erase(k)
	if not _fields(d, START):
		return {}
	var b := book(_era)
	var out := {"era": _era, "name": d["name"], "desc": d["desc"], "owners": d.get("owners", {}), "factions": [], "relations": [], "vassals": [], "rulers": d.get("rulers", {})}
	for f in d.get("factions", []):
		at = "start.json %s" % str(f.get("id", "?"))
		var old: bool = b["factions"].has(f.get("id", ""))
		if not _fields(f, FACTION, old) or (not old and not _mine(f["id"])):
			continue
		out["factions"].append(f if old else {"aggression": 0.3, "playable": false, "external": true, "difficulty": "보통", "desc": "", "spawn_only": false, "playable_eras": []}.merged(f, true))
	for pair in [["relations", RELATION], ["vassals", VASSAL]]:
		for r in d.get(pair[0], []):
			at = "start.json " + pair[0]
			if _fields(r, pair[1]):
				out[pair[0]].append({"allied": false}.merged(r, true) if pair[0] == "relations" else r)
	at = "start.json"
	if not ok():
		return {}
	# 성을 모두 잃는 나라, 도읍이 없는 새 세력이 없어야 한다
	var own: Dictionary = b["owners"].duplicate()
	own.merge(out["owners"], true)
	for f in b["owners"].values():
		if not f in own.values():
			_bad("성을 모두 잃는 나라가 있습니다: %s" % b["factions"][f]["name"])
			return {}
	for f in out["factions"]:
		if not b["factions"].has(f["id"]) and own.get(f["capital"], "") != f["id"]:
			_bad("새 세력 %s이(가) 도읍을 갖고 있지 않습니다" % f["name"])
		if not b["factions"].has(f["id"]) and not out["rulers"].has(f["id"]):
			_bad("새 세력 %s의 군주를 rulers에 적어야 합니다" % f["name"])
	for f in out["rulers"]:
		var p := _person_def(out["rulers"][f])
		if p.get("faction", "") != f or int(p.get("appear", 9999)) > int(b["start"]) or int(p.get("death", 0)) <= int(b["start"]):
			_bad("%s은(는) 시작할 때 그 나라에 있는 사람이 아닙니다" % p.get("name", out["rulers"][f]))
	for v in out["vassals"]:
		if v["vassal"] == v["to"]:
			_bad("스스로의 속국이 될 수 없습니다")
	return out


func _person_def(pid: String) -> Dictionary:
	var p: Dictionary = _own[_era]["people"].get(pid, {})
	return p if not p.is_empty() else book(_era)["people"].get(pid, {})


# ───────────── 칸 하나하나 ─────────────
## 모든 칸이 규격에 맞는가. part면 빠진 칸은 묻지 않는다.
func _fields(d: Variant, spec: Dictionary, part: bool = false) -> bool:
	if not d is Dictionary:
		_bad("{ }여야 합니다")
		return false
	var n := errors.size()
	for k in d:
		if str(k).begins_with("_"):
			continue
		if not spec.has(k):
			_bad("모르는 칸입니다: %s" % k)
	for k in spec:
		if not d.has(k) or (d[k] == null and k in ["clan", "father"]):
			if spec[k][1] and not part:
				_bad("%s이(가) 빠졌습니다" % k)
			continue
		var was := at
		at = was + " " + k if was != "" else k
		_value(d[k], spec[k])
		at = was
	return errors.size() == n


func _value(v: Variant, spec: Array) -> void:
	match spec[0]:
		"text": _text(v, spec[2], spec[3])
		"marked": _text(v, spec[2], spec[3], SOME)
		"int", "num":
			if not (v is float or v is int) or (spec[0] == "int" and float(v) != floorf(float(v))):
				_bad("수를 적어야 합니다")
			elif float(v) < spec[2] or float(v) > spec[3]:
				_bad("%s에서 %s까지 적을 수 있습니다" % [str(spec[2]), str(spec[3])])
		"bool":
			if not v is bool:
				_bad("true나 false를 적어야 합니다")
		"texts":
			if _array(v, 50):
				for x in v:
					_text(x, 1, 120)
		"word": _word(v)
		"own":
			if _word(v):
				_mine(v)
		"era":
			if not v in info["eras"]:
				_bad("mod.json의 eras에 없는 시대입니다: %s" % str(v))
		"gender":
			if not v in ["m", "f"]:
				_bad("m이나 f를 적습니다")
		"kind":
			if not v in ["effects", "story"]:
				_bad("effects나 story를 적습니다")
		"woe": _fields(v, WOE)
		"woe_kind":
			if not v in WOES:
				_bad("%s 가운데 적습니다" % ", ".join(WOES))
		"color":
			if not (v is String and Color.html_is_valid(v)):
				_bad("색은 #c8323a처럼 적습니다")
		"stats":
			if not v is Dictionary or v.size() != 5:
				_bad("lead, war, int, pol, cha 다섯을 적습니다")
				return
			for k in STATS:
				if not v.has(k):
					_bad("%s이(가) 빠졌습니다" % k)
				else:
					_value(v[k], ["int", true, 1, 100])
		"faction", "city", "person", "clan": _known(spec[0], v)
		"people", "cities", "factions", "two_factions":
			if _array(v, 200):
				if spec[0] == "two_factions" and v.size() != 2:
					_bad("두 나라를 적습니다")
				for x in v:
					_known({"people": "person", "cities": "city"}.get(spec[0], "faction"), x)
		"person_faction": _pairs(v, "person", "faction")
		"faction_person": _pairs(v, "faction", "person")
		"owners": _pairs(v, "city", "faction")
		"faction_cities":
			if v is Dictionary:
				for f in v:
					_known("faction", f)
					_value(v[f], ["cities"])
			else:
				_bad("{ }여야 합니다")
		"city_factions":
			if v is Dictionary:
				for c in v:
					_known("city", c)
					_value(v[c] if v[c] is Array else [v[c]], ["factions"])
			else:
				_bad("{ }여야 합니다")
		"facts":
			if _array(v, 50):
				for x in v:
					if not x is String or not (_facts.has(x) or _known_fact(x)):
						_bad("없는 사실입니다: %s" % str(x))
		"new_fact":
			if _word(v) and not _known_fact(v):
				_mine(v)
		"events":
			if _array(v, 50):
				for x in v:
					if not x is String or not book(_era)["events"].has(x):
						_bad("이 시대에 없는 사건입니다: %s" % str(x))
		"outcomes":
			if v is Dictionary:
				for k in v:
					if not book(_era)["events"].has(k) and not str(k).begins_with(id):
						_bad("이 시대에 없는 사건입니다: %s" % str(k))
					for w in (v[k] if v[k] is Array else [v[k]]):
						if not w in ["none", "conquered", "pushed", "repelled"]:
							_bad("none, conquered, pushed, repelled 가운데 적습니다")
			else:
				_bad("{ }여야 합니다")
		"needs", "when":
			if not v is Dictionary:
				_bad("{ }여야 합니다")
				return
			for k in v:
				if k == "ctx" and spec[0] == "when":
					if not v[k] is Dictionary or v[k].keys() != ["outcome"]:
						_bad("ctx에는 outcome만 적습니다")
					continue
				if not NEEDS.has(k):
					_bad("모르는 조건입니다: %s" % k)
					continue
				_value(v[k], [NEEDS[k]])
		"effects":
			if not _array(v, 50):
				return
			if v.is_empty():
				_bad("비어 있습니다")
			for e in v:
				if not e is Dictionary or not e.get("type") is String or not EFFECTS.has(e["type"]):
					_bad("모르는 효과입니다: %s" % str(e.get("type") if e is Dictionary else e))
					continue
				var was := at
				at = was + " " + e["type"]
				_fields(e, {"type": ["word", true]}.merged(EFFECTS[e["type"]]))
				if e["type"] == "relation" and e.has("set") == e.has("add"):
					_bad("set과 add 가운데 하나만 적습니다")
				at = was
		"lines":
			if not _array(v, 30):
				return
			if v.is_empty():
				_bad("비어 있습니다")
			for l in v:
				if not l is Dictionary:
					_bad("{ }여야 합니다")
					continue
				for k in l:
					if not k in ["who", "text", "when"]:
						_bad("모르는 칸입니다: %s" % k)
				_text(l.get("text"), 1, 600, SOME)
				var who = l.get("who", "narr")
				if who is String and who.begins_with("ruler:"):
					_known("faction", who.substr(6))
				elif not who is String or who != "narr":
					_known("person", who)
				_value(l.get("when", {}), ["when"])
		"art":
			if not v is String or not (pics.has("events/" + v) or (_word_re.search(v) != null and book(_era)["events"].has(v))):
				_bad("events 폴더에 없는 그림입니다: %s" % str(v))
		"dicts":
			if _array(v, 200):
				for x in v:
					if not x is Dictionary:
						_bad("{ }여야 합니다")


func _array(v: Variant, most: int) -> bool:
	if not v is Array:
		_bad("목록 [ ]이어야 합니다")
		return false
	if v.size() > most:
		_bad("너무 많습니다 (%d개까지)" % most)
		return false
	return true


func _pairs(v: Variant, a: String, b: String) -> void:
	if not v is Dictionary:
		_bad("{ }여야 합니다")
		return
	for k in v:
		_known(a, k)
		_known(b, v[k])


## 글: 길이, 꾸밈 표시, 자리표시(SOME이면 사건 글의 것만, ANY면 묻지 않는다)
enum {NONE, SOME, ANY}

func _text(v: Variant, least: int, most: int, marks: int = NONE) -> bool:
	if not v is String:
		_bad("글을 적어야 합니다")
		return false
	if v.length() > most or v.strip_edges().length() < least:
		_bad("글은 %d자에서 %d자까지입니다" % [least, most])
		return false
	if "[" in v or "]" in v:
		_bad("글에 대괄호 [ ]를 쓸 수 없습니다")
		return false
	for i in v.length():
		var u: int = v.unicode_at(i)
		if (u < 32 and u != 10) or (u >= 0x202A and u <= 0x202E) or (u >= 0x2066 and u <= 0x2069):
			_bad("글에 보이지 않는 글자가 있습니다")
			return false
	if marks == ANY:
		return true
	if marks == NONE and ("{" in v or "}" in v):
		_bad("여기에는 자리표시 { }를 쓸 수 없습니다")
		return false
	for m in _mark_re.search_all(v):
		var p := m.get_string(1).split(":")
		if not MARK.has(p[0]) or p.size() != (1 if MARK[p[0]] == "" else 2):
			_bad("모르는 자리표시입니다: %s" % m.get_string())
			return false
		if MARK[p[0]] != "":
			_known(MARK[p[0]], p[1])
	return true


func _word(v: Variant) -> bool:
	if v is String and _word_re.search(v) != null:
		return true
	_bad("영문자, 숫자, 밑줄만 쓸 수 있습니다: %s" % str(v))
	return false


## 새로 만드는 번호는 꾸러미 번호로 시작한다. 다른 꾸러미나 게임의 것과 겹치지 않게
func _mine(v: String) -> bool:
	if v.begins_with(id + "_") and _id_re.search(v) != null:
		return true
	_bad("새 번호는 %s_로 시작해야 합니다: %s" % [id, v])
	return false


func _known(kind: String, v: Variant) -> bool:
	var b := book(_era)
	var set: String = {"faction": "factions", "city": "cities", "person": "people", "clan": "clans"}[kind]
	if v is String and (b[set].has(v) or _own[_era].get(set, {}).has(v)):
		return true
	_bad({"faction": "없는 나라입니다: %s", "city": "없는 성입니다: %s", "person": "없는 인물입니다: %s", "clan": "없는 가문입니다: %s"}[kind] % str(v))
	return false


func _known_fact(n: String) -> bool:
	for e in info["eras"]:
		if book(e)["facts"].has(n):
			return true
	return false


# ───────────── 시대 팩에 있는 것 ─────────────
static func _eras() -> Dictionary:
	if not _books.has("_eras"):
		_books["_eras"] = {}
		for e in _res("res://data/eras.json")["eras"]:
			_books["_eras"][e["id"]] = e
	return _books["_eras"]


static func _res(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}


## 그 시대의 번호들: 나라, 성, 인물(규모에 상관없이 모두), 가문, 사건, 사실. 한 번 읽어 둔다.
static func book(e: String) -> Dictionary:
	if _books.has(e):
		return _books[e]
	var b := {"factions": {}, "cities": {}, "people": {}, "clans": {}, "events": {}, "facts": {}, "owners": {}}
	var d: String = "res://data/%s/" % _eras()[e]["dir"]
	var era: Dictionary = _res(d + "era.json")
	b["start"] = era["start_year"]
	b["end"] = era["end_year"]
	for f in _res(d + "factions.json")["factions"]:
		b["factions"][f["id"]] = f
	for c in _res(d + "map.json")["cities"]:
		b["cities"][c["id"]] = c
		b["owners"][c["id"]] = c["owner"]
	for f in ["people_more.json", "people.json"]:
		for p in _res(d + f).get("people", []):
			b["people"][p["id"]] = p
	for c in _res(d + "clans.json")["clans"]:
		b["clans"][c["id"]] = c
	for f in ["forced_events.json", "forks.json", "life_events.json"] + era.get("worlds", []):
		var j: Dictionary = _res(d + f)
		for k in ["events", "forks"]:
			for x in j.get(k, []):
				b["events"][x["id"]] = true
		_collect(j, b["facts"])
	_books[e] = b
	return b


static func _collect(v: Variant, out: Dictionary) -> void:
	if v is Dictionary:
		if v.get("type") is String and v["type"] == "fact":
			out[v["name"]] = true
		if v.get("facts") is Array:
			for n in v["facts"]:
				out[n] = true
		for x in v.values():
			_collect(x, out)
	elif v is Array:
		for x in v:
			_collect(x, out)
