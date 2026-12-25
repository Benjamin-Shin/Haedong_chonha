# 해동천하 홍보 페이지

게임과 따로 도는 정적 웹페이지입니다. 이 폴더만 있으면 되고, 빌드도 설치도 없습니다. 고도는 `.gdignore` 때문에 이 폴더를 읽지 않으므로 게임과 윈도우 실행 파일에 들어가지 않습니다.

| 파일 | 내용 |
|---|---|
| `index.html` | 글과 그림의 자리. 문구는 여기서 고친다 |
| `style.css` | 색, 글꼴, 휴대폰 화면 |
| `main.js` | 시대 고르기 |
| `img/` | 게임 그림과 실제 게임 화면 |
| `fonts/` | 고운바탕, 본고딕 (SIL OFL 1.1). 자주 쓰는 한글 2,350자만 담았다 |

내 컴퓨터에서 보기: `index.html`을 두 번 누르거나, 이 폴더에서 `python3 -m http.server`를 켜고 `http://localhost:8000`을 연다.

## Vercel에 올리기

1. Vercel에서 **Add New → Project**를 누르고 `haedong_chonha` 저장소를 고른다.
2. **Root Directory**를 `homepage`로 바꾼다.
3. **Framework Preset**은 `Other`로 두고, **Build Command**는 Override를 켠 채 비워 둔다. 나머지는 그대로 둔다.
4. **Deploy**를 누른다. 그 뒤로는 `main`에 합칠 때마다 저절로 다시 올라간다.

게임만 고쳤을 때 다시 올리지 않으려면 프로젝트의 Settings에서 **Ignored Build Step**에 `git diff --quiet HEAD^ HEAD ./`를 적는다.

지금 주소는 https://haedongchonha-homepage-hegt.vercel.app 이다. 주소를 바꾸면 `index.html`의 `canonical`, `og:url`, `og:image`도 바꾼다. 카카오톡 같은 곳에 링크를 붙일 때 나오는 제목과 그림이라 전체 주소가 있어야 한다.

## 고칠 때

- 아직 만들지 않은 것(기술 발전)은 만든 뒤에 적는다.
- 지어낸 이야기에는 '가상 역사'나 '가상'이라고 적는다.
- 출시일, 가격, 받는 곳이 정해지면 맨 아래 칸을 고친다.
- 숫자는 `data/`에서 셌다 (2026-12-25). 많이 늘면 다시 세어 고친다.
  - 인물 9,700여 명: 모든 시대의 `people.json`과 `people_more.json`에서 여러 시대에 나오는 사람을 한 번만 센 수. 핵심(900여 명)은 `people.json`만, 표준(2,100여 명)은 `tier` 2까지.
  - 사건 430여 개: `forced_events`, `forks`, `life_events`, 시대마다의 `goguryeo.json`, 현대와 미래의 `corp_events`를 더한 수. 지어낸 100여 개는 `goguryeo.json`과 미래의 사건, 현대의 2027~2029년 사건이다.
