class_name Mods
extends RefCounted
## 창작마당: 플레이어가 만든 꾸러미를 찾고, 켜고 끄고, 주고받는다. 검사는 mod_check.gd, 창은 scripts/ui/mod_window.gd, 설명은 docs/mods.md.
## 켠 꾸러미의 그림·곡·번역은 늘 쓰고, 이야기(인물·사건·시작 판도)는 새 판을 시작할 때 고른 것만 GameData.mods에 담겨 그 판의 저장에 남는다.

const SETTINGS := "user://settings.cfg"
const MINE := "user://mods"            # 플레이어가 만들거나 받은 꾸러미

static var roots: Array = []           # 비어 있으면 정해진 자리를 쓴다 (시험에서 바꾼다)
static var packs: Array = []           # 찾은 꾸러미 (ModCheck), 이름 차례
static var on: Array = []              # 켠 꾸러미의 번호. 뒤에 있는 것이 이긴다
static var _ready := false


## 번역기가 자동 로드보다 먼저 읽히므로 이름으로 부르지 않고 찾아 쓴다. 아직 없으면 null
static func _data() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("GameData") if Engine.get_main_loop() != null else null


static func places() -> Array:
	if not roots.is_empty():
		return roots
	if I18n.testing():
		return []
	# 게임에 딸려 오는 본보기: 내보낸 게임은 samples(), 편집기는 저장소의 mods
	var home := ProjectSettings.globalize_path("res://mods") if OS.has_feature("editor") else samples(OS.get_name(), OS.get_executable_path())
	return [home, ProjectSettings.globalize_path(MINE)]


## 내보낸 게임의 본보기 자리: 실행 파일 옆 mods. 맥은 앱 묶음 안의 Contents/Resources/mods (tools/build_macos.sh가 넣는다)
static func samples(os: String, exe: String) -> String:
	var d := exe.get_base_dir()
	return d.get_base_dir().path_join("Resources/mods") if os == "macOS" else d.path_join("mods")


## 켠 꾸러미만 읽는다. 게임이 뜰 때 한 번 (다른 것은 창을 열 때 검사한다)
static func ready() -> void:
	if _ready:
		return
	_ready = true
	var cf := ConfigFile.new()
	if not places().is_empty() and roots.is_empty() and cf.load(SETTINGS) == OK:
		var v = cf.get_value("mods", "on", [])
		on = v if v is Array else []
	if not on.is_empty():
		scan()


static func scan() -> void:
	_ready = true
	packs = []
	var ids := {}
	for r in places():
		if not DirAccess.dir_exists_absolute(r):
			continue
		var names := Array(DirAccess.get_directories_at(r))
		names.sort()
		for n in names:
			if n.begins_with("."):
				continue
			var c := ModCheck.run(r.path_join(n))
			if ids.has(c.id):
				c.errors.append("번호가 같은 꾸러미가 또 있습니다: %s" % c.id)
			ids[c.id] = true
			packs.append(c)


static func find(id: String) -> ModCheck:
	for p in packs:
		if p.id == id and p.ok():
			return p
	return null


static func is_on(id: String) -> bool:
	return id in on


static func set_on(id: String, yes: bool) -> void:
	on.erase(id)
	if yes:
		on.append(id)
	_save()


## 켠 것들 사이의 차례를 한 칸 뒤로 (뒤에 있는 꾸러미가 이긴다)
static func lift(id: String) -> void:
	var i := on.find(id)
	if i >= 0 and i < on.size() - 1:
		on.remove_at(i)
		on.insert(i + 1, id)
		_save()


static func _save() -> void:
	if not roots.is_empty():
		return
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("mods", "on", on)
	cf.save(SETTINGS)


## 지금 그림·곡·번역을 쓰는 꾸러미: 켠 것, 그리고 이 판에 들어 있는 것
static func live() -> Array:
	ready()
	var ids := on.duplicate()
	if _data() == null:
		return []
	for m in _data().mods:
		if not m["id"] in ids:
			ids.append(m["id"])
	return ids.map(func(i): return find(i)).filter(func(p): return p != null)


