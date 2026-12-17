extends SceneTree
## Stage 4: the whole 1500 v 1500 profile run, in a real window (it measures
## the GPU too, so it needs a display):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##       --resolution 1280x720 --script res://tests/profile_battle.gd -- [write]
## The same run as the "Profile 1500 v 1500" button in the quick battle (about
## two and a half minutes). Prints the report and checks that the limits held;
## "write" also saves the report as docs/PROFILE_RESULTS_WINDOW.txt (or, run
## with --headless, the processor's side alone as docs/PROFILE_RESULTS_CPU.txt).

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _run() -> void:
	await process_frame
	var write := OS.get_cmdline_user_args().has("write")
	var scene = load("res://scenes/battle.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.start_profile()
	var run: ProfileRun = scene.profile
	var t0 := Time.get_ticks_msec()
	while scene.profile != null and Time.get_ticks_msec() - t0 < 1200000:
		await process_frame
	check(scene.profile == null and scene.profile_panel.visible, "the run finished and shows its report")
	var prof: FrameProfiler = run.prof
	var rep: String = run.report_text
	print(rep)
	print("saved: ", run.saved_paths)
	check(scene.fb.count == 3000, "1500 a side")
	check(run.burst_results.size() == ProfileRun.SETTINGS.size(), "four bursts")
	for b in run.burst_results.size():
		var r: Dictionary = run.burst_results[b]
		check(int(r["close"]) >= 8, "burst %d: at least 8 close-up soldiers lost a limb at once (%d)" % [b + 1, r["close"]])
		check(int(r["live"]) + int(r["variants"]) + int(r["gone"]) >= int(r["close"]), "burst %d: every one acted out" % (b + 1))
	var most_lod0 := 0
	var most_debris := 0
	for i in prof.frames():
		most_lod0 = maxi(most_lod0, prof.counts[FrameProfiler.C_LOD0][i])
		most_debris = maxi(most_debris, prof.counts[FrameProfiler.C_DEBRIS][i])
	check(most_lod0 <= LodRules.MAX_LOD0, "at most 16 close-up models (%d)" % most_lod0)
	check(most_debris <= scene.slicer.max_active, "at most 32 debris bodies moving (%d)" % most_debris)
	check(scene.severs_cut == scene.severs_detail, "every limb cut off a close-up soldier was acted out")
	var gpu := 0
	for x in prof.times[FrameProfiler.GPU]:
		gpu += x
	var headless := DisplayServer.get_name() == "headless"
	check(gpu > 0 or headless, "the GPU time was measured")
	if write:
		var path := "res://docs/PROFILE_RESULTS_%s.txt" % ("CPU" if headless else "WINDOW")
		var f := FileAccess.open(path, FileAccess.WRITE)
		if headless:
			f.store_string("Made by tests/profile_battle.gd on the build machine WITHOUT a window (nothing is drawn):\n" +
					"the processor's side of the game alone. GPU, drawing, draw calls and triangles are 0 here.\n\n" + rep)
		else:
			f.store_string("Made by tests/profile_battle.gd on the build machine WITH a window, but no graphics card:\n" +
					"Mesa's llvmpipe draws on the processor, so every frame waits ~0.4 s for the picture and the\n" +
					"game falls to ~3 fps. Only the draw calls, triangles and which parts are heavy mean much here.\n\n" + rep)
		f.close()
		print("wrote ", path)
	scene.queue_free()
	await process_frame
	print("PROFILE BATTLE: %s" % ("FAIL (%d)" % failures if failures > 0 else "ok"))
	quit(1 if failures > 0 else 0)
