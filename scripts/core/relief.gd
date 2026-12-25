class_name Relief
extends RefCounted
## 나라가 성을 돕는 일: 전쟁으로 무너진 성의 복구와, 성주가 왕에게 청하는 구휼.
## 설명은 docs/relief.md. 플레이어의 나라에만 든다. 재해의 대응은 woes.gd에 있고 여기의 beg를 부른다.
## cities[성]["scar"] = {def: 무너진 성벽, t: 마지막 싸움의 계절}
## facs[나라]["mends"] = [{cities: [성 id], fief: 참거짓, begged: 참거짓}]: 답을 기다리는 복구. 나라를 맡은 왕의 것과 성주의 것.
## facs[나라]["mend_t"]: 나라가 마지막으로 복구를 정한 계절.

const EVERY := 4             # 복구는 한 해에 한 번 묻는다 (국경에서 싸움이 잦아도 창이 잇따르지 않게)
const LAST := 8              # 이만큼 지난 피해는 아문 것으로 본다
const HEAVY := 0.1           # 성벽이 이만큼 넘게 무너져야 피폐해진 성이다
const LOW := 30              # 적어도 이만큼은 무너져야
const BASE := 60             # 성 하나를 고치는 데 드는 금
const WALL := 1.0            # 무너진 성벽 1에 드는 금
const FOLK := 10.0           # 인구 만 명에 드는 금
const RICH := 3              # 넉넉히 고칠 때 드는 값의 곱


## 싸움이 끝날 때마다 부른다 (Game._meet_battle). was는 싸우기 전의 성벽.
static func scar(game, c: Dictionary, was: float, taken: bool) -> void:
	if c["f"] != game.player:
		c.erase("scar")
		return
	var lost := maxi(0, roundi(was - c["def"]))
	if not taken and lost < maxf(LOW, was * HEAVY):
		return
	c["scar"] = {"def": mini(lost + int(c.get("scar", {}).get("def", 0)), maxi(0, game.dev_cap(c["id"], "def") - c["def"])), "t": game.t}


static func asks(game) -> Array:
	return game.facs[game.player].get("mends", []) if game.facs.has(game.player) else []


## 계절마다 살림 뒤에 부른다. 피폐해진 성을 모아 묻거나, 컴퓨터 왕이 성격대로 정한다.
static func season(game) -> void:
	var f: String = game.player
	if not game.facs.has(f) or not game.facs[f]["alive"]:
		return
	var F: Dictionary = game.facs[f]
	for a in asks(game).duplicate():
		answer(game, a, "leave")     # 답하지 않고 넘긴 것
	F.erase("mends")
	var hurt: Array = []
	for c in game.cities_of(f):
		if c.has("scar") and game.t - int(c["scar"]["t"]) > LAST:
			c.erase("scar")
		if not c.has("scar"):
			continue
		if c.has("store") and not game.commands_nation():
			F["mends"] = [{"cities": [c["id"]], "fief": true, "begged": false}]
		else:
			hurt.append(c["id"])
	if hurt.is_empty() or game.t - int(F.get("mend_t", -EVERY)) < EVERY:
		return
	F["mend_t"] = game.t
	var ask := {"cities": worst(game, hurt), "fief": false, "begged": false}
	if game.commands_nation() and not game.skipping:
		F["mends"] = F.get("mends", []) + [ask]
	else:
		_king(game, ask)


## 많이 다친 성부터
static func worst(game, ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b): return _harm(game, a) > _harm(game, b))
	return out

static func _harm(game, id: String) -> int:
	return int(game.cities[id].get("scar", {}).get("def", 0)) + 100 - int(game.cities[id]["loy"])


static func cost(game, ids: Array) -> int:
	var n := 0.0
	for id in ids:
		var c: Dictionary = game.cities[id]
		n += BASE + int(c.get("scar", {}).get("def", 0)) * WALL + c["pop"] / 10000.0 * FOLK
	return roundi(n)


## 컴퓨터 왕: 성격에 따라 성마다 고쳐 주거나 미룬다. 곳간의 절반은 남긴다.
static func _king(game, ask: Dictionary) -> void:
	var done := PackedStringArray()
	var not_yet := PackedStringArray()
	for id in ask["cities"]:
		var n := cost(game, [id])
		if randf() < Royal.def(game, game.player)["aid"] and game.facs[game.player]["gold"] >= n * 2:
			Royal.spend(game, game.player, n)
			_mend(game, id, 0.6, 6)
			done.append(game.cities[id]["name"])
		else:
			game.cities[id].erase("scar")
			not_yet.append(game.cities[id]["name"])
	if not done.is_empty():
		game.add_log("왕이 나라 곳간을 열어 전쟁으로 무너진 성을 고쳤다: %s." % "·".join(done), "good")
	if not not_yet.is_empty():
		game.add_log("왕이 전쟁으로 무너진 성의 복구를 미루었다: %s." % "·".join(not_yet), "bad")


static func _mend(game, id: String, part: float, loy: int) -> void:
	var c: Dictionary = game.cities[id]
	game.raise_dev(c, "def", roundi(int(c.get("scar", {}).get("def", 0)) * part))
	c["loy"] = clampi(c["loy"] + loy, 0, 100)
	c.erase("scar")


