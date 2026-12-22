extends SceneTree
## 새 가문 세우기 화면이 시작 화면에서 (Game이 빈 상태로) 성씨 고르기까지 가는지 본다.
## 실행: godot --headless --path . --script res://tests/pick_clan_test.gd
func _initialize():
	change_scene_to_file("res://scenes/main.tscn"); _r.call_deferred()
func _btns(n,o):
	for c in n.get_children(true):
		if c is Button and c.is_visible_in_tree(): o.append(c)
		_btns(c,o)
func _r():
	for i in 10: await process_frame
	var m=current_scene; var G=root.get_node("Game"); G.met_path=""
	var last = ""
	print("facs ",G.facs.size()," def ",root.get_node("GameData").faction_def("goguryeo").get("name"))
	m._pick_clan("goguryeo")
	for step in 5:
		for i in 4: await process_frame
		var d=null
		for c in m.ui.get_children():
			if c is AcceptDialog and c.visible: d=c
		if d==null: break
		last = d.title
		var o=[]; _btns(d,o)
		var L=o.filter(func(b): return b.text!="" and b.text!="닫기" and b.text!="취소")
		print(step," ",d.title," ",L.size()," ",L.map(func(b): return b.text.left(16)).slice(0,8))
		var pick=L[0]
		if step==0:
			for b in L:
				if b.text.begins_with("새 가문"): pick=b
		pick.pressed.emit()
	print("PICK_CLAN_TEST ", "OK" if last == "성씨 고르기" else "FAIL")
	quit(0 if last == "성씨 고르기" else 1)
