"""인물 소개(bio) 번역 만들기: 백과에 나오는 소개 문장을 모두 옮겨 data/i18n/bios.json을 새로 쓴다.

  python3 tools/i18n_offices.py          data/i18n/bios.json을 새로 쓴다
  python3 tools/i18n_offices.py left     표로 풀리지 않는 문장을 적는다

"조선 후기의 문신.", "본관은 X.", "A·B를 지냈다.", "관련 사건: X.", "X의 아들."은 표를 이어 붙여 옮긴다. 손으로 쓴 표는 tools/i18n_names/에 있다.
  offices.txt       기관(한국어¦한자¦@영어)과 관직(한국어¦한자¦영어, {}는 기관이나 땅)
  counties.txt      고을과 본관 (이름=한자)
  office_fix.txt    표로 풀 수 없는 벼슬 (한국어¦영어¦일본어¦중국어)
  bio_words.txt     시대·신분·관련 사건 (한국어¦영어¦일본어¦중국어)
  bio_sentences.txt 나머지 소개 문장 (한국어¦영어¦일본어¦중국어)
벼슬 이름은 사람 이름이나 다른 말과 겹치므로(대장군, 한림) 낱말이 아니라 문장째로 적는다.
"""
import functools
import glob
import json
import os
import re
import sys

from i18n import OUT, ROOT, wide, write
from i18n_names import HERE, L, T, V, ja, zh

SENT = re.compile(r"(?<=[.])\s+")
KIN = {"아들": ("Son", "息子", "之子"), "딸": ("Daughter", "娘", "之女"), "손자": ("Grandson", "孫", "之孙"), "아우": ("Younger brother", "弟", "之弟"),
       "형": ("Elder brother", "兄", "之兄"), "증손": ("Great-grandson", "曾孫", "曾孙"), "현손": ("Great-great-grandson", "玄孫", "玄孙"),
       "아버지": ("Father", "父", "之父"), "사위": ("Son-in-law", "娘婿", "之婿"), "동생": ("Younger sibling", "弟", "之弟"),
       "후손": ("Descendant", "子孫", "后裔"), "부인": ("Wife", "夫人", "之妻"), "어머니": ("Mother", "母", "之母")}


