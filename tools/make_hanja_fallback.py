#!/usr/bin/env python3
"""assets/fonts/HanjaFallback-Medium.ttf 만들기: 본고딕 한국어판에 없는 한자를 다른 글꼴에서 모은다.

tests/font_test.gd가 없는 글자를 알려 줄 때 다시 돌린다.
준비: pip install fonttools brotli
  <폴더>/NotoSansTC-500.ttf, NotoSansJP-500.ttf, NotoSansSC-500.ttf   Google Fonts, SIL OFL 1.1
  <폴더>/jigmo/*.woff2   npm @free-fonts/jigmo 의 fonts 폴더 (Jigmo, CC0). 데이터에 나오는 글자만 가져온다
실행: python3 tools/make_hanja_fallback.py <폴더>
"""
import glob
import os
import sys

from fontTools import merge, subset
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "assets/fonts")
OUT = os.path.join(FONTS, "HanjaFallback-Medium.ttf")
DROP = ["vhea", "vmtx", "VORG", "GSUB", "GPOS", "GDEF", "BASE", "STAT"]


def is_hanja(c):
    return 0x3400 <= c <= 0x9FFF or 0xF900 <= c <= 0xFAFF or 0x20000 <= c < 0x33480


def cut(path, chars, tmp):
    """path에서 chars만 남긴 글꼴을 tmp에 저장한다."""
    o = subset.Options()
    o.layout_features = []
    o.name_IDs = ["*"]
    o.notdef_outline = True
    o.hinting = False
    o.drop_tables += DROP
    f = TTFont(path)
    f.flavor = None
    s = subset.Subsetter(o)
    s.populate(unicodes=chars)
    s.subset(f)
    if f["head"].unitsPerEm != 1000:
        scale_upem(f, 1000)
    f.save(tmp)
    return tmp


def main(src):
    have = set(TTFont(os.path.join(FONTS, "NotoSansKR-Medium.ttf")).getBestCmap())
    used = set()
    for p in glob.glob(ROOT + "/data/**/*.json", recursive=True):
        used |= {ord(c) for c in open(p, encoding="utf8").read() if is_hanja(ord(c))}
    parts = []
    sources = [(f"{src}/NotoSans{n}-500.ttf", None) for n in ("TC", "JP", "SC")]
    sources += [(p, used) for p in sorted(glob.glob(src + "/jigmo/jigmo-0*.woff2"))]
    for path, only in sources:
        chars = {c for c in TTFont(path, lazy=True).getBestCmap() if is_hanja(c)} - have
        if only is not None:
            chars &= only
        if chars:
            parts.append(cut(path, chars, f"{OUT}.{len(parts)}.tmp"))
            have |= chars
            print(os.path.basename(path), len(chars))
    m = merge.Merger().merge(parts)
    for r in list(m["name"].names):
        if r.nameID in (1, 3, 4, 6, 16):
            m["name"].setName("HaedongHanjaFallback" if r.nameID == 6 else "Haedong Hanja Fallback", r.nameID, r.platformID, r.platEncID, r.langID)
    m.save(OUT)
    for p in parts:
        os.remove(p)
    print("없는 글자:", "".join(map(chr, sorted(used - have))) or "없음", "/ 크기", os.path.getsize(OUT))


main(sys.argv[1])
