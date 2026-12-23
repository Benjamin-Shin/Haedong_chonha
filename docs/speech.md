# 사람들의 말투

글은 `data/world/speech.json`, 고르는 규칙은 `scripts/core/speech.gd`에 있다. `Speech.say(Game, 말하는 사람, 듣는 사람, 때)`가 한 줄을 돌려준다.

말투는 두 가지로 정한다.

1. **갈래** (말하는 사람): 왕 `king`, 부모 `parent`(듣는 사람이 자녀일 때), 왕비·태후·공주 `queen`, 여인 `woman`, 재야 `free`, 백성 `folk`, 임금 앞의 신하 `subject`, 무관 `mil`, 문관 `civ`. 갈래에 맞는 글이 없으면 `any`에서 찾는다. 여왕은 왕의 말을 쓴다.
2. **말높이** (두 사람 사이): 윗사람에게 `up`(습니다), 비슷하면 `even`(하오), 아랫사람에게 `down`(하게). 지위는 왕 > 왕실 여인 > 재상 > 대신 > 중급 > 하급 > 백성 > 하인 순이고, 명예 관등도 친다(2단계부터 대신, 4단계부터 재상). 같은 관직이면 성주가 위다. 자녀는 부모에게 높인다. 재야와 하급·중급 관리는 서로 하오를 쓴다.

왕은 누구에게나 "그대", "~하라"로 말하고 자신을 "과인"이라 한다. 왕의 부름 글(`court.gd`)도 같은 말투다.

때: `cold`(꺼림) `new`(서먹함) `known` `close` `devoted` `sour`(충성 60 미만) `gift` `order_ok` `order_bad` `learn` `recommend` `hire_yes` `hire_no` `party_yes` `party_no` `party_take` `swayed`(이간질에 흔들림) `caught`(계략을 들켰을 때).
임금 앞에서는 `sour` 대신 `sour_king`을 쓴다.

개인마다 다른 말투를 더할 때는 `speech.json`에 새 갈래를 넣고 `Speech.kinds()`가 그 갈래를 맨 앞에 돌려주게 한다.

시험: `godot --headless --path . --script res://tests/speech_test.gd`
