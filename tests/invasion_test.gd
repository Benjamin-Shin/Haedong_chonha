extends SceneTree
## 원정 결과 분포: 모든 세력을 AI에게 맡기고 551~670년을 16판 돌려 원정마다 결과를 센다.
## 실행: godot --headless --path . --script res://tests/invasion_test.gd -- 16   (판 수)
func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era()
	var Ai = load("res://scripts/core/ai.gd")
	var cnt = {}
	var args = OS.get_cmdline_user_args()
	var runs = int(args[0]) if args.size() > 0 else 16
	for r in runs:
		Game.new_game("silla")
		for i in (670 - 551) * 4:
			if Game.facs["silla"]["alive"]: Ai.run(Game, "silla")
			Game.end_turn()
			Game.over = false
			for fk in Game.pending_choices.duplicate(): Game.resolve_fork(fk, 0)
			Game.stories.clear()
		for k in Game.outcomes:
			var key = k + ":" + Game.outcomes[k]
			cnt[key] = cnt.get(key, 0) + 1
	var ks = cnt.keys(); ks.sort()
	for k in ks: print(k, " ", cnt[k])
	quit(0)
