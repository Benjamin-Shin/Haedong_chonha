"""일본어·중국어(간체) 글꼴을 게임에 넣을 만큼만 덜어 낸다. 일본어는 JIS 1·2수준, 중국어는 GB2312의 글자와, data/i18n의 번역에 나오는 글자를 남긴다.

준비: pip install fonttools, https://github.com/notofonts/noto-cjk 의 SubsetOTF 글꼴 넷 (SIL OFL 1.1)
  Sans/SubsetOTF/JP/NotoSansJP-Medium.otf   Sans/SubsetOTF/SC/NotoSansSC-Medium.otf
  Serif/SubsetOTF/JP/NotoSerifJP-Bold.otf   Serif/SubsetOTF/SC/NotoSerifSC-Bold.otf
실행: python3 tools/make_cjk_fonts.py <글꼴이 있는 폴더>
"""
import glob
import json
import os
import sys

from fontTools import subset

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts")


def charset(codec, rows, cells):
    out = set()
    for a in rows:
        for b in cells:
            s = bytes([a, b]).decode(codec, "ignore")
            if len(s) == 1:
                out.add(ord(s))
    return out


def used(col):
    out = set()
    for f in glob.glob(os.path.join(FONTS, "..", "..", "data", "i18n", "*.json")):
        for v in json.load(open(f, encoding="utf-8")).values():
            out |= {ord(c) for c in v[col]}
    return out


def main():
    common = set(range(0x20, 0x17F)) | set(range(0x2010, 0x2040)) | set(range(0x3000, 0x3100)) | set(range(0xFF01, 0xFF61))
    ja = common | charset("shift_jis", list(range(0x81, 0xA0)) + list(range(0xE0, 0xEB)), range(0x40, 0xFD)) | used(1)
    zh = common | charset("gb2312", range(0xA1, 0xF8), range(0xA1, 0xFF)) | used(2)
    for name, chars in (("NotoSansJP-Medium", ja), ("NotoSerifJP-Bold", ja), ("NotoSansSC-Medium", zh), ("NotoSerifSC-Bold", zh)):
        opt = subset.Options(layout_features=["kern", "palt", "ccmp", "locl"], hinting=False, desubroutinize=False, notdef_outline=True)
        font = subset.load_font(os.path.join(sys.argv[1], name + ".otf"), opt)
        s = subset.Subsetter(opt)
        s.populate(unicodes=chars)
        s.subset(font)
        out = os.path.join(FONTS, name + ".otf")
        subset.save_font(font, out, opt)
        print(out, len(font.getBestCmap()), os.path.getsize(out))


main()