def place(s):
    """땅 이름의 로마자: 국어의 로마자 표기법대로 소리가 바뀐 꼴을 적는다 (전라 → Jeolla)"""
    c = [(u // 588, u % 588 // 28, u % 28) for u in (ord(x) - 0xAC00 for x in s)]
    out = ""
    for i, (a, v, t) in enumerate(c):
        prev = c[i - 1][2] if i else 0
        first = L[a]
        if prev and a == 11:
            first = ""                                       # 받침이 넘어온다
        elif a == 5 and prev in (4, 8):
            first = "l"
        elif a == 5 and prev:
            first = "n"
        elif a == 2 and prev == 8:
            first = "l"
        out += first + V[v]
        nxt = c[i + 1][0] if i + 1 < len(c) else None
        end = T[t]
        if nxt == 11 and t:
            end = {1: "g", 7: "d", 8: "r", 17: "b", 19: "s", 22: "j"}.get(t, end)
        elif nxt in (2, 5, 6) and end in ("k", "t", "p"):
            end = {"k": "ng", "t": "n", "p": "m"}[end]
        elif nxt == 5 and t == 4:
            end = "l"
        out += end
    return out[:1].upper() + out[1:]


def rows(name):
    for line in open(os.path.join(HERE, name), encoding="utf-8"):
        if line.strip() and not line.startswith("#"):
            yield line.rstrip("\n").split("¦")


def load_table():
    words = {}
    for w in open(os.path.join(HERE, "counties.txt"), encoding="utf-8").read().split():
        k, h = w.split("=")
        words[k] = [(h, "@" + place(k))]
    for p in rows("offices.txt"):
        words.setdefault(p[0], []).append((p[1], p[2]))
    return words


WORDS = load_table()


# 관직 이름만으로 어느 기관인지 드러나는 것
SAME = [("Office of the Inspector-General", "Inspector"), ("Office of the Censor-General", "Censor"), ("Royal Secretariat", "Royal Secretary"), ("State Council", "State Council")]


@functools.lru_cache(None)
def parse(s):
    """말을 표의 낱말로 나눈다. 토막이 적을수록 좋고, 기관만 남고 관직이 없으면 나쁘다"""
    if not s:
        return (0, ())
    best = None
    for n in range(min(len(s), 24), 0, -1):
        for hanja, en in WORDS.get(s[:n], ()):
            rest = parse(s[n:])
            if rest is None:
                continue
            noun = en[0] in "@"
            cost = rest[0] + 10 + (3 if n == 1 or s[:n] in ("상서", "사도") and noun else 0) + (15 if noun and not rest[1] else 0)
            if noun and rest[1] and rest[1][0][1][0] == "@":
                cost += 4
            if not noun and en[0] not in "!+" and "{" in en and False:
                cost += 1
            if best is None or cost < best[0]:
                best = (cost, ((hanja, en),) + rest[1])
    return best


def english(parts):
    out, nouns, mods = [], [], ""
    for _, en in parts:
        if en[0] == "@":
            nouns.append(en[1:])
        elif en[0] == "!":
            mods += en[1:] + " "
        elif en[0] == "+":
            mods += "concurrent "
        elif en[0] == "(":
            if out:
                out[-1] += " " + en
        else:
            nouns = [n for n in nouns if not any(a in n and b in en for a, b in SAME)]
            if nouns:
                a = ", ".join(reversed(nouns))
                x = en.replace("{m}", a.replace("the Ministry of ", "", 1)).replace("{}", a)
                if "{" not in en:
                    x = en if a.split(",")[0] in en or a in en else "%s of %s" % (en, a)
            else:
                x = re.sub(r",? (?:of|in|to|for)(?: the)? \{m?\}(?: area)?", "", en)
            out.append(mods + x)
            nouns, mods = [], ""
    out += [n[0].upper() + n[1:] for n in nouns]
    t = " and ".join(out)
    t = re.sub(r"Assistant Magistrate of the (?!capital)", "Assistant Officer of the ", t)
    t = re.sub(r"Governor of the (?=\w+ Office|Office)", "Director of the ", t)
    t = re.sub(r"Junior Caretaker of the ", "Junior Clerk of the ", t)
    t = re.sub(r"^(.+) and Staff Officer$", r"Staff Officer to the \1", t)
    return t[:1].upper() + t[1:]


FIX = {p[0]: p[1:4] for p in rows("office_fix.txt")}
LORD = dict(x.split("=") for x in "감천=甘泉 길창=吉昌 낙창=樂昌 동산=東山 밀풍=密豐 보성=寶城 보안=保安 부천=富川 성산=星山 시령=始寧 영양=永陽 영월=寧越 영평=永平 의성=義城 익성=益城 진원=珍原 처인=處仁 "
            "청천=淸川 태안=泰安 해평=海平 화평=化平 회음=淮陰 회의=懷義 봉화=奉化 서원=西原 순흥=順興 영천=永川 오원=吳原 진원=珍原 철성=鐵城 청원=淸原 칠원=漆原 한양=漢陽 당성=唐城".split())
# 품계와 공신 칭호 (한자)
RANKS = dict(x.split("=") for x in "가선대부=嘉善大夫 가정대부=嘉靖大夫 간천대장군=幹天大將軍 광정대부=匡靖大夫 금자광록대부=金紫光祿大夫 돈용교위=敦勇校尉 보국숭록대부=輔國崇祿大夫 봉익대부=奉翊大夫 봉헌대부=奉憲大夫 "
             "선교랑=宣敎郞 선략장군=宣略將軍 선무랑=宣務郞 선무장군=宣武將軍 성록대부=成祿大夫 수덕대부=綏德大夫 순의대부=順義大夫 숭록대부=崇祿大夫 숭정대부=崇政大夫 승의랑=承議郞 승정대부=崇政大夫 어모장군=禦侮將軍 "
             "어모부장=禦侮副將 위용장군=威勇將軍 유록대부=綏祿大夫 자헌대부=資憲大夫 자의대부=資義大夫 절충장군=折衝將軍 정략장군=定略將軍 정의대부=正議大夫 정헌대부=正憲大夫 중의대부=中議大夫 창선대부=彰善大夫 충의교위=忠毅校尉 통사랑=通仕郞 "
             "통정대부=通政大夫 통헌대부=通憲大夫 통훈대부=通訓大夫 현록대부=顯祿大夫 승의랑=承議郞".split())
MERIT = dict(x.split("=") for x in "수성양절보리=輸誠亮節輔理 수성양절선력보리=輸誠亮節宣力輔理 수종총신=隨從寵臣 수충보절동덕좌리=輸忠保節同德佐理 수충보절정원=輸忠保節定遠 수충협의동덕익찬=輸忠協議同德翊贊 순성보리=純誠輔理 순성보절=純誠保節 "
             "익성동덕=翊聖同德 추성익대좌명=推誠翊戴佐命 추성정난위사=推誠靖難衛社 추충보절익대좌리=推忠保節翊戴佐理 추충보정=推忠保定 추충위사=推忠衛社 추충위사동덕=推忠衛社同德 추충좌리=推忠佐理 추충척경=推忠拓境 "
             "추충협보=推忠協輔 충근절의찬화=忠勤節義贊化 충근정량호성=忠勤貞亮扈聖 추충좌리공신상주국=推忠佐理功臣上柱國".split())


def office(s):
    """[영어, 일본어, 중국어] 또는 None"""
    if s in FIX:
        return FIX[s]
    x = s.replace(" ", "")
    m = re.fullmatch(r"(..)(부원군|군)", x)
    if m and m[1] in LORD:
        h = LORD[m[1]] + ("府院君" if len(m[2]) == 3 else "君")
        return ["Lord " + place(m[1]), ja(h), zh(h)]
    if x in RANKS:
        return ["%s (honorary rank)" % place(x), ja(RANKS[x]), zh(RANKS[x])]
    m = re.fullmatch(r"(.+)공신", x)
    if x in MERIT or m and m[1] in MERIT:
        h = MERIT.get(x) or MERIT[m[1]] + "功臣"
        return ["Merit Subject", ja(h), zh(h)]
    m = re.fullmatch(r"판(.+)(목|대도호부|도호부|병마)?사", x)
    if m and parse(x) is None:
        org = [w for w in WORDS.get(m[1], ()) if w[1][0] == "@"]
        if org:
            return ["Superintendent of " + org[0][1][1:], ja("判" + org[0][0] + "事"), zh("判" + org[0][0] + "事")]
        for t, th, te in (("목사", "牧事", "Magistrate"), ("병마사", "兵馬事", "Army Commander")):
            org = x.endswith(t) and WORDS.get(x[1 : -len(t)])
            if org:
                return ["%s of %s" % (te, org[0][1][1:]), ja("判" + org[0][0] + th), zh("判" + org[0][0] + th)]
    got = parse(x)
    if got is None:
        return None
    # 고을이 아니라 기관에 붙은 부사는 副使다
    row = [("副使", "Vice Commissioner of {}") if p[0] == "府使" and i and got[1][i - 1][1].startswith("@the ") else p for i, p in enumerate(got[1])]
    got = (got[0], tuple(row))
    if all(p[1][0] == "@" for p in got[1]):
        h = "".join(p[0] for p in got[1])
        return ["Official of " + english(got[1]).replace("The ", "the "), ja(h) + "の官", zh(h) + "官员"]
    h = "".join(p[0] for p in got[1])
    return [english(got[1]), ja(h), zh(h)]


def people():
    for f in sorted(glob.glob(os.path.join(ROOT, "data/era_*/people*.json"))):
        d = json.load(open(f, encoding="utf-8"))
        for p in d["people"] if isinstance(d, dict) else d:
            if p.get("bio"):
                yield f, p


HAND = {p[0]: p[1:4] for p in rows("bio_sentences.txt")}
BIO = {p[0]: p[1:4] for p in rows("bio_words.txt")}


OLD = {}                                                         # 다른 묶음에 이미 있는 번역 (사건 이름 등)
for _f in sorted(glob.glob(os.path.join(OUT, "*.json"))):
    if os.path.basename(_f) not in ("bios.json", "syllables.json", "surnames.json", "industries.json", "places.json", "people.json", "people_foreign.json"):
        OLD.update({k.rstrip("."): v for k, v in json.load(open(_f, encoding="utf-8")).items() if k[0] != "_"})


def event(x):
    if x in BIO:
        return BIO[x]
    return OLD.get(x) and [OLD[x][0][0].lower() + OLD[x][0][1:] if OLD[x][0].startswith("The ") else OLD[x][0]] + OLD[x][1:]


def join(xs, last=" and "):
    return last.join([", ".join(xs[:-1]), xs[-1]]) if len(xs) > 1 else xs[0]


def many(parts, get):
    """낱말마다 번역해 [영어들, 일본어들, 중국어들]로. 하나라도 모르면 None"""
    got = [get(x) for x in parts]
    return None if None in got else [list(x) for x in zip(*got)]


def sentence(s, templated):
    """소개 한 문장의 [영어, 일본어, 중국어]. 모르면 None, 엔진의 틀로 되는 것("X의 아들.")은 []"""
    if s in HAND:
        return HAND[s]
    m = re.fullmatch(r"본관은 (.+)\.", s)
    if m and m[1] in WORDS:
        h = WORDS[m[1]][0][0]
        return ["Clan seat: %s." % place(m[1]), "本貫は%s。" % ja(h), "本贯%s。" % zh(h)]
    m = re.fullmatch(r"관련 사건: (.+)\.", s)
    if m:
        w = many(list(dict.fromkeys(m[1].split(", "))), event)
        return w and ["Related events: %s." % "; ".join(w[0]), "関連する出来事：%s。" % "、".join(w[1]), "相关事件：%s。" % "、".join(w[2])]
    m = re.fullmatch(r"(.+?)의 (\S+)\.", s)
    if m:
        w, r = many(m[1].split("·"), BIO.get), many(m[2].split("·"), BIO.get)
        if w and r:
            era = join(w[0]).replace("early Joseon and late Joseon", "early and late Joseon").replace("early Goryeo and late Goryeo", "early and late Goryeo")
            who = join([x if i == 0 or not x[1:2].islower() or x.split()[0] in ("Confucian", "Catholic", "Korean", "Protestant", "Cheondogyo", "Daejonggyo", "Taoist", "Buddhist") else x[0].lower() + x[1:] for i, x in enumerate(r[0])])
            return ["%s of %s." % (who, era), "%sの%s。" % ("・".join(w[1]), "・".join(r[1])), "%s%s。" % ("、".join(w[2]), "、".join(r[2]))]
        if m[2] in KIN:
            return []
    m = re.fullmatch(r"(.+)(?:을|를) 지냈다\.", s)
    if m and templated:
        w = many(re.split(r"·|, ", m[1]), office)
        if w:
            return ["Served as %s." % join(w[0], ", and " if any("," in x or " and " in x for x in w[0]) else " and "), "%sを務めた。" % "・".join(w[1]), "历任%s。" % "、".join(w[2]) if len(w[2]) > 1 else "曾任%s。" % w[2][0]]
    return None


def main():
    names = {}
    for f in ("people_foreign.json", "people.json"):
        names.update(json.load(open(os.path.join(OUT, f), encoding="utf-8")))
    places = json.load(open(os.path.join(OUT, "places.json"), encoding="utf-8"))
    out, left = {}, {}
    for f, p in people():
        for s in SENT.split(p["bio"]):
            if s in out or s in left:
                continue
            r = sentence(s, f.endswith("people_more.json"))
            if r is None and s.rstrip(".") in OLD:
                continue
            if r is None:
                left[s] = p["name"]
            elif r:
                out[s] = r
            else:
                who, kin = re.fullmatch(r"(.+?)의 (\S+)\.", s).groups()
                if who not in names:
                    left[s] = p["name"]
                elif who in places:                     # 끼워 넣는 말은 땅 이름이 먼저라, 겹치는 이름은 문장째로 적는다
                    n, k = names[who], KIN[kin]
                    out[s] = ["%s of %s." % (k[0], n[0]), "%sの%s。" % (n[1], k[1]), n[2] + k[2] + "。"]
    if len(sys.argv) > 1 and sys.argv[1] == "left":
        for s, n in left.items():
            print(s, " ←", n)
        return
    for kin, k in KIN.items():
        out["%s의 " + kin + "."] = ["%s of {0}." % k[0], "{0}の%s。" % k[1], "{0}" + k[2] + "。"]
    write(os.path.join(OUT, "bios.json"), out)
    print(len(out), "문장, 못 옮긴 문장", len(left))


if __name__ == "__main__":
    main()
