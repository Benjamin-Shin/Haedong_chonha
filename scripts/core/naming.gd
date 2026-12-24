class_name Naming
extends RefCounted
## 우리 가문에 태어난 가상 인물의 이름을 플레이어가 지을 때 쓰는 규칙. 설명은 docs/clan_mode.md.
## 성씨와 뒤에 붙는 칭호(황자·황녀)는 가문을 따르고, 플레이어는 가운데 이름만 짓는다.

const MAX_KR := 4      # 성씨를 뺀 이름의 글자 수
const MAX_OTHER := 8   # 일본·북방 이름


## 이름을 {pre, given, post, style, max}로 나눈다. pre + given + post가 온전한 이름이다.
static func parts(full: String, surname: String, style: String = "kr") -> Dictionary:
	var pre := surname if full.begins_with(surname) else ""
	var post := ""
	if style == "jp_royal":
		for s in [" 황자", " 황녀"]:
			if full.ends_with(s):
				post = s
	return {"pre": pre, "given": full.substr(pre.length(), full.length() - pre.length() - post.length()), "post": post, "style": style,
		"max": MAX_KR if style == "kr" and I18n.lang == "ko" else MAX_OTHER}


## 친 글을 이름으로 다듬는다. 한글·한자·가나·로마자만 남기고, 성씨까지 쳤으면 뗀다. 쓸 글자가 없으면 "".
static func clean(text: String, p: Dictionary) -> String:
	var s := ""
	for ch in text:
		var u := ch.unicode_at(0)
		if u >= 0xAC00 and u <= 0xD7A3 or u >= 0x4E00 and u <= 0x9FFF or u >= 0x3041 and u <= 0x30FC or u >= 0x41 and u <= 0x5A or u >= 0x61 and u <= 0x7A:
			s += ch
	var sur: String = p["pre"].strip_edges()
	if sur != "" and s.begins_with(sur) and s.length() >= sur.length() + 2:
		s = s.substr(sur.length())
	return s.left(p["max"])


## 지은 이름을 온전한 이름으로. 쓸 글자가 없으면 "".
static func full(text: String, p: Dictionary) -> String:
	var s := clean(text, p)
	return p["pre"] + s + p["post"] if s != "" else ""
