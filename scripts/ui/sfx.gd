extends Node
## 효과음 (자동 로드 `Sfx`). 소리 목록은 data/sounds.json, 파일은 assets/sfx/<id>.ogg, 설명은 docs/sound.md.
## 단추와 대화 상자는 여기서 알아서 소리를 붙이므로 화면 코드는 뜻이 있는 곳에서만 Sfx.play("farm")처럼 부른다.
## 파일이 없으면 조용히 넘어간다.

const DIR := "res://assets/sfx/"
const LIST := "res://data/sounds.json"
const SETTINGS := "user://settings.cfg"
const BUS := "Effects"
const BUS_MUSIC := "Music"     # 배경 음악 (bgm.gd)
const VOICES := 12
const DEFAULT_VOLUME := 0.8

## 주인공의 행동(Game.hero_act) → 소리
const HERO := {
	"train": "train", "socialize": "hire", "child": "birth", "feast": "hire", "duty": "march", "ask_city": "march", "remonstrate": "page",
	"faction": "market", "usurp": "horn", "leave": "page", "serve": "stamp", "wander": "march", "trade": "market", "caravan": "market",
	"donate": "market", "craft": "wall", "research": "wall", "farm": "farm", "enlist": "recruit", "become_merchant": "market",
	"labor": "farm", "teach": "page", "freedom": "birth", "flee": "march",
}

var groups: Array = []
var volume := DEFAULT_VOLUME
var muted := false
var last := ""                 # 마지막으로 낸 소리 (시험용)

var _db: Dictionary = {}       # id → 음량 보정
var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _soft := ""                # 이번 프레임 끝에 낼 단추·창 소리
var _loud_frame := -1          # 뜻이 있는 소리를 낸 프레임. 그때는 단추·창 소리를 내지 않는다
var _battle := 0               # 전투 소리 묶음 번호. 바뀌면 남은 소리를 그만둔다
var _seen: Dictionary = {}     # 직전의 게임 모습


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in [BUS, BUS_MUSIC]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	var j = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if j is Dictionary:
		groups = j["groups"]
	for g in groups:
		for s in g["sounds"]:
			_db[s["id"]] = float(s["db"])
	for i in VOICES:
		var p = AudioStreamPlayer.new()
		p.bus = BUS
		add_child(p)
		_voices.append(p)
	var cf = ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		volume = clampf(float(cf.get_value("sound", "effects", DEFAULT_VOLUME)), 0.0, 1.0)
		muted = bool(cf.get_value("sound", "effects_muted", false))
	_apply()
	get_tree().node_added.connect(_on_node)
	Game.changed.connect(_on_changed)


# ───────────── 소리 내기 ─────────────
func play(id: String) -> void:
	_loud_frame = Engine.get_process_frames()
	_start(id)


func _start(id: String) -> AudioStreamPlayer:
	last = id
	var st = _stream(id)
	if st == null or muted or volume <= 0.0:
		return null
	# 노는 자리를 먼저 쓰고, 다 차 있으면 가장 오래된 것을 밀어낸다
	var p: AudioStreamPlayer = null
	for i in VOICES:
		var q = _voices[(_next + i) % VOICES]
		if not q.playing:
			p = q
			_next = (_next + i + 1) % VOICES
			break
	if p == null:
		p = _voices[_next]
		_next = (_next + 1) % VOICES
	p.stream = st
	p.volume_db = _db.get(id, 0.0)
	p.play()
	return p


func _stream(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var path = DIR + id + ".ogg"
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path)
	elif FileAccess.file_exists(path):     # 편집기가 아직 가져오지 않은 파일
		st = AudioStreamOggVorbis.load_from_file(path)
	_streams[id] = st
	return st


## 단추·창 소리는 프레임 끝까지 미룬다. 같은 프레임에 뜻이 있는 소리가 나면 겹치지 않게 뺀다.
func _play_soft(id: String) -> void:
	if _soft == "":
		_flush.call_deferred()
	if _soft != "open":
		_soft = id


func _flush() -> void:
	var id = _soft
	_soft = ""
	if _loud_frame != Engine.get_process_frames():
		_start(id)


## 명령 결과. 빈 문구는 명령이 먹히지 않은 것이다.
func command(result: String, id: String) -> void:
	if result == "":
		play("deny")
	elif id != "":
		play(id)


func hero(action: String) -> void:
	play(HERO.get(action, "click"))


## 전투 보고: 칼싸움 → 일기토·계략·전술 → 결과. 창을 닫으면 hush()로 멈춘다.
func battle(res: Dictionary, me: String) -> void:
	for x in battle_plan(res, me):
		_later(x[0], x[1], _battle)


static func battle_plan(res: Dictionary, me: String) -> Array:
	var out: Array = [[0.0, "clash"]]
	var at = 1.3
	var mid: Array = []
	var tac: String = res.get("tactic", "front")
	if tac == "flood" or tac == "night_cross":
		mid.append("flood" if res["tactic_ok"] else "arrows")
	elif tac != "front":
		mid.append("arrows")
	if res["duel"] != null:
		mid.append("duel")
	for r in res["rounds"]:
		if r["text"].contains("화공") and not mid.has("fire"):
			mid.append("fire")
		elif r["text"].contains("복병") and not mid.has("arrows"):
			mid.append("arrows")
	for id in mid.slice(0, 2):
		out.append([at, id])
		at += 1.6
	var won: bool = (res["af"] == me) == bool(res["win"])
	if res["af"] != me and res["df"] != me:
		out.append([at, "collapse" if res["win"] else "turn"])
	else:
		out.append([at, "win" if won else "lose"])
	return out


