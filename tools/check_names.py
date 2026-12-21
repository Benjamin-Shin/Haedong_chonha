"""성씨·인명 데이터 검사: data/world/surnames.json, data/world/names/*.json.

실행: python3 tools/check_names.py
- 성씨 id가 겹치지 않는지, 시대별 가문 id(clans)가 그 시대 clans.json에 있는지
- 인명의 surname이 성씨 목록에 있는지, people 링크가 시대 팩 people.json에 있는지
- 모든 항목에 출처(sources)가 있는지, 같은 나라에 같은 이름이 두 번 나오지 않는지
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
    eras = {e["id"]: e["dir"] for e in load("eras.json")["eras"] if e["status"] == "ready"}
    clans = {e: {c["id"] for c in load(d + "/clans.json")["clans"]} for e, d in eras.items()}
    people = {f"{e}:{p['id']}" for e, d in eras.items() for p in load(d + "/people.json")["people"]}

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
            key = (r["name"], r["country"])
            if key in seen:
                errors.append(f"{tag}: 같은 나라에 같은 이름이 두 번")
            seen.add(key)

    for e in errors:
        print("실패:", e)
    print(f"성씨 {len(surnames)}개, 인명 {total}명, 오류 {len(errors)}개")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
