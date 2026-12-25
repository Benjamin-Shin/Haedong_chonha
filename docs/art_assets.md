# 그림 에셋 자리

사람이 만든 그림은 `assets/art/` 아래에 넣는다. 파일이 없으면 게임은 코드로 그린 기본 그림을 쓴다
(`scripts/ui/art.gd`). 프롬프트·스타일 기준·초상화 가이드 전문은 프로젝트 문서
"해동천하 아트 에셋 제작 가이드"에 있다.

| 순위 | 파일 | 크기(px) | 배경 |
|---|---|---|---|
| P0 | `ui/title_bg_01.webp`, `_02` … (여러 장이면 실행마다 무작위) | 1920×1080 | 불투명 |
| P0 | `ui/paper_tile.webp` | 1024×1024, 이음매 없음 | 불투명 |
| P0 | `ui/frame.webp` | 512×512, 테두리 96 (9분할) | 투명 |
| P0 | `emblems/<세력 id>.webp` ×9 | 512×512 | 투명 |
| P0 | `emblems/china_qi.webp`, `_sui`, `_tang`, `_song`, `_ming`, `_qing` (선택) | 512×512 | 투명 |
| P0 | `icons/sheet_stats.webp` | 1024×1024, 3×3: 금 군량 병력 / 인구 농업 상업 / 성벽 민심 훈련 | 투명 |
| P0 | `icons/sheet_commands.webp` | 1024×1024, 3×3: 구휼 징병 출진 / 이동 등용 외교 / 연표 저장 턴종료 | 투명 |
| P1 | `icons/sheet_menu.webp`, `_meet`, `_hero`, `_life`, `_war`, `_corp`, `_house` | 1024×1024, 3×3. 칸의 순서는 `Art.SHEETS` | 투명 |
| P1 | `scenery/<id>.webp` | 폭 320쯤, 그림에 맞춰 자름. 산줄기 9장, 명산 18장, 명소 36장 (목록은 `data/world/landmarks.json`) | 투명 |
| P1 | `troops/<id>.webp` | 긴 변 256. 전장의 부대 28장 (목록은 `data/troops.json`의 units), 배 3장, 숲 3장, 집 2장. 부대는 오른쪽을 보고, 깃발은 그리지 않는다 | 투명 |
| P1 | `troops/ship_*.webp`, `islet`, `reef`, `wreck`, `wreck_steel` | 긴 변 256. 해전의 배 23장(목록은 `data/ships.json`의 `art`), 섬, 암초, 부서진 배 2장. 배는 오른쪽을 본다 | 투명 |
| P1 | `ui/title_<시대 id>_01.webp` … (그 시대를 고르면 `title_bg` 대신) | 1920×1080 | 불투명 |
| P1 | `events/intro_<시대 id>.webp` (시대의 첫 장면, 없으면 `events/intro.webp`) | 1536×640 | 불투명 |
| P1 | `icon.png` (앱 아이콘) | 1024×1024 | 불투명 |
| P1 | `events/<스크립트 id>.webp` | 1536×640 | 불투명 |
| P1 | `ui/battle_bg.webp` | 1536×640 | 불투명 |
| P1 | `ui/globe_moon.webp`, `ui/globe_mars.webp` (앞날 창의 달과 화성. 없으면 코드로 둥글게 칠한다) | 660×660, 400×400 | 투명 |
| P2 | `ui/compass.webp` | 512×512 | 투명 |
| P2 | `map/<이름>.webp` 지도 표시: `castle_<갈래>`, `capital_<갈래>`, `village`, `ferry`, `pass`, 현대의 `town_1`~`town_5`, `plant`, `plant_site`, `branch` | 폭 320, 여백 없이 자름 | 투명 |

초상화는 `assets/portraits/<인물 id>.webp` (512×640)에 넣고 `data/portraits.json`에 출처·라이선스를 적는다.
저장소에는 WebP로 넣는다. PNG의 5분의 1 크기다. 품질은 삽화·초상화·배경 92, 문장·아이콘 95이고, 어두운 색이 물드는 `ui/frame`만 무손실이다.
PNG를 그대로 넣어도 게임에는 나오지만, 같은 이름의 WebP가 있으면 WebP를 먼저 쓴다. 앱 아이콘은 PNG로 둔다.
내보낸 게임의 크기는 `project.godot`의 `importer_defaults`(손실 압축, 품질 0.9)가 정한다. `ui/frame`은 `frame.webp.import`로 무손실을 지킨다. 번호가 시대마다 다른 사람이면 파일 이름 뒤에 `_ns`를 붙이고 `eras`를 적는다.
그 밖의 그림은 `assets/art/credits.json`에 한 줄씩 기록한다.

지도 해안선과 강 일부는 Natural Earth(퍼블릭 도메인) 자료를 쓴다 (`data/era_four/map.json`의 `_sources`).


북제·수·당·송·명·청은 나라 이름에 맞는 `emblems/china_<qi|sui|tang|song|ming|qing>.webp`를 먼저 쓰고, 없으면 `emblems/china.webp`, 그것도 없으면 글자 도장을 그린다.

사건 삽화는 결말마다 따로 둘 수 있다. 원정 결과처럼 결말이 갈리는 사건은 `events/<id>_<결말>.webp`(결말: repelled 막아 냄, pushed 밀림, conquered 멸망, none 원정 없음)를 먼저 찾고, 없으면 `events/<id>.webp`를 쓴다.

시대마다 되풀이되는 "성이 짓밟히다" 결말은 스크립트에 `"art": "campaign_pushed"`를 적어 `events/campaign_pushed.webp` 한 장을 같이 쓴다.

새 단추를 만들면 `Art.set_icon(단추, "이름")`으로 아이콘을 단다. 대한제국은 나라 이름으로 `emblems/joseon_empire.webp`를 찾는다.

지도 표시의 갈래는 `map.json` 도시의 `look`이다: korea, joseon, korea_modern, korea_port(개항장), china, china_modern, manchuria_modern, jurchen, steppe, japan, japan_court(나라·헤이안), japan_castle(성곽), japan_modern, russia. 현대는 `look` 없이 해와 도시의 무게로 `town_1`~`town_5`를 고른다 (`corp_map.gd`). 그림이 없으면 코드로 그린 기호를 쓴다. `capital_<갈래>`가 없으면 `castle_<갈래>`를 쓴다. 세력 색 받침과 깃발은 코드가 그리므로 그림에는 깃발을 넣지 않는다.
