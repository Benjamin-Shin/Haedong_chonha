# 난이도

싸움, 살림, 재해, 외교, 조정 다섯 칸을 저마다 이야기·보통·어려움으로 맞춘다. 값은 `data/world/difficulty.json`, 규칙은 `scripts/core/difficulty.gd`에 있다. 현대와 미래는 시장과 위기 두 칸을 쓴다.

- 보통은 모든 값이 1이나 0이다. 난이도가 생기기 전의 세기 그대로다.
- 시작할 때 한 단계를 고르거나 다섯 칸을 따로 맞춘다(`main.gd _pick_difficulty`). ESC 메뉴의 옵션에서 놀다가 바꾼다.
- 상태는 `Game.diff {칸: 단계}`와 `Game.diff_low {칸: 가장 낮았던 단계}`다. 저장하고, 시대를 넘어 이어진다. 없는 옛 저장은 보통으로 읽는다. 결산 창에는 가장 낮았던 난이도를 적는다.
- **컴퓨터 나라에 공짜 금이나 병력을 주지 않는다.** 어려움은 이웃이 더 대담하고 우리 살림이 빠듯한 것이다.
- 역사 고정도(다른 인물이 역사를 얼마나 따르는가)와는 따로다. 시작 화면의 나라 카드에 적힌 것은 "시작 형편"이고 이 설정과 다르다.

| 칸 | 값 | 이야기 | 보통 | 어려움 | 쓰는 곳 |
|---|---|---|---|---|---|
| 싸움 | `grace` 시작 뒤 우리를 치지 않는 계절 | 20 | 8 | 4 | `AI._choose_target`, `_stage` |
| | `bold` 우리를 칠 때 더하는 승산 | -6% | 0 | +5% | `AI._choose_target` |
| | `raids` 한 계절의 출진. 둘째는 우리만 노린다 | 1 | 1 | 2 | `AI.run` |
| | `invasion` 우리에게 오는 원정군 | 70% | 100% | 120% | `Game.start_invasion` |
| 살림 | `income` 우리가 맡은 성의 세금과 추수, 장사·제작·농사 | 120% | 100% | 90% | `Game.city_income`, `hero_act` |
| 재해 | `rate` 우리나라에 드는 횟수 | 50% | 100% | 140% | `Woes._roll` |
| | `harm` 피해 | 70% | 100% | 120% | `Woes._hurt` |
| 외교 | `chance` 제안을 받아들일 가망 | +15%p | 0 | -10%p | `Game.diplomacy`, `vassal_chance` |
| | `spy` 첩보의 가망. 우리 성에 오는 첩자에게는 거꾸로 든다 | +15%p | 0 | -10%p | `Spy.chance`, `Prowl.chance` |
| 조정 | `rival` 맞수 가문과 다른 계파가 우리를 노리는 잦기 | 60% | 100% | 140% | `Houses.malice`, `Court.scheme_chance`, `Heirs.split_chance`, `Princes.trouble` |

## 현대와 미래

상태는 `Corp.diff`와 `Corp.diff_low`이고, 칸은 `corp_knobs`다. 창업 창에서 한 단계를 고르고 옵션에서 두 칸을 따로 바꾼다. 난이도가 없던 옛 저장은 보통이다.

| 칸 | 값 | 이야기 | 보통 | 어려움 | 쓰는 곳 |
|---|---|---|---|---|---|
| 시장 | `want` 우리 물건을 찾는 손님 | 120% | 100% | 95% | `Corp._market` |
| 위기 | `harm` 나쁜 사건의 깊이, 태풍 피해, 미래의 위기가 자라는 빠르기 | 70% | 100% | 120% | `Corp._deep`, `storm`, `Future.growth` |
| | `rate` 태풍과 큰물의 횟수 | 50% | 100% | 140% | `Corp._weather`, `Future._crises` |

새 값을 더할 때는 `knobs`에 키를 더하고 `Difficulty.v(game, 칸, 키)`로 읽는다.
