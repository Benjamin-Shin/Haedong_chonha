extends SceneTree

var Ai = null   # 자동 로드가 뜬 뒤에 불러온다 (컴파일 시점엔 GameData가 없음)
## 밸런스 측정: 여러 판을 자동 진행해 세력별 생존·영토 통계를 낸다.
## 실행: godot --headless --path . --script res://tests/balance_test.gd -- <판 수> <턴 수> <모드>
## 모드: ai (플레이어 자리도 AI가 둔다) / auto (플레이어는 자동 내정만)

func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	var runs = int(args[0]) if args.size() > 0 else 10
	var turns = int(args[1]) if args.size() > 1 else 400
	var mode = args[2] if args.size() > 2 else "ai"
	var Game = root.get_node("Game")
	var GameData = root.get_node("GameData")
	GameData.load_era()
	Ai = load("res://scripts/core/ai.gd")
	var ids: Array = GameData.faction_ids()
	var marks = [40, 120, 200, 400]
	for pf in ["goguryeo", "baekje", "silla", "gaya"]:
		var alive_at = {}   # mark -> fid -> count
		var cities_at = {}  # mark -> fid -> sum
		var moved = {}     # mark -> 직전 구간 동안 주인이 바뀐 성 수 합계
		for m in marks:
			alive_at[m] = {}; cities_at[m] = {}; moved[m] = 0
		for r in runs:
			Game.new_game(pf)
			var snap = {}
			for c in Game.cities.values():
				snap[c["id"]] = c["f"]
			for i in turns:
				if Game.over:
					break
				if mode == "ai":
					if Game.facs[pf]["alive"]:
						Ai.run(Game, pf)
				else:
					Game.auto_develop()
				Game.end_turn()
				if mode == "ai" and Game.over and Game.unified == "":
					Game.over = false   # 측정용: 플레이어 자리가 망해도 나머지 세계는 계속 돌린다
				for fk in Game.pending_choices.duplicate():
					Game.resolve_fork(fk, 0)
				if (i + 1) in marks:
					for c in Game.cities.values():
						if snap[c["id"]] != c["f"]:
							moved[i + 1] += 1
						snap[c["id"]] = c["f"]
					for f in ids:
						if Game.facs[f]["alive"]:
							alive_at[i + 1][f] = alive_at[i + 1].get(f, 0) + 1
						cities_at[i + 1][f] = cities_at[i + 1].get(f, 0) + Game.cities_of(f).size()
			if Game.over:
				for m in marks:
					if m > Game.t:
						for f in ids:
							if Game.facs[f]["alive"]:
								alive_at[m][f] = alive_at[m].get(f, 0) + 1
							cities_at[m][f] = cities_at[m].get(f, 0) + Game.cities_of(f).size()
		print("== 플레이어 %s, 모드 %s, %d판 ==" % [pf, mode, runs])
		for m in marks:
			if m > turns:
				continue
			var parts = []
			for f in ids:
				var a = alive_at[m].get(f, 0)
				if a > 0 or f != "balhae":
					parts.append("%s %d/%d(%.1f)" % [f.substr(0, 4), a, runs, cities_at[m].get(f, 0) / float(runs)])
			print("  %d년 (구간 변동 %.1f성): %s" % [551 + m / 4, moved[m] / float(runs), "  ".join(parts)])
	quit(0)
