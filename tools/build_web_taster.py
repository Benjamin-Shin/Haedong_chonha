#!/usr/bin/env python3
"""웹 맛보기판을 내보내고 압축한다. 쓰는 법과 까닭은 docs/taster.md.

    python3 tools/build_web_taster.py [고도 실행 파일]

본편의 파일은 건드리지 않는다. export/web/src에 맛보기에 쓰는 것만 옮겨 담고 거기서 내보낸다.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "export" / "web"
SRC = OUT / "src"
GAME = OUT / "haedong_taster"
ERA = "four_kingdoms"
# 555년까지의 백제에서 나올 수 있는 사건 그림 (앞부분이 같은 것)
EVENTS = ("intro.", "naje_", "gwansan_", "ureuk_", "birth.", "woe_", "campaign_", "tech_four_kingdoms.", "fall.",
          "end_fall.", "end_line.", "end_year_four_kingdoms.", "end_unify_four_kingdoms.")
FONTS_OUT = ("NotoSansJP", "NotoSansSC", "NotoSerifJP", "NotoSerifSC")   # 한국어만 쓴다

GLYPHS = {"⌂": "◎", "⚔": "※"}


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


def stage():
    if SRC.exists():
        shutil.rmtree(SRC)
    SRC.mkdir(parents=True)
    (OUT / ".gdignore").touch()      # 본편을 편집기로 열 때 이 사본까지 가져오지 않게
    for name in ("project.godot", "export_presets.cfg"):
        shutil.copy2(ROOT / name, SRC / name)
    for name in ("scenes", "scripts", "assets", "data"):
        shutil.copytree(ROOT / name, SRC / name, ignore=shutil.ignore_patterns("*.import", "music"))
    shutil.copy2(ROOT / "assets/art/ui/frame.webp.import", SRC / "assets/art/ui/frame.webp.import")
    (SRC / "tools/web").mkdir(parents=True)
    shutil.copy2(ROOT / "tools/web/shell.html", SRC / "tools/web/shell.html")

    # 자료: 다른 시대와 번역을 뺀다
    eras = read(SRC / "data/eras.json")
    for e in eras["eras"]:
        if e["id"] == ERA:
            keep = e["dir"]
        else:
            e["status"] = "soon"
            shutil.rmtree(SRC / "data" / e["dir"])
    write(SRC / "data/eras.json", eras)
    shutil.rmtree(SRC / "data/i18n")

    # 초상화: 사국시대 인물의 것만. 남의 것을 찾지 않게 출처 목록도 줄인다
    ids = {p["id"] for f in ("people.json", "people_more.json") for p in read(SRC / "data" / keep / f)["people"]}
    book = read(SRC / "data/portraits.json")
    book["entries"] = [e for e in book["entries"] if e["person"] in ids and ERA in e.get("eras", [ERA])]
    write(SRC / "data/portraits.json", book)
    used = {Path(e["file"]).name for e in book["entries"]} | {Path(f).name for f in book["defaults"].values()}
    shutil.rmtree(SRC / "assets/portraits/corp")
    for f in (SRC / "assets/portraits").iterdir():
        if f.name not in used:
            f.unlink()

    # 그림과 글꼴
    for f in (SRC / "assets/art/events").iterdir():
        if not f.name.startswith(EVENTS):
            f.unlink()
    for f in (SRC / "assets/art/ui").glob("title_*"):
        if not f.name.startswith("title_bg"):
            f.unlink()
    for f in (SRC / "assets/art/ui").glob("globe_*"):
        f.unlink()
    for f in (SRC / "assets/fonts").iterdir():
        if f.name.startswith(FONTS_OUT):
            f.unlink()

    # 브라우저에서는 컴퓨터의 글꼴을 빌리지 못한다. 넣은 글꼴에 없는 기호는 있는 것으로 바꾼다
    for f in [*(SRC / "scripts").rglob("*.gd"), *(SRC / "data").rglob("*.json")]:
        text = f.read_text(encoding="utf-8")
        if any(a in text for a in GLYPHS):
            for a, b in GLYPHS.items():
                text = text.replace(a, b)
            f.write_text(text, encoding="utf-8")


def main():
    godot = sys.argv[1] if len(sys.argv) > 1 else "godot"
    stage()
    if GAME.exists():
        shutil.rmtree(GAME)
    GAME.mkdir()
    subprocess.run([godot, "--headless", "--path", str(SRC), "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([godot, "--headless", "--path", str(SRC), "--export-release", "Web Taster", str(GAME / "index.html")], check=True)
    shutil.copy2(ROOT / "assets/art/ui/title_bg_01.webp", GAME / "title.webp")
    for f in (ROOT / "assets/fonts").glob("OFL-*.txt"):
        shutil.copy2(f, GAME / f.name)
    if not all((GAME / f).stat().st_size for f in ("index.html", "index.js", "index.wasm", "index.pck")):
        sys.exit("내보내지 못했다")
    zip_path = shutil.make_archive(str(OUT / "haedong_web_taster"), "zip", GAME)   # index.html이 압축의 맨 위에 온다
    for f in sorted(GAME.iterdir()):
        print("%8.2f MB  %s" % (f.stat().st_size / 1e6, f.name))
    print("%8.2f MB  %s" % (Path(zip_path).stat().st_size / 1e6, zip_path))


if __name__ == "__main__":
    main()
