# 창작마당: 꾸러미 만들기

플레이어가 만든 인물, 사건, 시작 판도, 그림, 곡, 번역을 폴더 하나(꾸러미)로 묶어 게임에 넣는다. 게임을 고치지 않고, 코드는 받지 않는다. 설계와 까닭은 [창작마당 설계](https://claude.ai/artifact/D8pTaBytgSeXsCBmHuEP97).

## 쓰는 법

1. 시작 화면의 **창작마당**에서 받은 압축 파일을 넣거나(끌어다 놓아도 된다) `%APPDATA%\Godot\app_userdata\해동천하\mods`(리눅스 `~/.local/share/godot/app_userdata/해동천하/mods`, 맥 `~/Library/Application Support/Godot/app_userdata/Haedong Cheonha/mods`)에 폴더를 둔다. 창작마당의 [꾸러미 폴더 열기]가 그 폴더를 연다.
2. 목록에서 켠다. 그림, 곡, 번역은 바로 쓰인다.
3. 이야기(인물, 사건, 시작 판도)는 새 판을 시작할 때 **시작 설정** 창에서 고른다. 그 판의 저장에 함께 담기므로, 나중에 꾸러미를 지우거나 고쳐도 하던 판은 그대로다. 그림은 저장에 담기지 않는다. 이야기를 켠 판에서는 업적을 얻지 못한다(`docs/achievements.md`).

게임에 딸려 오는 본보기는 실행 파일 옆 `mods` 폴더(저장소의 `mods/`)에 있다. 맥에서는 앱을 오른쪽 클릭해 [패키지 내용 보기]를 누르면 `Contents/Resources/mods`에 있다. 베껴서 고치는 것이 가장 쉽다.

## 폴더

```
sejong10/
  mod.json       꼭 있어야 한다
  cover.webp     표지 (png도 된다)
  people.json    인물과 가문
  events.json    사건과 글
  start.json     시작 판도
  portraits/     초상화. 파일 이름은 인물의 id: js04.webp
  events/        사건 그림. 파일 이름은 글(script)의 id: hunmin_1446.webp
  music/         곡. 이름 짓는 법은 docs/music.md (ogg, mp3)
  lang/          번역 en.json, ja.json, zh.json: {"원문": "번역"}
```

이 밖의 파일이 있으면 켜지지 않는다. `README`로 시작하는 파일은 있어도 되고 읽지 않는다. `_`로 시작하는 칸(`_doc`)은 설명을 적는 자리다.

한도: 꾸러미 200MB, 파일 2000개, JSON 2MB, 그림 5MB에 한 변 2048픽셀, 곡 40MB.

## mod.json

```
{"id": "sejong10", "name": "세종이 10년 더 산다면", "author": "만든 사람", "version": "1",
 "desc": "소개", "eras": ["joseon"]}
```

- `id`: 영문 소문자, 숫자, 밑줄. 꾸러미가 새로 만드는 번호는 모두 이것과 밑줄로 시작한다 (`sejong10_live`).
- `eras`: `four_kingdoms`, `north_south`, `goryeo`, `joseon`, `modern`. 현대와 미래에는 아직 이야기를 더할 수 없다. 시대가 둘 이상이면 인물, 가문, 사건, 글마다 `era`를 적는다 (적지 않으면 첫 시대).

## people.json

`people`의 칸은 `docs/data.md`의 인물과 같다. 꼭 적을 것은 `id`, `name`, `gender`, `faction`, `home`, `stats`(1~100), `appear`, `death`. 선택은 `clan`, `father`, `royal`, `bio`, `sources`.

게임에 있는 인물의 `id`를 쓰면 그 사람을 고친다. 적은 칸만 바뀐다: `{"id": "js04", "death": 1460}`.

`clans`: `id`, `name`(가람 온씨), `surname`(온), `desc`.

## events.json

사건(`events`):

| 칸 | 뜻 |
|---|---|
| `id`, `year`, `season` | 번호, 해, 계절 (봄 0, 여름 1, 가을 2, 겨울 3) |
| `needs` | 일어날 조건. 꼭 적는다. 늘 일어나면 `{}` |
| `effects` | 일어나는 일. 없으면 글만 보인다 |
| `chron` | 연표에 남길 한 줄. `effects`가 있으면 꼭 적는다 |
| `script` | 보여 줄 글의 `id` |
| `replaces` | 이 사건이 일어나면 더는 일어나지 않을 게임의 사건 `id` 목록 |
| `requires_facts`, `blocked_by_facts` | 있어야 하는 사실, 있으면 안 되는 사실 |

역사를 크게 바꾸면 `replaces`를 잊지 않는다. 세종을 살려 두기만 하면 3년 뒤 계유정난이 그대로 일어난다. 게임의 사건 `id`는 `data/<시대>/forced_events.json`, `forks.json`, `life_events.json`에 있다.

`needs`의 낱말은 `docs/worlds.md`와 같다: `alive` `alive_any` `dead` `player_is` `player_not` `leads` `border` `holds` `holds_any` `owner` `owner_not` `ruler_is` `person_in` `person_not_in` `person_gone` `facts` `no_facts` `outcome`.

효과(`effects`):

| `type` | 칸 |
|---|---|
| `live_on` | `person`, `to`(그해까지 산다) |
| `kill_people` | `people`, `why` |
| `move_people` | `people`, `to`(나라) |
| `make_ruler` | `person`, `faction`, `kill_prev`, `why` |
| `gain` | `person`, `merit` `fame` `infl` `gold` `off`(관직 0~4) |
| `gold`, `loyalty` | `faction`, `add` |
| `city_loyalty` | `city`, `max` |
| `grow` | `faction`, `cities`, `agri` `comm` `def` |
| `calamity` | `faction`, `cities`, `spare_capital`, `loyalty`, `troops` `pop` `agri` `food` `gold`(곱하는 수, 0~1), `woe`(자연재해로 이어 대응을 묻는다. `{"k": 종류, "hurt": 참거짓}`), `at`(적으면 이 성을 쥔 나라가 겪는다). 재해 종류와 규칙은 `docs/woes.md` |
| `transfer_city` | `city`, `from`, `to` |
| `cede`, `revolt` | `cities`, `from`, `to` |
| `capital` | `faction`, `city` |
| `annex` | `faction`, `to` |
| `relation` | `a`, `b`, `set`이나 `add` |
| `break_alliance`, `break_peace` | `a`, `b` |
| `fact` | `name`. 꾸러미가 만든 사실은 다음 시대에도 남는다 |
| `invasion` | `id`, `name`, `attacker`, `target`, `army`, `waves`, `attrition`, `train`, `generals`, `withdraw`, `script`. 글은 `<script>_start`, `_end`, `_none` |

글(`scripts`): `id`, `title`, `lines`, `art`, `sources`. 한 줄은 `{"who": "js04", "text": "..."}`. `who`를 빼면 해설이고, `ruler:joseon`이면 그때의 군주다. 글에는 `{year}` `{f:joseon}` `{ruler:joseon}` `{city:hanseong}` `{owner:hanseong}`을 쓸 수 있고, 대괄호는 쓸 수 없다.

## start.json

`name`, `desc`, `owners`(`{"성": "나라"}`), `relations`(`a` `b` `value` `allied`), `vassals`(`vassal` `to`), `rulers`(`{"나라": "인물"}`), `factions`(있는 나라를 고치거나 컴퓨터가 맡는 새 나라를 더한다). 성을 모두 잃는 나라가 있으면 켜지지 않는다. 시작 설정에서 다른 판도와 함께 고를 수 없다.

## 시험해 보기

창작마당 창의 **시험 판**은 컴퓨터끼리 마지막 사건의 5년 뒤까지 돌려 사건마다 일어났는지, 오류가 났는지 알려 준다. 파일을 고친 뒤에는 **다시 읽기**를 누른다.

## 역사와 사람

- 꾸러미의 사건에는 늘 "창작"과 만든 사람의 이름이 붙고 역사 배경 단추가 없다.
- 살아 있는 사람, 실존 기업, 허락받지 않은 사진과 그림을 넣지 않는다. 학살과 식민 지배를 찬양하거나 어떤 민족을 비하하는 것은 넣지 않는다.

## 구현

- `scripts/core/mod_check.gd`: 읽기와 검사. 잘못이 하나라도 있으면 통째로 쓰지 않는다. **새 효과나 조건 낱말을 게임에 더하면 여기의 `EFFECTS`, `NEEDS`에도 더한다.** 더하지 않으면 꾸러미에서 쓸 수 없을 뿐이다.
- `scripts/core/mods.gd`: 찾기, 켜고 끄기, 압축 파일. `scripts/ui/mod_window.gd`: 창과 시험 판.
- `GameData.mods`에 이 판의 꾸러미 자료가 있고 `_apply_mods()`가 시대를 읽을 때마다 더한다. 저장의 `mods` 칸에 그대로 남는다.
- 시험: `tests/mods_test.gd`.