## 꾸러미에 있는 그림의 자리. 없으면 "". name은 "portraits/js04", "events/hunmin_1446"
static func pic(name: String) -> String:
	ready()
	if packs.is_empty():
		return ""
	var l := live()
	for i in range(l.size() - 1, -1, -1):
		var p: ModCheck = l[i]
		if not p.pics.has(name):
			continue
		# 시대마다 다른 사람이 같은 번호를 쓰므로 초상화는 꾸러미가 적은 시대에서만. 꾸러미의 새 인물은 시대를 넘어가도 쓴다
		if name.begins_with("portraits/") and not p.info["eras"].is_empty() and not _data().era_id in p.info["eras"] and not name.begins_with("portraits/%s_" % p.id):
			continue
		return p.pics[name]
	return ""


static func songs() -> Dictionary:
	var out := {}
	for p in live():
		out.merge(p.songs, true)
	return out


## 켠 꾸러미들이 서로 같은 것을 바꾸는가: [{a, b, what}]. b가 이긴다
static func clashes() -> Array:
	var out: Array = []
	var l := on.map(func(i): return find(i)).filter(func(p): return p != null)
	for i in l.size():
		for j in range(i + 1, l.size()):
			var mine: Dictionary = _touches(l[i])
			for k in _touches(l[j]):
				if mine.has(k):
					out.append({"a": l[i], "b": l[j], "what": k})
					break
	return out


static func _touches(p: ModCheck) -> Dictionary:
	var out := {}
	for k in p.pics.keys() + p.songs.keys():
		out[k] = true
	for e in p.story.get("eras", {}):
		for x in p.story["eras"][e]["people"]:
			out[x["id"]] = true
		for x in p.story["eras"][e]["events"]:
			for r in x.get("replaces", []):
				out[r] = true
	return out


## 이 시대에서 새 판을 시작할 때 고를 수 있는 이야기 꾸러미: 이 시대나 뒤 시대의 이야기가 있는 것
static func stories_for(era: String) -> Array:
	ready()
	var order: Array = _data().eras.map(func(e): return e["id"])
	return on.map(func(i): return find(i)).filter(func(p): return p != null and p.has_story() and (starts(p, era) or p.story["eras"].keys().any(func(e):
		return order.find(e) >= order.find(era) and p.story["eras"][e].values().any(func(l): return not l.is_empty()))))


static func starts(p: ModCheck, era: String) -> bool:
	return p.story.get("start", {}).get("era", "") == era


# ───────────── 주고받기 ─────────────
## 꾸러미를 압축 파일 하나로 만든다. 성공했는지 돌려준다
static func pack_zip(p: ModCheck, out: String) -> bool:
	var z := ZIPPacker.new()
	if z.open(out) != OK:
		return false
	var files: Array = Array(DirAccess.get_files_at(p.dir))
	for sub in DirAccess.get_directories_at(p.dir):
		for f in DirAccess.get_files_at(p.dir.path_join(sub)):
			files.append(sub + "/" + f)
	for f in files:
		if f.get_file().to_lower() in ModCheck.JUNK:
			continue
		z.start_file(p.id + "/" + f)
		z.write_file(FileAccess.get_file_as_bytes(p.dir.path_join(f)))
		z.close_file()
	return z.close() == OK


const EXISTS := "exists"

