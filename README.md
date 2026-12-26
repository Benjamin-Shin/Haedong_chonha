# 해동천하

사국시대에서 시작해 고려·조선·근대·현대·미래까지 이어지는 한반도 역사 전략 게임입니다.
삼국지식 인물·영토 전략을 뼈대로 하고, 시대가 끝날 때의 판도가 다음 시대의 출발점이 됩니다.
기획서: 프로젝트의 「해동천하 기획서」 문서.

## 현재 상태 (뼈대)

- 시대 시나리오 둘 (시작 화면에서 고름, 시대 계획은 `docs/eras.md`)
  - 551년 사국시대: 세력 11개, 도시 84곳(한반도·만주에 중국과 일본까지), 실존 인물 322명 (역사서 출처 표기)
  - 698년 남북국시대: 신라·발해, 도시 42개, 인물 196명, 후삼국과 고려 건국, 거란의 발해 원정
- 현대(1953–2029, `docs/corp.md`): 1953년에 작은 공장 하나로 창업해 대를 이어 기업을 키우는 경영 게임. 기업과 총수는 모두 가상
- 미래(2030–2100, `docs/future.md`): 현대의 기업 가문이 이어져 위기를 넘고, 달에 기지를 세우고, 화성에 스스로 살아가는 도시를 만든다. 모두 지어낸 이야기
- 플레이어가 만든 세계에 맞는 사건만 일어난다(`docs/worlds.md`). 고구려가 통일한 세계에서는 3·1운동 같은 실제 역사의 사건 대신 고구려만의 가상 역사 사건 40개가 남북국부터 근대까지 이어지고, 그 결과와 가문이 현대로 넘어간다
- 시대가 끝나면(통일 또는 마지막 해) 결산 뒤 그 판도와 살아 있는 인물을 안고 다음 시대로 넘어감 (사국 → 남북국)
- 가문 모드(기본, `docs/clan_mode.md`): 가문을 고르고 그 가문의 한 사람이 주인공. 왕·권신·충신·대신·성주·장수·상인·기술자·평민·하인·노예 가운데 지금 처지에 맞는 일을 계절마다 두 가지 한다. 나라들은 컴퓨터가 움직이고, 목표는 가문을 일으켜 오래 살아남는 것. "나라로 시작"은 나라 하나를 맡는 자유 모드
- 대물림과 족보: 가문 있는 인물이 죽으면 자녀가 뒤를 잇고(역사 기록에 자녀가 없으면 가상 후손), 「족보」 화면에서 성씨·본관별 가계도를 보고 이름을 눌러 인물 백과로 감
- 시대마다 다른 규칙: 남북국시대는 해상 무역(청해진), 호족 이반(신라 하대), 오랜 평화
- 플레이어는 한반도 세력(고구려·백제·신라·가야) 중 하나를 고르고, 나머지 세력은 모두 AI
- 내정(개간·상업·성벽·구휼), 군사(징병·훈련·출진·부대 이동), 인사(재야 등용, 포로 처분), 외교(친선·동맹·파기·속국·항복 권고)
- 성주에게 성 맡기기(`docs/steward.md`): 나라를 다스릴 때 성을 하나씩 또는 한꺼번에 맡기면 계절마다 성주가 방침에 따라 내정, 훈련, 징병을 한다
- 난이도(`docs/difficulty.md`): 싸움, 살림, 재해, 외교, 조정을 따로 맞추고 놀다가 바꾼다
- 자연재해(`docs/woes.md`): 조짐, 닥침, 대응, 뒤끝. 둑과 저수지, 구휼 창고, 의원으로 대비한다
- 외교(`docs/diplomacy.md`): 기한 있는 약속, 신의, 찾아오는 사신, 역사 속 원정과 외교
- 왕의 성격과 나라 곳간(`docs/kings.md`): 왕마다 다른 세금과 씀씀이, 말릴 수 있는 고집, 묵으면 썩는 곡식
- 구휼과 전쟁 복구(`docs/relief.md`): 무너진 성을 나라 곳간으로 고치고, 성주는 왕에게 도움을 청한다
- 첩보(`docs/spy.md`): 남의 성은 사정이 가려져 있고, 사람을 보내 알아내야 병력과 승산이 보인다. 그 성에 지력이 높은 사람이 있으면 어렵다
- 무역(`docs/trade.md`): 교역 약속을 맺은 나라와 여는 교역로, 받아 올 것, 상인의 상단
- 기술(`docs/tech.md`): 시대마다 여섯 가지를 연구하거나 가진 나라에게서 배운다. 농사, 장사, 재해, 병종이 달라지고 다음 시대로 이어진다
- 관리 이동(`docs/travel.md`): 군사 없이 사람만 먼 우리 성으로 보낸다. 길은 게임이 찾고, 한 계절에 3칸을 간다
- 재야의 유랑과 인재 구하기(`docs/offices.md`): 재야 인물이 계절마다 성 사이를 떠돌고, 성을 맡으면 이웃 성의 재야를 수소문하거나 왕에게 사람을 보내 달라고 청한다
- 왕에게 출전 건의하기(`docs/offices.md`): 왕을 섬기는 벼슬아치가 칠 성을 골라 청하고, 왕이 받아들이면 곧바로 출진한다. 직접 이끌 수도 있다
- 직접 지휘하는 싸움(`docs/skirmish.md`): 플레이어가 공격하거나 공격받으면 칸 위에서 부대를 움직여 싸운다 (이동, 공격, 책략, 일기토, 성문, 구원군, 후퇴). 자동으로 처리할 수도 있고, 컴퓨터끼리는 늘 자동이다. 바다를 건널 때와 임진왜란 같은 역사 속 해전에서는 배로 싸운다(`docs/naval.md`)
- 자동 공성전(일기토·계략), 인물 등장·사망, 분기점 3개(우륵 망명, 나제동맹, 관산성), 중원 왕조 교체(수·당)
- 연표(실제 역사와 갈라진 순간 기록), 저장·불러오기
- 업적(`docs/achievements.md`): 판이 끝나도 남는 기록 60개. 시작 화면과 ESC 메뉴에서 본다
- 도전 모드(`docs/trials.md`): 시작과 목표와 기한이 정해진 짧은 판 열 가지와 메달. 보통 판에 스스로 거는 제약 네 가지
- 웹 맛보기판(`docs/taster.md`): 551년 백제로 한강을 되찾는 네 해짜리 쉬운 판. 브라우저용으로 따로 내보낸다
- ESC 메뉴: 저장, 옵션(전체 화면, 소리, 게임 설정), 업적, 초기 화면으로, 바탕화면으로. 위쪽 「메뉴」 단추로도 연다 (`scripts/ui/game_menu.gd`)
- 다국어(`docs/i18n.md`): 한국어, 영어, 일본어, 중국어 간체. 시작 화면이나 옵션 창에서 고른다. 아직 번역하지 않은 글은 한국어로 보인다
- 창작마당(`docs/mods.md`): 플레이어가 만든 인물, 가문, 사건, 시작 판도, 그림, 곡, 번역을 꾸러미로 넣고 켠다. 본보기 셋이 `mods` 폴더에 있다
- 찾아오는 일(`docs/affairs.md`): 조선의 벼슬아치에게 계절마다 오는 일. 답마다 얻고 잃는 것이 다르고, 승진에는 머문 햇수와 큰일이 든다
- 벼슬 사다리(`docs/ladder.md`): 조선의 벼슬을 정9품부터 정1품까지 열한 칸으로 나누고, 칸마다 권한과 일과 갈림길을 준다
- 벼슬길의 위기(`docs/peril.md`): 조선에서 탄핵과 모함, 사화에 휘말려 강등·낙향·귀양·처형을 당하고, 처형되면 먼 친족이 가문을 잇는다
- 나라의 목표(`docs/goals.md`): 단기 2년, 중기 10년, 장기 40년의 목표. 나라마다 다르고, 침입이나 왕의 바뀜이 닥치면 이어 갈지 버릴지 고른다
- 후계(`docs/heirs.md`): 자녀에게 스승을 붙이고 뒤를 이을 사람을 정한다. 밀려난 형제는 갈라져 나가 맞수가 되기도 한다
- 길잡이와 도움말(`docs/guide.md`): 처음 하는 사람에게 나라, 왕, 성주, 벼슬아치, 상인, 노예 같은 처지에 맞는 첫 할 일을 한 걸음씩 알려 준다. 도움말은 위쪽 단추나 F1
- 고구려가 멸망하면 668년 이후 발해가 강제로 생겨남
- 인물의 성별·가문·부자 관계, 초상화(출처 목록 + 남녀 기본 초상화)

