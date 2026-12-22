# 데이터 규칙

## 인물 (`data/<시대>/people.json`)

| 필드 | 뜻 |
| --- | --- |
| `id`, `name`, `gender` | 식별자, 이름, 성별(m/f). 성별은 기본 초상화를 고르는 데 쓴다 |
| `clan`, `father` | 가문(`clans.json`의 id)과 아버지의 인물 id. 가계를 이어 다음 시대 후손 인물로 넘긴다 |
| `faction`, `home` | 처음 섬기는 세력, 등장하는 도시 |
| `stats` | 통솔·무력·지력·정치·매력. 게임용 판단 |
| `appear`, `death` | 등장 연도, 자연사 연도 |
| `historical_violent_death` | 실제 역사에서 전사·횡사한 해. 이 세계에서는 강제로 죽이지 않고 연표에 갈림을 적는다 |
| `portrait` | 비워 두면 `data/portraits.json`에서 찾고, 없으면 기본 초상화 |
| `sources` | 고증에 쓴 문헌 (예: "삼국사기 권44 열전 거칠부") |
| `approx_years` | true면 등장·사망 연도가 추정치 (생몰년이 기록에 없어 활동 시기로 잡음) |

사국시대는 약 300명, 다른 시대는 150–200명을 목표로 한다. 두 시대에 걸친 인물은 같은 id를 써서 다음 시대로 이어진다 (docs/eras.md). 가급적 실존 인물로 채우고, 이름이 전하지 않는 인물은 `unnamed: true`로 표시한다.

## 시대 목록과 지형

- `data/eras.json`: 시대 순서, 시대 팩 폴더(`dir`), 상태(`ready`면 고를 수 있음).
- `data/world/geo.json`: 모든 시대가 함께 쓰는 지형. 시대 팩의 `map.json`에 같은 키가 있으면 그 시대만 덮어쓴다.
- 도시의 `region`: peninsula, manchuria, china, japan, steppe. 중국·일본 확장팩에서 쓴다.

## 시대 (`era.json`)

| 필드 | 뜻 |
|---|---|
| `start_year`, `end_year` | 시작·끝 해. 끝 해 봄이 되면 시대 결산을 띄운다 |
| `next_era` | 다음 시대 id |
| `unify_label`, `goal_text` | 통일의 이름과 목표 설명 (`map.json`의 `peninsula`가 통일 대상 성) |
| `carryover.faction_map` | 앞 시대 세력 id → 이 시대 세력 id |
| `rules` | 시대만의 규칙. 아래 참고 |

시대 규칙 (`rules`):
- `sea_trade`: 바닷길이 닿는 성의 상업 수입 `+bonus`, 무역항(`hubs`)은 그만큼 더.
- `unrest`: `from`년부터 `factions`의 지방 성 민심이 해마다 `decay`씩 깎이고, 민심 40 미만이면 병사가 `desertion` 비율로 흩어지며, `threshold` 미만이면 `chance` 확률로 `to` 세력(호족)에 떨어져 나간다. 세력의 성이 3개 이하이면 떨어져 나가지 않는다.
- `peace`: `{a, b, until}` 기간에는 컴퓨터가 상대를 먼저 치지 않는다. `b: "*"`이면 a는 아무도 먼저 치지 않는다. 한쪽이 먼저 공격하면 그 평화는 깨진다.
  선택 필드: `from`(시작 해), `except`(`"*"` 평화에서 빠지는 상대. 예: 고려는 밖으로 쳐 나가지 않지만 대위·삼별초·민란과는 싸운다),
  `from_facts`(이 사실이 모두 있어야 시작. 예: 몽골과의 강화), `end_facts`(이 사실 중 하나라도 생기면 끝. 예: 공민왕의 반원 개혁).
- `tribute`: `[{payer, to, gold, food, from_facts, end_facts}]` 사실이 맞는 동안 해마다 payer가 to에게 금과 군량을 바친다 (원 간섭기).
- `dammul`: 남북국시대의 가상 특성 (docs/clan_mode.md).

## 가문 (`clans.json`)

성씨·본관 단위로 묶는다. 나라별 성씨·본관 목록과 기록에 이름이 남은 사람들의 목록은 `data/world/surnames.json`, `data/world/names/`에 따로 있다 (docs/names.md). `surname`은 가상 후손의 성, `name_style`은 이름 짓는 방식(`kr` 기본, `jp`, `jp_royal`, `steppe`).

