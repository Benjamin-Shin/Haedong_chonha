# 리눅스 실행 파일

설정은 `export_presets.cfg`의 `Linux`. 준비물은 윈도우와 같다(`docs/windows.md`): 고도와 같은 판의 내보내기 틀.

- 명령: `sh tools/build_linux.sh` → `export/linux/haedong_linux.tar.gz` (x86_64). 실행 권한을 지키려고 tar.gz로 묶는다.
- `music`과 `mods` 폴더는 윈도우처럼 실행 파일 옆에 둔다.

맥은 장기 목표로 미루었다 (2026-12-25). 만들던 설정과 명령은 PR 74에 남아 있고, 켜 보던 작업의 마지막 모습은 커밋 89b9ca7이다. 애플 칩에서는 켜졌고, 인텔은 깃허브의 가상 맥에서 꺼지는 까닭을 찾지 못했다.
