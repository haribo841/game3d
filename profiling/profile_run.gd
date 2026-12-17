class_name ProfileRun
extends RefCounted
## Stage 4 of the target model: the 1500 v 1500 profile battle.
##
## Drives the quick battle scene (scenes/battle.gd) through a fixed script while
## the FrameProfiler notes every frame. The spec asks for "regular situations
## and a series of separations at the same moment", so the camera goes through
## these parts (battle time, at speed x1):
##   1 the armies marching, seen from above, until they meet
##   2 the melee up close (16 full models), 20 s
##   3 four BURSTS: every close-up soldier loses a limb at the same moment,
##     and CROWD_SEVERS soldiers in the crowd too. Each burst uses other
##     cutting limits (SETTINGS), so the frames with injuries show what each
##     limit costs; then BURST_GAP s of watching the debris fall
##   4 the melee from the middle distance (LOD1 and LOD2), 15 s
##   5 the whole field from high up, 10 s
##   6 the melee up close again, 25 s (or until the battle ends)
## Then the profile stops, the battle pauses and the report is shown and saved
## (user://profile/). The bursts are real for the rules too: the soldiers
## really lose those limbs (so a profile battle ends differently).

enum { MARCH, CLOSE, BURSTS, MIDDLE, FIELD, CLOSE2, DONE }

const PHASE_NAMES := [
	"armies marching, seen from above",
	"melee up close (16 full models)",
	"limbs lost all at once (4 bursts)",
	"melee from the middle distance",
	"the whole field from high up",
	"melee up close again",
]
const SIZE_INDEX := 7                  # 1500 a side (battle.gd SIZES)
const SEED := 1500
## Cutting limits tried in the bursts: [solids rebuilt per frame, budget in usec].
## The first is the spec's starting point.
const SETTINGS := [[2, 2000], [1, 1000], [3, 3000], [4, 4000]]
const CROWD_SEVERS := 100
const BURST_GAP := 6.0                 # battle seconds watched after each burst
const MARCH_MAX := 45.0
const LIMBS := ["right_lower_arm", "left_lower_arm", "right_lower_leg", "left_lower_leg",
		"right_upper_arm", "left_upper_arm", "right_upper_leg", "left_upper_leg"]
const DURATION := {CLOSE: 20.0, MIDDLE: 15.0, FIELD: 10.0, CLOSE2: 25.0}
const TARGET_FRAME := [16667, 33333]   # 60 fps, else 30 fps

var scene                              # the battle scene (scenes/battle.gd)
var prof: FrameProfiler
var durations := DURATION.duplicate()  # battle seconds of each part (quick() shortens them for tests)
var burst_gap := BURST_GAP
var march_max := MARCH_MAX
var phase := MARCH
var phase_start := 0.0                 # battle clock when this part began
var bursts_done := 0
var burst_results: Array = []          # one Dictionary per burst
var started_usec := 0
var started_clock := 0.0
var report_text := ""
var suggestion := []                   # [rebuilds per frame, budget usec]
var saved_paths := []
var _aim_timer := 0.0
var _burst_at := -1.0                  # battle clock of the current burst (-1 = waiting for one)
var _wait_from := 0.0
var _before := {}                      # cut stats before the current burst
var _vsync := DisplayServer.VSYNC_ENABLED
var _limits := []                      # the battle's own limits, put back after the bursts


func _init(battle_scene) -> void:
	scene = battle_scene


## Shorter parts, for the quick test (tests/profile_smoke.gd).
func quick() -> void:
	for k in durations:
		durations[k] = durations[k] * 0.25
	burst_gap = 2.0
	march_max = 15.0


func start() -> void:
	prof = FrameProfiler.new()
	scene.add_child(prof)
	var vps: Array[RID] = [scene.view.viewport.get_viewport_rid(), scene.get_viewport().get_viewport_rid()]
	prof.start(vps)
	_vsync = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # measure the real cost, not the wait for the screen
	_limits = [scene.cuts.rebuilds_per_frame, scene.cuts.budget_usec]
	started_usec = Time.get_ticks_usec()
	started_clock = scene.clock
	scene.speed = 1.0
	scene.paused = false
	_set_phase(MARCH)


