#!/bin/sh
# 리눅스용 게임을 내보내고 묶는다. 쓰는 법과 준비물은 docs/linux_macos.md.
#   sh tools/build_linux.sh [고도 실행 파일]
set -eu
cd "$(dirname "$0")/.."
GODOT="${1:-godot}"
OUT=export/linux/haedong
rm -rf "$OUT"
mkdir -p "$OUT/music"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release Linux "$OUT/haedong.x86_64"
test -s "$OUT/haedong.x86_64" && test -s "$OUT/haedong.pck"
chmod +x "$OUT/haedong.x86_64"
cp docs/linux_readme.txt "$OUT/읽어보세요.txt"
cp -r mods "$OUT/mods"
rm -f "$OUT/mods/.gdignore"
cp docs/mods.md "$OUT/mods/만드는 법.md"
cp assets/fonts/OFL-*.txt "$OUT/"
# zip은 실행 권한을 잃기 쉬워 tar.gz로 묶는다
tar -C export/linux --owner=0 --group=0 -czf export/linux/haedong_linux.tar.gz haedong
ls -l export/linux/haedong_linux.tar.gz
