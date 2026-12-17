class_name CutQueue
extends RefCounted
## Dominika's cutting rules (stage 2 of the target model): which separations
## are cut live through the solid, and which use a ready-made variant.
##
## A limb is cut through where the record's plane says only if ALL of these hold:
##   1. the event describes a separation, names the part and the record holds
##      its plane (InjuryRecord.parts);
##   2. the part is on a close-up (LOD0) model and its larger side stands at
##      least MIN_PX pixels tall on a 720-pixel-high screen;
##   3. the plane goes through the closed convex solid, each solid has at most
##      MAX_TRIS triangles, at most MAX_PIECES solids per event (the part and
##      the armour on it), and neither side is a sliver (MIN_SHARE);
##   4. there is room this frame: at most REBUILDS_PER_FRAME solids rebuilt
##      and BUDGET_USEC of the queue's work per frame (rebuilds_per_frame /
##      budget_usec on each queue; stage 4's profiler tunes them). A job that
##      finds no room within WAIT_FRAMES frames uses the variant.
## Otherwise the ready-made variant: the limb comes off at its joint (with a
## stump on both ends), broken gear just falls. The record then says which
## (state "joint"), so a model rebuilt later shows the same thing.
## Every event is acted out once: InjuryRecord.shown remembers it.

const MIN_PX := 12.0
const MAX_TRIS := 64
const MAX_PIECES := 2
const REBUILDS_PER_FRAME := 2
const BUDGET_USEC := 2000
const WAIT_FRAMES := 2
const MIN_SHARE := 0.06
enum { PLAN_PART, CUT_PART, VARIANT_PART }

var world: SliceWorld
var cam: Camera3D = null         # null: everything counts as big enough on screen
## Rule 4's limits for this queue (the battle can use the ones tuned on this PC,
## see FrameProfiler.saved_limits; the profiler tries others in its bursts).
var rebuilds_per_frame := REBUILDS_PER_FRAME
var budget_usec := BUDGET_USEC
## Microseconds the last process() spent [planning, cutting live, on variants].
var last_frame := [0, 0, 0]
var jobs: Array = []
## What happened so far: cuts made, variants used (and why), cutting time per job
## (and how many solids each job rebuilt).
## (sever_cut / sever_variant and gear_cut / gear_variant split them by kind.)
## sever_gone / gear_gone: the model was taken away before its turn came
## (the record still holds the cut; a model made later shows it).
var stats := {"cut": 0, "variant": 0, "sever_cut": 0, "sever_variant": 0, "gear_cut": 0, "gear_variant": 0,
		"sever_gone": 0, "gear_gone": 0,
		"why": {}, "usec": [], "solids": [], "frames_with_cuts": 0, "worst_frame_usec": 0}


func _init(slicer: SliceWorld = null) -> void:
	world = slicer


## A limb comes off (event `event_id`, recorded in rec.parts[part_id]).
func sever(m: FighterModel, part_id: String, rec: InjuryRecord, event_id: int) -> void:
	if rec != null and rec.shown.has(event_id):
		return
	if rec != null:
		rec.shown[event_id] = true
	jobs.append({"model": m, "kind": "sever", "part": part_id, "rec": rec, "event": event_id, "waited": 0})


## A weapon or shield breaks (role and the spot `at` from the rules).
func break_gear(m: FighterModel, tag: String, role: String, at: float, rec: InjuryRecord, event_id: int) -> void:
	if rec != null and rec.shown.has(event_id):
		return
	if rec != null:
		rec.shown[event_id] = true
	jobs.append({"model": m, "kind": "gear", "tag": tag, "role": role, "at": at, "rec": rec,
			"event": event_id, "waited": 0})


