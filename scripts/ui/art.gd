class_name Art
extends RefCounted
## 사람이 그린 그림 에셋(assets/art/)을 찾아 돌려준다. 파일이 없으면 null을 돌려주고,
## 화면 쪽은 그때 코드로 그린 기본 그림을 쓴다. 규격은 docs/art_assets.md.

const ROOT := "res://assets/art/"
const EXTS := [".webp", ".png"]
## 아이콘 묶음(3×3 칸) 안의 순서
const SHEETS := {
	"icons/sheet_stats": ["gold", "food", "troops", "pop", "agri", "comm", "def", "loy", "train"],
	"icons/sheet_commands": ["relief", "recruit", "attack", "move", "hire", "diplomacy", "chronicle", "save", "end_turn"],
	"icons/sheet_menu": ["auto", "family", "book", "people", "seek", "ask_talent", "party", "petition", "policy"],
	"icons/sheet_meet": ["talk", "learn", "recommend", "invite", "gift", "scheme", "offices", "tribute", "sound"],
	"icons/sheet_hero": ["practice", "socialize", "wed", "feast", "duty", "remonstrate", "usurp", "ask_city", "leave"],
	"icons/sheet_life": ["donate", "craft", "labor", "freedom", "flee", "strike", "duel", "retreat", "signal"],
	"icons/sheet_war": ["fire", "water", "confuse", "rally", "wait", "speed", "result", "horn", "year"],
	"icons/sheet_corp": ["rivals", "market", "money", "house", "gov", "plant", "branch", "ad", "sell"],
	"icons/sheet_house": ["fame", "prestige", "years", "dike", "granary", "clinic"],
}
## 주인공의 할 일(Game.hero_actions의 id) → 아이콘
const HERO_ICONS := {"train": "practice", "socialize": "socialize", "child": "wed", "feast": "feast", "duty": "duty",
	"remonstrate": "remonstrate", "faction": "party", "usurp": "usurp", "ask_city": "ask_city", "leave": "leave",
	"serve": "hire", "wander": "move", "teach": "learn", "trade": "comm", "caravan": "market", "donate": "donate", "craft": "craft", "research": "learn",
	"farm": "agri", "enlist": "recruit", "become_merchant": "gold", "labor": "labor", "freedom": "freedom", "flee": "flee"}

const ICON_PX := 52

static var _cache: Dictionary = {}


## 그림을 연다. rel은 이름이고 확장자는 없어도 된다 (예: "events/intro").
## 저장소의 그림은 WebP다. 새로 넣은 PNG도 같은 이름의 WebP가 없으면 쓴다.
static func tex(rel: String) -> Texture2D:
	rel = rel.trim_suffix(".webp").trim_suffix(".png")
	if _cache.has(rel):
		return _cache[rel]
	var t: Texture2D = null
	for ext in EXTS:
		var path = ROOT + rel + ext
		if ResourceLoader.exists(path):
			t = load(path)
		elif FileAccess.file_exists(path):
			var img = Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				t = ImageTexture.create_from_image(img)
		if t != null:
			break
	_cache[rel] = t
	return t


## 자리를 아는 그림을 연다. 게임에 든 것은 그대로, 꾸러미의 것은 파일에서 읽는다. 읽지 못하면 얼굴 없는 실루엣.
static func picture(path: String) -> Texture2D:
	if path.begins_with("res://"):
		return load(path)
	if not _cache.has(path):
		var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
		_cache[path] = ImageTexture.create_from_image(img) if img != null and not img.is_empty() else load("res://assets/portraits/default_m.webp")
	return _cache[path]


## 꾸러미를 다시 읽으면 바뀐 그림도 다시 연다
static func forget_files() -> void:
	for k in _cache.keys():
		if not k.begins_with("res://") and k.is_absolute_path():
			_cache.erase(k)


