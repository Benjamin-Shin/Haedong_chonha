extends SceneTree
## 시대별 판도 흐름 보기: 플레이어 자리는 자동 내정만 하고, 20년마다 세력별 성 수를 찍는다.
## 실행: godot --headless --path . --script res://tests/era_balance.gd -- north_south silla 4 952

func _initialize() -> void:
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	var args = OS.get_cmdline_user_args()
	var era: String = args[0] if args.size() > 0 else "north_south"
	var pf: String = args[1] if args.size() > 1 else "silla"
	var runs = int(args[2]) if args.size() > 2 else 4
	var turns = int(args[3]) if args.size() > 3 else 400
	for r in runs:
		Game.new_game(pf, era)
		var line = ""
		for i in turns:
			if Game.over:
				break
			Game.auto_develop()
			Game.end_turn()
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
			if i % 80 == 79:
				var parts = []
				for f in GameData.faction_ids():
					if Game.facs[f]["alive"]:
						parts.append("%s%d" % [Game.fname(f), Game.cities_of(f).size()])
				line += "\n  %d: %s" % [Game.year(), " ".join(parts)]
		print("판 %d:%s" % [r + 1, line])
	quit()
