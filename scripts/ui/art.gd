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


static func emblem(faction: String) -> Texture2D:
	return tex("emblems/%s.png" % faction)


static func event(script_id: String) -> Texture2D:
	return tex("events/%s.png" % script_id)
