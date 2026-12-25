#!/bin/sh
# 맥용 게임(인텔과 애플 칩 겸용)을 내보내고 압축한다. 맥이 없어도 된다. 쓰는 법과 준비물은 docs/linux_macos.md.
#   sh tools/build_macos.sh [고도 실행 파일]
set -eu
cd "$(dirname "$0")/.."
GODOT="${1:-godot}"
OUT=export/macos
rm -rf "$OUT"
mkdir -p "$OUT"
V="$("$GODOT" --version | sed -n 's/^\([0-9.]*\)\.\([a-z][a-z0-9]*\)\..*/\1.\2/p')"
for d in "$HOME/.local/share/godot" "$HOME/Library/Application Support/Godot" "${APPDATA:-/none}/Godot"; do
	[ -f "$d/export_templates/$V/macos.zip" ] && TPL="$d/export_templates/$V/macos.zip"
done
# 서명한 앱에는 나중에 파일을 더할 수 없으므로, 본보기 꾸러미를 넣은 틀을 먼저 만들고 그것으로 내보낸다
python3 tools/macos_zip.py template "${TPL:?맥 내보내기 틀이 없습니다: $V}" "$OUT/template.zip"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release macOS "$OUT/haedong.zip"
test -s "$OUT/haedong.zip"
python3 tools/macos_zip.py pack "$OUT/haedong.zip" "$OUT/haedong_macos.zip"
ls -l "$OUT/haedong_macos.zip"
