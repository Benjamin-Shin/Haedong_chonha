"""사료 이름과 백과의 짧은 글 번역 만들기: data/i18n/bio_sources.json을 새로 쓴다.

  python3 tools/i18n_sources.py          data/i18n/bio_sources.json을 새로 쓴다
  python3 tools/i18n_sources.py left     풀리지 않는 사료 이름을 적는다

사료 이름은 "책 권N 편 사람 N년"을 표로 나누어 옮긴다. 표는 tools/i18n_names/에 있다.
  books.txt      책과 비석 (한국어¦한자¦영어)
  pens.txt       문집의 호, 일기 이름 (한국어=한자)
  sections.txt   정사의 편과 왕·황제 (한국어¦한자¦영어). 책마다 다른 것은 앞에 책 이름을 붙인다
  lives.txt      중국 정사 열전의 사람 (한국어=한자=영어)
  bio_notes.txt  성씨 설명, 참고 글, 다른 이름, 신분 (한국어¦영어¦일본어¦중국어)
"""
import glob
import json
import os
import re
import sys

from i18n import OUT, ROOT, write
from i18n_names import HERE, english, ja, roman, zh
from i18n_offices import WORDS, place, rows

NAMU = "한국민족문화대백과사전 '%s'"
STEMS = dict(zip("갑을병정무기경신임계", "甲乙丙丁戊己庚辛壬癸"))
BRANCHES = dict(zip("자축인묘진사오미신유술해", "子丑寅卯辰巳午未申酉戌亥"))
ERAS = {"선광": ("宣光", "Xuanguang"), "정덕": ("正德", "Zhengde"), "가정": ("嘉靖", "Jiajing"), "융경": ("隆慶", "Longqing"), "만력": ("萬曆", "Wanli"),
        "천계": ("天啓", "Tianqi"), "숭정기원후": ("崇禎紀元後", "after Chongzhen"), "숭정": ("崇禎", "Chongzhen"), "성상": ("聖上", "Reign")}
# 과거 급제자 명단에 나오는 말
EXAM = [("숙종대왕부태묘", "肅宗大王祔太廟"), ("문생진", "文生進"), ("생원진사", "生員進士"), ("문무과", "文武科"), ("문무", "文武"), ("종계", "宗系"), ("사마", "司馬"), ("증광", "增廣"),
        ("별시", "別試"), ("추별시", "秋別試"), ("식년", "式年"), ("사시", "司試"), ("방목", "榜目"), ("원년", "元年"), ("초", "初"), ("윤", "閏"), ("월", "月"), ("일", "日"), ("년", "年"),
        ("시", "試"), ("추", "秋"), ("오", "五"), ("십", "十"), ("육", "六"), ("식", "式"), ("○", "○"), ("병술", "丙戌")]


