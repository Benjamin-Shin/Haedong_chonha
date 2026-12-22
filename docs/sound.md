# 소리

효과음 31개는 모두 `tools/make_sfx.py`가 수식으로 합성한 것이다. 녹음이나 내려받은 음원을 쓰지 않았다.

| 파일 | 내용 |
|---|---|
| `data/sounds.json` | 소리 목록: 이름, 설명, 언제 나는지, 음량 보정(`db`) |
| `assets/sfx/<id>.ogg` | 소리 파일. 같은 이름의 ogg로 바꿔 넣으면 그 소리가 난다 |
| `scripts/ui/sfx.gd` | 자동 로드 `Sfx`: 재생, 음량, 소리 설정 창 |
| `tests/sfx_test.gd` | 파일이 다 있는지, 알맞은 때에 나는지 |

## 다시 만들기

```
python3 tools/make_sfx.py            # 전부
python3 tools/make_sfx.py win fork   # 고른 것만
```

numpy와 ffmpeg가 필요하다. 소리마다 난수 씨앗이 고정되어 있다.

## 새 소리를 붙일 때

- 합성 함수 `s_<id>`를 만들고 `data/sounds.json`에 한 줄 더한 뒤, 화면 코드에서 `Sfx.play("<id>")`를 부른다.
- 단추 소리와 창 여는 소리는 저절로 붙는다. 같은 프레임에 `Sfx.play`가 불리면 단추 소리는 빠진다.
- 내려받은 음원으로 바꾼다면 출처와 라이선스를 이 문서에 적는다.

## 배경 음악 자리

버스가 `Effects`와 `Music`으로 나뉘어 있다. 배경 음악은 `Music` 버스로 재생하면 효과음과 따로 음량을 조절할 수 있다.
아직 음악과 음악 음량 조절은 없다.
