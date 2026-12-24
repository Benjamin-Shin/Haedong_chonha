extends SceneTree
## 조사: 규칙, 코드에 굳어 있는 조사, 기록과 사건 글에 남은 표시.
## godot --headless --path . --script res://tests/josa_test.gd

const CASES := {
	"등주을(를) 함락하다": "등주를 함락하다", "통일을(를) 이루다": "통일을 이루다", "성왕은(는) 북제이(가)": "성왕은 북제가",
	"서울(으)로 도읍(으)로 경주(으)로": "서울로 도읍으로 경주로", "돌궐과(와) 고려과(와)": "돌궐과 고려와",
	"등주(도읍)을(를)": "등주(도읍)를", "[b]평양[/b]을(를)": "[b]평양[/b]을", "'자동차'(으)로 「삼국」이(가)": "'자동차'로 「삼국」이",
	"금 120이(가) 금 45이(가) 금 7(으)로 금 1,000(으)로": "금 120이 금 45가 금 7로 금 1,000으로", "50%을(를)": "50%를",
	"'벽파'(이)라고 '청람'(이)라고": "'벽파'라고 '청람'이라고", "AI을(를) LNG은(는) KTX과(와) SM이(가)": "AI를 LNG는 KTX와 SM이",
	"남북국시대(676–935)(으)로": "남북국시대(676–935)로", "을(를)": "을(를)", "표시 없는 글 (괄호)": "표시 없는 글 (괄호)",
}
## 끼워 넣는 말의 받침이 늘 같아서 조사를 그대로 적어도 되는 곳
const FIXED_OK := ["%s이 이미 최고치"]

var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for k in CASES:
		_check(Josa.fix(k) == CASES[k], "%s → %s (바라는 글 %s)" % [k, Josa.fix(k), CASES[k]])
	_scan("res://scripts")
	_scripts()
	_play()
	print("JOSA_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(0 if bad == 0 else 1)

## 이름이나 숫자 바로 뒤에 조사를 하나로 적은 코드 ("%s을")
func _scan(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(d))
	var re := RegEx.create_from_string("%[sd](\\[/\\w+\\])?(을|를|은|는|이|가|과|와|으로|로)(?=[ ,.!?\"\\\\]|의 )")
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() != "gd":
			continue
		var n := 0
		for line in FileAccess.get_file_as_string(dir.path_join(f)).split("\n"):
			n += 1
			if not line.strip_edges().begins_with("#") and re.search(line) != null and not FIXED_OK.any(func(x): return x in line):
				_check(false, "조사가 굳어 있다 %s:%d %s" % [f, n, line.strip_edges().left(110)])

## 사건 글: 끼워 넣는 자리({took} 등) 뒤의 조사
func _scripts() -> void:
	var re := RegEx.create_from_string("\\{\\w+(:\\w+)?\\}(을|를|은|는|이|가|과|와|으로|로)(?=[ ,.!?\"])")
	for d in DirAccess.get_directories_at("res://data"):
		for f in DirAccess.get_files_at("res://data/" + d):
			if f.get_extension() == "json":
				for m in re.search_all(FileAccess.get_file_as_string("res://data/%s/%s" % [d, f])):
					_check(false, "조사가 굳어 있다 %s/%s %s" % [d, f, m.get_string()])

## 여러 시대를 컴퓨터끼리 두고 기록, 연표, 사건 글에 표시가 남는지 본다
func _play() -> void:
	var G = root.get_node("Game")
	var mark := RegEx.create_from_string("을\\(를\\)|은\\(는\\)|이\\(가\\)|과\\(와\\)|\\(으\\)로|\\(이\\)")
	var seen := 0
	for e in [["four_kingdoms", "goguryeo"], ["north_south", "silla"], ["goryeo", "goryeo"], ["joseon", "joseon"]]:
		G.new_game(e[1], e[0])
		for i in 120:
			if G.over or G.era_end != "":
				break
			G.end_turn()
			for x in G.log_lines.map(func(l): return l["t"]) + G.stories.map(func(s): return s["title"] + " " + " ".join(s["lines"].map(func(l): return l["text"]))):
				seen += 1
				_check(mark.search(x) == null, "표시가 남았다: " + x)
			G.stories.clear()
			G.log_lines.clear()
			while not G.pending_choices.is_empty():
				G.resolve_fork(G.pending_choices[0], 0)
		for c in G.chron:
			_check(mark.search(c["t"]) == null, "연표에 표시가 남았다: " + c["t"])
	print("살펴본 글 ", seen)
