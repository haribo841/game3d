extends SceneTree
## Checks the army battle: it ends, it is the same every time for the same
## seed, casualties make sense, and it is fast enough for thousands.
## godot --headless --path . --script res://tests/field_tests.gd [-- size]

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var size := int(args[0]) if args.size() > 0 else 1000
	# 1. Same seed, same battle.
	var a := _run(150, 77, false)
	var b := _run(150, 77, false)
	check(a["fingerprint"] == b["fingerprint"], "same seed gives the same battle")
	check(a["result"] >= 0, "a 150 v 150 battle ends with a winner (got %d)" % a["result"])
	print("150 v 150: winner %s after %.0f s, %s" % [a["result"], a["time"], a["census"]])
	# 2. A big one, quick tables only, with timing.
	var big := _run(size, 5, true)
	print("%d v %d: winner %s after %.0f s of battle, %d steps, %.2f ms per step (%.1f s total)" % [
			size, size, big["result"], big["time"], big["steps"], big["ms_per_step"], big["total_s"]])
	print("   census (fighting, down, dead): ", big["census"], "  severed: ", big["severed"])
	check(big["result"] != -2, "the big battle finishes")
	var dead: int = big["census"][0][2] + big["census"][1][2]
	check(dead > size * 0.2, "a big battle kills a fair number of soldiers (%d)" % dead)
	print("FIELD TESTS: %s" % ("ok" if failures == 0 else "%d failures" % failures))
	quit()


func _run(size: int, seed_value: int, timed: bool) -> Dictionary:
	UnitFactory._next_id = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var red := UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], size, 0, rng)
	var blue := UnitFactory.make_army(UnitTypes.ARMY_MIXES[1], size, 1, rng)
	var fb := FieldBattle.new(red, blue, seed_value * 7919 + 17)
	fb.keep_events = false
	var start := Time.get_ticks_msec()
	var first_contact := -1.0
	var worst := 0
	var before := 0
	while fb.step():
		worst = maxi(worst, fb.compute_usec - before)
		before = fb.compute_usec
		if first_contact < 0.0 and fb.resolver.stats["attacks"] > 0:
			first_contact = fb.time
	var total := (Time.get_ticks_msec() - start) / 1000.0
	var fp := ""
	for i in range(0, fb.count, 7):
		fp += "%d:%.3f,%.3f;" % [i, fb.pos[i].x, fb.pos[i].y]
	fp += str(fb.census())
	var out := {"result": fb.result, "time": fb.time, "census": fb.census(), "fingerprint": fp.md5_text(),
			"steps": fb.steps, "ms_per_step": fb.compute_usec / 1000.0 / maxi(1, fb.steps), "total_s": total,
			"severed": fb.resolver.stats["severed"], "first_contact": first_contact}
	if timed:
		print("   first blow at %.1f s, slowest step %.1f ms" % [first_contact, worst / 1000.0])
	fb.release()
	return out
