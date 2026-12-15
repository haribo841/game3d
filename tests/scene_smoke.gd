extends SceneTree
## Opens the Step 2 scenes without a window and runs them quickly.
##   godot --headless --path . --script res://tests/scene_smoke.gd
## Checks that every duel plays to the end and that every limb the dice
## cut off is really cut in 3D, and that blade mode cuts things.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	# Menu.
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 3:
		await process_frame
	menu.queue_free()
	await process_frame

	# Duels: fast-forward many fights.
	var duel = load("res://scenes/duel.tscn").instantiate()
	root.add_child(duel)
	await process_frame
	var rolled := 0
	var cut := 0
	var live := 0
	var marks := 0
	var fights := 0
	var types := ["random", "levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]
	for n in 40:
		duel.seed_value = 1000 + n * 37
		duel.picks = [types[n % types.size()], types[(n * 5 + 3) % types.size()]]
		duel.start_duel()
		var guard := 0
		while not duel.finished and guard < 4000:
			duel._process(0.1)
			guard += 1
			if guard % 50 == 0:
				await process_frame     # let physics and freeing happen now and then
		fights += 1
		check(duel.finished, "duel %d reached the end" % n)
		check(duel.ev_index == duel.events.size(), "duel %d acted out every event (%d of %d)" % [n, duel.ev_index, duel.events.size()])
		rolled += duel.severs_rolled
		cut += duel.severs_cut
		live += int(duel.cuts.stats["sever_cut"])
		for m in duel.models:
			marks += m.mark_count()
		if duel.severs_cut != duel.severs_rolled:
			check(false, "duel %d: %d severed parts rolled, %d acted out in 3D" % [n, duel.severs_rolled, duel.severs_cut])
	print("duels: %d fights, %d severed parts rolled, %d acted out in 3D (%d cut live, %d at the joint), %d wound marks" % [
			fights, rolled, cut, live, cut - live, marks])
	check(marks > 0, "the fighters show wound marks")
	check(rolled > 0, "some limbs were severed in 40 fights")
	duel.queue_free()
	await process_frame
	Engine.time_scale = 1.0

	# Blade mode: cut along many lines.
	var blade = load("res://scenes/blade.tscn").instantiate()
	root.add_child(blade)
	for i in 3:
		await process_frame
	var before: int = blade.slicer.all_pieces().size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var size: Vector2 = blade.view.size
	print("view size ", size, " viewport ", blade.view.viewport.size)
	var total := 0
	for i in 25:
		var a := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
		var b := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
		total += blade.slice_screen_line(a, b)
		for k in 3:
			await physics_frame
	var after: int = blade.slicer.all_pieces().size()
	print("blade mode: %d pieces before, %d after %d cut pieces" % [before, after, total])
	check(total > 0, "blade mode cut something")
	check(after > before, "blade mode made more pieces")
	# A horizontal cut through the middle of the screen must hit the targets.
	blade.reset()
	await process_frame
	var mid: float = blade.view.size.y * 0.5
	var hits: int = blade.slice_screen_line(Vector2(0, mid), Vector2(blade.view.size.x, mid + 4))
	print("blade mode: a level cut across the screen cut %d pieces" % hits)
	check(hits >= 3, "a level cut across the middle cuts the targets")
	for i in 30:
		await physics_frame
	blade.queue_free()
	await process_frame
	print("SCENE SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