## 고를 수 있는 답: [{id, text, ok}]. ok가 false면 금이 모자란다.
static func options(game, ask: Dictionary) -> Array:
	var P: Dictionary = game.purse(game.cities[ask["cities"][0]])
	var n := cost(game, ask["cities"])
	var out: Array = []
	if ask["fief"] and not ask["begged"]:
		out.append({"id": "beg", "text": "왕에게 고칠 금을 청한다 · 들어줄 가망 %d%% (나라 곳간에서 나간다)" % chance(game, n, 0), "ok": true})
	out.append({"id": "rich", "text": "넉넉히 고친다 · 금 %d (무너진 성벽을 모두 되살리고 민심 +12, 농업과 상업도 조금 오른다)" % (n * RICH), "ok": P["gold"] >= n * RICH})
	out.append({"id": "mend", "text": "급한 곳부터 고친다 · 금 %d (무너진 성벽을 절반 넘게 되살리고 민심 +6)" % n, "ok": P["gold"] >= n})
	if ask["cities"].size() >= 3:
		var few := _few(ask["cities"])
		var m := cost(game, few) * RICH
		out.append({"id": "few", "text": "가장 심한 성만 넉넉히 고친다: %s · 금 %d (나머지 성은 민심 -2)" % [Woes.places(game, few), m], "ok": P["gold"] >= m})
	out.append({"id": "tax", "text": "세금을 덜어 준다 · 다음 봄 세금을 걷지 않는다 (민심 +4)", "ok": true})
	out.append({"id": "leave", "text": "미룬다 (민심 -3)", "ok": true})
	return out

static func _few(ids: Array) -> Array:
	return ids.slice(0, ceili(ids.size() / 2.0))


## 답을 따르고 결과를 말로 돌려준다. 청했다가 거절당하면 ask가 남아 다시 묻는다.
static func answer(game, ask: Dictionary, id: String) -> String:
	var f: String = game.player
	ask["cities"] = ask["cities"].filter(func(x): return game.cities[x]["f"] == f and game.cities[x].has("scar"))
	if ask["cities"].is_empty():
		asks(game).erase(ask)
		return ""
	var ids: Array = ask["cities"]
	var names := "·".join(ids.map(func(x): return game.cities[x]["name"]))
	var P: Dictionary = game.purse(game.cities[ids[0]])
	var n := cost(game, ids)
	var said := ""
	match id:
		"beg":
			var got := beg(game, n, 0)
			if not got["ok"]:
				ask["begged"] = true
				return got["text"]
			_mend(game, ids[0], 0.6, 6)
			said = got["text"]
		"rich", "few":
			var some: Array = ids if id == "rich" else _few(ids)
			P["gold"] = maxi(0, P["gold"] - cost(game, some) * RICH)
			for x in ids:
				if x in some:
					for k in ["agri", "comm"]:
						game.raise_dev(game.cities[x], k, roundi(game.cities[x][k] * 0.03))
					_mend(game, x, 1.0, 12)
				else:
					_mend(game, x, 0.0, -2)
			said = "%s의 성벽과 집을 넉넉히 고쳤다." % "·".join(some.map(func(x): return game.cities[x]["name"]))
		"mend":
			P["gold"] = maxi(0, P["gold"] - n)
			for x in ids:
				_mend(game, x, 0.6, 6)
			said = "%s의 급한 곳부터 고쳤다." % names
		"tax":
			for x in ids:
				game.cities[x]["taxfree"] = true
				_mend(game, x, 0.0, 4)
			said = "%s의 다음 봄 세금을 덜어 주었다." % names
		_:
			for x in ids:
				_mend(game, x, 0.0, -3)
			said = "%s의 복구를 미루었다." % names
	asks(game).erase(ask)
	game.add_log(said, "bad" if id == "leave" else "good")
	return said


# ───────────── 왕에게 청하기 ─────────────
## 왕이 들어줄 가망(%): 왕의 성격과 성주의 매력. 나라 곳간이 넉넉하지 않으면 0.
static func chance(game, gold: int, food: int) -> int:
	var F: Dictionary = game.facs[game.player]
	if F["gold"] < gold or F["food"] < food:
		return 0
	var charm: int = game.people[game.hero]["s"][4] if game.people.has(game.hero) else 50
	return clampi(roundi(Royal.def(game, game.player)["aid"] * 100 + (charm - 50) * 0.3), 3, 95)


## 성주가 왕에게 청한다. 들어주면 나라 곳간에서 나간다. {ok, text}
static func beg(game, gold: int, food: int) -> Dictionary:
	var king: String = game.facs[game.player]["ruler"]
	var who: String = game.ruler_name(game.player)
	if randi() % 100 < chance(game, gold, food):
		Royal.spend(game, game.player, gold, food)
		return {"ok": true, "text": "%s이(가) 청을 들어주어 나라 곳간을 열었다." % who}
	if Royal.kind(game, game.player) == "tyrant" and king != "" and game.hero != "":
		Bonds.add(game, king, game.hero, -8)
		return {"ok": false, "text": "%s이(가) 청을 물리치고 그대를 언짢게 여긴다. (왕과 친밀도 -8)" % who}
	return {"ok": false, "text": "%s이(가) 청을 들어주지 않았다." % who}