아직 없는 것: 중국·일본 전역 지도(중기 확장팩).

## 실행

Godot 4.4 이상에서 이 폴더를 프로젝트로 열고 실행(F5)합니다. 설치 없이 켜는 실행 파일은 `docs/windows.md`(윈도우)와 `docs/linux.md`(리눅스)를 봅니다.

```
# 헤드리스 스모크 테스트: 플레이 가능한 세력마다 60턴 자동 진행
godot --headless --path . --script res://tests/smoke_test.gd -- 60
# 밸런스 측정: 세력마다 6판씩 100년(400턴), 플레이어 자리도 AI가 둔다 (auto면 자동 내정만)
godot --headless --path . --script res://tests/balance_test.gd -- 6 400 ai
# 시대 테스트: 남북국시대 시작, 후삼국·고려·거란 원정, 사국 → 남북국 이어하기, 저장
godot --headless --path . --script res://tests/era_test.gd -- 80
# 직접 지휘하는 싸움: 모든 길의 전장, 병력 비율별 승률, 행동, 맡는 몫, 턴 멈춤
godot --headless --path . --script res://tests/skirmish_test.gd -- 120
# 재야의 유랑, 수소문, 왕에게 인재 청하기
godot --headless --path . --script res://tests/talent_test.gd
# 상납: 국경 성 30%, 안쪽 성 50%, 국경이 옮겨질 때, 화면
godot --headless --path . --script res://tests/dues_test.gd
# 왕의 성격과 곳간: 기록, 바칠 몫, 고집, 묵은 곡식, 저장, 화면
godot --headless --path . --script res://tests/kings_test.gd
# 구휼과 전쟁 복구: 피폐해진 성, 고르는 길, 왕에게 청하기, 저장, 화면
godot --headless --path . --script res://tests/relief_test.gd
# 왕에게 출전 건의하기
godot --headless --path . --script res://tests/campaign_test.gd
# 훈련: 성마다 한 계절에 한 번 (단추, 자동 내정, 컴퓨터 세력, 저장)
godot --headless --path . --script res://tests/train_test.gd
# 성주에게 성 맡기기
godot --headless --path . --script res://tests/steward_test.gd
godot --headless --path . --script res://tests/woes_test.gd
# 관리 이동: 길, 계절마다 3칸, 끊긴 길, 저장, 화면
godot --headless --path . --script res://tests/travel_test.gd
# 업적: 목록의 조건, 얻기, 난이도, 저장, 화면
godot --headless --path . --script res://tests/feats_test.gd
godot --headless --path . --script res://tests/trials_test.gd
# 웹 맛보기판: 시작 형편, 끝까지 두기, 화면, 본편에 새지 않는지
godot --headless --path . --script res://tests/taster_test.gd -- 6
# ESC 메뉴: 저장, 옵션, 나가기 (옛 시대, 현대, 싸움)
godot --headless --path . --script res://tests/game_menu_test.gd
# 위쪽 줄과 옆 패널: 시대, 네 언어, 긴 이름과 큰 수에서 아이콘과 턴 종료가 남는지 (언어를 붙이면 하나만)
godot --headless --path . --script res://tests/top_bar_test.gd -- ko
# 옛 시대 길잡이: 처지마다 시키는 대로 따라가기, 귀띔, 도움말, 저장
godot --headless --path . --script res://tests/era_guide_test.gd
# 미래: 새로 시작, 현대에서 이어 가기, 규칙
godot --headless --path . --script res://tests/future_test.gd -- 4
# 세계에 맞는 사건: 고구려가 통일한 세계와 실제 역사 (data, real, north_south, goryeo, joseon, modern으로 나누어 돌릴 수 있다)
godot --headless --path . --script res://tests/world_test.gd -- data
# 근대에서 현대로: 세계와 가문, 앞 시대의 선택 잇기
godot --headless --path . --script res://tests/legacy_test.gd
# 그림: 삽화·초상화·문장이 모두 열리고 시대에 맞게 이어지는지
godot --headless --path . --script res://tests/art_test.gd
# 엔딩: 모든 결말의 창, 돌아보기의 저장, 옛 저장
godot --headless --path . --script res://tests/ending_test.gd
# 조사: 굳은 조사("%s을")와 남은 표시("을(를)") 찾기 (docs/josa.md)
godot --headless --path . --script res://tests/josa_test.gd
# 다국어: 언어 바꾸기, 이름과 수, 한국어로 남는 저장 (docs/i18n.md)
godot --headless --path . --script res://tests/i18n_test.gd
# 창작마당: 검사기, 켜기, 놀이와 저장, 시험 판 (docs/mods.md)
godot --headless --path . --script res://tests/mods_test.gd
# 시대별 판도 흐름: 20년마다 세력별 성 수
godot --headless --path . --script res://tests/era_balance.gd -- north_south silla 4 952
```

