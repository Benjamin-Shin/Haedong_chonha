extends SceneTree
## 다국어: 언어를 바꿔도 저장되는 글은 한국어인가, 이름·수·끼워 넣은 글이 제대로 옮겨지는가, 번역 파일에 빠진 자리가 없는가.
## godot --headless --path . --script res://tests/i18n_test.gd

const CASES := {
	"en": {
		"민영환, 을사늑약에 항거해 자결했다.": "Min Yeonghwan took his own life in protest at the Eulsa Treaty.", "전주 이씨 · 하급 관리 이재면": "Yi of Jeonju · Junior official Yi Jaemyeon", "알렉세이 쿠로파트킨이 러시아에 출사했다.": "Aleksey Kuropatkin entered the service of Russia.",
		"551년 봄 · 사국시대": "Spring 551 · The Four Kingdoms", "김유신": "Kim Yusin", "1.9만": "19k", "120억": "12B", "난이도 매우 어려움": "Difficulty: Very Hard",
		"고구려": "Goguryeo", "가을 추수로 군량 27384를 거두었다.": "", "김철수": "Kim Cheolsu"},
	"ja": {
		"민영환, 을사늑약에 항거해 자결했다.": "閔泳煥、乙巳勒約に抗して自決した。", "전주 이씨 · 하급 관리 이재면": "", "알렉세이 쿠로파트킨이 러시아에 출사했다.": "アレクセイ・クロパトキンがロシアに出仕した。",
		"고구려": "高句麗", "김유신": "金庾信", "백제가 신라의 한성을 점령했다.": "", "1.9만": "1.9万"},
	"zh": {
		"민영환, 을사늑약에 항거해 자결했다.": "闵泳焕为抗议乙巳勒约而自尽。", "전주 이씨 · 하급 관리 이재면": "", "알렉세이 쿠로파트킨이 러시아에 출사했다.": "阿列克谢·库罗帕特金出仕俄罗斯。",
		"고구려": "高句丽", "김유신": "金庾信", "을지문덕": "乙支文德", "백제가 신라의 한성을 점령했다.": ""},
}
var bad := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)

func _initialize() -> void:
	_run.call_deferred()

## 백과: 소개는 모두, 한 사람의 화면 전체는 서른 명마다 하나씩 본다. 한국어나 채우지 못한 자리가 남으면 안 된다.
func _encyclopedia(l: String) -> void:
	var gd = root.get_node("GameData")
	var ui = load("res://scripts/ui/main.gd").new()
	var n := 0
	for era in gd.eras:
		if not gd.era_ready(era["id"]):
			continue
		gd.pack_def(era["id"], "people", "")
		var all: Dictionary = gd._packs[era["id"]]["people"]
		for id in all:
			var p: Dictionary = all[id]
			if str(p.get("bio", "")) == "":
				continue
			n += 1
			var text: String = p["bio"] if n % 30 != 0 else ui._enc_person({"era": era["id"], "id": id, "name": p["name"], "y": 560, "how": "이야기를 나눔"})
			var r := I18n.t(text)
			_check(not I18n.has_hangul(r) and not "%s" in r and not "{0}" in r, "%s 백과 %s: %s" % [l, p["name"], r])
	_check(n > 9000, "백과에 실린 소개 %d" % n)
	ui.free()

func _run() -> void:
	await process_frame
	var Lang = root.get_node("Lang")
	var G = root.get_node("Game")
	_check(I18n.lang == "ko" and I18n.t("고구려") == "고구려", "시험은 한국어로 시작한다")
	G.new_game("goguryeo")
	G.add_log("사비를 함락했다.", "good")
	for l in CASES:
		var t0 := Time.get_ticks_msec()
		I18n.set_lang(l)
		var ms := Time.get_ticks_msec() - t0
		_check(ms < 3000, "%s 읽는 데 %d ms" % [l, ms])
		for k in CASES[l]:
			var r := I18n.t(k)
			_check(r == CASES[l][k] if CASES[l][k] != "" else not I18n.has_hangul(r), "%s %s → %s" % [l, k, r])
		# 화면의 글은 고도가 스스로 바꾸고, 글 자체는 한국어로 남는다
		var b := Button.new()
		b.text = "턴 종료"
		root.add_child(b)
		_check(b.text == "턴 종료" and b.atr(b.text) != b.text, "단추 글 %s" % l)
		b.free()
		_check(I18n.t("이런 글은 번역에 아직 없어서 그대로 나와야 한다") == "이런 글은 번역에 아직 없어서 그대로 나와야 한다", "없는 글은 한국어로")
		for i in 40:
			_check(not I18n.has_hangul(I18n.t(G._heir_name("silla_kim", i % 2 == 0))), "%s 지어낸 이름" % l)
		_encyclopedia(l)
		var two := [I18n.tagged("성씨", "정(鄭)"), I18n.tagged("성씨", "정(丁)"), I18n.tagged("본관", "정주")]
		_check(two[0] != two[1] and not two.any(func(x): return I18n.has_hangul(x)), "성과 본관 %s %s" % [l, two])
		_check(I18n.known("김유신", I18n.t("김유신").left(2)), "이름으로 찾기 %s" % l)
	_check(G.log_lines[-1]["t"] == "사비를 함락했다.", "기록은 한국어로 남는다")
	var given := Naming.full("みなと", {"pre": "", "given": "", "post": "", "style": "kr", "max": 8})
	_check(given == "みなと", "가나 이름 %s" % given)
	I18n.set_lang("ko")
	_check(I18n.t("고구려") == "고구려" and I18n.it == null, "한국어로 돌아온다")
	_check(Lang.row().get_child_count() == I18n.LANGS.size(), "언어 단추")
	print("I18N_TEST ", "OK" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad > 0 else 0)
