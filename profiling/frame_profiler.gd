class_name FrameProfiler
extends Node
## Stage 4 of the target model: where each frame's time goes in a big battle.
##
## The spec asks to measure four things SEPARATELY: the combat rules, mesh
## rebuilds, debris physics and the GPU, and to tune the cutting budget on the
## percentiles of the frames with injuries. So every frame gets one row with
## these times (microseconds):
##   RULES    the combat rules (FieldBattle: moving, finding targets, the dice)
##   EVENTS   acting the rules' events out (swings, blood, wound marks, queueing cuts)
##   CUTS     mesh rebuilds by cutting (CutQueue: live cuts and ready-made variants)
##   MODELS   mesh rebuilds for close-ups: building LOD0 models, picking levels of detail
##   ANIM     moving the close-up models and sending the crowd's new data
##   PHYSICS  debris physics: the physics engine's steps (and the debris bookkeeping)
##   GPU      the graphics card's time to draw the frame (the 3D view and the screen)
##   RENDER   the processor's time to hand the drawing to the graphics card
##   FRAME    the whole frame, from the start of one frame to the start of the next
##   CUT_PLAN, CUT_LIVE, CUT_VARIANT   the three parts of CUTS (CutQueue.last_frame)
##   WORK     the processor's work that was measured: RULES + EVENTS + CUTS + MODELS
##            + ANIM + PHYSICS + RENDER (FRAME also holds what was not measured:
##            the UI, effects, the engine itself, and waiting for the graphics card)
## and these counts: close-up models, moving debris bodies, cuts made and
## variants used in the frame, limbs that came off close-up soldiers, draw
## calls and triangles drawn.
##
## How it times things: this node runs first in every frame (process_priority)
## and first in every physics step (process_physics_priority). The time from the
## first physics step of a frame to the start of the frame's _process is the
## physics. The battle adds the rest with add(). A row is finished when the
## next frame starts, so FRAME is real time and includes drawing.
## The graphics card reports its time a frame or two late; that is fine for
## percentiles.

enum { RULES, EVENTS, CUTS, MODELS, ANIM, PHYSICS, GPU, RENDER, FRAME, CUT_PLAN, CUT_LIVE, CUT_VARIANT, WORK, N_TIMES }
enum { C_LOD0, C_DEBRIS, C_CUT, C_VARIANT, C_SEVERS, C_DRAWS, C_TRIS, C_JOBS, C_BUDGET, N_COUNTS }

const TIME_NAMES := ["rules", "events", "cuts", "models", "anim", "physics", "gpu", "render", "frame",
		"cut_plan", "cut_live", "cut_variant", "work"]
const COUNT_NAMES := ["lod0", "debris", "cuts_live", "variants", "severs", "draw_calls", "triangles", "jobs_waiting",
		"cut_budget_us"]
const TIME_LABELS := [
	"combat rules",
	"acting out events",
	"mesh rebuilds: cutting",
	"mesh rebuilds: close-up models",
	"moving models + crowd data",
	"debris physics",
	"GPU (drawing)",
	"CPU side of drawing",
	"whole frame",
	"  cutting: planning",
	"  cutting: live cuts",
	"  cutting: ready-made variants",
	"processor work (all of the above)",
]
const LIMITS_PATH := "user://cut_limits.cfg"

var running := false
var phase := 0                         # set by ProfileRun; stored with each row
var burst := -1                        # which burst the frame belongs to (-1 = none)
var viewports: Array[RID] = []         # whose drawing time counts as GPU / RENDER

var times: Array[PackedInt32Array] = []
var counts: Array[PackedInt32Array] = []
var phases := PackedByteArray()
var bursts := PackedInt32Array()
var injury := PackedByteArray()        # 1 = cutting work or a close-up limb came off this frame
var cut_jobs := PackedInt32Array()     # microseconds of each live cut (one job = one limb or gear, 1-2 solids)

var _cur := PackedInt64Array()
var _cnt := PackedInt64Array()
var _frame_start := 0
var _phys_start := 0


func _init() -> void:
	name = "FrameProfiler"
	process_priority = -100000
	process_physics_priority = -100000
	for k in N_TIMES:
		times.append(PackedInt32Array())
	for k in N_COUNTS:
		counts.append(PackedInt32Array())
	_cur.resize(N_TIMES)
	_cnt.resize(N_COUNTS)


func start(vps: Array[RID]) -> void:
	viewports = vps
	for rid in viewports:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	running = true
	_frame_start = 0
	_phys_start = 0


func stop() -> void:
	if running:
		_finish_row(Time.get_ticks_usec())
	running = false
	for rid in viewports:
		if rid.is_valid():
			RenderingServer.viewport_set_measure_render_time(rid, false)


func _physics_process(_dt: float) -> void:
	if running and _phys_start <= _frame_start:
		_phys_start = Time.get_ticks_usec()


func _process(_dt: float) -> void:
	if not running:
		return
	var now := Time.get_ticks_usec()
	if _frame_start > 0:
		_finish_row(now)
	_frame_start = now
	_cur.fill(0)
	_cnt.fill(0)


