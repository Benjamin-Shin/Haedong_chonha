extends SceneTree
## 글꼴 확인: 데이터에 나오는 모든 한글·한자가 게임에 넣은 글꼴 안에 있는지, 창을 키우면 화면도 커지는지 본다.
## 실행: godot --headless --path . --script res://tests/font_test.gd

func _files(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(d)))
	return out

func _initialize() -> void:
	var fonts: Array = [load("res://assets/fonts/NotoSansKR-Medium.ttf"), load("res://assets/fonts/HanjaFallback-Medium.ttf"), load("res://assets/fonts/HanjaRare-Regular.ttf")]
	var seen := {}
	var missing := {}
	for path in _files("res://data"):
		if "/i18n/" in path:
			continue        # 번역은 언어마다 글꼴이 다르다. tools/i18n.py check가 본다
		for ch in FileAccess.get_file_as_string(path):
			var u: int = ch.unicode_at(0)
			var cjk: bool = (u >= 0x3400 and u <= 0x9fff) or (u >= 0xac00 and u <= 0xd7a3) or (u >= 0xf900 and u <= 0xfaff) or u >= 0x20000
			if not cjk or seen.has(u):
				continue
			seen[u] = true
			if not fonts.any(func(f): return f.has_char(u)):
				missing[ch] = path
	print("글자 %d자 확인, 없는 글자 %d자 %s" % [seen.size(), missing.size(), missing])
	var stretch: bool = ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items"
	print("창 크기에 맞춘 확대: ", stretch)
	var ok: bool = seen.size() > 1000 and missing.is_empty() and stretch
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
