extends SceneTree
## Stage 4: a quick check of the profiler (no window needed).
##   godot --headless --path . --script res://tests/profile_smoke.gd
## The FrameProfiler's sums and percentiles, the saved cutting limits, and a
## short profile run of a 100 v 100 battle (shorter parts): every part of the
## script happens, the four bursts sever a limb on every close-up soldier at
## once, each burst keeps its limits, and the report and the frames file are
## written. The real 1500 v 1500 run needs a window: tests/profile_battle.gd.

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	_test_numbers()
	_test_limits()
	await _test_run()
	print("profile smoke: %d checks" % checks)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _test_numbers() -> void:
	print("percentiles and rows")
	var v := PackedInt32Array()
	for k in range(1, 101):
		v.append(k * 10)
	check(FrameProfiler.pct(v, 50) == 500.0 and FrameProfiler.pct(v, 95) == 950.0 and FrameProfiler.pct(v, 99) == 990.0,
			"nearest-rank percentiles (50 -> %s, 95 -> %s)" % [FrameProfiler.pct(v, 50), FrameProfiler.pct(v, 95)])
	check(FrameProfiler.pct(v, 100) == 1000.0 and FrameProfiler.pct(PackedInt32Array(), 50) == 0.0, "max and an empty list")
	var p := FrameProfiler.new()
	root.add_child(p)
	p.running = true
	p._frame_start = Time.get_ticks_usec() - 5000
	p.add(FrameProfiler.RULES, 1200)
	p.add(FrameProfiler.RULES, 300)
	p.add(FrameProfiler.CUTS, 800)
	p.count(FrameProfiler.C_CUT, 1)
	p._finish_row(p._frame_start + 5000)
	check(p.frames() == 1 and p.times[FrameProfiler.RULES][0] == 1500 and p.times[FrameProfiler.FRAME][0] == 5000,
			"a row sums what was added and times the frame")
	check(p.injury[0] == 1, "a frame with a cut is a frame with injuries")
	var lines := p.csv().strip_edges().split("\n")
	check(lines.size() == 2 and lines[0].begins_with("frame,phase,burst,injury,rules_us"), "the frames file has a header and a row")
	check(p.table(func(_i: int) -> bool: return true).contains("combat rules"), "the table names the parts")
	p.running = false
	p.queue_free()


func _test_limits() -> void:
	print("cutting limits saved on this PC")
	var keep := FileAccess.file_exists(FrameProfiler.LIMITS_PATH)
	var old := FrameProfiler.saved_limits()
	FrameProfiler.forget_limits()
	var none := FrameProfiler.saved_limits()
	check(none[0] == CutQueue.REBUILDS_PER_FRAME and none[1] == CutQueue.BUDGET_USEC, "without a saved file: the spec's 2 solids, 2 ms")
	FrameProfiler.save_limits(3, 2750)
	var got := FrameProfiler.saved_limits()
	check(got[0] == 3 and got[1] == 2750, "saved limits are read back (%s)" % str(got))
	FrameProfiler.forget_limits()
	if keep:
		FrameProfiler.save_limits(old[0], old[1])


