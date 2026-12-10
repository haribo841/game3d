extends SceneTree
## Prints a few example fights to the terminal.
##   godot --headless --path . --script res://tests/sample_fights.gd

func _init() -> void:
	var pairs := [["swordsman", "axeman"], ["knight", "berserker"], ["spearman", "levy"], ["maceman", "knight"], ["cutthroat", "swordsman"]]
	var seed_value := 1000
	for p in pairs:
		seed_value += 1
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var a: Array[Soldier] = [UnitFactory.make(p[0], 0, rng)]
		var b: Array[Soldier] = [UnitFactory.make(p[1], 1, rng)]
		var battle := Battle.new(a, b, seed_value)
		var everyone: Array = [a[0], b[0]]
		print("\n==== %s vs %s (seed %d) ====" % [p[0], p[1], seed_value])
		print(BattleReport.roster(everyone, false))
		battle.run()
		print(BattleReport.log_text(battle, false))
		print(BattleReport.outcome_line(battle, false))
		print(BattleReport.aftermath(everyone, false))
		battle.release()
	quit()
