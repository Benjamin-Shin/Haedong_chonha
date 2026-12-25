#!/bin/sh
# 윈도우용 게임을 내보내고 압축한다. 쓰는 법과 준비물은 docs/windows.md.
#   sh tools/build_windows.sh [고도 실행 파일]
set -eu
cd "$(dirname "$0")/.."
GODOT="${1:-godot}"
OUT=export/windows/haedong
rm -rf "$OUT"
mkdir -p "$OUT/music"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release Windows "$OUT/haedong.exe"
test -s "$OUT/haedong.exe" && test -s "$OUT/haedong.pck"
cp docs/windows_readme.txt "$OUT/읽어보세요.txt"
cp -r mods "$OUT/mods"
rm -f "$OUT/mods/.gdignore"
cp docs/mods.md "$OUT/mods/만드는 법.md"
cp assets/fonts/OFL-*.txt "$OUT/"
(cd export/windows && rm -f haedong_windows.zip && python3 -m zipfile -c haedong_windows.zip haedong)
ls -l export/windows/haedong_windows.zip
