# 리눅스와 맥 실행 파일

설정은 `export_presets.cfg`의 `Linux`와 `macOS`. 준비물은 윈도우와 같다(`docs/windows.md`): 고도와 같은 판의 내보내기 틀, 그리고 파이썬 3. 둘 다 리눅스에서 만들 수 있고 맥은 없어도 된다.

- 리눅스: `sh tools/build_linux.sh` → `export/linux/haedong_linux.tar.gz` (x86_64). 실행 권한을 지키려고 tar.gz로 묶는다.
- 맥: `sh tools/build_macos.sh` → `export/macos/haedong_macos.zip`. 앱 하나에 애플 칩과 인텔이 다 들어 있다. 편집기에서 바로 내보내지 말고 이 명령을 쓴다.
- 저장소에 `.github/workflows/macos.yml`이 있다. 깃허브의 맥에서 앱을 만들고, 서명을 검사하고, 켜 본다. 저장소의 Actions 탭에서 손으로 돌린다.

## 맥에서 다른 점

- 본보기 꾸러미는 앱 안의 `Contents/Resources/mods`에 있다 (`Mods.samples()`). 서명한 뒤에 넣으면 서명이 깨지므로, `tools/macos_zip.py`가 내보내기 틀에 먼저 넣고 고도가 한꺼번에 서명한다.
- 앱 이름과 저장 폴더 이름은 로마자 `Haedong Cheonha`다 (`project.godot`의 `config/name.macos`). 앱 안에 한글 파일 이름이 있으면 압축을 풀 때 글자가 자모로 풀려 서명이 어긋날 수 있다.
- 곡은 저장 폴더의 `music`에 넣는다 (`Bgm.folder()`). 받은 앱은 맥이 임시 자리에서 켜기도 해서(App Translocation) 앱 옆의 폴더를 찾지 못할 수 있다.
- 애플 칩용으로 내보내려면 `project.godot`의 `import_etc2_astc`가 켜져 있어야 한다. 우리 그림은 비디오 압축을 쓰지 않아 크기는 늘지 않는다.
- 지금은 임시 서명(ad-hoc)만 한다. 받은 사람은 처음 한 번 [시스템 설정 > 개인정보 보호 및 보안 > 그래도 열기]를 눌러야 한다. 이 안내가 뜨지 않게 하려면 유료 Apple Developer Program에서 받는 Developer ID 서명과 공증(notarization)이 필요하다.
