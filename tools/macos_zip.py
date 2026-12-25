#!/usr/bin/env python3
"""tools/build_macos.sh가 부른다. 압축을 풀지 않고 옮겨 담아 맥 앱의 실행 권한을 지킨다.
  template 틀.zip 새틀.zip   본보기 꾸러미를 앱의 Contents/Resources/mods에 넣는다
  pack 앱.zip 묶음.zip       안내와 글꼴 허가 글을 앱 옆에 넣는다
"""
import glob
import os
import sys
import zipfile


def copy(src, dst, prefix=""):
    for i in src.infolist():
        data = src.read(i)
        i.filename = prefix + i.filename
        i.compress_type = zipfile.ZIP_STORED if i.is_dir() else zipfile.ZIP_DEFLATED
        dst.writestr(i, data)


def main():
    mode, a, b = sys.argv[1:]
    with zipfile.ZipFile(a) as src, zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED) as dst:
        if mode == "template":
            copy(src, dst)
            for d, dirs, files in os.walk("mods"):
                dirs.sort()
                for f in sorted(files):
                    if not f.startswith("."):
                        p = os.path.join(d, f)
                        dst.write(p, "macos_template.app/Contents/Resources/" + p.replace(os.sep, "/"))
        elif mode == "pack":
            copy(src, dst, "haedong/")
            dst.write("docs/macos_readme.txt", "haedong/읽어보세요.txt")
            dst.write("docs/mods.md", "haedong/창작마당 만드는 법.md")
            for p in sorted(glob.glob("assets/fonts/OFL-*.txt")):
                dst.write(p, "haedong/" + os.path.basename(p))
        else:
            sys.exit(__doc__)


main()