## Puts the screen back as it was (also when the run is cancelled).
func stop() -> void:
	if prof != null:
		prof.stop()
	DisplayServer.window_set_vsync_mode(_vsync)
	if scene.cuts != null and not _limits.is_empty():
		scene.cuts.rebuilds_per_frame = _limits[0]
		scene.cuts.budget_usec = _limits[1]


func done() -> bool:
	return phase == DONE


func status_text() -> String:
	if phase == DONE:
		return "PROFILE DONE"
	var part := "%d/6 %s" % [phase + 1, PHASE_NAMES[phase]]
	if phase == BURSTS:
		part += " (%d of %d)" % [mini(bursts_done + 1, SETTINGS.size()), SETTINGS.size()]
	return "PROFILING %s   %d s   %d frames   please don't touch the camera (Esc stops)" % [
			part, int(scene.clock - started_clock), prof.frames()]


func _set_phase(p: int) -> void:
	phase = p
	phase_start = scene.clock
	prof.phase = p
	_aim_timer = 0.0
	var cam: RtsCamera = scene.cam
	cam.follow = Callable()
	cam.auto_goal = null
	match p:
		MARCH:
			cam.target = Vector3.ZERO
			cam.distance = 75.0
			cam.pitch = -42.0
		CLOSE, CLOSE2:
			_aim_close()
		BURSTS:
			_aim_close()
			_wait_from = scene.clock
			_burst_at = -1.0
		MIDDLE:
			_aim(28.0, -28.0)
		FIELD:
			cam.target = Vector3.ZERO
			cam.distance = 120.0
			cam.pitch = -55.0


func _aim_close() -> void:
	_aim(6.0, -22.0)                   # LOD0 needs 160 px: closer than ~7.7 m


func _aim(dist: float, pitch: float) -> void:
	var goal = scene._busiest_point()
	if goal != null:
		scene.cam.target = goal
	scene.cam.distance = dist
	scene.cam.pitch = pitch


## Called by the battle at the start of every frame.
func tick(delta: float) -> void:
	if phase == DONE:
		return
	var t: float = scene.clock - phase_start
	var cam: RtsCamera = scene.cam
	var fb: FieldBattle = scene.fb
	if phase != BURSTS:
		cam.yaw += 4.0 * delta
	_aim_timer -= delta
	match phase:
		MARCH:
			if (fb.resolver.stats["attacks"] > 0 and t > minf(8.0, march_max)) or t > march_max:
				_set_phase(CLOSE)
		CLOSE, CLOSE2:
			if _aim_timer <= 0.0:
				_aim_timer = 3.0
				_aim_close()
			if t > durations[phase] or fb.over:
				_set_phase(BURSTS if phase == CLOSE else DONE)
		BURSTS:
			_tick_bursts()
		MIDDLE:
			if _aim_timer <= 0.0:
				_aim_timer = 5.0
				_aim(28.0, -28.0)
			if t > durations[MIDDLE]:
				_set_phase(FIELD)
		FIELD:
			if t > durations[FIELD]:
				_set_phase(CLOSE2)
	if phase == DONE:
		_finish()


func _tick_bursts() -> void:
	var now: float = scene.clock
	if _burst_at < 0.0:
		# Wait (up to 5 s) for a full set of close-up models where it is busy.
		if now - _wait_from > 5.0 or scene.detail.size() >= LodRules.MAX_LOD0 - 2 or scene.fb.over:
			_burst()
		elif _aim_timer <= 0.0:
			_aim_timer = 2.0
			_aim_close()
		return
	var res: Dictionary = burst_results[-1]
	if int(res["frames_to_empty"]) < 0 and scene.cuts.jobs.is_empty():
		res["frames_to_empty"] = prof.frames() - int(res["first_frame"]) + 1
	if now - _burst_at >= burst_gap:
		_end_burst(res)
		bursts_done += 1
		_burst_at = -1.0
		_wait_from = now
		prof.burst = -1
		if bursts_done >= SETTINGS.size() or scene.fb.over:
			scene.cuts.rebuilds_per_frame = _limits[0]
			scene.cuts.budget_usec = _limits[1]
			_set_phase(MIDDLE)
		else:
			_aim_close()


