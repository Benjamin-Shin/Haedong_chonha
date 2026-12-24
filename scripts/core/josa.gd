class_name Josa
extends RefCounted
## 앞말에 맞는 조사 고르기. 이름이나 숫자를 끼워 넣는 글은 조사를 "%s을(를)"처럼 표시로 적고, 보여 주기 전에 fix()를 거친다.
## 기록·연표·사건·대화 상자는 저마다 fix()를 부르므로 글을 쓰는 쪽은 표시만 적으면 된다. 쓰는 법은 docs/josa.md.

## 표시 → [받침이 있을 때, 없을 때]
const MARKS := {
	"을(를)": ["을", "를"], "은(는)": ["은", "는"], "이(가)": ["이", "가"], "과(와)": ["과", "와"],
	"(으)로": ["으로", "로"], "(이)": ["이", ""],
}
const RIEUL := 8                            # 종성 ㄹ: '(으)로'는 받침이 없을 때처럼 '로'가 된다
const QUOTES := "'\"’”」』》〉"
const DIGITS := [1, 8, 0, 1, 0, 0, 1, 8, 8, 0]   # 영 일 이 삼 사 오 육 칠 팔 구의 받침 (십·백·천·만도 0처럼 받침이 있다)
const LETTERS := {"L": 8, "M": 1, "N": 1, "R": 8}   # 엘 엠 엔 알


static func fix(text: String) -> String:
	if not "(" in text:
		return text
	for m in MARKS:
		var i := text.find(m)
		while i >= 0:
			var end := _word_end(text, i - 1)
			if end < 0:
				i = text.find(m, i + 1)
				continue
			var tail := _tail(text[end])
			var closed: bool = tail > 0 and not (m == "(으)로" and tail == RIEUL)
			var w: String = MARKS[m][0 if closed else 1]
			text = text.substr(0, i) + w + text.substr(i + m.length())
			i = text.find(m, i + w.length())
	return text


## 조사가 붙는 글자의 자리. 닫는 따옴표, 굵은 글씨 같은 태그([/b]), 괄호로 덧붙인 말은 건너뛴다. 붙을 말이 없으면 -1
static func _word_end(text: String, j: int) -> int:
	while j >= 0:
		var ch := text[j]
		var open := -1
		if ch == ")":
			open = text.rfind("(", j)
		elif ch == "]":
			open = text.rfind("[", j)
		if open > 0:
			j = open - 1
		elif ch in QUOTES:
			j -= 1
		else:
			return -1 if ch in " \n\t" else j
	return -1


## 종성 번호 (0이면 받침 없음)
static func _tail(ch: String) -> int:
	var u := ch.unicode_at(0)
	if u >= 0xAC00 and u <= 0xD7A3:
		return (u - 0xAC00) % 28
	if u >= 0x30 and u <= 0x39:
		return DIGITS[u - 0x30]
	return LETTERS.get(ch.to_upper(), 0)
