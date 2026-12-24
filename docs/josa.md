# 조사

이름이나 숫자를 끼워 넣는 글은 앞말이 무엇이 될지 모르므로, 조사를 하나로 적지 않고 표시로 적는다.

| 표시 | 받침 있음 / 없음 |
|---|---|
| `을(를)` `은(는)` `이(가)` `과(와)` | 을/를, 은/는, 이/가, 과/와 |
| `(으)로` | 으로 / 로 (ㄹ 받침은 로) |
| `(이)` | 이 / 없음: `(이)라고`, `(이)나` |

```gdscript
Game.add_log("%s이(가) %s을(를) 함락했다." % [나라, 성])   # 돌궐이 등주를 함락했다.
```

- 맞는 조사는 `Josa.fix()`(`scripts/core/josa.gd`)가 고른다. 숫자(45가, 120이)와 로마자(LNG는), 닫는 따옴표, `[/b]`, 괄호로 덧붙인 말(`등주(도읍)를`)도 안다.
- 다음은 스스로 `fix()`를 부르므로 표시만 적으면 된다: `Game.add_log` `Game.add_chron` `Game.fill_text`(사건 글의 `{took}` 등), `Corp._log` `Corp._chron`, main.gd의 `_dialog` 제목, `_text` `_message` `_choose` `_pick_list` `_story_dialog`, 싸움의 말.
- 그 밖에 글을 바로 `Label.text`나 `tooltip_text`에 넣을 때는 `Josa.fix(글)`로 감싼다.
- `Offices.josa`와 `Corp.josa`는 같은 함수를 부르는 옛 이름이다.

`tests/josa_test.gd`가 코드와 사건 글에 하나로 굳은 조사(`"%s을"`)를 찾고, 시대를 돌려 기록에 표시가 남는지 본다.
