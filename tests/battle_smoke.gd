extends SceneTree
## Opens the Step 3 battle scene without a window and plays a whole battle fast.
##   godot --headless --path . --script res://tests/battle_smoke.gd -- [soldiers per side]
## Moves the camera into the thick of the fighting so soldiers get drawn in
## full, checks that the limbs the dice cut off them are cut in 3D, that the
## levels of detail keep their limits (16 at LOD0, 64 at LOD1), and that the
## battle reaches its end and shows the result.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var size_index := 1                      # 100 a side
	if args.size() > 0:
		size_index = maxi(0, [50, 100, 200, 300, 500, 750, 1000, 1500].find(int(args[0])))
	var scene = load("res://scenes/battle.tscn").instantiate()
	scene.seed_value = 4242
	scene.choices = [[size_index, 0], [size_index, 1]]
	root.add_child(scene)
	await process_frame
	scene.set_process(false)                 # the test drives the clock itself
	scene.speed = 2.0
	var steps := 0
	var max_detail := 0
	var most := [0, 0, 0, 0]
	var counts_ok := true
	var most_tris := 0
	var promoted_ever := {}
	var worst_usec := 0
	var total_usec := 0
	var calls := 0
	var most_active := 0
	var marks_seen := 0
	var rebuilt := 0
	var seen_models := {}
	while not scene.end_shown and steps < 20000:
		var t0 := Time.get_ticks_usec()
		scene._process(0.05)
		var used := Time.get_ticks_usec() - t0
		worst_usec = maxi(worst_usec, used)
		total_usec += used
		calls += 1
		steps += 1
		# Keep the camera on the fighting, close enough for full detail.
		if steps % 20 == 0:
			var goal = scene._busiest_point()
			if goal != null:
				scene.cam.target = goal
				scene.cam.distance = 6.0     # LOD0 needs 160 px: closer than ~7.7 m
		max_detail = maxi(max_detail, scene.detail.size())
		var lc: Array = scene.lod_counts
		if lc.size() == 4:
			var sum := 0
			for lv in 4:
				most[lv] = maxi(most[lv], lc[lv])
				sum += lc[lv]
			counts_ok = counts_ok and sum == scene.fb.count
		if steps % 100 == 0:
			var tris: int = scene.crowd.triangles()
			for i in scene.detail:
				tris += scene.detail[i].triangles()
			most_tris = maxi(most_tris, tris)
		for i in scene.detail:
			promoted_ever[i] = true
			var m: FighterModel = scene.detail[i]
			if not seen_models.has(m):
				seen_models[m] = true
				var s: Soldier = scene.fb.soldiers[i]
				if not s.injuries.marks.is_empty() or not s.injuries.parts.is_empty():
					rebuilt += 1
			if steps % 50 == 0:
				marks_seen = maxi(marks_seen, m.mark_count())
		if steps % 10 == 0:
			await process_frame
			most_active = maxi(most_active, scene.slicer.chunks.size())
	var fb: FieldBattle = scene.fb
	var c := fb.census()
	print("battle: %d v %d, over at %.1f s, result %d, census %s" % [fb.count - fb.side_of.count(1), fb.side_of.count(1), fb.time, fb.result, str(c)])
	print("detail: at most %d at once, %d soldiers drawn in full at some point" % [max_detail, promoted_ever.size()])
	print("severed: %d in all, %d off soldiers drawn in full, %d of those cut in 3D, %d chunks lying around" % [
			fb.resolver.stats["severed"], scene.severs_detail, scene.severs_cut, scene.slicer.chunks.size()])
	var st: Dictionary = scene.cuts.stats
	print("cutting rules: %d limbs cut live, %d at the joint %s; gear: %d cut, %d fell whole; worst frame of cutting %.2f ms" % [
			st["sever_cut"], st["sever_variant"], st["why"], st["gear_cut"], st["gear_variant"], st["worst_frame_usec"] / 1000.0])
	print("debris: at most %d moving at once, %d went to shared drawing (%d triangles)" % [
			most_active, scene.slicer.baked_chunks, scene.slicer.baked_triangles()])
	print("injuries: %d close-up models made for soldiers already hurt (rebuilt from the record), most marks on one model %d" % [
			rebuilt, marks_seen])
	print("levels of detail: most at once LOD0 %d, LOD1 %d, LOD2 %d, LOD3 %d; at most %d triangles" % [most[0], most[1], most[2], most[3], most_tris])
	print("frame work: %.2f ms on average, %.1f ms at worst (%d frames)" % [total_usec / 1000.0 / maxi(calls, 1), worst_usec / 1000.0, calls])
	check(scene.finished, "the battle finished")
	check(scene.end_shown and scene.banner.visible, "the result banner is shown")
	check(scene.pending.is_empty() and scene.impacts.is_empty(), "every event was acted out")
	check(max_detail > 0, "some soldiers were drawn in full")
	check(most[0] <= LodRules.MAX_LOD0 and most[1] <= LodRules.MAX_LOD1, "LOD limits kept (16 at LOD0, 64 at LOD1)")
	check(most[1] > 0 and most[2] > 0, "the crowd uses LOD1 and LOD2")
	check(counts_ok, "every soldier has one level")
	check(scene.severs_cut == scene.severs_detail, "every limb cut off a soldier drawn in full was acted out in 3D")
	check(most_active <= 33, "at most 32 debris bodies moving (seen %d)" % most_active)
	# A new battle with other armies, then back to the menu.
	scene.choices = [[0, 2], [0, 7]]
	scene.seed_value = 99
	scene.start_battle()
	for i in 40:
		scene._process(0.05)
	check(scene.fb.count == 100, "a new 50 v 50 battle started")
	scene.queue_free()
	await process_frame
	print("BATTLE SMOKE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