func _test_run() -> void:
	print("a short profile run, 100 v 100")
	var scene = load("res://scenes/battle.tscn").instantiate()
	scene.seed_value = 7
	root.add_child(scene)
	await process_frame
	scene.start_profile(1, true)
	var run: ProfileRun = scene.profile
	check(run != null and scene.prof != null and scene.fb.count == 200, "the profile run starts a 100 v 100 battle")
	var seen := {}
	var limits_in_burst := {}
	var frames := 0
	while scene.profile != null and frames < 30000:
		await process_frame
		frames += 1
		if scene.profile == null:
			break
		seen[run.phase] = true
		if run.phase == ProfileRun.BURSTS and run.prof.burst >= 0:
			limits_in_burst[run.prof.burst] = [scene.cuts.rebuilds_per_frame, scene.cuts.budget_usec]
	check(scene.profile == null and scene.profile_panel.visible, "the run ends and shows its report (%d frames)" % frames)
	for ph in [ProfileRun.MARCH, ProfileRun.CLOSE, ProfileRun.BURSTS, ProfileRun.MIDDLE, ProfileRun.FIELD, ProfileRun.CLOSE2]:
		check(seen.has(ph) or (ph == ProfileRun.CLOSE2 and scene.fb.over), "part %d of the script happened" % (ph + 1))
	check(run.burst_results.size() == ProfileRun.SETTINGS.size(), "four bursts (%d)" % run.burst_results.size())
	var prof: FrameProfiler = run.prof
	for b in run.burst_results.size():
		var r: Dictionary = run.burst_results[b]
		check(int(r["close"]) >= 4, "burst %d: close-up soldiers lost limbs at once (%d)" % [b + 1, r["close"]])
		check(int(r["crowd"]) > 0, "burst %d: soldiers in the crowd too (%d)" % [b + 1, r["crowd"]])
		check(int(r["live"]) + int(r["variants"]) + int(r["gone"]) >= int(r["close"]),
				"burst %d: every close-up limb was cut live or came off at the joint (%d + %d of %d)" % [b + 1, r["live"], r["variants"], r["close"]])
		var lim: Array = limits_in_burst.get(b, [])
		check(lim == ProfileRun.SETTINGS[b], "burst %d used its limits %s (%s)" % [b + 1, str(ProfileRun.SETTINGS[b]), str(lim)])
		var most := 0
		for i in prof.frames():
			if prof.bursts[i] == b:
				most = maxi(most, prof.counts[FrameProfiler.C_CUT][i])
		check(most <= int(ProfileRun.SETTINGS[b][0]), "burst %d: at most %d live cuts in a frame (%d)" % [b + 1, ProfileRun.SETTINGS[b][0], most])
	check(scene.severs_cut == scene.severs_detail, "every limb cut off a close-up soldier was acted out (%d of %d)" % [scene.severs_cut, scene.severs_detail])
	check(scene.cuts.rebuilds_per_frame == FrameProfiler.saved_limits()[0], "after the bursts the battle's own limits are back")
	var sums := {}
	for k in [FrameProfiler.RULES, FrameProfiler.CUTS, FrameProfiler.MODELS, FrameProfiler.PHYSICS, FrameProfiler.FRAME]:
		var s := 0
		for x in prof.times[k]:
			s += x
		sums[k] = s
		check(s > 0, "%s was measured" % FrameProfiler.TIME_NAMES[k])
	check(prof.injury.count(1) > 0, "there were frames with injuries (%d)" % prof.injury.count(1))
	var most_lod0 := 0
	var most_debris := 0
	for i in prof.frames():
		most_lod0 = maxi(most_lod0, prof.counts[FrameProfiler.C_LOD0][i])
		most_debris = maxi(most_debris, prof.counts[FrameProfiler.C_DEBRIS][i])
	check(most_lod0 <= LodRules.MAX_LOD0, "at most 16 close-up models (%d)" % most_lod0)
	check(most_debris <= 33, "at most 32 debris bodies moving (%d)" % most_debris)
	var rep: String = run.report_text
	for head in ["1. EVERY FRAME", "2. EACH PART", "3. FRAMES WITH INJURIES", "4. CUTTING", "5. THE BURSTS",
			"6. DEBRIS PHYSICS", "7. GPU", "8. THE CUTTING BUDGET"]:
		check(rep.contains(head), "the report has '%s'" % head)
	check(run.suggestion.size() == 2 and int(run.suggestion[0]) >= 1 and int(run.suggestion[1]) >= 1000,
			"a suggested limit (%s)" % str(run.suggestion))
	check(run.saved_paths.size() == 2 and FileAccess.file_exists(run.saved_paths[0]) and FileAccess.file_exists(run.saved_paths[1]),
			"the report and the frames file are saved (%s)" % str(run.saved_paths))
	var csv_lines := FileAccess.get_file_as_string(run.saved_paths[1]).strip_edges().split("\n")
	check(csv_lines.size() == prof.frames() + 1, "one line per frame in the frames file")
	for path in run.saved_paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print(rep)
	scene.queue_free()
	await process_frame