**대물림**: 가문이 있는 인물이 죽을 때, 명단에 아직 살아 있거나 등장을 기다리는 자녀(`father`가 그 인물)가 없으면 가상의 자녀 하나가 태어나 뒤를 잇는다. 세력·고향·왕족 신분을 이어받고, 능력치는 부모 절반 + 새로 정한 값 절반, 수명은 25–45년. 가상 인물은 `fic: true`이고 id는 `x1`, `x2` …. 왕위는 역사 인물인 왕족이 먼저, 없으면 죽은 군주의 자녀, 그다음 다른 가상 왕족 순으로 잇는다. 가상 후손도 시대를 넘어 이어지므로, 예컨대 고구려가 살아남으면 고씨 왕실이 남북국시대에도 이어진다. 게임 화면의 「족보」에서 볼 수 있다.

 족보를 차용할 때는 어느 족보·문헌에서 왔는지 `sources`에 적는다. 족보의 상대(고대) 부분은 후대에 덧붙여진 경우가 많으므로, 역사서와 어긋나면 역사서를 따르고 `note`에 차이를 남긴다.

## 세력 (`factions.json`)

| 필드 | 뜻 |
|---|---|
| `aggression` | AI 공격성. 출진에 필요한 승산 = 0.80 - 공격성 × 0.16 (군주 통솔이 높으면 공격성이 오른다) |
| `external` | 바깥 세력(중원·일본·북방). 시대를 이을 때 이 세력의 새 성은 그대로 둔다 |
| `emblem` | 문장 그림이 없을 때 빌려 쓸 문장 (예: 후백제 → baekje) |
| `spawn_only` | 처음에는 없고 사건으로 생기는 세력 |
| `hinterland` | 지도 밖 본국에서 해마다 오는 지원. `from` 연도부터 `troops`·`gold`·`food`를 받고, 가장 약한 국경 성의 병력을 `cap`까지만 채운다. 지도 위 영토가 시작보다 3성 넘게 늘면 끊긴다. 중원 왕조(589년 수 통일 뒤 증가)와 돌궐(630년 동돌궐 멸망 뒤 끊김)에 쓴다. |

## 밸런스 기준

`tests/balance_test.gd`로 잰다. 2026-12 조정 때 맞춘 목표:
- 모든 세력을 AI가 둘 때 100년 뒤에도 사국 대부분이 살아 있고, 50년 구간마다 성 몇 개는 주인이 바뀐다 (완전 고착 없음).
- 플레이어가 자동 내정만 해도 100년 동안 멸망하지 않는다 (영토는 줄 수 있음). 가야는 1성으로 버티는 어려운 시작이다.
- AI는 군량으로 6계절을 버틸 수 있을 때만 징병한다.
- 수백 년짜리 시대(고려 456년)에서도 숫자가 폭주하지 않게 (2026-12 고려 팩 때 추가):
  - 인구는 농업 × `POP_PER_AGRI`(120) + 1만까지만 는다.
  - AI는 나라 전체 병력이 인구의 `ARMY_SHARE`(20%)를 넘으면 징병하지 않는다. 오랜 평화로 먼저 쳐들어오지 않는 이웃의 병력은 30%만 위협으로 센다.
  - 컴퓨터가 움직이는 나라의 창고는 금 2만 + 성마다 1500, 군량 10만 + 성마다 8000을 넘지 않는다.

## 강제 사건 (`forced_events.json`)

