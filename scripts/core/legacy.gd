class_name Legacy
## 근대까지의 결과를 현대로 잇는다 (docs/worlds.md). 나라의 판도 대신 세 가지가 넘어간다:
## 어떤 세계인가(고구려가 이끌면 「고구려가 통일한 현대」), 그 세계에서 고른 길(gg_ 사실), 플레이어 가문의 성씨와 이름값.

const WORLDS := ["goguryeo"]      # 현대에 이 이름의 가상 역사(era.json variants)가 있는 나라
const FAME_PER := 500.0           # 가문의 가장 컸던 위세를 이만큼마다 평판 1로 친다
const FAME_MAX := 8.0

## 지금 판에서 현대로 넘길 것. 저장해 두지 않고 넘어가는 순간에 만든다.
static func of(g: Node) -> Dictionary:
	var d := {"variant": "", "facts": g.facts.keys().filter(func(n): return str(n).begins_with("gg_")), "surname": "", "house": "", "years": 0, "fame": 0.0}
	for f in WORLDS:
		if g.leads(f):
			d["variant"] = f
	if d["variant"] == "":
		d["facts"] = []   # 다른 세계의 현대에는 그 선택이 남을 자리가 없다
	if g.mode != "nation" and GameData.clans.has(g.lead):
		var c: Dictionary = GameData.clans[g.lead]
		d["surname"] = str(c.get("surname", ""))
		d["house"] = c["name"]
		d["years"] = g.survived_years()
		d["fame"] = clampf(g.best_prestige / FAME_PER, 0, FAME_MAX)
	return d

## 현대로 넘어가기 전에 보여 줄 글
static func describe(d: Dictionary) -> String:
	var t := ""
	if d["variant"] != "":
		t = "고구려가 이끈 세계가 그대로 이어집니다. 수도는 평양이고, 요동과 부여까지 장사할 수 있습니다."
	else:
		t = "현대는 실제 역사의 1953년에서 시작합니다. 지금의 판도는 이어지지 않습니다."
	if d["house"] != "":
		t += " %s의 후손이 작은 공장을 열고, 가문의 이름값이 평판이 됩니다." % d["house"]
	return t

## 새 회사에 유산을 얹는다: 첫 이야기에 붙일 글을 돌려주고 효과를 준다. data는 goguryeo.json의 legacy.
static func grant(corp: Corp, d: Dictionary, data: Array) -> Array:
	var lines: Array = []
	if d.get("house", "") != "":
		lines.append("창업주는 %s의 후손입니다. %s조상의 이름을 기억하는 사람이 아직 많습니다." % [d["house"], "%d년을 이어 온 집안입니다. " % d["years"] if int(d["years"]) > 0 else ""])
		corp._apply([{"rep": d["fame"]}, {"infl": d["fame"] / 2.0}])
	for x in data:
		if x["fact"] in d.get("facts", []):
			lines.append(x["line"])
			corp._apply(x.get("effects", []))
			corp._chron("앞 시대의 유산: " + x["line"])
	return lines
