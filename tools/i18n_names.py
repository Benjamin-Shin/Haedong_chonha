"""이름 번역 만들기: 사람 이름과 땅 이름을 한자에서 일본어·중국어로, 한글에서 로마자로 옮긴다.

  pip install opencc-python-reimplemented
  python3 tools/i18n_names.py

손으로 쓴 표는 tools/i18n_names/에 있다.
  places.txt    나라·도시·산·강 (한국어¦영어¦한자[¦일본어¦중국어])
  foreign.txt   우리나라 밖의 사람 (같은 꼴)
  hanja.txt     인명 목록에 한자가 없는 사람 (이름=한자)
  split.txt     첫 글자가 성인데 자료만으로는 알 수 없는 사람 (영어에서 성과 이름을 띄운다)
인물 자료나 인명 목록에 사람을 더한 뒤 다시 돌리면 data/i18n의 people·syllables·surnames·places가 새로 만들어진다.
"""
import collections
import glob
import json
import os
import re

import opencc

from i18n import OUT, ROOT, write

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "i18n_names")
T2S = opencc.OpenCC("t2s")
# 우리나라 활자에서 쓰는 꼴 → 흔히 쓰는 정자
KR = dict(zip("昻淸靑眞鎭敎旣尙卽鄕裵兪衞鷄緖倂竝晩峯爲僞敍郞曺戶靖說銳稅閱錄祿綠黃產溫姬寬硏姸硯凞煕熈槪冑瑤恆巖",
              "昂清青真鎮教既尚即鄉裴俞衛雞緒併並晚峰為偽敘郎曹戶靖說銳稅閱錄祿綠黃產溫姬寬研妍硯熙熙熙概胄瑤恆巖"))
JP = {a[0]: a[1] for a in (
    "亞亜 惡悪 壓圧 圍囲 醫医 爲為 隱隠 榮栄 營営 衞衛 驛駅 圓円 鹽塩 緣縁 應応 歐欧 櫻桜 奧奥 橫横 溫温 穩穏 假仮 價価 畫画 會会 壞壊 懷懐 繪絵 擴拡 覺覚 學学 "
    "樂楽 卷巻 陷陥 勸勧 寬寛 關関 歡歓 觀観 氣気 歸帰 僞偽 戲戯 犧犠 舊旧 據拠 擧挙 峽峡 狹狭 曉暁 區区 驅駆 勳勲 薰薫 徑径 惠恵 溪渓 經経 繼継 莖茎 螢蛍 輕軽 "
    "鷄鶏 藝芸 擊撃 儉倹 劍剣 圈圏 檢検 權権 獻献 縣県 險険 顯顕 驗験 嚴厳 廣広 恆恒 鑛鉱 號号 國国 黑黒 濟済 齋斎 劑剤 雜雑 參参 棧桟 蠶蚕 贊賛 殘残 絲糸 齒歯 兒児 "
    "辭辞 濕湿 實実 舍舎 寫写 釋釈 壽寿 收収 從従 獸獣 縱縦 肅粛 處処 緖緒 敍叙 奬奨 將将 燒焼 稱称 證証 乘乗 壤壌 條条 淨浄 狀状 讓譲 觸触 寢寝 愼慎 晉晋 眞真 盡尽 "
    "圖図 粹粋 醉酔 隨随 數数 樞枢 聲声 靜静 齊斉 攝摂 專専 戰戦 淺浅 潛潜 纖繊 踐践 錢銭 禪禅 曾曽 雙双 壯壮 插挿 爭争 總総 聰聡 莊荘 裝装 騷騒 增増 藏蔵 卽即 屬属 "
    "續続 體体 對対 帶帯 臺台 瀧滝 擇択 澤沢 單単 擔担 膽胆 團団 彈弾 斷断 遲遅 晝昼 蟲虫 鑄鋳 廳庁 聽聴 鎭鎮 鐵鉄 轉転 點点 傳伝 黨党 燈灯 當当 德徳 獨独 讀読 腦脳 "
    "霸覇 廢廃 拜拝 賣売 麥麦 發発 髮髪 拔抜 蠻蛮 祕秘 濱浜 佛仏 倂併 竝並 變変 邊辺 寶宝 豐豊 萬万 滿満 默黙 彌弥 藥薬 譯訳 豫予 餘余 與与 譽誉 搖揺 樣様 來来 賴頼 "
    "亂乱 覽覧 兩両 綠緑 壘塁 勵励 禮礼 靈霊 齡齢 爐炉 勞労 樓楼 祿禄 錄録 灣湾 瀨瀬 說説 銳鋭 稅税 閱閲 淸清 靑青 敎教 旣既 黃黄 尙尚 每毎 步歩 產産 歲歳 查査 姬姫 "
    "遙遥 鄕郷 郞郎 硏研 姸妍 裵裴 兪兪 峯峯 晩晩 戶戸 曺曺 槪概 瘦痩 冰氷 飜翻 巖巌 嶋島 內内 吳呉 虛虚 尋尋 壬壬 瑤瑤 靖靖 吿告 悅悦 兌兌 緖緒 都都 脫脱 淚涙 戾戻 强強").split()}
