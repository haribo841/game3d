extends SceneTree
## Automatic checks for the combat rules. You don't need to run these yourself;
## they are here so changes can be checked quickly. From a terminal:
##   godot --headless --path . --script res://tests/run_tests.gd

var failures := 0


func _init() -> void:
	_test_body_plan()
	_test_determinism()
	_test_many_fights()
	_test_quick_battle()
	_test_camera_battle()
	print("\n--- Tuning report (100 duels per matchup) ---")
	print(Tuning.report(false, 100))
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _test_body_plan() -> void:
	print("Body plan")
	var parts := BodyData.parts()
	_check(parts.size() == 16, "16 body parts (got %d)" % parts.size())
	_check(BodyData.descendants("left_upper_arm").size() == 2, "upper arm carries lower arm and hand")
	_check(BodyData.descendants("neck").has("head"), "the head hangs from the neck")
	_check(BodyData.limb_parts("right_leg").size() == 3, "a leg has 3 parts")


func _fight_log(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a: Array[Soldier] = [UnitFactory.make("swordsman", 0, rng)]
	var b: Array[Soldier] = [UnitFactory.make("axeman", 1, rng)]
	var battle := Battle.new(a, b, seed_value)
	battle.run()
	var text := BattleReport.log_text(battle, false)
	battle.release()
	return text


func _test_determinism() -> void:
	print("Determinism")
	_check(_fight_log(42) == _fight_log(42), "same seed gives the same fight")
	_check(_fight_log(42) != _fight_log(43), "different seeds give different fights")


func _test_many_fights() -> void:
	print("500 random duels with the full simulation")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var keys := UnitTypes.TYPES.keys()
	var draws := 0
	var lines := 0
	var bad_text := 0
	var start := Time.get_ticks_msec()
	for i in 500:
		var a: Array[Soldier] = [UnitFactory.make(keys[rng.randi_range(0, keys.size() - 1)], 0, rng)]
		var b: Array[Soldier] = [UnitFactory.make(keys[rng.randi_range(0, keys.size() - 1)], 1, rng)]
		var battle := Battle.new(a, b, rng.randi())
		battle.run()
		if battle.winner() == -1:
			draws += 1
		for ev in battle.resolver.events:
			var l := Narrator.line(ev, false)
			lines += 1
			var words := l.substr(l.find("]") + 2)   # skip the time stamp
			if words.contains("%s") or words.contains("%d") or words.contains("  ") or words.contains(" ,") or words.contains("..") or words.contains("Nil") or words.contains("the the"):
				bad_text += 1
				if bad_text <= 5:
					print("    odd line: ", l)
			# Every line must also survive the coloured version.
			Narrator.line(ev, true)
		battle.release()
	print("    %d log lines in %d ms, %d fights with no winner" % [lines, Time.get_ticks_msec() - start, draws])
	_check(bad_text == 0, "log lines read cleanly")
	_check(draws < 25, "fewer than 5% of duels end without a winner")


func _test_quick_battle() -> void:
	print("1000 v 1000 with the quick tables")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var red := UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 1000, 0, rng)
	var blue := UnitFactory.make_army(UnitTypes.ARMY_MIXES[1], 1000, 1, rng)
	var battle := Battle.new(red, blue, 99)
	battle.focus_mode = "none"
	battle.frontage = 150
	battle.run()
	print("    ", BattleReport.summary(battle, false).replace("\n", "\n    "))
	print("    took %d ms for %d simulated seconds" % [battle.elapsed_msec, int(battle.seconds())])
	_check(battle.winner() != -1, "the big battle has a winner")
	battle.release()


func _test_camera_battle() -> void:
	print("100 v 100 with the camera watching 3 per side")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var red := UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 100, 0, rng)
	var blue := UnitFactory.make_army(UnitTypes.ARMY_MIXES[1], 100, 1, rng)
	var battle := Battle.new(red, blue, 5)
	battle.focus_mode = "camera"
	battle.frontage = 20
	battle.run()
	var detailed := 0
	var camera_moves := 0
	for ev in battle.resolver.events:
		if ev.kind == CombatEvent.Kind.ATTACK:
			detailed += 1
		if ev.status == "camera_move":
			camera_moves += 1
	print("    %d detailed attacks on camera, camera moved %d times, %d ms" % [detailed, camera_moves, battle.elapsed_msec])
	_check(detailed > 0, "some fights were shown in detail")
	_check(camera_moves > 0, "the camera moved to new fights")
	_check(battle.winner() != -1, "the watched battle has a winner")
	battle.release()