## 구조

| 경로 | 내용 |
| --- | --- |
| `data/eras.json` | 시대 목록과 상태 |
| `data/world/geo.json` | 모든 시대가 함께 쓰는 지형 (해안선·강·산) |
| `data/era_four/` | 사국시대 시대 팩 (era, map, factions, people, forks, forced_events JSON) |
| `data/era_north_south/` | 남북국시대 시대 팩 |
| `scripts/core/game_data.gd` | 시대 팩을 읽는 자동 로드 `GameData` |
| `scripts/core/game_state.gd` | 게임 상태와 규칙, 턴 진행, 분기점, 저장 (자동 로드 `Game`) |
| `scripts/core/legacy.gd` | 근대까지의 결과를 현대의 기업 가문으로 잇기 (`docs/worlds.md`) |
| `scripts/core/mods.gd`, `scripts/core/mod_check.gd`, `scripts/ui/mod_window.gd` | 창작마당: 꾸러미 찾기와 켜기, 검사기, 창 (`docs/mods.md`) |
| `scripts/core/josa.gd` | 앞말에 맞는 조사 고르기 (`docs/josa.md`) |
| `scripts/core/i18n.gd`, `scripts/ui/lang.gd` | 화면의 글을 고른 언어로 옮기기, 언어 고르기 (`docs/i18n.md`) |
| `scripts/core/battle.gd` | 공성전 판정 자동 처리 (컴퓨터끼리의 싸움과 자동으로 맡긴 싸움) |
| `scripts/core/skirmish.gd` | 직접 지휘하는 싸움의 규칙과 컴퓨터의 수 |
| `scripts/core/talent.gd` | 재야의 유랑과 등용, 수소문, 성주의 인재 요청 |
| `scripts/core/epilogue.gd`, `scripts/ui/ending_window.gd` | 엔딩 창과 이 판의 역사 돌아보기 (`docs/endings.md`) |
| `scripts/core/campaign.gd` | 왕에게 올리는 출전 건의 |
| `scripts/core/spy.gd` | 첩보: 남의 성에서 무엇이 보이는가, 사람을 보내 알아내기 |
| `scripts/core/prowl.gd` | 우리 성에 숨어든 첩자: 컴퓨터 나라의 염탐, 붙잡은 첩자의 처분 |
| `scripts/core/ai.gd` | 컴퓨터 세력 행동 |
| `scripts/core/travel.gd` | 관리 이동: 길 찾기와 계절마다의 걸음 |
| `scripts/core/steward.gd` | 성주에게 맡긴 성의 내정, 훈련, 징병 |
| `scripts/core/woes.gd` | 자연재해와 대응, 대비 시설 |
| `scripts/core/difficulty.gd` | 난이도 다섯 칸 |
| `scripts/core/houses.gd` | 세도 순위, 맞수 가문, 은혜와 원한, 혼담, 가풍 (docs/houses.md) |
| `scripts/core/heirs.gd` | 후계 점수, 자녀 교육과 성격, 분가와 양자 (docs/heirs.md) |
| `scripts/core/princes.gd` | 왕자들의 왕위 다툼과 편들기 (docs/princes.md) |
| `scripts/core/trials.gd`, `scripts/ui/trial_window.gd` | 도전 모드의 판정과 화면, 스스로 거는 제약 (docs/trials.md) |
| `scripts/core/taster.gd`, `scripts/ui/taster_screen.gd`, `tools/build_web_taster.py` | 웹 맛보기판: 켜기와 시작 형편, 화면, 내보내기 (docs/taster.md) |
| `scripts/core/corp_kin.gd` | 기업 후계자의 지분 다툼, 기업 사이의 은혜와 원한 (docs/corp.md) |
| `scripts/core/corp.gd`, `scripts/ui/corp_screen.gd` | 현대 기업 가문의 규칙과 화면 (`docs/corp.md`) |
| `scripts/core/future.gd`, `scripts/ui/future_window.gd` | 미래에만 있는 규칙과 [앞날] 창 (`docs/future.md`) |
| `scripts/ui/guide.gd`, `era_guide.gd`, `corp_guide.gd` | 길잡이와 도움말의 틀, 옛 시대, 현대·미래 (`docs/guide.md`) |
| `scripts/ui/map_view.gd` | 지도 그리기, 확대·이동, 도시 선택 |
| `scripts/ui/minimap.gd` | 미니맵: 전체 지도와 지금 보이는 곳, 눌러서 이동 |
| `scripts/ui/map_scenery.gd` | 지도의 강, 호수, 산줄기, 명산과 명소 그림 |
| `data/world/landmarks.json` | 명산과 명소의 자리, 세운 해와 사라진 해 |
| `scripts/ui/main.gd` | 화면 구성과 대화 상자 |
| `scripts/ui/skirmish_scene.gd` | 직접 지휘하는 싸움의 화면 (`skirmish_board.gd` 격자 전장 그림과 연출) |
| `scripts/ui/sfx.gd` | 효과음 (자동 로드 `Sfx`), 소리 설정 창. 설명은 `docs/sound.md` |
| `scripts/ui/bgm.gd` | 배경 음악 (자동 로드 `Bgm`). 곡 넣는 법은 `docs/music.md` |
| `homepage/` | 홍보 웹페이지. 게임과 따로 돈다 (`homepage/README.md`) |
| `tests/` | 스모크 테스트, 밸런스 측정, 화면 캡처 스크립트 |

