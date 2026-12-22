extends SceneTree
## 배경 음악 시험: 이름 읽기, 본관·성씨·공통 순서, 번갈아 틀기, 전투 뒤 이어 틀기, 곡이 없을 때.
## 곡은 짧은 소리를 user:// 폴더에 만들어 쓴다. 실행: godot --headless --path . --script res://tests/bgm_test.gd
## 넣어 둔 진짜 곡 목록만 보려면 뒤에 -- list

const D := "user://bgm_test/"
var bad := 0
var Bgm
var Game
var GameData

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		bad += 1

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int = 3) -> void:
	for i in n:
		await process_frame

func use(files: Array) -> void:
	for f in DirAccess.get_files_at(D):
		DirAccess.remove_absolute(D + f)
	for f in files:
		var w = AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = 8000
		var b = PackedByteArray()
		b.resize(8000 * 2 * 20)     # 20초
		w.data = b
		w.save_to_wav(D + f)
	Bgm.scan()
	Bgm.key = ""
	Bgm.now = ""
	Bgm._memory.clear()
	Bgm.refresh()
	await frames()

func _run() -> void:
	Bgm = root.get_node("Bgm")
	Game = root.get_node("Game")
	GameData = root.get_node("GameData")
	if "list" in OS.get_cmdline_user_args():
		for k in Bgm.songs:
			for s in Bgm.songs[k]:
				var st = Bgm._load(s["path"])
				print("%s: %s %.1f초" % [k, s["label"], st.get_length() if st != null else -1.0])
		print(Bgm.status())
		quit()
		return
	# 이름 읽기
	for x in [["김_1.ogg", "김", 1], ["김_경주_2.mp3", "김_경주", 2], ["김.ogg", "김", 1], ["김_경주.ogg", "김_경주", 1], [" 부여 _ 10.OGG", "부여", 10],
			["\u1100\u1175\u11B7_\u1100\u1167\u11BC\u110C\u116E_1.ogg", "김_경주", 1]]:
		var p: Dictionary = Bgm.parse(x[0])
		check(p.get("key") == x[1] and p.get("n") == x[2], "이름 %s → %s" % [x[0], p])
	for x in ["1_김.ogg", "김__1.ogg", "김_경주_새곡_1.ogg"]:
		check(Bgm.parse(x).is_empty(), "알아볼 수 없는 이름 %s" % x)

	DirAccess.make_dir_recursive_absolute(D)
	Bgm.dir = D
	change_scene_to_file("res://scenes/main.tscn")
	await frames(5)
	var main = current_scene

	# 곡이 하나도 없을 때
	await use([])
	check(Bgm.key == "" and Bgm.now == "", "시작 화면, 곡 없음")
	Game.new_game("silla", GameData.DEFAULT_ERA)
	main._enter_game()
	Bgm.scene("battle")
	await frames()
	Bgm.next()
	check(Bgm.now == "", "게임과 전투, 곡 없음")

	# 공통 곡만
	Bgm.scene("title")
	await use(["공통_1.wav"])
	check(Bgm.now == "공통_1", "시작 곡이 없으면 공통")
	Bgm.scene("game")
	await frames()
	check(Bgm.now == "공통_1", "성씨 곡이 없으면 공통")

	# 신라(김씨 왕, 경주): 성씨 곡 → 본관 곡
	await use(["공통_1.wav", "김_2.wav", "김_1.wav", "김_10.wav", "부여_1.wav", "시작_1.wav", "이상한이름_1.wav"])
	check(Bgm.now == "김_1", "신라 왕 → %s" % Bgm.now)
	check(Bgm.strange == ["이상한이름_1.wav"], "모르는 성씨 알림")
	Bgm.next(); check(Bgm.now == "김_2", "다음 → 김_2")
	Bgm.next(); check(Bgm.now == "김_10", "번호 순서 (10은 2 다음)")
	Bgm.next(); check(Bgm.now == "김_1", "처음으로 돌아옴")
	# 곡이 끝나 갈 때 저절로 넘어간다
	Bgm._players[Bgm._cur].seek(18.5)
	for i in 400:
		await process_frame
		if Bgm.now != "김_1":
			break
		OS.delay_msec(5)
	check(Bgm.now == "김_2", "곡이 끝나면 다음 곡")
	await use(["김_1.wav", "김_경주_1.wav", "전투_1.wav", "부여_1.wav", "고_고구려_1.wav", "공통_1.wav"])
	check(Bgm.now == "김_경주_1", "본관 곡이 먼저")

	# 전투: 끝나면 듣던 자리에서 잇는다. 잇단 전투 사이에는 바뀌지 않는다
	Bgm._players[Bgm._cur].seek(9.0)
	await frames()
	Bgm.scene("battle")
	await frames()
	check(Bgm.now == "전투_1", "전투 곡")
	var pl = Bgm._players[Bgm._cur]
	Bgm.scene("game")
	Bgm.scene("battle")
	await frames()
	check(Bgm._players[Bgm._cur] == pl, "잇단 전투에서 곡이 끊기지 않음")
	Bgm.scene("game")
	await frames()
	check(Bgm.now == "김_경주_1" and Bgm._memory["김_경주"][1] >= 8.5, "전투 뒤 %.1f초부터 이음" % Bgm._memory["김_경주"][1])

	# 나라가 바뀌면 그 왕의 성씨
	Game.new_game("baekje", GameData.DEFAULT_ERA)
	await frames()
	check(Bgm.now == "부여_1", "백제 → 부여씨")
	Game.new_game("goguryeo", GameData.DEFAULT_ERA)
	await frames()
	check(Bgm.now == "고_고구려_1", "고구려 → 고씨")
	Game.new_game("gaya", GameData.DEFAULT_ERA)
	await frames()
	check(Bgm.now == "공통_1", "가문이 없는 왕 → 공통")
	# 가문 모드: 왕이 아니라 주인공의 성씨. 새 가문은 고향 성 이름이 본관 자리
	Game.new_game("silla", GameData.DEFAULT_ERA)
	var city: Dictionary = Game.cities_of("silla")[0]
	var hid: String = Game.found_clan("부여", "commoner", city["id"])
	Game.start_clan(Game.people[hid]["clan"], hid)
	await frames()
	check(Bgm.now == "부여_1", "신라에 사는 부여씨 주인공 → 부여씨")
	check(Bgm.clan_keys(Game.people[hid]["clan"])[0] == "부여_" + city["name"], "새 가문의 본관 자리")
	# 조선: 정(鄭)과 정(丁)
	GameData.load_era("goryeo")
	check(Bgm.clan_keys("gyeongwon_lee") == ["이_경원", "이_인주", "이"], "본관의 다른 이름")
	GameData.load_era("joseon")
	check(Bgm.clan_keys("naju_jeong")[0] == "정_나주" and Bgm.clan_keys("bonghwa_jeong")[0] == "정_봉화", "나주 정씨와 봉화 정씨")
	# 깨진 파일은 건너뛴다
	await use([])
	var f = FileAccess.open(D + "공통_1.ogg", FileAccess.WRITE)
	f.store_string("노래가 아님")
	f.close()
	Bgm.scan()
	Bgm.scene("title")
	await frames()
	check(Bgm.now == "", "깨진 파일")
	# 음량은 효과음과 따로
	var v: float = Bgm.volume
	var e = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects"))
	Bgm.set_volume(0.1)
	check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) + 20) < 0.1 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")) == e, "음량 따로")
	Bgm.set_volume(v)
	for x in DirAccess.get_files_at(D):
		DirAccess.remove_absolute(D + x)
	DirAccess.remove_absolute(D)
	print("배경 음악 시험 ", "통과" if bad == 0 else "실패 %d개" % bad)
	quit(1 if bad else 0)