def table(name, sep="¦"):
    out = {}
    for line in open(os.path.join(HERE, name), encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        for w in [line] if sep == "¦" else line.split() if name == "pens.txt" else re.findall(r"\S+?=\S+?=.+?(?= \S+=|$)", line):
            p = w.split(sep)
            out[p[0]] = p[1:]
    return out


BOOKS, PENS, SECTIONS, LIVES = table("books.txt"), table("pens.txt", "="), table("sections.txt"), table("lives.txt", "=")
KNOWN = {}                           # 이미 있는 인물 이름 번역
for _f in ("people_foreign.json", "people.json"):
    KNOWN.update(json.load(open(os.path.join(OUT, _f), encoding="utf-8")))


def cjk(h):
    return [ja(h), zh(h)]


def roster(s):
    """과거 급제자 명단: "만력12년갑신추별시문무방목" """
    if not s.endswith("방목"):
        return None
    x, h, era = s, "", None
    for k, (e, en) in ERAS.items():
        m = re.match(k + r"(\d*)", x)
        if m:
            era, h, x = en, e, x[len(k):]
            break
    years = re.search(r"\d+", x)
    y = years[0] if years else ""
    ganji = None
    while x:
        a = STEMS.get(x[0]) and x[1:2] in BRANCHES and STEMS[x[0]] + BRANCHES[x[1]]
        w = next((p for p in EXAM if x.startswith(p[0])), None)
        if a and not ganji:
            ganji, h, x = place(x[:2]), h + a, x[2:]
        elif w:
            h, x = h + w[1], x[len(w[0]):]
        elif re.match(r"[\d\[\]【】]", x):
            h, x = h + x[0], x[1:]
        elif x[0] in BRANCHES:
            h, x = h + BRANCHES[x[0]], x[1:]
        else:
            return None
    kind = "Examination Roster" if "문무" in s or "사마" not in s and "생원" not in s and "문생진" not in s else "Licentiate Examination Roster"
    when = [w for w in ("%s %s" % (era, y or "5" if y or "오년" in s else "") if era and era != "Reign" else "", (ganji or "") + " year" if ganji else "") if w]
    return [kind + "".join(", " + w.strip() for w in when)] + cjk(h)


def book(s):
    if s in BOOKS:
        h, en, *more = BOOKS[s]
        return [en, h, more[0]] if more else [en] + cjk(h)
    m = re.fullmatch(r"(.+) ?(묘지명|묘지)", s)
    if m:
        w = person(m[1].strip())
        k = ["墓誌銘" if m[2] == "묘지명" else "墓誌"]
        return w and ["Epitaph of " + w[0], w[1] + " " + ja(k[0]), w[2] + " " + zh(k[0])]
    m = re.fullmatch(r"([가-힣]+?)(군|부|현)?읍지", s)
    if m:
        w = WORDS.get(m[1]) or [({"관북": "關北", "관서": "關西", "단성": "丹城"}.get(m[1]), "")]
        if w[0][0]:
            h = w[0][0] + {"군": "郡", "부": "府", "현": "縣", None: ""}[m[2]] + "邑誌"
            return ["Gazetteer of " + place(m[1])] + cjk(h)
        return ["Gazetteer of " + place(m[1]), place(m[1]) + "邑誌", place(m[1]) + "邑志"]
    if s in PENS:
        return ["Diary: " + place(s[:-2]) + " Ilgi"] + cjk(PENS[s][0])
    m = re.fullmatch(r"(국역 )?([가-힣]+?)(선생|공)?(문집|일기)", s)
    if m:
        pen, k = m[2], {"문집": "文集", "일기": "日記"}[m[4]]
        en = ("Diary of " if m[4] == "일기" else "Collected Works of ") + place(pen)
        t = {"선생": "先生", "공": "公", None: ""}[m[3]] + k
        if m[1]:
            en += ", Korean translation"
        pre = "國譯 " if m[1] else ""
        if pen in PENS:
            return [en] + cjk(pre + PENS[pen][0] + t)
        return [en, place(pen) + " " + ja(t), place(pen) + " " + zh(t)]
    return roster(s)


KOREAN = json.load(open(os.path.join(OUT, "people.json"), encoding="utf-8"))
CITED = {}                           # (사료 이름, 사람 이름) → 한자. 이름이 같은 사람이 많아 그 사료를 단 사람에게서 먼저 찾는다
HANJA = {}                           # (나라, 이름) → 한자
COUNTRY = {"고려사": ("goryeo", "later_three", "balhae"), "삼국사기": ("silla", "goguryeo", "baekje", "gaya", "later_three"), "삼국유사": ("silla", "goguryeo", "baekje", "gaya", "later_three"), "조선왕조실록": ("joseon",)}


def person(n, bk="", src=""):
    b = bk.split(" ")[0]
    h = CITED.get((src, n)) or next((HANJA[c, n] for c in COUNTRY.get(b, ()) if (c, n) in HANJA), None)
    if h and re.fullmatch("[一-鿿㐀-䶿𠀀-𯿿]+", h):
        if h[-1] in "宗祖" and len(n) == 2:
            return [place(n)] + cjk(h)
        if n in KOREAN and KOREAN[n][1:] == cjk(h):
            return KOREAN[n]
        return [english(n, 1)] + cjk(h)
    if n in LIVES:
        return [LIVES[n][1]] + cjk(LIVES[n][0])
    if n in KNOWN:
        return KNOWN[n]
    h = next((h for (_, k), h in HANJA.items() if k == n), None)
    return h and [english(n, 1)] + cjk(h)


def section(s, bk, src=""):
    """책 이름 뒤의 말. 모르면 None"""
    s = s.strip()
    if not s:
        return ["", "", ""]
    for k in (bk + " " + s, s):
        if k in SECTIONS:
            return [SECTIONS[k][1]] + cjk(SECTIONS[k][0])
    m = re.fullmatch(r"(\d+)(?:[–~](\d+))?년", s)
    if m:
        y = m[1] + ("–" + m[2] if m[2] else "")
        return [("years " if m[2] else "year ") + y, y + "年", y + "年"]
    m = re.fullmatch(r"권(\d+(?:·\d+)*)", s)
    if m:
        return ["vol. " + m[1].replace("·", ", "), "巻" + m[1].replace("·", "・"), "卷" + m[1]]
    m = re.fullmatch(r"열전(\d+)", s)
    if m:
        return ["biographies " + m[1], "列伝" + m[1], "列传" + m[1]]
    if s == "하":
        return ["part 3", "下", "下"]
    if s == "부":
        return ["with", "附", "附"]
    if s in SECTIONS:
        return [SECTIONS[s][1]] + cjk(SECTIONS[s][0])
    w = person(s, bk, src) or bk == "조선왕조실록" and book(s)
    if w:
        return list(w)
    if s.endswith("전"):
        w = person(s[:-1], bk, src)
        if w:
            return [w[0], w[1] + "伝", w[2] + "传"]
    if re.fullmatch(r"\S+ (이사금|마립간)", s):
        return section(s.replace(" ", ""), bk, src)
    # 가장 긴 앞부분부터 떼어 본다
    for m in reversed(list(re.finditer(" ", s))):
        a, b = section(s[:m.start()], bk, src), section(s[m.end():], bk, src)
        if a and b:
            sep = " " if s[:m.start()].endswith(" 부") or s[:m.start()] == "부" else ", "
            return [a[0] + sep + b[0], a[1] + " " + b[1], a[2] + " " + b[2]]
    if "·" in s:
        parts = [section(x, bk, src) for x in s.split("·")]
        if None not in parts:
            p = list(zip(*parts))
            return [" and ".join(p[0]), "・".join(p[1]), "·".join(p[2])]
    return None


def source(s, src=""):
    s = s.strip()
    src = src or s
    w = book(s)
    if w:
        return w
    m = re.fullmatch(r"(.+)\((원문 대조 못 함)\)", s)
    if m:
        w = source(m[1], src)
        return w and [w[0] + " (original text not checked)", w[1] + "（原文未照合）", w[2] + "（未核对原文）"]
    for m in reversed(list(re.finditer(" ", s))):
        bk = s[:m.start()]
        a = book(bk)
        b = a and section(s[m.end():], bk, src)
        if b:
            return [a[0] + ", " + b[0], a[1] + " " + b[1], a[2] + " " + b[2]]
    for m in re.finditer("·", s):
        a, b = source(s[:m.start()], src), source(s[m.end():], src)
        if a and b:
            return [a[0] + "; " + b[0], a[1] + "・" + b[1], a[2] + "·" + b[2]]
    return None


def walk(o, out):
    if isinstance(o, dict):
        if o.get("name") and o.get("hanja") and re.fullmatch("[가-힣]{2,4}", str(o["name"])):
            HANJA.setdefault((o.get("country", ""), o["name"]), o["hanja"])
            for x in o.get("sources") or []:
                CITED.setdefault((x, o["name"]), o["hanja"])
        if isinstance(o.get("sources"), list):
            out.update(dict.fromkeys(x for x in o["sources"] if isinstance(x, str)))
        for v in o.values():
            walk(v, out)
    elif isinstance(o, list):
        for v in o:
            walk(v, out)


def main():
    src, left, out = {}, [], {}
    for f in sorted(glob.glob(os.path.join(ROOT, "data/era_*/people*.json")) + glob.glob(os.path.join(ROOT, "data/world/names/*.json")) + glob.glob(os.path.join(ROOT, "data/world/*.json"))):
        walk(json.load(open(f, encoding="utf-8")), src)
    have = json.load(open(os.path.join(OUT, "sources.json"), encoding="utf-8"))
    for s in src:
        if s in have or not re.search("[가-힣]", s) or re.fullmatch(NAMU % ".+", s):
            continue
        w = source(s)
        if w:
            out[s] = w
        else:
            left.append(s)
    if len(sys.argv) > 1 and sys.argv[1] == "left":
        print("\n".join(left))
        return
    out[NAMU] = ["Encyclopedia of Korean Culture, “{0}”", "韓国民族文化大百科事典「{0}」", "韩国民族文化大百科全书“{0}”"]
    for p in rows("bio_notes.txt"):
        out[p[0]] = p[1:]
    # 본관과 성은 사람 이름과 겹치므로(정주, 한수) 앞에 무엇인지 붙여 둔다. I18n.tagged가 찾는다
    pairs = {(s["surname"], s.get("hanja")): 1 for s in json.load(open(os.path.join(ROOT, "data/world/surnames.json"), encoding="utf-8"))["surnames"]}
    for (_, n), h in HANJA.items():
        for i in (1, 2):
            if n[:i] in KNOWN_SUR and len(h) == len(n) > i:
                pairs[n[:i], h[:i]] = 1
    for k, h in pairs:
        if h:
            out["성씨 %s(%s)" % (k, h)] = ["%s (%s)" % (KNOWN_SUR.get(k, place(k)), h), ja(h) + "氏", zh(h) + "氏"]
        else:
            out["성씨 " + k] = ["(royal house of Daegaya)", "（大伽倻王室）", "（大伽倻王室）"]
    out["성씨 류·유(柳)"] = ["Ryu/Yu (柳)", "柳氏", "柳氏"]
    for b in seats():
        w = [WORDS.get(x) for x in re.findall("[가-힣]+", b)]
        if b in ("안동김씨", "경주최씨"):
            out["본관 " + b] = {"안동김씨": ["Andong Kim", "安東金氏", "安东金氏"], "경주최씨": ["Gyeongju Choe", "慶州崔氏", "庆州崔氏"]}[b]
            continue
        h = re.search(r"\(([一-鿿]+)\)", b)
        if not all(w):
            left.append("본관 " + b)
            continue
        n = [place(x) for x in re.findall("[가-힣]+", b)]
        c = [x[0][0] for x in w]
        if h:
            c = [h[1]]
        out["본관 " + b] = [n[0] + (" (%s)" % (h[1] if h else n[1]) if len(n) > 1 or h else ""), ja(c[0]) + ("（%s）" % ja(c[1]) if len(c) > 1 else ""), zh(c[0]) + ("（%s）" % zh(c[1]) if len(c) > 1 else "")]
    out.update(families(out))
    write(os.path.join(OUT, "bio_sources.json"), out)
    print(len(out), "개, 못 옮긴 것", left)


KNOWN_SUR = {k: v[0] for k, v in json.load(open(os.path.join(OUT, "surnames.json"), encoding="utf-8")).items() if k[0] != "_"}


def families(out):
    """행적에 "본관은 청주."로 적힌 집안의 이름(청주 한씨). 가문 창이 쓴다 (scripts/core/houses.gd).
    같은 한글 성이 한자로는 여럿이므로(유: 柳·兪·劉) 그 본관 사람들의 한자 이름에서 가장 많은 것을 쓴다"""
    have = json.load(open(os.path.join(OUT, "world.json"), encoding="utf-8"))
    names = json.load(open(os.path.join(OUT, "people.json"), encoding="utf-8"))
    count = {}
    for f in sorted(glob.glob(os.path.join(ROOT, "data/era_*/people*.json"))):
        for p in json.load(open(f, encoding="utf-8")).get("people", []):
            m = re.search(r"본관은 ([가-힣]{1,4})\.", p.get("bio") or "")
            if not m:
                continue
            n = p["name"]
            sur = n[:2] if n[:2] in ("남궁", "황보", "선우", "제갈", "독고", "사공", "서문", "동방") else n[:1]
            han = names.get(n, ["", "", ""])
            ok = len(han[1]) == len(n) and not re.search("[가-힣]", han[1])
            c = count.setdefault((m.group(1), sur), {})
            pair = (han[1][:len(sur)], han[2][:len(sur)]) if ok else ("", "")
            c[pair] = c.get(pair, 0) + 1
    new = {}
    one = json.load(open(os.path.join(OUT, "surnames.json"), encoding="utf-8"))
    for (bon, sur), c in count.items():
        k = "%s %s씨" % (bon, sur)
        seat = out.get("본관 " + bon)
        c.pop(("", ""), None)
        if not c and sur in one:
            c = {(one[sur][1], one[sur][2]): 1}
        if k in have or not seat or sur not in KNOWN_SUR or not c:
            if k not in have:
                print("집안을 못 옮김:", k)
            continue
        h = max(c, key=c.get)
        new[k] = ["%s of %s" % (KNOWN_SUR[sur], seat[0]), seat[1] + h[0] + "氏", seat[2] + h[1] + "氏"]
    return new


def seats():
    out = {}

    def go(o):
        if isinstance(o, dict):
            if isinstance(o.get("bon"), str) and o["bon"]:
                out[o["bon"]] = 1
            for v in o.values():
                go(v)
        elif isinstance(o, list):
            for v in o:
                go(v)
    for f in sorted(glob.glob(os.path.join(ROOT, "data/**/*.json"), recursive=True)):
        if "i18n" not in f:
            go(json.load(open(f, encoding="utf-8")))
    return out


if __name__ == "__main__":
    main()