# 성의 로마자: 널리 굳은 것만 따로 두고 나머지는 국어의 로마자 표기법
SUR_EN = {"김": "Kim", "이": "Yi", "박": "Park", "노": "No", "임": "Im", "유": "Yu", "우": "U", "오": "O"}
FULL_EN = {"강씨부인": "Lady Gang", "이승만": "Syngman Rhee", "서재필": "Philip Jaisohn (Seo Jaepil)", "벨테브레이": "Weltevree",
           "박연(벨테브레이)": "Jan Weltevree (Park Yeon)", "위만": "Wiman", "단군왕검": "Dangun Wanggeom",
           "명성황후": "Empress Myeongseong", "사도세자": "Crown Prince Sado", "소현세자": "Crown Prince Sohyeon",
           "강빈": "Crown Princess Gang", "안평대군": "Grand Prince Anpyeong", "부여경": "Buyeo Gyeong", "사택지적": "Sataek Jijeok",
           # 현대 인물은 본인이 쓰거나 널리 굳은 꼴
           "박정희": "Park Chung-hee", "전두환": "Chun Doo-hwan", "노태우": "Roh Tae-woo", "김영삼": "Kim Young-sam",
           "김대중": "Kim Dae-jung", "노무현": "Roh Moo-hyun", "장면": "Chang Myon", "김종필": "Kim Jong-pil",
           "정주영": "Chung Ju-yung", "이병철": "Lee Byung-chul", "이건희": "Lee Kun-hee", "백남준": "Nam June Paik"}
# 두 글자 이름의 첫 글자가 이 한자면 성으로 본다 (삼국·남북국 사람은 성이 없는 이름이 많아 김씨만)
SHORT_SUR = "姜權金朴徐宋申安吳柳尹李林張全鄭趙崔韓洪黃"
# 이름 끝의 칭호 (긴 것부터)
TITLES = [("이사금", "{} Isageum"), ("마립간", "{} Maripgan"), ("거서간", "{} Geoseogan"), ("차차웅", "{} Chachaung"),
          ("대장공주", "Grand Princess {}"), ("대원군", "Prince Regent {}"), ("부원군", "Lord {}"), ("여왕", "Queen {}"), ("왕후", "Queen {}"), ("황후", "Empress {}"), ("태후", "Queen Dowager {}"), ("대비", "Queen Dowager {}"),
          ("공주", "Princess {}"), ("옹주", "Princess {}"), ("부인", "Lady {}"), ("태자", "Crown Prince {}"), ("세자", "Crown Prince {}"),
          ("대군", "Grand Prince {}"), ("대왕", "King {} the Great"), ("왕", "King {}")]
KINGS_KEEP = {"태조대왕": "King Taejo", "차대왕": "King Chadae", "신대왕": "King Sindae"}
PRINCES = {"연산군": "Yeonsan-gun", "광해군": "Gwanghae-gun", "예군": "Prince Ye", "검군": "Geomgun", "상군": "Sanggun"}

L = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
V = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
T = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]
HANGUL = re.compile("[가-힣]")


