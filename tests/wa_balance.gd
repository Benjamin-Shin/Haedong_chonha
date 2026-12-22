extends SceneTree
## 왜의 한반도 진출 측정 (사국시대): 여러 판을 돌려 왜가 한반도 성을 얼마나 자주, 얼마나 오래 쥐는지 센다.
## 실행: godot --headless --path . --script res://tests/wa_balance.gd -- <판 수> <턴 수> <모드> <플레이어 세력> <시작 판도>
## 모드: ai (플레이어 자리도 AI가 둔다) / auto (플레이어는 자동 내정만)

func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	var runs = int(args[0]) if args.size() > 0 else 20
	var turns = int(args[1]) if args.size() > 1 else 200
	var mode = args[2] if args.size() > 2 else "ai"
	var pf = args[3] if args.size() > 3 else "silla"
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.variant = args[4] if args.size() > 4 else ""   # 예: japan_vassals
	GameData.load_era()
	var japan: Array = GameData.rule("sea_raid")["factions"]
	var Ai = load("res://scripts/core/ai.gd")
	var pen: Array = GameData.map["peninsula"]
	var ever = {}       # 성 -> 왜가 한 번이라도 쥔 판 수
	var any_runs = 0    # 왜가 한반도 성을 하나라도 쥔 판 수
	var held = 0        # 왜가 쥔 한반도 성 × 계절
	var longest = 0     # 한 성을 가장 오래 이어서 쥔 계절 수
	var wa_dead = 0
	var first = []
	var raids = 0       # 노략질에 나선 횟수
	var raid_wins = 0   # 그 가운데 성을 턴 횟수
	for r in runs:
		Game.new_game(pf)
		var mine = {}
		var streak = {}
		for i in turns:
			if mode == "ai":
				if Game.facs[pf]["alive"]:
					Ai.run(Game, pf)
			else:
				Game.auto_develop()
			Game.log_lines.clear()
			Game.end_turn()
			if int(Game.fired.get("sea_raid_t", -1)) == Game.t - 1:
				raids += 1
				if str(Game.log_lines).contains("노략질하고"):
					raid_wins += 1
			Game.over = false
			for fk in Game.pending_choices.duplicate():
				Game.resolve_fork(fk, 0)
			Game.stories.clear()
			for id in pen:
				if Game.cities[id]["f"] in japan:
					if mine.is_empty():
						first.append(Game.year())
					mine[id] = true
					held += 1
					streak[id] = streak.get(id, 0) + 1
					longest = maxi(longest, streak[id])
				else:
					streak[id] = 0
		for id in mine:
			ever[id] = ever.get(id, 0) + 1
		if not mine.is_empty():
			any_runs += 1
		if not Game.facs["wa"]["alive"]:
			wa_dead += 1
	first.sort()
	print("플레이어 %s, 모드 %s, %d판 × %d턴" % [pf, mode, runs, turns])
	print("  왜가 한반도 성을 쥔 판 %d/%d, 성·계절 평균 %.1f, 가장 오래 쥔 계절 %d, 왜 멸망 %d판" % [any_runs, runs, held / float(runs), longest, wa_dead])
	print("  노략질 판마다 %.1f번, 그 가운데 성공 %.1f번" % [raids / float(runs), raid_wins / float(runs)])
	print("  처음 쥔 해: ", first)
	print("  성별 판 수: ", ever)
	quit(0)
