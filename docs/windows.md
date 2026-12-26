# 윈도우 실행 파일

아무것도 설치하지 않고 더블클릭으로 켜는 게임을 만든다. 설정은 `export_presets.cfg`의 `Windows`. 리눅스는 `docs/linux.md`.

- 준비: 고도와 같은 판(지금은 4.8)의 내보내기 틀(export templates). 편집기에서는 [편집기 > 내보내기 템플릿 관리]에서 받는다.
- 편집기: [프로젝트 > 내보내기 > Windows > 프로젝트 내보내기]
- 명령: `sh tools/build_windows.sh` → `export/windows/haedong_windows.zip` (리눅스나 Git Bash). `export/`는 저장소에 올리지 않는다.
- `haedong.exe`와 `haedong.pck`는 늘 같은 폴더에 둔다. 압축 파일에 들어가는 안내는 `docs/windows_readme.txt`.
- 새 자료 파일(JSON)은 `data/` 아래에 두면 저절로 들어간다. 코드에서 폴더를 뒤질 때 그림과 소리는 원본 이름이 없으므로 `Art.pool()`처럼 `.import`를 세거나 `ResourceLoader.list_directory()`를 쓴다.
- 서명이 없어서 처음 켤 때 "Windows의 PC 보호" 창이 뜬다.

본보기 꾸러미가 든 `mods` 폴더도 실행 파일 옆에 놓인다 (`docs/mods.md`).
저장과 설정은 `user://`(`%APPDATA%\Godot\app_userdata\해동천하`)라 편집기로 돌린 게임과 함께 쓴다.
로그는 그 안의 `logs`에 최근 열 판까지 남는다(`godot.log`가 마지막 판). 누른 단추와 뜬 창이 한 줄씩 바로 적히므로(`scripts/ui/trail.gd`), 게임이 멈추거나 꺼지면 마지막 줄이 그때 한 일이다. 엔진이 표준 오류로만 내는 말(메시지 큐가 넘쳤을 때 등)은 로그에 남지 않는다.
배경 음악은 실행 파일 옆 `music` 폴더에서 읽는다 (`Bgm.beside()`).

내보낸 게임은 전체 화면으로 시작한다. 옵션 창(시작 화면이나 ESC 메뉴)이나 F11로 바꾸고, 고른 대로 다음에도 켜진다 (`scripts/ui/screen_mode.gd`).