- `rename_faction`: 정해진 해에 세력 이름과 군주가 바뀐다 (북제 → 수 → 당).
- `spawn_faction`: 조건이 맞으면 매년 봄 검사해 새 세력을 세운다. 고구려가 멸망한 뒤 668년 이후 첫 봄에 발해가 일어난다. 플레이어의 도읍은 빼앗지 않는다.
- `rename_faction`의 선택 필드: `region`(연표에 "중원의" 등), `keep_dynasty`(나라 이름만 바뀜), `requires_ruler`(새 군주가 그 세력에 없으면 일어나지 않음), `depose`(앞 군주가 죽음), `depose_why`(앞 군주가 죽는 까닭).
- `effects`: 정해진 해에 효과 묶음(`effects`)을 적용하고 `chron`을 연표에 남긴다 (금이 요의 동경을 빼앗다, 최충헌이 왕을 바꾸다, 원의 동녕부).
- 모든 강제 사건의 선택 필드: `requires_facts`(이 사실이 모두 있어야 일어남), `blocked_by_facts`(이 사실이 하나라도 있으면 안 일어남), `lost`(안 일어났을 때 연표의 "사라진 역사").
- `spawn_faction`의 선택 필드: `when.year_max`, `when.faction_alive`, `when.max_loyalty`(후보 성의 민심이 이 값 이하일 때만), `take`(같은 주인의 성을 함께 가져감).
- `annex`: 정해진 해에 한 세력이 다른 세력에 귀순한다 (935년 신라 → 고려). 플레이어 세력은 귀순하지 않는다. `requires_name`이면 받는 세력의 이름이 맞을 때만.
- `special_phase`: 원정 같은 특수 국면 (아래). 속국은 아직 구현 전이다.

분기점·생애 사건·`effects` 사건의 효과: `move_people`, `break_alliance`, `relation`(`add` 또는 `set`), `kill_people`(인물이 죽음), `transfer_city`(`from` 세력의 성이면 `to`로 넘김), `gold`,
`fact`(사실을 남김), `calamity`(재난), `revolt`(성들이 `to` 세력으로 돌아섬), `make_ruler`(인물을 군주로. `kill_prev`면 앞 군주가 죽음), `gain`(인물의 공적·명성·영향력·재산·관직),
`loyalty`(세력 전체 민심), `city_loyalty`(성 민심 상한), `invasion`(효과 자체가 원정 정의. 서희가 담판 대신 싸우면 거란의 1차 침입),
`phase_army`(진행 중인 원정 `phase`의 원정군에 `mult`를 곱함. 귀주대첩), `capital`(도읍 옮기기. 강화 천도), `break_peace`(두 세력의 오랜 평화를 깸).

발해는 사국시대에서는 AI 세력이고, 발해가 있는 시대의 시나리오에서는 플레이어가 고를 수 있다 (`playable_eras`).


## 사건 설명 스크립트 (`event_scripts.json`)

역사 사건이 일어날 때 보여 주는 장면이다. 같은 `id`에 판본을 여러 개 두면 `when` 조건이 맞는 첫 판본을 쓴다. 장면(`lines`)마다 `when`을 따로 둘 수 있어서, 실제 역사대로 흘렀는지 비틀어졌는지에 따라 문장이 바뀐다.

| 필드 | 뜻 |
|---|---|
| `who` | `narr`(해설), 인물 id, 또는 `ruler:<세력>`(그 세력의 현재 군주) |
| `when` | `player_is`, `player_not`, `alive`, `dead`, `person_in`({인물: 세력}), `person_gone`, `outcome`({사건 id: 결과}), `ctx`({키: 값}) |
| 자리표시 | `{year}` `{player}` `{f:세력}` `{ruler:세력}` `{city:성}` `{owner:성}`, 그리고 ctx 값 (`{took}`, `{by}`, `{name}`) |
| `sources` | 장면 내용의 근거 문헌 |

부르는 곳: 게임 시작(`intro`), 분기점(`script`는 고르기 전 소개, `<분기점 id>_result`는 결과), 강제 사건의 `script`, 원정(`<script>_start` / `_none` / `_end`), 세력 멸망(`fall`).

## 특수 국면: 원정 (`type: special_phase`, `phase: invasion`)

지도 밖에서 온 원정군(`army`)이 `waves` 계절 동안 대상 세력의 국경 성을 하나씩 친다. 계절마다 `attrition` 비율만큼 남고(보급난·역병), 함락한 성에는 30%를 남긴다. 원정 중 플레이어는 공격 세력과 외교를 할 수 없다.

결과(`outcomes`): 성을 0~1개 잃으면 `repelled`(막은 쪽 금·군량·민심 보상, 친 쪽 민심 하락), 2개 이상이면 `pushed`, 멸망하면 `conquered`, 조건이 안 맞아 일어나지 않으면 `none`. 뒤 사건의 스크립트가 이 결과를 읽는다 (예: 618년 수 멸망 장면).

`tests/invasion_test.gd`로 결과 분포를 잰다. 2026-12 기준, 모두 AI일 때 612년 원정은 일어난 판의 절반 남짓에서 고구려가 막아 낸다.
