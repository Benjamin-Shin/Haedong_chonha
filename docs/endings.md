# 엔딩과 돌아보기

통일, 시대의 끝, 멸망, 대 끊김, 기업의 부도, 현대 결산, 2130년 결산, 화성 도시, 통일·연합이 모두 같은 창(`scripts/ui/ending_window.gd`)으로 끝난다. 그림, 글, 이 판의 기록, 판도(기업은 재계 순위)의 흐름, 시대마다 지나온 길을 보여 준다. 보여 줄 것은 `scripts/core/epilogue.gd`(`Epilogue`)가 만든다.

## 돌아보기의 재료

- **연표** (`chron`): 줄마다 `me`(우리 일)와 `pick`(플레이어가 직접 고른 갈림길)을 덧붙인다. 시대마다 큰일 16개를 골라 보이고, "연표 모두 보기"로 전부 볼 수 있다. 고르는 무게는 `Epilogue.weight`.
- **자취** (`trail`): 나라마다 성의 수와 이끄는 사람을 바뀔 때만 적는다. 시대를 넘어도 이어진다. 기업은 해마다 재계 순위와 회장을 적는다.
- 자취가 없는 옛 저장은 판도 그림과 이끈 사람을 빼고 연표만으로 끝맺는다.
- 붉은 줄 가운데 "실제 역사와 달라진 일"로 세는 것은 `Epilogue.differs`: 역사와 다른 길, 사라진 역사(`lost`), 지어낸 이야기(`fiction`), "실제 역사에서 …"로 시작하는 줄.
- **업적**: 이 판에서 얻은 업적의 이름을 기록 아래에 적는다 (`docs/achievements.md`).

## 그림과 글

`events/end_unify_<시대>`, `end_unify_other`(남이 통일함), `end_year_<시대>`, `end_fall`(조선과 근대는 `end_fall_<시대>`), `end_line`, `end_corp_bankrupt`, `end_corp_line`, `end_corp_2029`, `end_future_2130`, `end_union_asia`. 화성 도시와 통일은 사건 그림(`future_mars_city`, `future_union_5`)을 같이 쓴다. 어느 나라로 끝나도 맞도록 그림의 깃발에는 글자를 넣지 않는다.

실제 역사와 견주는 글은 `data/endings.json`에 있다.

## 통일한 뒤

통일 결산에서 "이 시대를 계속한다"를 고르면 그 시대의 마지막 해에 다시 결산하고 다음 시대로 넘어갈 수 있다.

## 끝난 판의 저장

끝난 판도 저장 칸에 남는다. 시작 화면의 단추는 "이어하기" 대신 "결말 보기"가 되고, 누르면 결산이나 엔딩 창을 다시 보여 준다 (`Game.saved_over`, `Corp.saved_info`의 `over`, `TrialWindow.saved`의 `over`).

- 기업의 판은 마지막 겨울을 넘기며 끝나므로 `t`가 이듬해 봄(2131년 봄)을 가리킨다. 화면과 연표에는 `Corp.when_str`이 마지막 해의 겨울로 적는다. 저장의 `t`는 고치지 않는다.
- 2100년에 끝나던 예전 저장은 끝난 판으로 치지 않고 2101년 봄부터 이어진다 (`Corp._lengthen`, `docs/future.md`).
- 2029년 결산은 끝난 판으로 치지 않는다. 미래의 첫 계절로 저장되어 이어진다.
- 기업의 부도와 대 끊김은 끝난 판으로 저장하지 않는다. 저장에는 그 전 계절이 남아 다시 해 볼 수 있다.

## 시험

```
godot --headless --path . --script res://tests/ending_test.gd
xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tests/ending_test.gd -- /tmp/shots   # 엔딩 창을 PNG로
```