## Call once a frame: does the jobs there is room for. Everything the queue
## does counts against the frame's budget: planning a cut, the cut itself and
## the ready-made variants (they move pieces into a falling body too). It does
## at least one job a frame, so nothing waits for ever; a job that found no
## room in WAIT_FRAMES frames becomes "late" and uses the variant as soon as
## there is room (late jobs are the oldest, so they go first).
func process() -> void:
	last_frame = [0, 0, 0]
	if jobs.is_empty():
		return
	var rebuilt := 0
	var spent := 0
	var done := 0
	var keep: Array = []
	for job in jobs:
		# (The model may be gone already: a typed variable can't even hold a freed one.)
		var held = job["model"]
		if not is_instance_valid(held) or (held as FighterModel).is_queued_for_deletion():
			stats[job["kind"] + "_gone"] = int(stats[job["kind"] + "_gone"]) + 1
			continue
		var m: FighterModel = held
		if spent >= budget_usec and done > 0:
			_wait(job, keep)
			continue
		var t0 := Time.get_ticks_usec()
		if job.get("late", false):
			_variant(job, "no room")
			spent += _took(t0, VARIANT_PART)
			done += 1
			continue
		var plan := _plan(job)
		var why := check(m, plan)
		spent += _took(t0, PLAN_PART)
		if why != "":
			var t1 := Time.get_ticks_usec()
			_variant(job, why)
			spent += _took(t1, VARIANT_PART)
			done += 1
			continue
		var n: int = (plan["pieces"] as Array).size()
		if rebuilt + n > rebuilds_per_frame:
			_wait(job, keep)
			continue
		var t2 := Time.get_ticks_usec()
		var ok := m.do_cut(plan, world, 1.4 if job["kind"] == "sever" else 0.8)
		var used := _took(t2, CUT_PART)
		spent += used
		rebuilt += n
		done += 1
		(stats["usec"] as Array).append(used)
		(stats["solids"] as Array).append(n)
		if ok:
			stats["cut"] = int(stats["cut"]) + 1
			stats[job["kind"] + "_cut"] = int(stats[job["kind"] + "_cut"]) + 1
		else:
			_variant(job, "cut failed")
	if spent > 0:
		stats["frames_with_cuts"] = int(stats["frames_with_cuts"]) + 1
		stats["worst_frame_usec"] = maxi(int(stats["worst_frame_usec"]), spent)
	jobs = keep


## No room this frame: the job waits (and is late after WAIT_FRAMES frames).
func _wait(job: Dictionary, keep: Array) -> void:
	job["waited"] = int(job["waited"]) + 1
	if int(job["waited"]) > WAIT_FRAMES:
		job["late"] = true
	keep.append(job)


## Microseconds since t0, noted in this frame's part (plan, cut or variant).
func _took(t0: int, part: int) -> int:
	var used := Time.get_ticks_usec() - t0
	last_frame[part] += used
	return used


## Why a planned cut may not be made live ("" = it may).
func check(m: FighterModel, plan: Dictionary) -> String:
	if plan.has("why"):
		return plan["why"]
	if m.lod != 0:
		return "not LOD0"
	var list: Array = plan["pieces"]
	if list.size() > MAX_PIECES:
		return "too many pieces"
	for p: SlicePiece in list:
		if FighterModel._tris(p) > MAX_TRIS:
			return "too many triangles"
	if plan.has("share") and float(plan["share"]) < MIN_SHARE:
		return "too small"
	if screen_px(list[0]) < MIN_PX:
		return "too small on screen"
	return ""


## How tall a piece's larger side stands on a 720-pixel-high screen.
func screen_px(p: SlicePiece) -> float:
	if cam == null or not p.is_inside_tree():
		return 10000.0
	var box: AABB = p.data.aabb()
	var size := (p.global_basis * box.size).length() * 0.7
	var c := p.to_global(box.get_center())
	var depth := (c - cam.global_position).dot(-cam.global_basis.z)
	if depth <= 0.05:
		return 0.0 if depth < 0.0 else 10000.0
	return size * LodRules.SCREEN_HEIGHT / (2.0 * tan(deg_to_rad(cam.fov) * 0.5) * depth)


func _plan(job: Dictionary) -> Dictionary:
	var m: FighterModel = job["model"]
	if job["kind"] == "sever":
		var rec: InjuryRecord = job["rec"]
		var e: Dictionary = rec.parts.get(job["part"], {}) if rec != null else {}
		if e.is_empty() or e.get("state", "") != "cut":
			return {"why": "no plane"}
		return m.plan_cut(job["part"], e)
	return m.plan_gear_cut(job["tag"], job["role"], float(job["at"]))


func _variant(job: Dictionary, why: String) -> void:
	var m: FighterModel = job["model"]
	stats["variant"] = int(stats["variant"]) + 1
	stats[job["kind"] + "_variant"] = int(stats[job["kind"] + "_variant"]) + 1
	stats["why"][why] = int(stats["why"].get(why, 0)) + 1
	if job["kind"] == "sever":
		m.off_at_joint(job["part"], world)
		var rec: InjuryRecord = job["rec"]
		if rec != null and rec.parts.has(job["part"]):
			rec.parts[job["part"]]["state"] = "joint"
			rec.parts[job["part"]]["variant"] = why
	else:
		m.gear_variant(job["tag"], job["role"], world)
