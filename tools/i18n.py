"""번역 도구. 쓰는 법은 docs/i18n.md.

  python3 tools/i18n.py list <묶음> [파일]     아직 번역이 없는 한국어 글을 번호와 함께 적는다
  python3 tools/i18n.py add <묶음> <목록> <번역>   번역한 글(번호|en|ja|zh)을 data/i18n/<묶음>.json에 넣는다
  python3 tools/i18n.py check                    자리 표시({0} 등)와 글꼴에 없는 글자를 검사한다
  python3 tools/i18n.py stat                     묶음마다 얼마나 번역했는지 센다

묶음: ui(코드), world(함께 쓰는 자료), events(사건·갈림길), guide(도움말), corp(현대·미래), backgrounds(역사 배경)
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "data", "i18n")
LANGS = ["en", "ja", "zh"]
HANGUL = re.compile("[가-힣]")
SPEC = re.compile(r"%[-+0-9.]*[sdf]|%%|\{\w+(?::\w+)?\}")
SKIP_KEYS = {"sources", "note", "_doc", "_note", "bio", "source_url", "license", "examples", "site"}
OLD = ["era_four", "era_north_south", "era_goryeo", "era_joseon", "era_modern"]
NEW = ["era_contemporary", "era_future"]
GROUPS = {
    "ui": ["scripts/**/*.gd"],
    "world": ["data/eras.json", "data/world/kings.json", "data/battle.json", "data/troops.json", "data/ships.json", "data/endings.json", "data/sounds.json", "data/world/offices.json", "data/world/speech.json", "data/world/difficulty.json", "data/world/woes.json", "data/world/trade.json", "data/world/tech.json", "data/world/feats.json", "data/world/trials.json", "data/world/affairs.json", "data/world/ladders.json", "data/era_joseon/affairs.json", "data/era_joseon/peril.json", "data/world/goals.json"]
    + ["data/%s/%s.json" % (e, f) for e in OLD + NEW for f in ("era", "factions", "clans")] + ["data/era_four/variant_*.json"],
    "events": ["data/%s/%s.json" % (e, f) for e in OLD for f in ("event_scripts", "forced_events", "forks", "life_events", "goguryeo")],
    "guide": ["data/world/guide.json"] + ["data/%s/guide.json" % e for e in OLD + NEW],
    "corp": ["data/%s/%s.json" % (e, f) for e in NEW for f in ("corp", "corp_events", "goguryeo", "future", "map", "forks")],
    "backgrounds": ["data/%s/backgrounds.json" % e for e in OLD + NEW],
}
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
ESC = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'"}


def code_strings(path):
    for line in open(path, encoding="utf-8"):
        out, in_str, i = [], False, 0
        for m in STRING.finditer(line):
            if "#" in STRING.sub("", line[: m.start()]):
                break  # 뒤는 설명
            yield re.sub(r"\\(.)", lambda e: ESC.get(e[1], e[1]), m[1])


def data_strings(o):
    if isinstance(o, dict):
        for k, v in o.items():
            if k not in SKIP_KEYS:
                yield from data_strings(v)
    elif isinstance(o, list):
        for v in o:
            yield from data_strings(v)
    elif isinstance(o, str):
        yield o


def trim(s):
    return s.strip(" \n\t·,:")


def sources(group, only=None):
    seen = {}
    for pat in GROUPS[group]:
        for path in sorted(glob.glob(os.path.join(ROOT, pat), recursive=True)):
            rel = os.path.relpath(path, ROOT)
            if only and only not in rel:
                continue
            it = code_strings(path) if path.endswith(".gd") else data_strings(json.load(open(path, encoding="utf-8")))
            for s in it:
                s = trim(s)
                if HANGUL.search(s):
                    seen.setdefault(s, rel)
    return seen


def load_all():
    known = {}
    for path in sorted(glob.glob(os.path.join(OUT, "*.json"))):
        for k, v in json.load(open(path, encoding="utf-8")).items():
            if not k.startswith("_"):
                known.setdefault(k, v)
    return known


def write(path, d):
    """한 줄에 글 하나씩: 여러 갈래에서 함께 고쳐도 덜 부딪힌다"""
    with open(path, "w", encoding="utf-8") as f:
        f.write('{\n"_langs": ["en", "ja", "zh"]')
        for k, v in d.items():
            if not k.startswith("_"):
                f.write(",\n%s: %s" % (json.dumps(k, ensure_ascii=False), json.dumps(v, ensure_ascii=False)))
        f.write("\n}\n")


def holes(s):
    n, out = 0, []
    for m in SPEC.finditer(s):
        if m[0] == "%%":
            continue
        out.append(m[0][1:-1] if m[0][0] == "{" else str(n))
        n += 1
    return out


def bad_holes(k, v):
    want = set(holes(k))
    have = set(re.findall(r"\{([\w:]+)(?:[|*][^}]*)?\}", v))
    return want != have


FULL = {",": "，", "!": "！", "?": "？", ":": "：", ";": "；", "(": "（", ")": "）"}


def wide(s, lang):
    """일본어와 중국어의 문장 부호를 전각으로. 태그와 자리, 숫자 사이의 쉼표는 그대로 둔다"""
    out, i = "", 0
    cjk = lambda c: ord(c) >= 0x2E80 or c in "}]”’"
    for part in re.split(r"(\[/?\w+(?:=[^\]]*)?\]|\{[^}]*\})", s):
        if part[:1] in "[{" and part[-1:] in "]}":
            out += part
            continue
        for j, c in enumerate(part):
            near = (out[-1:] and cjk(out[-1])) or (j + 1 < len(part) and cjk(part[j + 1])) or (j + 1 == len(part) and i + 1 < len(s))
            if c in FULL and near and not (c == "," and part[j - 1 : j].isdigit() and part[j + 1 : j + 2].isdigit()):
                c = FULL[c]
            out += c
        i += len(part)
    out = re.sub(r"([！？：，；）]) (?=\S)", r"\1", out)
    return out.replace("，", "、") if lang == "ja" else out


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "stat"
    if cmd == "list":
        known = load_all()
        for i, s in enumerate(s for s in sources(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None) if s not in known):
            print("%d|%s" % (i, s.replace("\n", "\\n")))
    elif cmd == "add":
        group, src, tr = sys.argv[2:5]
        ko = dict(l.rstrip("\n").split("|", 1) for l in open(src, encoding="utf-8"))
        path = os.path.join(OUT, group + ".json")
        d = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
        n = 0
        for line in open(tr, encoding="utf-8"):
            if not line.strip():
                continue
            p = line.rstrip("\n").split("¦")
            if len(p) != 4 or p[0] not in ko:
                print("잘못된 줄:", line.strip()[:100])
                continue
            k = ko[p[0]].replace("\\n", "\n")
            v = [x.strip().replace("\\n", "\n") for x in p[1:]]
            v = [v[0], wide(v[1], "ja"), wide(v[2], "zh")]
            for lang, x in zip(LANGS, v):
                if bad_holes(k, x):
                    print("자리가 다르다", lang, p[0], k[:70], "→", x[:90])
            d[k] = v
            n += 1
        write(path, d)
        print("%d개를 넣었다. 남은 글 %d개" % (n, len(set(x.replace("\\n", "\n") for x in ko.values()) - set(d))))
    elif cmd == "check":
        sys.exit(check())
    else:
        known = load_all()
        for g in GROUPS:
            s = sources(g)
            done = [k for k in s if k in known]
            print("%-12s 글 %5d / %5d   글자 %6d / %6d" % (g, len(done), len(s), sum(map(len, done)), sum(map(len, s))))


def check():
    from fontTools.ttLib import TTFont

    def chars(*names):
        out = set()
        for n in names:
            out |= set(TTFont(os.path.join(ROOT, "assets", "fonts", n)).getBestCmap())
        return out

    rest = ("NotoSansKR-Medium.ttf", "HanjaFallback-Medium.ttf", "HanjaRare-Regular.ttf")
    have = {"en": chars(*rest), "ja": chars("NotoSansJP-Medium.otf", "NotoSansSC-Medium.otf", *rest), "zh": chars("NotoSansSC-Medium.otf", *rest)}
    bad = 0
    for path in sorted(glob.glob(os.path.join(OUT, "*.json"))):
        names = os.path.basename(path) in ("places.json", "people.json", "people_foreign.json", "surnames.json", "syllables.json")
        for k, v in json.load(open(path, encoding="utf-8")).items():
            if k.startswith("_"):
                continue
            for lang, x in zip(LANGS, v):
                miss = {c for c in x if ord(c) > 32 and ord(c) not in have[lang] and c not in k}   # 원문에도 있는 기호는 한국어 화면에서 이미 쓰는 글꼴로 나온다
                if miss or HANGUL.search(x.replace("김_1.ogg", "")) or (not names and x and bad_holes(k, x)):
                    bad += 1
                    print(os.path.basename(path), lang, repr(k[:60]), "→", repr(x[:80]), "글꼴에 없다 %s" % miss if miss else "")
    print("I18N_CHECK", "OK" if bad == 0 else "FAIL %d" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    main()
