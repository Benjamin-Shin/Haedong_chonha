"""성씨·인명 데이터 검사: data/world/surnames.json, data/world/names/*.json.

실행: python3 tools/check_names.py
- 성씨 id가 겹치지 않는지, 시대별 가문 id(clans)가 그 시대 clans.json에 있는지
- 인명의 surname이 성씨 목록에 있는지, people 링크가 시대 팩 people.json에 있는지
- 더 많은 인물(people_more.json)의 id·가문·아버지·성·규모(tier)가 맞는지
- 가족 관계(kin.json)의 아버지·형제·인물 링크가 있고, 아버지를 따라 올라가 제자리로 돌아오지 않는지
- 모든 항목에 출처(sources)가 있는지, 같은 나라에 같은 이름(한자와 활동 연도까지)이 두 번 나오지 않는지
"""
import glob
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")


def load(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return json.load(f)


def main():
    errors = []
    # 기업 시대(현대·미래)에는 가문·인물 파일이 없다
    eras = {e["id"]: e["dir"] for e in load("eras.json")["eras"] if e["status"] == "ready" and e.get("kind") != "corp"}
    clans = {e: {c["id"] for c in load(d + "/clans.json")["clans"]} for e, d in eras.items()}
    people = {f"{e}:{p['id']}" for e, d in eras.items() for p in load(d + "/people.json")["people"]}
    for e, d in eras.items():
        if not os.path.exists(os.path.join(ROOT, d, "people_more.json")):
            continue
        cities = {c["id"] for c in load(d + "/map.json")["cities"]}
        more = load(d + "/people_more.json")["people"]
        for p in more:
            key = f"{e}:{p['id']}"
            if key in people:
                errors.append(f"인물 id 중복: {key}")
            people.add(key)
        for p in more:
            tag = f"people_more {e}:{p['id']} {p['name']}"
            if p["clan"] and p["clan"] not in clans[e]:
                errors.append(f"{tag}: 가문 {p['clan']} 없음")
            if p["father"] and f"{e}:{p['father']}" not in people:
                errors.append(f"{tag}: 아버지 {p['father']} 없음")
            if p["home"] not in cities:
                errors.append(f"{tag}: 성 {p['home']} 없음")
            if p["tier"] not in (2, 3) or p["appear"] >= p["death"] or not p["sources"]:
                errors.append(f"{tag}: 규모·연도·출처가 잘못됨")

    surnames = load("world/surnames.json")["surnames"]
    ids = set()
    for s in surnames:
        if s["id"] in ids:
            errors.append(f"성씨 id 중복: {s['id']}")
        ids.add(s["id"])
        if not s.get("sources"):
            errors.append(f"성씨 {s['id']}: 출처 없음")
        for e, cid in s.get("clans", {}).items():
            if e in clans and cid not in clans[e]:
                errors.append(f"성씨 {s['id']}: {e} 시대에 가문 {cid} 없음")

    total = 0
    for path in sorted(glob.glob(os.path.join(ROOT, "world", "names", "*.json"))):
        seen = set()
        with open(path, encoding="utf-8") as f:
            rows = json.load(f)["names"]
        for r in rows:
            total += 1
            tag = f"{os.path.basename(path)} {r.get('id')} {r.get('name')}"
            for k in ("id", "name", "gender", "country", "role", "sources"):
                if not r.get(k):
                    errors.append(f"{tag}: {k} 없음")
            if r.get("surname") and r["surname"] not in ids:
                errors.append(f"{tag}: 성씨 {r['surname']} 없음")
            for link in r.get("people", []):
                if link not in people:
                    errors.append(f"{tag}: 인물 {link} 없음")
            key = (r["name"], r["country"], r.get("hanja"), r.get("year"))  # 한자나 활동 연도가 다르면 다른 사람이다
            if "born" in r:  # 백과에서 옮긴 목록에는 동명이인이 있다
                key += (r["born"], r["died"])
            if key in seen:
                errors.append(f"{tag}: 같은 나라에 같은 이름이 두 번")
            seen.add(key)

    kin = load("world/kin.json")["nodes"]
    for k, n in kin.items():
        for o in ([n["f"]] if "f" in n else []) + n.get("b", []):
            if o not in kin:
                errors.append(f"가족 {k} {n['n']}: 마디 {o} 없음")
        for link in n.get("p", []):
            if link not in people:
                errors.append(f"가족 {k} {n['n']}: 인물 {link} 없음")
        up, seen_up = k, set()
        while up and up not in seen_up:
            seen_up.add(up)
            up = kin.get(up, {}).get("f")
        if up:
            errors.append(f"가족 {k} {n['n']}: 아버지를 따라가면 제자리로 돌아온다")

    for e in errors:
        print("실패:", e)
    print(f"성씨 {len(surnames)}개, 인명 {total}명, 가족 관계 {len(kin)}명, 오류 {len(errors)}개")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