func _later(delay: float, id: String, token: int) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if token != _battle:
		return
	play(id)


func hush() -> void:
	_battle += 1


# ───────────── 저절로 붙는 소리 ─────────────
func _on_node(n: Node) -> void:
	if n is BaseButton:
		n.pressed.connect(func(): _play_soft(n.get_meta("sfx", "click")))
	elif n is AcceptDialog:
		n.about_to_popup.connect(func(): _play_soft("open"))


## 게임이 바뀔 때마다 직전 모습과 견주어 큰일(통일, 멸망, 주인공·군주의 죽음)을 알아챈다.
func _on_changed() -> void:
	if Game.facs.is_empty() or not Game.facs.has(Game.player):
		return
	var head: String = Game.hero if Game.mode != "nation" else Game.facs[Game.player]["ruler"]
	var now = {"t": Game.t, "era": Game.era_id, "player": Game.player, "head": head, "unified": Game.unified, "over": Game.over}
	var was = _seen
	_seen = now
	# 새 게임이나 불러오기처럼 이어지지 않는 변화는 넘긴다
	if was.is_empty() or was["era"] != now["era"] or was["player"] != now["player"] or now["t"] < was["t"] or now["t"] > was["t"] + 1:
		return
	if now["over"]:
		if not was["over"]:
			play("gameover")
	elif now["unified"] != was["unified"] and now["unified"] == Game.player:
		play("unify")
	elif was["head"] != head and Game.people.get(was["head"], {}).get("st", "") == "dead":
		play("death")


# ───────────── 음량 ─────────────
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply()


func set_muted(m: bool) -> void:
	muted = m
	_apply()


func _apply() -> void:
	var i = AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(i, muted or volume <= 0.0)


func save_settings() -> void:
	var cf = ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("sound", "effects", volume)
	cf.set_value("sound", "effects_muted", muted)
	cf.set_value("sound", "music", Bgm.volume)
	cf.set_value("sound", "music_muted", Bgm.muted)
	cf.save(SETTINGS)


## 음량 한 줄: 이름, 막대, 퍼센트, 끄기. target은 Sfx나 Bgm.
func _volume_row(title: String, target: Node) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l = Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(76, 0)
	row.add_child(l)
	var s = HSlider.new()
	s.max_value = 100
	s.step = 5
	s.value = roundi(target.volume * 100)
	s.custom_minimum_size = Vector2(260, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var pct = Label.new()
	pct.text = "%d%%" % int(s.value)
	pct.custom_minimum_size = Vector2(52, 0)
	row.add_child(pct)
	var m = CheckBox.new()
	m.text = "꺼짐" if target.muted else "끄기"
	m.button_pressed = target.muted
	row.add_child(m)
	s.value_changed.connect(func(v):
		pct.text = "%d%%" % int(v)
		target.set_volume(v / 100.0))
	if target == self:
		s.drag_ended.connect(func(_c): play("city"))
	m.toggled.connect(func(on):
		m.text = "꺼짐" if on else "끄기"
		target.set_muted(on))
	return row


## 소리 설정 창의 내용: 효과음과 배경 음악 음량, 지금 나오는 곡, 소리마다 듣기 단추.
func settings_panel(list_h: float = 350.0) -> Control:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(_volume_row("효과음", self))
	var music = _volume_row("배경 음악", Bgm)
	box.add_child(music)
	var st = Label.new()
	st.text = Bgm.status()
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.custom_minimum_size = Vector2(620, 0)
	st.add_theme_font_size_override("font_size", 14)
	box.add_child(st)
	var nx = Button.new()
	nx.text = "다음 곡"
	nx.disabled = Bgm.key == ""
	nx.pressed.connect(func():
		Bgm.next()
		st.text = Bgm.status())
	music.add_child(nx)
	if Bgm.beside() != "":
		var op = Button.new()
		op.text = "곡 폴더 열기"
		op.tooltip_text = "넣은 곡은 게임을 다시 켜면 나옵니다."
		op.pressed.connect(Bgm.open_folder)
		music.add_child(op)
	var tick = Timer.new()     # 창을 열어 둔 사이 곡이 바뀌면 이름도 바꾼다
	tick.wait_time = 0.5
	tick.autostart = true
	tick.timeout.connect(func():
		st.text = Bgm.status()
		nx.disabled = Bgm.key == "")
	box.add_child(tick)
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, list_h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for g in groups:
		var h = Label.new()
		h.text = g["name"]
		h.add_theme_color_override("font_color", Color("e8b64a"))
		list.add_child(h)
		var grid = GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		list.add_child(grid)
		for x in g["sounds"]:
			var b = Button.new()
			b.text = x["name"]
			b.tooltip_text = "%s\n%s" % [x["desc"], x["use"]]
			b.custom_minimum_size = Vector2(144, 38)
			b.pressed.connect(play.bind(x["id"]))
			grid.add_child(b)
	return box
