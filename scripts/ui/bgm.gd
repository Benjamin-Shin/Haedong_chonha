extends Node
## 배경 음악 (자동 로드 `Bgm`). assets/music/ 에 넣은 곡을 파일 이름으로 알아본다. 약속은 docs/music.md.
##   김_1.ogg 성씨 곡 · 김_경주_1.ogg 본관 곡 · 고려_1.ogg 시대 곡 · 공통_1.ogg · 시작_1.ogg · 전투_1.ogg
##   "04.고려 — 청자의 시대.mp3", "03.평산신씨-평산의 충혼.mp3"처럼 제목이 붙은 이름도 알아본다. 한 단계 아래 폴더까지 찾는다.
## 가문 모드는 주인공, 나라 모드는 왕, 현대와 미래는 회사 가문의 성씨 곡을 번호 순서로 번갈아 튼다.
## 성씨 곡이 없으면 시대 곡, 그것도 없으면 공통 곡. 곡이 하나도 없으면 조용하다.

const DIR := "res://assets/music/"
const EXTS := ["ogg", "mp3", "wav"]
const COMMON := "공통"
const TITLE := "시작"
const BATTLE := "전투"
# 시대 곡 이름. "사국시대"처럼 뒤에 시대를 붙여도 된다. 근대에는 두 묶음이 있다 (era_keys)
const ERAS := {"four_kingdoms": "사국", "north_south": "남북국", "goryeo": "고려", "joseon": "조선", "modern": "근대", "contemporary": "현대", "future": "미래"}
const EMPIRE := "대한제국"
const FADE := 2.0              # 곡이 바뀔 때 겹치는 초
const DEFAULT_VOLUME := 0.6

var dir := DIR                 # 시험에서 바꾼다
var songs: Dictionary = {}     # "김" 또는 "김_경주" → [{n, path, label}] (번호 순서)
var strange: Array = []        # 성씨를 알아볼 수 없는 파일 이름
var volume := DEFAULT_VOLUME
var muted := false
var key := ""                  # 지금 트는 묶음
var now := ""                  # 지금 나오는 곡 이름

var _corp: Corp = null         # 현대·미래의 판. 옛 시대에는 없다
var _scene := ""               # "" | "title" | "game" | "battle"
var _asked := false
var _players: Array[AudioStreamPlayer] = []
var _fades: Array = [null, null]
var _cur := 0
var _memory: Dictionary = {}   # 묶음 → [곡 번호, 멈춘 자리]. 전투가 끝나면 듣던 곳부터 잇는다
var _idx := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p = AudioStreamPlayer.new()
		p.bus = Sfx.BUS_MUSIC
		add_child(p)
		p.finished.connect(_on_finished.bind(i))
		_players.append(p)
	var cf = ConfigFile.new()
	if cf.load(Sfx.SETTINGS) == OK:
		volume = clampf(float(cf.get_value("sound", "music", DEFAULT_VOLUME)), 0.0, 1.0)
		muted = bool(cf.get_value("sound", "music_muted", false))
	_apply()
	scan()
	Game.changed.connect(refresh)


# ───────────── 곡 찾기 ─────────────
## 내보낸 게임에서 곡을 넣는 폴더: 실행 파일 옆 music. 편집기에서 돌릴 때는 빈 값.
## 맥은 받은 앱을 다른 자리에서 켜기도 해서(App Translocation) 옆을 믿을 수 없으므로 저장 폴더의 music을 쓴다.
func beside() -> String:
	return "" if OS.has_feature("editor") else folder(OS.get_name(), OS.get_executable_path())


static func folder(os: String, exe: String) -> String:
	return ProjectSettings.globalize_path("user://music") if os == "macOS" else exe.get_base_dir().path_join("music")


## 곡 폴더를 파일 창으로 연다. 없으면 만든다
func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(beside())
	OS.shell_open(beside())