func _finish_row(now: int) -> void:
	if _frame_start <= 0:
		return
	_cur[FRAME] = now - _frame_start
	if _phys_start > _frame_start:
		_cur[PHYSICS] += now - _phys_start
	var gpu := 0.0
	var cpu := 0.0
	for rid in viewports:
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_cur[GPU] = int(gpu * 1000.0)
	_cur[RENDER] = int(cpu * 1000.0)
	_cur[WORK] = _cur[RULES] + _cur[EVENTS] + _cur[CUTS] + _cur[MODELS] + _cur[ANIM] + _cur[PHYSICS] + _cur[RENDER]
	_cnt[C_DRAWS] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_cnt[C_TRIS] = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	for k in N_TIMES:
		times[k].append(clampi(_cur[k], 0, 2000000000))
	for k in N_COUNTS:
		counts[k].append(clampi(_cnt[k], 0, 2000000000))
	phases.append(phase)
	bursts.append(burst)
	injury.append(1 if (_cnt[C_CUT] + _cnt[C_VARIANT] + _cnt[C_SEVERS]) > 0 else 0)


## The battle adds its own work (k = RULES, EVENTS, CUTS, MODELS or ANIM).
func add(k: int, usec: int) -> void:
	if running:
		_cur[k] += usec


func count(k: int, n: int) -> void:
	if running:
		_cnt[k] += n


func set_count(k: int, n: int) -> void:
	if running:
		_cnt[k] = n


func frames() -> int:
	return phases.size()


# ============================================================ numbers

## The p-th percentile (0..100) of a list (nearest rank), in the list's units.
static func pct(values, p: float) -> float:
	var n: int = values.size()
	if n == 0:
		return 0.0
	var sorted := Array(values)
	sorted.sort()
	var rank := clampi(int(ceil(p / 100.0 * n)) - 1, 0, n - 1)
	return float(sorted[rank])


## The values of time k (microseconds) in the frames that pass `keep(i)`.
func pick(k: int, keep: Callable) -> PackedInt32Array:
	var out := PackedInt32Array()
	var src: PackedInt32Array = times[k]
	for i in src.size():
		if keep.call(i):
			out.append(src[i])
	return out


func pick_count(k: int, keep: Callable) -> PackedInt32Array:
	var out := PackedInt32Array()
	var src: PackedInt32Array = counts[k]
	for i in src.size():
		if keep.call(i):
			out.append(src[i])
	return out


## "p50 / p95 / p99 / max" of a list of microseconds, in milliseconds.
static func ms4(values) -> String:
	if values.size() == 0:
		return "      -      -      -      -"
	return "%7.2f%7.2f%7.2f%7.2f" % [pct(values, 50) / 1000.0, pct(values, 95) / 1000.0,
			pct(values, 99) / 1000.0, pct(values, 100) / 1000.0]


## A table of every time, one line each, for the frames that pass `keep`.
func table(keep: Callable, indent := "  ") -> String:
	var out := indent + "%-32s%7s%7s%7s%7s\n" % ["(milliseconds)", "p50", "p95", "p99", "max"]
	for k in [FRAME, WORK, RULES, EVENTS, CUTS, MODELS, ANIM, PHYSICS, RENDER, GPU]:
		out += indent + "%-32s%s\n" % [TIME_LABELS[k], ms4(pick(k, keep))]
	return out


## Everything in one CSV line per frame (for a spreadsheet).
func csv() -> String:
	var head := PackedStringArray(["frame", "phase", "burst", "injury"])
	for n in TIME_NAMES:
		head.append(n + "_us")
	head.append_array(PackedStringArray(COUNT_NAMES))
	var lines := PackedStringArray([",".join(head)])
	for i in frames():
		var row := PackedStringArray([str(i), str(phases[i]), str(bursts[i]), str(injury[i])])
		for k in N_TIMES:
			row.append(str(times[k][i]))
		for k in N_COUNTS:
			row.append(str(counts[k][i]))
		lines.append(",".join(row))
	return "\n".join(lines) + "\n"


# ============================================================ tuned limits

## The cutting limits tuned on this PC ([rebuilds per frame, budget usec]),
## or the spec's starting values if the profiler has not saved any.
static func saved_limits() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(LIMITS_PATH) != OK:
		return [CutQueue.REBUILDS_PER_FRAME, CutQueue.BUDGET_USEC]
	return [clampi(int(cfg.get_value("cut", "rebuilds_per_frame", CutQueue.REBUILDS_PER_FRAME)), 1, 8),
			clampi(int(cfg.get_value("cut", "budget_usec", CutQueue.BUDGET_USEC)), 250, 8000)]


static func save_limits(rebuilds: int, budget: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("cut", "rebuilds_per_frame", rebuilds)
	cfg.set_value("cut", "budget_usec", budget)
	cfg.save(LIMITS_PATH)


static func forget_limits() -> void:
	if FileAccess.file_exists(LIMITS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LIMITS_PATH))
