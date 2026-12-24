class_name Art
extends RefCounted
## 사람이 그린 그림 에셋(assets/art/)을 찾아 돌려준다. 파일이 없으면 null을 돌려주고,
## 화면 쪽은 그때 코드로 그린 기본 그림을 쓴다. 규격은 docs/art_assets.md.

const ROOT := "res://assets/art/"
## 아이콘 묶음(3×3 칸) 안의 순서
const SHEETS := {
	"icons/sheet_stats.png": ["gold", "food", "troops", "pop", "agri", "comm", "def", "loy", "train"],
	"icons/sheet_commands.png": ["relief", "recruit", "attack", "move", "hire", "diplomacy", "chronicle", "save", "end_turn"],
}

static var _cache: Dictionary = {}


static func tex(rel: String) -> Texture2D:
	if _cache.has(rel):
		return _cache[rel]
	var path = ROOT + rel
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	elif FileAccess.file_exists(path):
		var img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			t = ImageTexture.create_from_image(img)
	_cache[rel] = t
	return t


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
			var a = AtlasTexture.new()
			a.atlas = t
			a.region = Rect2(Vector2(i % 3, i / 3) * cell, cell)
			out = a
	_cache[key] = out
	return out


## 왕조가 바뀌는 세력은 지금 이름에 맞는 문장을 먼저 찾는다 (예: 수 → emblems/china_sui.png), 없으면 세력 문장.
## 청은 후금(jurchen)이 이름을 바꾼 나라라서, 세력 id가 아니라 나라 이름으로 찾는다.
const DYNASTY_EMBLEMS = {"북제": "china_qi", "수": "china_sui", "당": "china_tang", "송": "china_song", "명": "china_ming", "청": "china_qing"}

static func emblem(faction: String) -> Texture2D:
	var g = Engine.get_main_loop().root.get_node_or_null("/root/Game")
	if g != null and g.get("facs") is Dictionary and g.facs.has(faction):
		var key = DYNASTY_EMBLEMS.get(str(g.facs[faction].get("name", "")), "")
		if key != "":
			var t = tex("emblems/%s.png" % key)
			if t != null:
				return t
	var t2 = tex("emblems/%s.png" % faction)
	if t2 != null:
		return t2
	# 그림이 없는 세력은 세력 정의의 emblem(이어받은 나라의 문장)을 쓴다. 예: 후백제 → 백제
	var gd = Engine.get_main_loop().root.get_node_or_null("/root/GameData")
	if gd != null:
		var alias: String = gd.faction_def(faction).get("emblem", "")
		if alias != "":
			return tex("emblems/%s.png" % alias)
	return null


static func event(script_id: String) -> Texture2D:
	return tex("events/%s.png" % script_id)


## 폴더 안에서 이름이 prefix로 시작하는 PNG를 모두 찾는다 (예: ui/title_bg_01.png, ui/title_bg_02.png …).
## 내보낸 게임에서는 .png.import만 남으므로 그것도 센다.
static func pool(folder: String, prefix: String) -> Array:
	var out: Array = []
	var d = DirAccess.open(ROOT + folder)
	if d == null:
		return out
	for f in d.get_files():
		var name = f.trim_suffix(".import")
		if name.begins_with(prefix) and name.ends_with(".png") and not out.has(folder + "/" + name):
			out.append(folder + "/" + name)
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