func scan() -> void:
	songs.clear()
	strange.clear()
	var names := {}
	# 내보낸 게임에는 원본 이름이 폴더에 없으므로 ResourceLoader로 찾고, 편집기가 아직 가져오지 않은 파일은 폴더에서 찾는다
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			for g in ResourceLoader.list_directory(dir.path_join(f)):
				names[f + g] = dir.path_join(f + g)
		else:
			names[f] = dir.path_join(f)
	_look(dir, names)
	# 내보낸 게임은 따로 둔 music 폴더(beside)의 곡도 튼다. 이름이 같으면 이쪽을 쓴다
	var out_dir := beside()
	if out_dir != "":
		_look(out_dir, names)
	names.merge(Mods.songs(), true)     # 켠 꾸러미의 곡 (docs/mods.md)
	var known := {COMMON: true, TITLE: true, BATTLE: true}
	for s in GameData.surnames:
		known[s["surname"]] = true
	for e in ERAS.values() + [EMPIRE]:
		known[e] = true
	for f in names:
		if not f.get_extension().to_lower() in EXTS:
			continue
		var p = parse(f.get_file(), known)
		if p.is_empty():
			strange.append(f)
			continue
		if not known.has(p["key"].get_slice("_", 0)):
			strange.append(f)     # 외국 성씨일 수도 있으니 쓰기는 한다
		if not songs.has(p["key"]):
			songs[p["key"]] = []
		songs[p["key"]].append({"n": p["n"], "path": names[f], "label": compose(f.get_file().get_basename())})
	for k in songs:
		songs[k].sort_custom(func(a, b): return a["n"] < b["n"] or (a["n"] == b["n"] and a["label"] < b["label"]))
		_drop_copies(songs[k])


