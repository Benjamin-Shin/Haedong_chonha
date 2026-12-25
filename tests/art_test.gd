extends SceneTree
## 그림 연결 테스트: 기록된 그림이 모두 열리고, 규격이 맞고, 번호가 겹치는 인물의 얼굴이 시대마다 맞게 나온다.
## 실행: godot --headless --path . --script res://tests/art_test.gd
var failed = false

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("실패: ", msg)
		failed = true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	Game.met_path = ""
	var credits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/credits.json"))
	for e in credits["entries"]:
		var f: String = e["file"]
		if not f.begins_with("events/"):
			continue
		var t: Texture2D = Art.tex(f.get_basename())
		_check(t != null, "삽화가 열리지 않는다 " + f)
		if t != null:
			_check(absf(t.get_size().aspect() - 2.4) < 0.05, "삽화 비율이 12:5가 아니다 " + f)

	# 등록된 초상화의 인물은 그 시대 자료에 있어야 한다
	var seen := {}
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		GameData.load_era(era)
		for p in GameData.people:
			seen[p["id"]] = true
		if era in ["four_kingdoms", "north_south", "goryeo"]:
			var own: bool = GameData.portrait_path("t02", "m") == "res://assets/portraits/t02.webp"
			_check(own == (era != "four_kingdoms"), "왕건의 얼굴이 시대에 맞지 않는다 " + era)
			var yu: bool = GameData.portrait_path("t08", "m").ends_with("t08_ns.webp")
			_check(yu == (era != "four_kingdoms"), "유금필의 얼굴이 시대에 맞지 않는다 " + era)
	for e in GameData.portraits["entries"]:
		_check(seen.has(e["person"]), "초상화의 인물이 없다 " + e["person"])

	# 지도 표시: look을 적은 시대는 모든 도시에 그림이 있어야 한다 (섞이면 기호와 그림이 한 지도에 나온다)
	for era in ["four_kingdoms", "north_south", "goryeo", "joseon", "modern"]:
		GameData.load_era(era)
		var looks: Array = GameData.map["cities"].filter(func(c): return c.has("look"))
		_check(looks.size() == GameData.map["cities"].size(), "look이 없는 도시가 있다 " + era)
		for c in looks:
			_check(Art.tex("map/castle_%s" % c["look"]) != null, "지도 표시 그림이 없다 " + c["id"])
	for f in ["village", "ferry", "pass", "town_1", "town_2", "town_3", "town_4", "town_5", "plant", "plant_site", "branch"]:
		_check(Art.tex("map/%s" % f) != null, "지도 표시 그림이 없다 " + f)

	# 확장자를 적어도 같은 그림을 찾는다
	_check(Art.tex("ui/frame.webp") != null and Art.tex("ui/frame.webp") == Art.tex("ui/frame"), "확장자를 적으면 그림을 못 찾는다")

	# 나라 이름이 바뀌면 문장도 바뀐다
	Game.new_game("goryeo", "goryeo")
	for pair in [["송", "china_song"], ["명", "china_ming"], ["청", "china_qing"]]:
		Game.facs["china"]["name"] = pair[0]
		_check(Art.emblem("china") == Art.tex("emblems/%s" % pair[1]), "문장이 다르다 " + pair[0])

	# 성이 짓밟힌 결말은 삽화를 보여 준다
	Game.stories.clear()
	Game.story("mongol_1231_end", {"outcome": "pushed", "took": "귀주"})
	_check(not Game.stories.is_empty() and Art.event(Game.stories[0]["art"][0]) != null, "짓밟힌 결말에 삽화가 없다")

	# 시대마다 첫 장면, 시작 화면, 문장
	for era in ["north_south", "goryeo", "joseon", "modern"]:
		_check(Art.event("intro_" + era) != null, "첫 장면이 없다 " + era)
	for f in ["corp_intro", "zhou_unify_577"]:
		_check(Art.event(f) != null, "삽화가 없다 " + f)
	Game.new_game("joseon", "modern")
	_check(Art.emblem("joseon") == Art.tex("emblems/joseon_empire"), "대한제국 문장이 다르다")
	_check(Game.stories.is_empty() or "intro_modern" in Game.stories[0]["art"], "근대의 첫 장면이 다르다")
	Game.new_game("joseon", "joseon")
	_check(Art.emblem("joseon") == Art.tex("emblems/joseon"), "조선 문장이 다르다")

	# 단추 아이콘: 묶음마다 아홉 개까지, 주인공의 할 일과 성 안 명령에 모두 그림이 있다
	for sheet in Art.SHEETS:
		_check(Art.SHEETS[sheet].size() in range(1, 10), "아이콘 수가 다르다 " + sheet)
		for n in Art.SHEETS[sheet]:
			_check(Art.icon(n) != null, "아이콘이 없다 " + n)
	for id in Art.HERO_ICONS:
		_check(Art.icon(Art.HERO_ICONS[id]) != null, "할 일 아이콘이 없다 " + id)
	for id in Bonds.ORDERS:
		_check(Art.icon(id) != null, "명령 아이콘이 없다 " + id)
	var src := FileAccess.get_file_as_string("res://scripts/core/game_state.gd")
	var re := RegEx.new()
	re.compile("out\\.append\\(\\[\"(\\w+)\"")
	for m in re.search_all(src):
		_check(Art.HERO_ICONS.has(m.get_string(1)), "할 일에 아이콘이 없다 " + m.get_string(1))

	print("그림 테스트 ", "실패" if failed else "통과")
	quit(1 if failed else 0)