## Every close-up soldier loses a limb at this moment, and CROWD_SEVERS in the crowd.
func _burst() -> void:
	var setting: Array = SETTINGS[bursts_done]
	scene.cuts.rebuilds_per_frame = setting[0]
	scene.cuts.budget_usec = setting[1]
	var st: Dictionary = scene.cuts.stats
	_before = {"cut": int(st["sever_cut"]), "variant": int(st["sever_variant"]), "gone": int(st["sever_gone"]),
			"usec": (st["usec"] as Array).size(),
			"why": (st["why"] as Dictionary).duplicate()}
	var fb: FieldBattle = scene.fb
	var close := 0
	for i in scene.detail.keys():
		if _sever(i):
			close += 1
	# The crowd: fighting soldiers nearest the camera first.
	var c: Vector3 = scene.cam.target
	var near: Array = []
	for i in fb.count:
		if scene.detail.has(i) or not fb.soldiers[i].is_active() or fb.target[i] < 0:
			continue
		var p: Vector2 = scene.to_pos[i]
		near.append([Vector2(c.x, c.z).distance_squared_to(p), i])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var crowd := 0
	for e in near:
		if crowd >= CROWD_SEVERS:
			break
		if _sever(int(e[1])):
			crowd += 1
	_burst_at = scene.clock
	prof.burst = bursts_done
	burst_results.append({"setting": setting, "close": close, "crowd": crowd, "first_frame": prof.frames(),
			"frames_to_empty": -1, "at": scene.clock})


## Soldier i loses his first limb that is still on: the rules note it now and
## the picture acts it out in this very frame. False if he has none left.
func _sever(i: int) -> bool:
	var fb: FieldBattle = scene.fb
	var s: Soldier = fb.soldiers[i]
	var part := ""
	for pid in LIMBS:
		if not s.parts[pid]["severed"]:
			part = pid
			break
	if part == "" or not s.alive:
		return false
	var att: Soldier = fb.soldiers[fb.target[i]] if fb.target[i] >= 0 else null
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.ATTACK
	ev.tick = fb.tick
	ev.attacker = att
	ev.defender = s
	ev.detailed = s.in_focus           # what follows (a dropped weapon, a fall) is shown like the rules' own
	ev.outcome = "hit"
	ev.part = part
	ev.attack = {"type": "edge"}
	fb.resolver._quick_sever(s, part, ev)
	s.injuries.note_attack(ev, att, s)
	fb.resolver._after_hit(s, ev)      # dropped weapons and falls come as the rules' own events
	ev.detailed = false                # (not written in the fight log)
	scene.impacts.push_front([scene.clock, ev])
	return true


func _end_burst(res: Dictionary) -> void:
	var st: Dictionary = scene.cuts.stats
	res["live"] = int(st["sever_cut"]) - int(_before["cut"])
	res["variants"] = int(st["sever_variant"]) - int(_before["variant"])
	res["gone"] = int(st["sever_gone"]) - int(_before["gone"])     # the model was put away first (the record keeps the cut)
	var why := {}
	for k in st["why"]:
		var n: int = int(st["why"][k]) - int(_before["why"].get(k, 0))
		if n > 0:
			why[k] = n
	res["why"] = why
	var b: int = burst_results.size() - 1
	var in_b := func(i: int) -> bool: return prof.bursts[i] == b
	var first: int = res["first_frame"]
	var soon := func(i: int) -> bool: return i >= first and i < first + 4
	res["frame_worst"] = FrameProfiler.pct(prof.pick(FrameProfiler.FRAME, soon), 100)
	res["cuts_worst"] = FrameProfiler.pct(prof.pick(FrameProfiler.CUTS, soon), 100)
	res["frame_p95"] = FrameProfiler.pct(prof.pick(FrameProfiler.FRAME, in_b), 95)
	res["physics_p95"] = FrameProfiler.pct(prof.pick(FrameProfiler.PHYSICS, in_b), 95)
	res["debris_max"] = FrameProfiler.pct(prof.pick_count(FrameProfiler.C_DEBRIS, in_b), 100)


# ============================================================ the report

func _finish() -> void:
	stop()
	scene.paused = true
	report_text = make_report()
	saved_paths = save()