## 폴더와 그 바로 아래 폴더의 파일을 names에 더한다: "성씨별 OST/03.평산신씨-평산의 충혼.mp3" → 전체 경로
func _look(d: String, names: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		names[f] = d.path_join(f)
	for sub in DirAccess.get_directories_at(d):
		for f in DirAccess.get_files_at(d.path_join(sub)):
			names[sub + "/" + f] = d.path_join(sub).path_join(f)


## 이름만 다른 같은 파일은 하나만 남긴다 (김_김해_1.mp3와 "01.김해김씨-….mp3")
func _drop_copies(list: Array) -> void:
	if list.size() < 2:
		return
	var seen := {}
	for x in list.duplicate():
		var h := FileAccess.get_md5(x["path"]) if FileAccess.file_exists(x["path"]) else ""
		if h != "" and seen.has(h):
			list.erase(x)
		seen[h] = true


## "김_경주_1.ogg" → {key: "김_경주", n: 1}. 번호가 없으면 1번으로 본다. 알아볼 수 없으면 빈 사전.
## "04.고려 — 청자의 시대.mp3" → {key: "고려", n: 4}. 앞 번호와 줄표 뒤의 제목은 떼고 읽는다.
## "03.평산신씨-평산의 충혼.mp3" → {key: "신_평산", n: 3}. known은 아는 성씨들 (본관과 성을 가르는 데 쓴다).
static func parse(file: String, known: Dictionary = {}) -> Dictionary:
	var stem := compose(file.get_basename())
	var n := 1
	var dot := stem.find(".")
	if dot > 0 and stem.left(dot).strip_edges().is_valid_int():
		n = int(stem.left(dot))
		stem = stem.substr(dot + 1)
	for dash in ["—", "–", "-"]:
		stem = stem.get_slice(dash, 0)
	var parts: Array = Array(stem.split("_")).map(func(x): return x.strip_edges())
	if parts.size() > 1 and parts.back().is_valid_int():
		n = int(parts.pop_back())
	if parts.size() > 2 or parts.has("") or parts[0].is_valid_int():
		return {}
	var k := era_name("_".join(parts))
	if k.to_lower() == "main":
		k = TITLE
	elif k.ends_with("씨"):
		k = clan_name(k.trim_suffix("씨").strip_edges(), known)
	return {"key": k, "n": n}


## "평산신" → "신_평산", "김" → "김", "부여" → "부여", "의령남궁" → "남궁_의령". 두 글자 성씨를 먼저 본다.
static func clan_name(s: String, known: Dictionary) -> String:
	if known.has(s):
		return s
	for n in [2, 1]:
		if s.length() > n and known.has(s.right(n)):
			return s.right(n) + "_" + s.left(-n).strip_edges()
	return s


## 시대 곡의 다른 이름을 하나로: "사국시대" → "사국", "근현대" → "근대". 시대가 아니면 그대로.
static func era_name(s: String) -> String:
	var e := s.trim_suffix("시대").strip_edges()
	if e == "근현대":
		e = ERAS["modern"]
	return e if e in ERAS.values() or e == EMPIRE else s


## 맥에서 만든 파일 이름은 한글이 자모로 풀려 있기도 하다. 완성된 글자로 모은다.
static func compose(s: String) -> String:
	var out := ""
	var i := 0
	while i < s.length():
		var l = s.unicode_at(i) - 0x1100
		var v = s.unicode_at(i + 1) - 0x1161 if i + 1 < s.length() else -1
		if l >= 0 and l < 19 and v >= 0 and v < 21:
			var t = s.unicode_at(i + 2) - 0x11A7 if i + 2 < s.length() else 0
			var has_t = t > 0 and t < 28
			out += String.chr(0xAC00 + (l * 21 + v) * 28 + (t if has_t else 0))
			i += 3 if has_t else 2
		else:
			out += s[i]
			i += 1
	return out


## 이 가문의 곡을 찾을 이름들: 본관 곡이 먼저, 그다음 성씨 곡.
func clan_keys(clan) -> Array:
	var c: Dictionary = GameData.clans.get(clan, {}) if clan != null else {}
	var sur: String = c.get("surname", "").strip_edges()
	if sur == "":
		return []
	var bons: Array = []
	# 가문 이름의 앞말: "경주 김씨" → 경주. 새로 세운 가문은 고향 성 이름이다
	var words: PackedStringArray = str(c["name"]).split(" ")
	if words.size() > 1 and words[1].begins_with(sur + "씨"):
		bons.append(words[0])
	for s in GameData.surnames:
		if s.get("bon") != null and s["surname"] == sur and clan in s.get("clans", {}).values():
			# "경원(인주)"처럼 옛 이름이 함께 적힌 본관은 둘 다 된다
			for b in s["bon"].replace(")", "").split("("):
				bons.append(b)
	var out: Array = []
	for b in bons:
		if not (sur + "_" + b) in out:
			out.append(sur + "_" + b)
	out.append(sur)
	return out


## 지금 시대의 곡을 찾을 이름들. 근대는 나라를 빼앗기기 전에는 대한제국, 뒤에는 근대 곡이고, 한쪽만 있으면 그 곡을 내내 쓴다.
func era_keys() -> Array:
	var id: String = _corp.stage if _corp != null else Game.era_id
	if id != "modern":
		return [ERAS[id]] if ERAS.has(id) else []
	var lost: bool = Game.facts.has("annexed") or Game.cities.get("hanseong", {}).get("f", "") == "wa"
	return [ERAS[id], EMPIRE] if lost else [EMPIRE, ERAS[id]]


## 지금 장면에서 틀 묶음. 없으면 "".
func wanted() -> String:
	var keys: Array = []
	if _scene == "title":
		keys = [TITLE]
	elif _scene in ["game", "battle"]:
		if _scene == "battle":
			keys.append(BATTLE)
		if _corp != null:
			keys.append(_corp.firm()["surname"])     # 회사 가문에는 본관이 없다
		else:
			var who: String = Game.hero if Game.mode != "nation" else Game.facs.get(Game.player, {}).get("ruler", "")
			keys.append_array(clan_keys(Game.people.get(who, {}).get("clan")))
		keys.append_array(era_keys())
	else:
		return ""
	keys.append(COMMON)
	for k in keys:
		if songs.has(k):
			return k
	return ""


# ───────────── 틀기 ─────────────
## 장면이 바뀔 때 화면 코드가 부른다: "title" | "game" | "battle". 현대와 미래는 판(Corp)도 함께 준다.
func scene(s: String, corp: Corp = null) -> void:
	_scene = s
	_corp = corp
	refresh()


## 프레임 끝에 한 번만 고른다. 전투가 잇달아 나와도 곡이 들락날락하지 않는다.
func refresh() -> void:
	if not _asked:
		_asked = true
		_choose.call_deferred()


func _choose() -> void:
	_asked = false
	var k = wanted()
	if k == key:
		return
	if key != "" and _players[_cur].playing:
		_memory[key] = [_idx, _players[_cur].get_playback_position()]
	key = k
	if k == "":
		_fade_out(_cur)
		now = ""
		return
	var m: Array = _memory.get(k, [0, 0.0])
	_start(m[0], m[1])


## 묶음의 i번째 곡을 새로 틀고, 나오던 곡은 줄인다. 읽히지 않는 파일은 건너뛴다.
func _start(i: int, from: float = 0.0) -> void:
	var list: Array = songs[key]
	for step in list.size():
		var j: int = (i + step) % list.size()
		var st = _load(list[j]["path"])
		if st == null:
			continue
		_fade_out(_cur)
		_cur = 1 - _cur
		_idx = j
		now = list[j]["label"]
		var p = _players[_cur]
		if _fades[_cur] != null:
			_fades[_cur].kill()
		p.stream = st
		p.volume_db = -40.0
		p.play(from if step == 0 and from < st.get_length() - FADE * 2 else 0.0)
		_fades[_cur] = create_tween()
		_fades[_cur].tween_property(p, "volume_db", 0.0, FADE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		return
	now = ""
	_fade_out(_cur)


func _fade_out(i: int) -> void:
	var p = _players[i]
	if not p.playing:
		return
	if _fades[i] != null:
		_fades[i].kill()
	_fades[i] = create_tween()
	_fades[i].tween_property(p, "volume_db", -40.0, FADE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_fades[i].tween_callback(p.stop)


func next() -> void:
	if key != "":
		_start(_idx + 1)


func _process(_dt: float) -> void:
	# 곡이 끝나기 조금 전에 다음 곡을 겹쳐 시작한다
	var p = _players[_cur]
	if key != "" and p.playing and p.stream.get_length() > FADE * 3 and p.get_playback_position() > p.stream.get_length() - FADE:
		next()


func _on_finished(i: int) -> void:
	if i == _cur and key != "":     # 아주 짧은 곡
		next()


func _load(path: String) -> AudioStream:
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path)
	elif FileAccess.file_exists(path):
		match path.get_extension().to_lower():
			"ogg": st = AudioStreamOggVorbis.load_from_file(path)
			"mp3": st = AudioStreamMP3.load_from_file(path)
			"wav": st = AudioStreamWAV.load_from_file(path)
	if st == null or st.get_length() <= 0.0:
		push_warning("배경 음악을 읽지 못했습니다: " + path)
		return null
	if st is AudioStreamWAV:
		st.loop_mode = AudioStreamWAV.LOOP_DISABLED
	else:
		st.loop = false     # 반복은 여기서 번갈아 틀며 한다
	return st


# ───────────── 음량 ─────────────
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply()


func set_muted(m: bool) -> void:
	muted = m
	_apply()


func _apply() -> void:
	var i = AudioServer.get_bus_index(Sfx.BUS_MUSIC)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(i, muted or volume <= 0.0)


## 소리 설정 창에 보일 한 줄 안내
func status() -> String:
	if songs.is_empty():
		return "넣은 곡이 없습니다. %s 폴더에 김_1.ogg처럼 넣으면 나옵니다." % ("assets/music" if beside() == "" else "music" if OS.get_name() == "macOS" else "실행 파일 옆 music")
	var n := 0
	for k in songs:
		n += songs[k].size()
	var t = "지금 나오는 곡: %s  ·  찾은 곡 %d개" % [now if now != "" else "없음", n]
	if not strange.is_empty():
		t += "\n이름을 확인해 주세요: " + ", ".join(strange)
	return t