## 압축 파일을 내 꾸러미 폴더에 푼다. 잘못이 있으면 까닭, 잘 되면 "".
## 같은 번호의 꾸러미가 이미 있으면 EXISTS. 바꿔도 된다고 하면(replace) 새것으로 바꾼다.
static func add_zip(path: String, replace: bool = false, home: String = "") -> String:
	if home == "":
		home = ProjectSettings.globalize_path(MINE)
	var why := _zip_weight(path)
	if why != "":
		return why
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return "압축 파일을 읽지 못했습니다"
	# mod.json이 있는 자리를 꾸러미의 첫 자리로 본다 (폴더째 눌렀든 속만 눌렀든)
	var top := "-"
	for f in z.get_files():
		if f.get_file() == "mod.json" and f.count("/") <= 1:
			top = f.trim_suffix("mod.json")
			break
	if top == "-":
		z.close()
		return "mod.json이 없습니다"
	DirAccess.make_dir_recursive_absolute(home)
	var tmp := home.path_join(".new")
	_wipe(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in z.get_files():
		if f.ends_with("/") or not f.begins_with(top):
			continue
		var rel := f.substr(top.length())
		# 폴더 밖으로 나가는 이름을 막는다. 아는 이름이 아니면 검사기가 알려 주므로 한 단계 폴더까지만 푼다
		if rel.is_absolute_path() or ".." in rel or "\\" in rel or ":" in rel or rel.count("/") > 1:
			z.close()
			_wipe(tmp)
			return "압축 파일에 쓸 수 없는 이름이 있습니다: %s" % rel
		if rel.get_file().to_lower() in ModCheck.JUNK:
			continue
		if rel.contains("/"):
			DirAccess.make_dir_recursive_absolute(tmp.path_join(rel.get_base_dir()))
		var w := FileAccess.open(tmp.path_join(rel), FileAccess.WRITE)
		if w == null:
			z.close()
			_wipe(tmp)
			return "꾸러미 폴더에 쓰지 못했습니다"
		w.store_buffer(z.read_file(f))
		w.close()
	z.close()
	var c := ModCheck.run(tmp)
	if not c.ok():
		_wipe(tmp)
		return "\n".join(c.errors.slice(0, 5))
	if DirAccess.dir_exists_absolute(home.path_join(c.id)):
		if not replace:
			_wipe(tmp)
			return EXISTS
		_wipe(home.path_join(c.id))
	if DirAccess.rename_absolute(tmp, home.path_join(c.id)) != OK:
		_wipe(tmp)
		return "꾸러미 폴더에 쓰지 못했습니다"
	return ""


## 풀어 보기 전에 압축 파일의 차림표에서 푼 크기를 더해 본다. 작은 파일에 아주 큰 것을 눌러 담은 것을 막는다.
static func _zip_weight(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 22:
		return "압축 파일을 읽지 못했습니다"
	if f.get_length() > ModCheck.MAX_TOTAL:
		return "꾸러미가 너무 큽니다 (%dMB까지)" % (ModCheck.MAX_TOTAL / 1024 / 1024)
	var tail := mini(f.get_length(), 65557)
	f.seek(f.get_length() - tail)
	var b := f.get_buffer(tail)
	var i := tail - 22
	while i >= 0 and b.decode_u32(i) != 0x06054B50:
		i -= 1
	if i < 0:
		return "압축 파일을 읽지 못했습니다"
	var n := b.decode_u16(i + 10)
	if n > ModCheck.MAX_FILES:
		return "파일이 너무 많습니다 (%d개까지)" % ModCheck.MAX_FILES
	f.seek(b.decode_u32(i + 16))
	var total := 0
	for k in n:
		var h := f.get_buffer(46)
		if h.size() < 46 or h.decode_u32(0) != 0x02014B50:
			return "압축 파일을 읽지 못했습니다"
		total += h.decode_u32(24)
		f.seek(f.get_position() + h.decode_u16(28) + h.decode_u16(30) + h.decode_u16(32))
	if total > ModCheck.MAX_TOTAL:
		return "꾸러미가 너무 큽니다 (%dMB까지)" % (ModCheck.MAX_TOTAL / 1024 / 1024)
	return ""


## 우리가 만든 꾸러미 폴더(한 단계)만 지운다. 링크는 따라가지 않는다.
static func _wipe(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	da.include_hidden = true
	for sub in da.get_directories():
		if not da.is_link(sub):
			var sd := DirAccess.open(dir.path_join(sub))
			sd.include_hidden = true
			for f in sd.get_files():
				sd.remove(f)
		da.remove(sub)
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(dir)


## 빈 꾸러미를 만들어 준다. 새 폴더의 자리, 못 만들면 ""
static func make_new(home: String = "") -> String:
	if home == "":
		home = ProjectSettings.globalize_path(MINE)
	var n := 1
	while DirAccess.dir_exists_absolute(home.path_join("my_pack%d" % n)):
		n += 1
	var id := "my_pack%d" % n
	var dir := home.path_join(id)
	for sub in ["portraits", "events", "music"]:
		if DirAccess.make_dir_recursive_absolute(dir.path_join(sub)) != OK:
			return ""
	var files := {
		"mod.json": {"id": id, "name": I18n.t("새 꾸러미"), "author": I18n.t("이름을 적으세요"), "version": "1", "desc": "", "eras": ["joseon"]},
		"people.json": {"clans": [], "people": [{"id": id + "_hong", "name": "홍길동", "gender": "m", "faction": "joseon", "home": "hanseong",
			"stats": {"lead": 60, "war": 70, "int": 80, "pol": 50, "cha": 85}, "appear": 1440, "death": 1500, "bio": ""}]},
		"events.json": {"events": [], "scripts": []},
	}
	for f in files:
		var w := FileAccess.open(dir.path_join(f), FileAccess.WRITE)
		if w == null:
			return ""
		w.store_string(JSON.stringify(files[f], " ", false))
	return dir
