# 역사 배경 (`data/<시대>/backgrounds.json`)

이벤트 창, 갈림길 선택 창, 연표의 "역사 배경"을 누르면 그 일이 실제로는 어떻게 일어났는지 보여 준다. 창은 `scripts/ui/history_window.gd`, 글을 찾는 곳은 `GameData.background_of()`다. 글이 없는 사건에는 단추가 없다.

| 필드 | 뜻 |
| --- | --- |
| `id`, `title` | 글의 식별자와 제목 |
| `for` | 이 글을 쓰는 사건·스크립트 id 목록. 없으면 `id` 하나. 스크립트 id는 `_intro`·`_result`·`_start`·`_end`·`_none`을 떼고 적는다. 멸망은 `fall_<세력>` |
| `real` | 실제 역사와 같은 결말 (`history`, `repelled`, `conquered`). 결말이 이와 다르면 "이 판의 역사는 실제와 다르게 흘렀습니다"라고 알린다 |
| `before`, `event`, `after` | 앞선 사정, 벌어진 일, 그 뒤. 문단 목록이고 꼭 있어야 한다 |
| `debate` | 기록이 서로 다른 점과 뒷날의 해석 |
| `game` | 게임이 실제와 다르게 옮긴 점 |
| `people`, `see` | 나오는 인물 id, 이어지는 글 id |
| `sources` | 확인한 문헌 |

## 쓰는 법

- 사료를 직접 확인하고 쓴다. 한국·중국·일본 기록이 있으면 견주고, 다르면 어느 쪽이 맞다고 고르지 말고 `debate`에 함께 적는다.
- 기록에 있는 일은 그대로, 해석은 "보는 견해가 있다"처럼 구별해서 쓴다. 후대의 전설은 전설이라고 밝힌다.
- 이벤트 글을 되풀이하지 않고 까닭과 결과를 쓴다. 한 편은 500~1,200자.

지금은 사국시대 17편, 남북국시대 26편이 있다. 시험: `godot --headless --path . --script res://tests/background_test.gd`