## The cutting limits the numbers suggest for this PC: [rebuilds, budget usec,
## target frame, p95 work of calm close-up frames, p95 cost of one solid].
## Frames with cutting should stay inside the target frame (60 fps, or 30 if
## this PC can't manage 60 here): budget = target - p95 of the processor's work
## in the close-up frames without injuries (at least 1 ms, at most 4 ms);
## solids per frame = how many solids of p95 cost fit in it (1 to 4).
func suggest() -> Array:
	var normal := prof.pick(FrameProfiler.WORK, func(i: int) -> bool:
			return prof.injury[i] == 0 and prof.phases[i] in [CLOSE, CLOSE2])
	var n95 := FrameProfiler.pct(normal, 95)
	var target: int = TARGET_FRAME[0] if n95 <= TARGET_FRAME[0] * 0.85 else TARGET_FRAME[1]
	var room := float(target) - n95
	var budget := clampi(int(snappedf(room, 250.0)), 1000, 4000)   # (no room at all: the least, 1 ms)
	var solid95 := FrameProfiler.pct(_solid_costs(), 95)
	if solid95 <= 0.0:
		solid95 = 500.0
	var rebuilds := clampi(int(floor(budget / solid95)), 1, 4)
	return [rebuilds, budget, target, n95, solid95]


## The cost of each live cut divided by the solids it rebuilt (usec).
func _solid_costs() -> PackedInt32Array:
	var st: Dictionary = scene.cuts.stats
	var out := PackedInt32Array()
	var usec: Array = st["usec"]
	var solids: Array = st.get("solids", [])
	for k in usec.size():
		var n: int = int(solids[k]) if k < solids.size() else 1
		out.append(int(usec[k]) / maxi(n, 1))
	return out


