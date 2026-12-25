class_name Royal
extends RefCounted
## 왕의 성격과 나라 곳간: 왕마다 성주가 바칠 몫과 씀씀이가 다르고, 너무 쌓인 곳간은 해마다 축난다.
## 설명은 docs/kings.md, 값과 기록은 data/world/kings.json. 플레이어의 나라에만 든다 (컴퓨터 나라의 곳간에는 상한이 있다).
## facs[나라]["whim"] = {id, gold, king, asked}: 왕의 고집. 플레이어의 답을 기다린다. facs[나라]["whim_t"]: 마지막으로 고집한 계절.
## facs[나라]["mien"] = "왕의 id:성격": 지난번에 알린 성격.

const FILE := "res://data/world/kings.json"
const FIRST := 4             # 첫 해에는 나라 살림에 손대지 않는다
const WHIM_EVERY := 8        # 왕의 고집은 두 해에 한 번
const KEEP_YEARS := 2.0      # 한 해 수입의 몇 해 치까지 축나지 않는가
const ROT := 0.3             # 그것을 넘은 몫에서 해마다 축나는 몫
const CALMED := 0.35         # 말리면 쓰는 몫
const LOCK_LOY := 6          # 곳간을 잠그면 신하들의 충성이 내리는 값

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


# ───────────── 왕의 성격 ─────────────
## 이 왕의 기록 한 줄. 그해까지의 기록 가운데 마지막 것. 없으면 {}
static func record(game, id: String) -> Dictionary:
	var out := {}
	if game.people.has(id) and not game.people[id].get("fic", false):
		for k in data()["kings"]:
			if k["id"] == id and k["name"] == game.people[id]["name"] and game.year() >= int(k.get("from", -9999)):
				out = k
	return out


## 이 나라 왕의 성격 id. 플레이어가 왕이면 씀씀이도 플레이어의 것이므로 보통이다.
static func kind(game, f: String) -> String:
	var id: String = game.facs[f]["ruler"]
	if id == "" or not game.people.has(id) or id == game.hero:
		return "normal"
	var r := record(game, id)
	if not r.is_empty():
		return r["kind"]
	return _born(game.people[id]) if game.people[id].get("fic", false) else "normal"


## 가상의 왕: 정치와 매력, 그리고 타고난 운(이름과 id로 정해져 늘 같다)
static func _born(g: Dictionary) -> String:
	var v: float = (g["s"][3] + g["s"][4]) / 2.0
	var w := {"kind": clampf(v - 40, 5, 45), "frugal": 15.0, "normal": 30.0, "lavish": clampf(85 - v, 5, 35), "tyrant": clampf(60 - v, 3, 30)}
	var x := absi(hash(str(g["id"]) + g["name"])) % 1000 / 1000.0
	var all := 0.0
	for k in w:
		all += w[k]
	x *= all
	for k in w:
		x -= w[k]
		if x < 0:
			return k
	return "normal"


## 왕의 성격이 moods 가운데 하나이고, 기록에 남은 씀씀이가 정해진 왕이면 topic도 그것인가
static func fits(game, f: String, moods: Array, topic := "") -> bool:
	return kind(game, f) in moods and (topic == "" or topic in record(game, game.facs[f]["ruler"]).get("only", [topic]))


static func def(game, f: String) -> Dictionary:
	return data()["kinds"][kind(game, f)]


## 화면에 적을 왕의 성격: "사치스러운 왕". 보통이면 ""
static func title(game, f: String) -> String:
	return "" if kind(game, f) == "normal" else def(game, f)["name"]


# ───────────── 곳간 ─────────────
## 나라 곳간의 한 해 수입 (성 창고를 따로 둔 성은 빼고)
static func income(game, f: String) -> Dictionary:
	var out := {"gold": 0, "food": 0}
	for c in game.cities_of(f):
		if not c.has("store"):
			var i: Dictionary = game.city_income(c)
			out["gold"] += i["tax"] + i["market"] * 4
			out["food"] += i["harvest"]
	return out


## 나라 곳간에서 낸다. 있는 만큼만 나가고, 나간 [금, 군량]을 돌려준다. 나라의 큰일도 이것으로 쓴다.
static func spend(game, f: String, gold: int, food: int = 0) -> Array:
	var F: Dictionary = game.facs[f]
	var g := clampi(gold, 0, maxi(0, F["gold"]))
	var d := clampi(food, 0, maxi(0, F["food"]))
	F["gold"] -= g
	F["food"] -= d
	return [g, d]


## 계절마다 살림 뒤에 부른다.
static func season(game) -> void:
	var f: String = game.player
	if not game.facs.has(f) or not game.facs[f]["alive"] or game.facs[f]["ruler"] == "":
		return
	if game.facs[f].has("whim"):
		answer(game, "let")   # 답하지 않고 넘긴 고집은 왕의 뜻대로 된다
	_note(game, f)
	if game.t < FIRST:
		return
	if game.season() == 0:
		_house(game, f)
		_whim(game, f)
	elif game.season() == 2:
		_rot(game, f)


## 왕이 바뀌거나 달라지면 성격을 알린다. 판을 시작할 때의 왕은 화면에만 적는다.
static func _note(game, f: String) -> void:
	var F: Dictionary = game.facs[f]
	var now: String = F["ruler"] + ":" + kind(game, f)
	var was: String = F.get("mien", "")
	F["mien"] = now
	if was == "" or was == now:
		return
	var d := def(game, f)
	var r := record(game, F["ruler"])
	var who: String = game.people[F["ruler"]]["name"]
	if kind(game, f) == "normal":
		return
	game.add_log("%s은(는) %s이다. %s." % [who, d["name"], d["desc"]], "bad" if d["share"] > 0 else "good")
	if not r.is_empty():
		game.add_log("기록에 남은 %s: %s." % [who, r["why"]], "info")