static func icon(name: String) -> Texture2D:
	var key = "icon:" + name
	if _cache.has(key):
		return _cache[key]
	var out: Texture2D = null
	for sheet in SHEETS:
		var i: int = SHEETS[sheet].find(name)
		if i < 0:
			continue
		var t = tex(sheet)
		if t != null:
			var cell = t.get_size() / 3.0
			var part := Rect2(Vector2(i % 3, i / 3) * cell, cell)
			var img: Image = t.get_image()
			if img != null and not img.is_empty():
				# 단추에는 24~30px로 들어간다. 큰 그림을 바로 줄이면 깨져 보여서 미리 부드럽게 줄여 둔다
				if img.is_compressed():
					img.decompress()
				img = img.get_region(Rect2i(part))
				img.resize(ICON_PX, ICON_PX, Image.INTERPOLATE_LANCZOS)
				out = ImageTexture.create_from_image(img)
			else:
				var a = AtlasTexture.new()
				a.atlas = t
				a.region = part
				out = a
	_cache[key] = out
	return out


## 단추에 아이콘을 단다. 그림이 없으면 글만 남는다.
static func set_icon(b: Button, name: String, width: int = 24) -> void:
	b.icon = icon(name) if name != "" else null
	b.add_theme_constant_override("icon_max_width", width)
	b.add_theme_constant_override("h_separation", 6)
	if b.icon != null:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT   # 넓은 단추에서도 그림과 글이 떨어지지 않게


## 왕조가 바뀌는 세력은 지금 이름에 맞는 문장을 먼저 찾는다 (예: 수 → emblems/china_sui), 없으면 세력 문장.
## 청은 후금(jurchen)이 이름을 바꾼 나라라서, 세력 id가 아니라 나라 이름으로 찾는다.
const DYNASTY_EMBLEMS = {"북제": "china_qi", "수": "china_sui", "당": "china_tang", "송": "china_song", "명": "china_ming", "청": "china_qing", "대한제국": "joseon_empire"}

static func emblem(faction: String) -> Texture2D:
	var g = Engine.get_main_loop().root.get_node_or_null("/root/Game")
	var gd = Engine.get_main_loop().root.get_node_or_null("/root/GameData")
	var name := ""
	if gd != null:
		name = gd.faction_def(faction).get("name", "")   # 시작 화면에서는 아직 놀이가 없다
	if g != null and g.get("facs") is Dictionary and g.facs.has(faction) and g.era_id == gd.era_id:
		name = g.facs[faction].get("name", name)
	if DYNASTY_EMBLEMS.has(name):
		var t = tex("emblems/%s" % DYNASTY_EMBLEMS[name])
		if t != null:
			return t
	var t2 = tex("emblems/%s" % faction)
	if t2 != null:
		return t2
	# 그림이 없는 세력은 세력 정의의 emblem(이어받은 나라의 문장)을 쓴다. 예: 후백제 → 백제
	if gd != null:
		var alias: String = gd.faction_def(faction).get("emblem", "")
		if alias != "":
			return tex("emblems/%s" % alias)
	return null


static func event(script_id: String) -> Texture2D:
	var own := Mods.pic("events/" + script_id)     # 켠 꾸러미의 그림이 먼저다
	if own != "":
		var t := picture(own)
		if t != null:
			return t
	return tex("events/%s" % script_id)


## 폴더 안에서 이름이 prefix로 시작하는 그림을 모두 찾는다 (예: ui/title_bg_01, ui/title_bg_02 …).
## 내보낸 게임에서는 .import만 남으므로 그것도 센다.
static func pool(folder: String, prefix: String) -> Array:
	var out: Array = []
	var d = DirAccess.open(ROOT + folder)
	if d == null:
		return out
	for f in d.get_files():
		var name = f.trim_suffix(".import")
		var rel = folder + "/" + name.get_basename()
		if name.begins_with(prefix) and "." + name.get_extension() in EXTS and not out.has(rel):
			out.append(rel)
	out.sort()
	return out


## 그림의 한 영역(0~1 비율)의 평균 밝기. 제목 글자를 어두운 먹색으로 쓸지 밝은 색으로 쓸지 고를 때 쓴다.
static func brightness(t: Texture2D, area: Rect2) -> float:
	var img = t.get_image()
	if img == null:
		return 0.5
	if img.is_compressed():
		img.decompress()
	var sum = 0.0
	var n = 0
	for yi in 12:
		for xi in 20:
			var px = Vector2(area.position.x + area.size.x * (xi + 0.5) / 20.0, area.position.y + area.size.y * (yi + 0.5) / 12.0)
			sum += img.get_pixel(int(px.x * (img.get_width() - 1)), int(px.y * (img.get_height() - 1))).get_luminance()
			n += 1
	return sum / n
