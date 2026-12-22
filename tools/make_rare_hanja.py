"""데이터에 나오지만 본문 글꼴에 없는 아주 드문 한자만 하나미 글꼴에서 뽑아 HanjaRare-Regular.ttf를 만든다.

준비: pip install fonttools, 우분투 fonts-hanazono 패키지의 HanaMinA.ttf·HanaMinB.ttf (SIL OFL 1.1)
실행: python3 tools/make_rare_hanja.py <HanaMinA.ttf> <HanaMinB.ttf>
인물을 더한 뒤 tests/font_test.gd가 없는 글자를 알려 주면 다시 돌린다.
"""
import glob
import os
import sys
import tempfile

from fontTools import merge, subset
from fontTools.ttLib import TTFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FONTS = os.path.join(ROOT, "assets", "fonts")
NAME = "Haedong Rare Hanja"  # 원래 글꼴 이름은 예약되어 있어 고친 글꼴에 쓸 수 없다


def is_hanja(u):
    return 0x3400 <= u <= 0x9FFF or 0xF900 <= u <= 0xFAFF or u >= 0x20000


def main():
    need = set()
    for path in glob.glob(os.path.join(ROOT, "data", "**", "*.json"), recursive=True):
        with open(path, encoding="utf-8") as f:
            need |= {ord(c) for c in f.read() if is_hanja(ord(c))}
    for name in ("NotoSansKR-Medium.ttf", "HanjaFallback-Medium.ttf"):
        need -= set(TTFont(os.path.join(FONTS, name)).getBestCmap())
    parts = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, src in enumerate(sys.argv[1:3]):
            font = TTFont(src)
            have = need & set(font.getBestCmap())
            if not have:
                continue
            need -= have
            opt = subset.Options(layout_features=[], hinting=False, notdef_outline=True)
            sub = subset.Subsetter(opt)
            sub.populate(unicodes=have)
            sub.subset(font)
            for tag in ("vhea", "vmtx", "VORG", "GSUB", "GPOS", "GDEF"):
                if tag in font:
                    del font[tag]
            parts.append(os.path.join(tmp, f"{i}.ttf"))
            font.save(parts[-1])
        out = merge.Merger().merge(parts) if len(parts) > 1 else TTFont(parts[0])
        for rec in list(out["name"].names):
            if rec.nameID in (1, 3, 4, 6, 16):
                rec.string = NAME.replace(" ", "") if rec.nameID == 6 else NAME
        out.save(os.path.join(FONTS, "HanjaRare-Regular.ttf"))
        print("넣은 글자", len([u for u in out.getBestCmap() if is_hanja(u)]), "끝내 없는 글자", "".join(map(chr, sorted(need))))


if __name__ == "__main__":
    main()
