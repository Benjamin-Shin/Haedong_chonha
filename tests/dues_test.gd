extends SceneTree
## 상납 시험: 국경 성과 안쪽 성의 규정, 고를 거리의 몫, 실제로 옮겨지는 금과 군량, 국경이 옮겨질 때, 옛 저장, 화면.
## 실행: godot --headless --path . --script res://tests/dues_test.gd
## 화면도 찍기: xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/dues_test.gd -- shot

var bad := 0
var G
var main

func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["통과" if ok else "실패", what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()

func _texts(n: Node, out: Array) -> Array:
	for ch in n.get_children():
		if ch.is_queued_for_deletion():
			continue
		if ch is Button or ch is Label:
			out.append(ch.text)
		if ch is Control and ch.tooltip_text != "":
			out.append(ch.tooltip_text)   # (i)에 담긴 설명
		_texts(ch, out)
	return out

func _shown(cid: String) -> String:
	main.selected = cid
	main._refresh()
	return "\n".join(_texts(main.hud, []))

func _snap(name: String) -> void:
	if not "shot" in OS.get_cmdline_user_args():
		return
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("user://dues_%s.png" % name)

## 주인공을 이 성의 성주로 앉힌다
func _sit(g: Dictionary, c: Dictionary) -> void:
	g["c"] = c["id"]
	c["lord"] = g["id"]
	G.sync_fief()

## 봄 세금 1000과 가을 추수 1000을 k로 바치고 옮겨진 [금, 군량]
func _paid(c: Dictionary, k: String) -> Array:
	G.set_tribute(k)
	c["store"]["gold"] = 5000; c["store"]["food"] = 5000
	var F: Dictionary = G.facs[c["f"]]
	var was := [F["gold"], F["food"]]
	G._pay_tribute(c, 1000, 0)
	G._pay_tribute(c, 0, 1000)
	var got := [F["gold"] - was[0], F["food"] - was[1]]
	_check(c["store"]["gold"] == 5000 - got[0] and c["store"]["food"] == 5000 - got[1], "성 창고에서 나간 만큼 나라 창고로 간다")
	return got

func _run() -> void:
	for i in 10:
		await process_frame
	main = current_scene
	G = root.get_node("Game")
	G.met_path = ""
	G.new_game("silla")
	var king: String = G.facs["silla"]["ruler"]
	var g: Dictionary = G.gens_of("silla").filter(func(x): return x["clan"] != null and x["id"] != king)[0]
	G.start_clan(str(g["clan"]), g["id"])
	G.stories.clear()
	main._ensure_map()
	main._enter_game()
	var mine: Array = G.cities_of("silla").filter(func(c): return c["id"] != G.capital("silla"))
	var edge: Dictionary = mine.filter(func(c): return G.on_border(c))[0]
	var inner: Dictionary = mine.filter(func(c): return not G.on_border(c))[0]

	_sit(g, inner)
	_check(inner.has("store"), "안쪽 성의 성주가 된다")
	_check(_paid(inner, "rule") == [500, 500], "안쪽 성은 규정대로면 절반")
	_check("규정대로 (50%)" in _shown(inner["id"]) and not "국경 성이라" in _shown(inner["id"]), "안쪽 성의 화면에는 50%")

	_sit(g, edge)
	_check(edge.has("store") and not inner.has("store"), "국경 성의 성주가 된다")
	_check(_paid(edge, "rule") == [300, 300], "국경 성은 규정대로면 30%")
	_check(_paid(edge, "more") == [500, 500], "국경 성에서 더 바치면 50%")
	seed(1)
	_check(_paid(edge, "less") == [100, 100], "국경 성에서 덜 바치면 10%")
	var merit: int = g["merit"]
	G.set_tribute("rule")
	_paid(edge, "rule")
	_check(g["merit"] == merit, "규정대로 바치면 공적이 그대로다")
	G.set_tribute("rule")
	var said := _shown(edge["id"])
	_check("규정대로 (30%)" in said and "국경 성이라 규정이 30%" in said, "국경 성의 화면에는 30%와 그 까닭")
	await _snap("border")

	# 국경이 옮겨지면 알리고 규정이 바뀐다
	var owners := {}
	for o in G.neighbors(edge["id"]):
		owners[o["id"]] = o["f"]
		o["f"] = "silla"
	var n: int = G.log_lines.size()
	G._note_edge(edge)
	G._note_edge(edge)
	_check(G.log_lines.size() == n + 1 and "50%" in G.log_lines[-1]["t"], "안쪽 성이 되면 한 번만 알린다: " + G.log_lines[-1]["t"])
	_check(is_equal_approx(G.tribute_rule(edge), 0.5), "안쪽 성이 되면 절반으로 돌아간다")
	for id in owners:
		G.cities[id]["f"] = owners[id]
	G._note_edge(edge)
	_check("30%" in G.log_lines[-1]["t"], "다시 국경이 되면 알린다: " + G.log_lines[-1]["t"])

	# 이 규칙 전에 저장한 판에는 edge가 없다
	edge["store"].erase("edge")
	n = G.log_lines.size()
	G._note_edge(edge)
	_check(G.log_lines.size() == n and edge["store"]["edge"], "옛 저장은 말없이 이어진다")

	print("DUES_TEST ", "OK" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