규칙은 화면과 분리되어 있어서 새 시대를 더할 때는 `data/<시대>/` 폴더를 만들고 엔진 코드는 최소한으로 고칩니다.

## 데이터 주의

데이터 규칙은 `docs/data.md`, 초상화 출처 기록은 `docs/portraits.md`를 봅니다.


인물의 능력치는 게임용 판단이며, 등장·사망 연도 일부는 근사치입니다. 출처 확인은 데이터 확장 단계에서 진행합니다.

## 글꼴

| 파일 | 쓰는 곳 |
| --- | --- |
| `NotoSansKR-Medium.ttf` | 본문 (본고딕) |
| `HanjaFallback-Medium.ttf` | 본고딕 한국어판에 없는 한자 9,944자. Noto Sans TC·JP·SC에서 뽑아 합친 파일 |
| `GowunBatang-Bold.ttf` | 제목, 나라·성·인물 이름 (고운바탕) |
| `NanumGothic-Bold.ttf` | 지도 위 병력 숫자 (나눔고딕) |
| `HanjaRare-Regular.ttf` | 본고딕과 HanjaFallback에도 없는 인명 한자. 하나조노 명조에서 뽑은 파일 (`tools/make_rare_hanja.py`) |

`assets/fonts/`의 글꼴은 모두 SIL Open Font License 1.1을 따릅니다 (같은 폴더의 OFL 파일). 게임에 넣어 팔 수 있지만, 글꼴 파일만 따로 팔 수는 없습니다.

본문 글꼴은 `scripts/ui/ui_theme.gd`의 `body_font()`와 `project.godot`의 `theme/custom_font`에서 바꿉니다. 화면은 1600×900 기준으로 그리고 창 크기에 맞춰 글자와 함께 커집니다 (`window/stretch`).