def roman(s):
    out = ""
    for c in s:
        u = ord(c) - 0xAC00
        out += L[u // 588] + V[u % 588 // 28] + T[u % 28] if 0 <= u < 11172 else c
    return out[:1].upper() + out[1:]


def ja(h):
    return "".join(JP.get(c, c) for c in h.replace("昻", "昂"))


def zh(h):
    out = ""
    for c in h:
        c = KR.get(c, c)
        x = T2S.convert(c)
        out += x if ord(x[0]) < 0x20000 else c     # 간체 꼴이 글꼴에 없을 만큼 드문 글자는 정자로 둔다
    return out


def table(name):
    out = {}
    for line in open(os.path.join(HERE, name), encoding="utf-8"):
        p = line.rstrip("\n").split("¦")
        if len(p) < 3:
            continue
        h = p[2]
        out[p[0]] = [p[1], p[3] if len(p) > 3 else ja(h), p[4] if len(p) > 4 else zh(h)]
    return out


def split_name(n, h, surs, sure):
    """성의 길이. 성을 알 수 없으면 0"""
    if h and (h[-1:] in "王后主妃" and len(n) > 2 or h[-3:] in ("大院君", "尼師今", "麻立干") or len(n) == 2 and h[-1:] in "祖宗"):
        return 0
    if len(n) < 2 or not h or len(h) != len(n):
        return 0
    if len(n) > 2 and (n[:2], h[:2]) in surs:
        return 2
    return 1 if (n[0], h[0]) in surs and (sure or len(n) >= 3) else 0


def english(n, cut):
    if n in FULL_EN:
        return FULL_EN[n]
    if n in KINGS_KEEP:
        return KINGS_KEEP[n]
    if n in PRINCES:
        return PRINCES[n]
    m = re.fullmatch(r"(\S+)\([^)]*\)", n)
    if m:
        return english(m[1], 0)
    if " " in n:
        a, b = n.split(" ", 1)
        if b.endswith("씨") and len(b) == 2:
            kind = {"폐비": "Deposed Queen", "희빈": "Royal Consort Hui,", "숙빈": "Royal Consort Suk,"}.get(a)
            sur = SUR_EN.get(b[0], roman(b[0]))
            if kind:
                return "%s %s" % (kind, sur)
            return "%s (%s)" % (english(a, 0) if a != "혜경궁" else "Lady Hyegyeong", sur)
        return ""
    if cut:
        return "%s %s" % (SUR_EN.get(n[:cut], roman(n[:cut])), roman(n[cut:]))
    for t, f in TITLES:
        if f and n.endswith(t) and len(n) > len(t):
            return f.format(roman(n[: -len(t)]))
    if len(n) == 2 and n[1] == "씨":
        return "Lady " + SUR_EN.get(n[0], roman(n[0]))
    return roman(n)


def main():
    extra = dict(x.split("=") for x in open(os.path.join(HERE, "hanja.txt"), encoding="utf-8").read().split())
    foreign = table("foreign.txt")
    lists = [e for f in sorted(glob.glob(os.path.join(ROOT, "data/world/names/*.json"))) for e in json.load(open(f, encoding="utf-8"))["names"]]
    kin = json.load(open(os.path.join(ROOT, "data/world/kin.json"), encoding="utf-8"))["nodes"]
    byid = {p: e for e in lists for p in e.get("people") or []}
    kinid = {p: v for v in kin.values() for p in v.get("p") or []}
    apart = set(open(os.path.join(HERE, "split.txt"), encoding="utf-8").read().split())
    surs = collections.Counter()
    for e in lists:
        if e.get("bon") and e.get("hanja") and len(e["hanja"]) == len(e["name"]) and len(e["name"]) >= 2:
            surs[(e["name"][0], e["hanja"][0])] += 1
    surs = {k for k, v in surs.items() if v >= 1}
    for s in json.load(open(os.path.join(ROOT, "data/world/surnames.json"), encoding="utf-8"))["surnames"]:
        if len(s["surname"]) == len(s["hanja"]) and HANGUL.match(s["surname"]):
            surs.add((s["surname"], s["hanja"]))
    compound = {"명림": "明臨", "을지": "乙支", "중실": "仲室", "소실": "少室", "부정": "負鼎", "부여": "扶餘", "흑치": "黑齒", "귀실": "鬼室", "고이": "古尒",
                "조미": "祖彌", "재증": "再曾", "사택": "沙宅", "목협": "木劦", "제갈": "諸葛", "남궁": "南宮", "황보": "皇甫", "선우": "鮮于", "독고": "獨孤", "사공": "司空"}
    surs |= set(compound.items())
    hanja, sure, order = {}, {}, []

    def see(n, h, known):
        if not HANGUL.search(n) or n in foreign:
            return
        if n not in hanja:
            order.append(n)
            hanja[n] = None
            sure[n] = False
        h = extra.get(n) or h
        if h and not hanja[n]:
            hanja[n] = h
        sure[n] = sure[n] or known

    foreign_f = set("wa china zhou liang turk malgal emishi khitan mongol jurchen ming russia".split())
    for f in sorted(glob.glob(os.path.join(ROOT, "data/era_*/people.json"))) + sorted(glob.glob(os.path.join(ROOT, "data/era_*/people_more.json"))):
        era = os.path.basename(os.path.dirname(f))[4:]
        d = json.load(open(f, encoding="utf-8"))
        for p in d["people"] if isinstance(d, dict) else d:
            key = era + ":" + p["id"]
            e = byid.get(key, {})
            h = extra.get(p["name"]) or (e.get("hanja") if e.get("name") == p["name"] else None) or p.get("hanja")
            if not h and kinid.get(key, {}).get("n") == p["name"]:
                h = kinid[key].get("h")
            see(p["name"], h, bool(e.get("surname") or e.get("bon") or (p.get("clan") and p.get("faction") not in foreign_f)) or era in ("goryeo", "joseon", "modern", "contemporary"))
    for e in lists:
        see(e["name"], e.get("hanja"), bool(e.get("surname") or e.get("bon")))
    for v in kin.values():
        see(v["n"], v.get("h"), False)
    early = {p["name"] for f in ("four", "north_south") for g in ("people", "people_more") for q in [os.path.join(ROOT, "data/era_%s/%s.json" % (f, g))]
             if os.path.exists(q) for d in [json.load(open(q, encoding="utf-8"))] for p in (d["people"] if isinstance(d, dict) else d)}
    out, syl, sur, none = {}, collections.defaultdict(collections.Counter), collections.defaultdict(collections.Counter), []
    title = {"왕": "王", "왕후": "王后", "부인": "夫人", "공주": "公主", "옹주": "翁主", "공": "公", "여왕": "女王", "대군": "大君", "태자": "太子"}
    for n in order:
        h = hanja[n]
        if h:
            h = re.sub(r"\(.*\)", "", h) if "(" not in n else h
            for k in sorted(title, key=len, reverse=True):      # 칭호를 뺀 한자만 적힌 것
                if n.endswith(k) and len(h) == len(n) - len(k):
                    h += title[k]
            if len(h) != len(n) and len(h) < len(n) and "(" not in n:   # 이름만 적힌 것: 성을 채운다
                short = len(n) - len(h)
                for k, v in compound.items():
                    if n.startswith(k) and short == len(k):
                        h = v + h
                if len(h) != len(n):
                    h = None
        cut = split_name(n, h, surs, sure[n])
        if h and len(h) == len(n):
            for c, x in zip(n[cut:], h[cut:]):
                if HANGUL.match(c):
                    syl[c][x] += 1
            if cut:
                sur[n[:cut]][h[:cut]] += 1
        if len(n) == 2 and h and h[0] in SHORT_SUR and h != "安宗" and (n[0] == "김" if h[0] == "金" else n not in early):
            cut = 1
        en = english(n, cut or (1 if n in apart else 0))
        if not h or not en:
            none.append(n)
        if en or h:
            out[n] = [en, ja(h) if h else "", zh(h) if h else ""]
    write(os.path.join(OUT, "people.json"), out)
    write(os.path.join(OUT, "people_foreign.json"), foreign)
    write(os.path.join(OUT, "places.json"), table("places.txt"))
    write(os.path.join(OUT, "syllables.json"), {c: ["", ja(x.most_common(1)[0][0]), zh(x.most_common(1)[0][0])] for c, x in sorted(syl.items())})
    write(os.path.join(OUT, "surnames.json"), {s: [SUR_EN.get(s, roman(s)), ja(x.most_common(1)[0][0]), zh(x.most_common(1)[0][0])] for s, x in sorted(sur.items())})
    print("사람 %d명, 한자를 모르는 이름 %d개: %s" % (len(out), len(none), " ".join(none)))


if __name__ == "__main__":
    main()