func make_report() -> String:
	var fb: FieldBattle = scene.fb
	var n := prof.frames()
	var all := func(_i: int) -> bool: return true
	var hurt := func(i: int) -> bool: return prof.injury[i] == 1
	var calm_close := func(i: int) -> bool: return prof.injury[i] == 0 and prof.phases[i] in [CLOSE, CLOSE2]
	var real_s := (Time.get_ticks_usec() - started_usec) / 1e6
	var frame_all := prof.pick(FrameProfiler.FRAME, all)
	var out := "GAME3D PROFILE: %d v %d battle (mixed armies A and B), seed %d\n" % [
			fb.count - fb.side_of.count(1), fb.side_of.count(1), scene.seed_value]
	out += "%s, Godot %s, %s\n" % [Time.get_datetime_string_from_system(false, true),
			Engine.get_version_info()["string"], OS.get_name()]
	out += "CPU: %s (%d threads)   GPU: %s (%s)\n" % [OS.get_processor_name(), OS.get_processor_count(),
			RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()]
	out += "Window %s, 3D view %s (pixel size %d), vsync off during the run\n" % [
			str(scene.get_viewport().get_visible_rect().size), str(scene.view.viewport.size), scene.view.pixel_size]
	out += "Profiled %.0f s of battle in %.0f s, %d frames, median %.0f fps\n\n" % [
			scene.clock - started_clock, real_s, n, 1e6 / maxf(FrameProfiler.pct(frame_all, 50), 1.0)]

	out += "1. EVERY FRAME (%d frames)\n" % n
	out += prof.table(all) + "\n"

	out += "2. EACH PART OF THE RUN (milliseconds; LOD0 to k-tris: most at once)\n"
	out += "  %-36s%7s%5s%7s%7s%7s%7s%7s%7s%6s%6s%7s%7s\n" % ["", "frames", "fps", "work", "work", "rules", "rebld", "phys", "gpu",
			"LOD0", "debr", "draws", "k-tris"]
	out += "  %-36s%7s%5s%7s%7s%7s%7s%7s%7s\n" % ["", "", "", "p95", "p99", "p95", "p99", "p95", "p95"]
	for p in PHASE_NAMES.size():
		var inp := func(i: int) -> bool: return prof.phases[i] == p
		var fr := prof.pick(FrameProfiler.FRAME, inp)
		if fr.is_empty():
			continue
		var rebuild := PackedInt32Array()
		var cuts := prof.pick(FrameProfiler.CUTS, inp)
		var models := prof.pick(FrameProfiler.MODELS, inp)
		for k in cuts.size():
			rebuild.append(cuts[k] + models[k])
		var work := prof.pick(FrameProfiler.WORK, inp)
		out += "  %-36s%7d%5.0f%7.1f%7.1f%7.1f%7.1f%7.1f%7.1f%6d%6d%7d%7d\n" % [
				"%d %s" % [p + 1, PHASE_NAMES[p]], fr.size(), 1e6 / maxf(FrameProfiler.pct(fr, 50), 1.0),
				FrameProfiler.pct(work, 95) / 1000.0, FrameProfiler.pct(work, 99) / 1000.0,
				FrameProfiler.pct(prof.pick(FrameProfiler.RULES, inp), 95) / 1000.0,
				FrameProfiler.pct(rebuild, 99) / 1000.0,
				FrameProfiler.pct(prof.pick(FrameProfiler.PHYSICS, inp), 95) / 1000.0,
				FrameProfiler.pct(prof.pick(FrameProfiler.GPU, inp), 95) / 1000.0,
				int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_LOD0, inp), 100)),
				int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_DEBRIS, inp), 100)),
				int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_DRAWS, inp), 100)),
				int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_TRIS, inp), 100) / 1000.0)]
	out += "\n"

	var n_hurt := prof.pick(FrameProfiler.FRAME, hurt).size()
	out += "3. FRAMES WITH INJURIES (%d of %d): a limb or gear came off a close-up soldier, or the cutting queue worked\n" % [n_hurt, n]
	out += prof.table(hurt)
	out += "  ...and the close-up frames WITHOUT injuries, to compare:\n"
	out += prof.table(calm_close) + "\n"

	var st: Dictionary = scene.cuts.stats
	out += "4. CUTTING (the spec's rules from stage 2)\n"
	out += "  limbs: %d cut live, %d came off at the joint %s; gear: %d cut, %d fell whole\n" % [
			st["sever_cut"], st["sever_variant"], str(st["why"]), st["gear_cut"], st["gear_variant"]]
	out += "  %-32s%7s%7s%7s%7s\n" % ["(milliseconds)", "p50", "p95", "p99", "max"]
	out += "  %-32s%s   (%d cuts)\n" % ["one live cut (limb + its armour)", FrameProfiler.ms4(PackedInt32Array(st["usec"])), (st["usec"] as Array).size()]
	out += "  %-32s%s\n" % ["...per solid rebuilt", FrameProfiler.ms4(_solid_costs())]
	var worked := func(i: int) -> bool:
			return prof.counts[FrameProfiler.C_CUT][i] + prof.counts[FrameProfiler.C_VARIANT][i] > 0
	var cut_frames := prof.pick(FrameProfiler.CUTS, worked)
	out += "  %-32s%s   (%d frames)\n" % ["the queue's work in those frames", FrameProfiler.ms4(cut_frames), cut_frames.size()]
	for k in [FrameProfiler.CUT_PLAN, FrameProfiler.CUT_LIVE, FrameProfiler.CUT_VARIANT]:
		out += "  %-32s%s\n" % [FrameProfiler.TIME_LABELS[k], FrameProfiler.ms4(prof.pick(k, worked))]
	var over := 0
	for i in prof.frames():
		if worked.call(i) and prof.times[FrameProfiler.CUTS][i] > prof.counts[FrameProfiler.C_BUDGET][i] + 1000:
			over += 1
	out += "  frames where the queue went over its budget by more than 1 ms: %d\n" % over
	out += "\n"

	out += "5. THE BURSTS: every close-up soldier loses a limb at the same moment (and %d in the crowd)\n" % CROWD_SEVERS
	out += "  %-16s%7s%6s%9s%6s%8s%7s%12s%12s%10s%8s\n" % ["limits", "limbs", "live", "variant", "gone", "frames", "crowd",
			"worst frame", "worst cuts", "frame p95", "debris"]
	for r in burst_results:
		var s: Array = r["setting"]
		out += "  %-16s%7d%6d%9d%6d%8d%7d%12.1f%12.2f%10.1f%8d\n" % [
				"%d / %.1f ms" % [s[0], s[1] / 1000.0], r["close"], r.get("live", 0), r.get("variants", 0), r.get("gone", 0),
				r["frames_to_empty"], r["crowd"], float(r.get("frame_worst", 0)) / 1000.0,
				float(r.get("cuts_worst", 0)) / 1000.0, float(r.get("frame_p95", 0)) / 1000.0, int(r.get("debris_max", 0))]
	out += "  (limits = solids rebuilt per frame / cutting budget; gone = the model went back to the crowd first,\n"
	out += "   its record keeps the cut; frames = until the queue was empty;\n"
	out += "   worst frame and worst cuts = the burst's first frames; frame p95 = the %.0f s after it)\n\n" % burst_gap

	var moving := func(i: int) -> bool: return prof.counts[FrameProfiler.C_DEBRIS][i] > 0
	var still := func(i: int) -> bool: return prof.counts[FrameProfiler.C_DEBRIS][i] == 0
	out += "6. DEBRIS PHYSICS\n"
	out += "  most debris bodies moving at once: %d (limit %d)\n" % [
			int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_DEBRIS, all), 100)), scene.slicer.max_active]
	out += "  %-32s%7s%7s%7s%7s\n" % ["(milliseconds)", "p50", "p95", "p99", "max"]
	out += "  %-32s%s   (%d frames)\n" % ["physics, debris moving", FrameProfiler.ms4(prof.pick(FrameProfiler.PHYSICS, moving)),
			prof.pick(FrameProfiler.PHYSICS, moving).size()]
	out += "  %-32s%s   (%d frames)\n" % ["physics, no debris moving", FrameProfiler.ms4(prof.pick(FrameProfiler.PHYSICS, still)),
			prof.pick(FrameProfiler.PHYSICS, still).size()]
	out += "  pieces in the shared debris drawing at the end: %d (%d triangles)\n\n" % [
			scene.slicer.baked_chunks, scene.slicer.baked_triangles()]

	out += "7. GPU\n"
	out += "  %-32s%s\n" % ["GPU time per frame", FrameProfiler.ms4(prof.pick(FrameProfiler.GPU, all))]
	out += "  most draw calls in a frame %d, most triangles %d\n\n" % [
			int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_DRAWS, all), 100)),
			int(FrameProfiler.pct(prof.pick_count(FrameProfiler.C_TRIS, all), 100))]

	var sug := suggest()
	suggestion = [sug[0], sug[1]]
	out += "8. THE CUTTING BUDGET FOR THIS PC\n"
	out += "  frame target: %.1f ms (%d fps)\n" % [sug[2] / 1000.0, roundi(1e6 / float(sug[2]))]
	out += "  processor work in close-up frames without injuries, p95: %.1f ms -> room for cutting: %.1f ms\n" % [sug[3] / 1000.0, (sug[2] - sug[3]) / 1000.0]
	out += "  one solid rebuilt by a cut, p95: %.2f ms\n" % [sug[4] / 1000.0]
	if sug[2] - sug[3] < 1000:
		out += "  (this PC is already slower than %d fps here without any injuries, so cutting gets the least: 1 ms)\n" % roundi(1e6 / float(sug[2]))
	out += "  suggested: %d solids per frame, budget %.2f ms   (in use now: %d, %.2f ms; the spec's start: %d, %.2f ms)\n" % [
			sug[0], sug[1] / 1000.0, _limits[0], _limits[1] / 1000.0, CutQueue.REBUILDS_PER_FRAME, CutQueue.BUDGET_USEC / 1000.0]
	return out


## Writes the report and every frame's numbers to user://profile/. Returns the paths.
func save() -> Array:
	DirAccess.make_dir_recursive_absolute("user://profile")
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var txt := "user://profile/profile_%s.txt" % stamp
	var csv := "user://profile/profile_%s_frames.csv" % stamp
	var f := FileAccess.open(txt, FileAccess.WRITE)
	if f != null:
		f.store_string(report_text)
		f.close()
	f = FileAccess.open(csv, FileAccess.WRITE)
	if f != null:
		f.store_string(prof.csv())
		f.close()
	return [txt, csv]