static func _house(game, f: String) -> void:
	var paid: int = spend(game, f, roundi(income(game, f)["gold"] * def(game, f)["house"]))[0]
	if paid > 0 and game.commands_nation():
		game.add_log("궁궐 살림에 금 %d을(를) 썼다." % paid, "")


static func _rot(game, f: String) -> void:
	var inc := income(game, f)
	var F: Dictionary = game.facs[f]
	var lost := spend(game, f, roundi(maxf(0, F["gold"] - inc["gold"] * KEEP_YEARS) * ROT), roundi(maxf(0, F["food"] - inc["food"] * KEEP_YEARS) * ROT))
	if not game.commands_nation():
		return
	if lost[1] > 0:
		game.add_log("곳간에 묵은 군량 %d이(가) 썩어 못 쓰게 되었다." % lost[1], "bad")
	if lost[0] > 0:
		game.add_log("쌓아 둔 금 가운데 %d이(가) 관리들의 손에서 새어 나갔다." % lost[0], "bad")


# ───────────── 왕의 고집 ─────────────
static func _whim(game, f: String) -> void:
	var F: Dictionary = game.facs[f]
	var d := def(game, f)
	if d["whim"] <= 0 or game.t - int(F.get("whim_t", -999)) < WHIM_EVERY:
		return
	F["whim_t"] = game.t
	var gold: int = mini(F["gold"], roundi(income(game, f)["gold"] * d["whim"] * WHIM_EVERY / 4.0))
	if gold <= 0:
		return
	var ids: Array = data()["whims"].map(func(x): return x["id"]).filter(func(x): return x in record(game, F["ruler"]).get("only", [x]))
	F["whim"] = {"id": ids.pick_random(), "gold": gold, "king": F["ruler"], "kind": kind(game, f)}
	if not game.commands_nation():
		answer(game, "let")


static func whim(game) -> Dictionary:
	return game.facs[game.player].get("whim", {}) if game.facs.has(game.player) else {}


static func whim_def(w: Dictionary) -> Dictionary:
	return data()["whims"].filter(func(x): return x["id"] == w["id"])[0]


## 왕을 말릴 신하: 정치와 매력이 가장 높은 사람. 없으면 {}
static func voice(game) -> Dictionary:
	var best := {}
	for g in game.gens_of(game.player):
		if g["id"] != game.facs[game.player]["ruler"] and (best.is_empty() or g["s"][3] + g["s"][4] > best["s"][3] + best["s"][4]):
			best = g
	return best


## 말려서 들을 가망(%)
static func chance(w: Dictionary, g: Dictionary) -> int:
	return clampi(roundi(10 + (g["s"][3] + g["s"][4]) / 4.0 + data()["kinds"][w["kind"]]["calm"]), 5, 90)


## 고를 수 있는 답: [[id, 글]]
static func options(game) -> Array:
	var w := whim(game)
	var d: Dictionary = data()["kinds"][w["kind"]]
	var out: Array = [["let", "왕의 뜻대로 한다 · 금 %d (모든 성의 민심 -%d)" % [int(w["gold"]), int(d["loy"])]]]
	var g := voice(game)
	if not g.is_empty():
		out.append(["calm", "%s이(가) 말린다 · 들을 가망 %d%% (들으면 금 %d만 쓴다. 듣지 않으면 뜻대로 하고 %s의 충성 -%d)" % [g["name"], chance(w, g), roundi(w["gold"] * CALMED), g["name"], int(d["grudge"])]])
	out.append(["lock", "곳간을 열지 않는다 (금은 그대로지만, 왕이 신하들을 닦달해 모두의 충성 -%d)" % LOCK_LOY])
	return out


## 답을 따르고 결과를 말로 돌려준다.
static func answer(game, id: String) -> String:
	var f: String = game.player
	var F: Dictionary = game.facs[f]
	var w := whim(game)
	F.erase("whim")
	if w.is_empty() or w["king"] != F["ruler"]:
		return ""   # 그사이 왕이 바뀌었다
	var d: Dictionary = data()["kinds"][w["kind"]]
	var king: String = game.people[w["king"]]["name"]
	var gold := int(w["gold"])
	var loy := int(d["loy"])
	var head := ""
	match id:
		"calm":
			var g := voice(game)
			if not g.is_empty() and randi() % 100 < chance(w, g):
				gold = roundi(gold * CALMED)
				loy = 0
				if g.has("merit"):
					g["merit"] += 5
				head = "%s이(가) %s의 말을 들었다." % [king, g["name"]]
			elif not g.is_empty():
				g["loy"] = maxi(0, g["loy"] - int(d["grudge"]))
				head = "%s이(가) 듣지 않고 %s을(를) 꾸짖었다." % [king, g["name"]]
		"lock":
			for g in game.gens_of(f):
				if g["id"] != w["king"]:
					g["loy"] = maxi(0, g["loy"] - LOCK_LOY)
			var no := "곳간을 열지 않자 %s이(가) 신하들을 닦달했다." % king
			game.add_log(no, "bad")
			return no
	var paid: int = spend(game, f, gold)[0]
	if loy > 0:
		for c in game.cities_of(f):
			c["loy"] = maxi(0, c["loy"] - loy)
	var did := "%s이(가) %s 나라 창고의 금 %d을(를) 썼다." % [king, whim_def(w)["did"], paid]
	if head != "":
		game.add_log(head, "info")
	game.add_log(did, "bad")
	return did if head == "" else head + "\n" + did
