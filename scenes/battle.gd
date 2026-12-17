extends Control
## Step 3: two whole armies on an open field.
##
## FieldBattle runs the rules for every soldier (the same dice as the duel and
## the text simulator). How much detail each soldier gets depends on how tall
## he is on the screen (LodRules): the closest (LOD0) get the detailed dice and
## are drawn as full FighterModels that can be sliced; everyone else is drawn
## by the CrowdRenderer at LOD1, LOD2 or LOD3 and settled with the quick
## tables. Walk the camera somewhere else and the detail follows it.
##
## The simulation runs one step (0.25 s) ahead of what is shown, so its work
## can be spread over several frames, and the picture blends smoothly between
## steps.

const GOLD := Color("#e0a44a")
const TEXT := Color("#dccfb4")
const DIM := Color("#8a8072")
const RED := Color("#e0644a")
const BLUE := Color("#6f93e0")
const SIZES := [50, 100, 200, 300, 500, 750, 1000, 1500]
const MIXES := ["mixed army (A)", "mixed army (B)", "levy", "spearman", "swordsman", "axeman",
		"maceman", "knight", "berserker", "cutthroat"]
const LOD_EVERY := 0.2               # how often the levels of detail are worked out (seconds)
const PROMOTE_EACH := 1              # full models built per update (each takes ~8 ms)
const IMPACT := 0.3                  # a blow lands this long after its swing starts
const BUDGET_USEC := 3000            # simulation work per frame (it catches up if it must)

var seed_value := 0                  # 0 = pick a random seed when the scene opens
var keep_field := false              # true = a new battle reuses the same field
var side_names := ["Red", "Blue"]    # what the head count along the top calls the sides
var choices := [[4, 0], [4, 1]]      # [size index, mix index] for Red and Blue

var view: RetroView
var world: Node3D
var field: Battlefield
var cam: RtsCamera
var effects: Effects
var slicer: SliceWorld
var crowd: CrowdRenderer
var fb: FieldBattle

var clock := 0.0                     # battle time being shown
var alpha := 0.0
var t_a := 0.0
var t_b := 0.0
var from_pos := PackedVector2Array()
var to_pos := PackedVector2Array()
var from_yaw := PackedFloat32Array()
var to_yaw := PackedFloat32Array()
var seg_speed := PackedFloat32Array()
var speed := 1.0
var paused := false
var running := false
var finished := false
var end_shown := false
var pending: Array = []              # [time, CombatEvent] whose swing has not started
var impacts: Array = []              # [time, CombatEvent] whose blow has not landed
var detail := {}                     # soldier index -> FighterModel (the soldiers at LOD0)
var levels := PackedByteArray()      # level of detail per soldier (0..3, see LodRules)
var lod_counts := [0, 0, 0, 0]       # how many soldiers at each level now
var following := -1
var hotspot = null                   # where something bloody happened lately (for the auto camera)
var _detail_timer := 0.0
var _hud_timer := 0.0
var _step_cost := 8000               # how long the last simulation step took (microseconds)
var _usec_mark := 0
var _auto := false
var _auto_timer := 0.0
var _log_lines := 0
var _flash := {}
var severs_detail := 0               # limbs the dice cut off soldiers drawn in full...
var severs_cut := 0                  # ...and how many of those were acted out in 3D (cut live or at the joint)
var cuts: CutQueue                   # Dominika's cutting rules: which cuts are made live
var profile: ProfileRun = null       # the 1500 v 1500 profile run (stage 4), while it runs
var prof: FrameProfiler = null       # ...and its frame clock
var last_profile: ProfileRun = null  # the last finished run (its numbers stay until the next battle)
var profile_panel: PanelContainer
var profile_label: RichTextLabel
var profile_use: Button

var log_label: RichTextLabel
var red_label: Label
var blue_label: Label
var clock_label: Label
var info_label: Label
var follow_label: RichTextLabel
var setup_panel: PanelContainer
var banner: PanelContainer
var banner_label: RichTextLabel
var size_opts: Array[OptionButton] = []
var mix_opts: Array[OptionButton] = []
var seed_box: SpinBox
var speed_buttons: Array[Button] = []
var pause_button: Button
var auto_button: Button
var new_button: Button
var replay_button: Button
var controls_panel: PanelContainer
var help_label: Label


func _ready() -> void:
	randomize()
	if seed_value <= 0:
		seed_value = randi() % 100000
	_setup_world()
	_build_ui()
	start_battle()
	# "-- --profile" on the command line: the stage 4 profile run straight away
	# (godot --path . res://scenes/battle.tscn -- --profile).
	if OS.get_cmdline_user_args().has("--profile"):
		start_profile.call_deferred()


## The 3D view, camera, effects and slicer (everything but the battle itself).
func _setup_world() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	view = RetroView.new()
	view.kind = "field"
	add_child(view)
	world = Node3D.new()
	world.name = "World"
	view.viewport.add_child(world)
	effects = Effects.new()
	world.add_child(effects)
	slicer = SliceWorld.new()
	world.add_child(slicer)
	slicer.max_chunks = 220
	# Debris rules: 32 moving bodies, 3 collision shapes each, then shared drawing.
	slicer.max_active = 32
	slicer.max_shapes = 3
	slicer.bake_asleep = true
	slicer.cut_made.connect(effects.on_cut)
	cuts = _new_cut_queue()
	cam = RtsCamera.new()
	world.add_child(cam)
	cam.make_current()
	cam.moved_by_hand.connect(_on_camera_moved)


# ============================================================ setting up

func start_battle() -> void:
	_clear()
	UnitFactory._next_id = 1
	var made := _make_armies()
	_begin(made["armies"], made.get("plan", {}))


## The two armies for the next battle: {"armies": [red, blue], "plan": {...}}
## (plan = where regiments stand, see FieldBattle; none = they line up alone).
func _make_armies() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var armies: Array = []
	for side in 2:
		var size: int = SIZES[choices[side][0]]
		var mix_index: int = choices[side][1]
		var mix: Dictionary
		if mix_index < 2:
			mix = UnitTypes.ARMY_MIXES[mix_index]
		else:
			mix = {MIXES[mix_index]: 1}
		armies.append(UnitFactory.make_army(mix, size, side, rng))
	return {"armies": armies}


## Sets up the field battle and its drawing, and starts the clock.
func _begin(armies: Array, plan: Dictionary) -> void:
	fb = FieldBattle.new(armies[0], armies[1], seed_value * 7919 + 17, plan)
	fb.keep_events = true
	var half_w := 10.0
	var half_d := 10.0
	for p in fb.pos:
		half_w = maxf(half_w, absf(p.x))
		half_d = maxf(half_d, absf(p.y))
	if field == null:
		field = Battlefield.new()
		world.add_child(field)
		field.build(half_w, half_d, seed_value)
	crowd = CrowdRenderer.new()
	world.add_child(crowd)
	crowd.setup(fb)
	FighterModel.warm_up()
	from_pos = fb.pos.duplicate()
	from_yaw = fb.yaw.duplicate()
	fb.step()
	_step_cost = fb.compute_usec
	_usec_mark = fb.compute_usec
	to_pos = fb.pos.duplicate()
	to_yaw = fb.yaw.duplicate()
	seg_speed = fb.speed.duplicate()
	t_a = 0.0
	t_b = fb.time
	crowd.push_step(from_pos, to_pos, from_yaw, to_yaw, seg_speed)
	pending.append_array(fb.events)
	fb.events.clear()
	fb.begin_step()
	clock = 0.0
	running = true
	finished = false
	end_shown = false
	_place_camera(half_w, half_d)
	cam.follow = Callable()
	cam.auto_goal = null
	_auto = false
	_update_auto_button()
	log_label.clear()
	_log_lines = 0
	_log(_intro_text(armies))
	banner.visible = false
	_update_speed_buttons()


## Where the camera starts: behind Red, looking over both armies.
func _place_camera(half_w: float, half_d: float) -> void:
	cam.limit = maxf(half_w, half_d) + 60.0
	cam.target = Vector3(0, 0, half_d * 0.55)
	cam.yaw = 0.0
	cam.pitch = -24.0
	cam.distance = clampf(half_w * 0.9, 28.0, 80.0)


func _intro_text(armies: Array) -> String:
	return "[color=#e0a44a]Seed %d.[/color] %d Red against %d Blue. Every blow is rolled with the same dice as the duels; the soldiers closest to the camera get the detailed dice and are drawn in full." % [
			seed_value, armies[0].size(), armies[1].size()]


func _clear() -> void:
	_stop_profile()
	for i in detail.keys():
		_demote(i)
	detail.clear()
	_flash.clear()
	levels = PackedByteArray()
	severs_detail = 0
	severs_cut = 0
	following = -1
	hotspot = null
	pending.clear()
	impacts.clear()
	slicer.clear_chunks()
	cuts = _new_cut_queue()
	effects.clear()
	if crowd != null:
		crowd.queue_free()
		crowd = null
	if field != null and not keep_field:
		field.queue_free()
		field = null
	_release_battle()


func _exit_tree() -> void:
	_stop_profile()
	_release_battle()


func _release_battle() -> void:
	if fb != null:
		fb.release()
		fb = null


# ============================================================ every frame

func _process(delta: float) -> void:
	if fb == null:
		return
	if profile != null:
		profile.tick(delta)
		if profile.done():
			_show_profile()
	var dt := 0.0 if (paused or not running) else delta * speed
	# The four kinds of work are timed apart for the profiler (stage 4).
	var t0 := Time.get_ticks_usec()
	var rules0 := fb.compute_usec
	var cut0 := int(cuts.stats["cut"])
	var variant0 := int(cuts.stats["variant"])
	_advance(dt)
	var t1 := Time.get_ticks_usec()
	cuts.cam = cam
	cuts.process()
	var t2 := Time.get_ticks_usec()
	# Cuts and dropped gear make new debris bodies: keep the 32 limit at once,
	# not only at the next physics step.
	if slicer.chunks.size() > slicer.max_active:
		slicer.limit_active()
	var t2b := Time.get_ticks_usec()
	severs_cut = int(cuts.stats["sever_cut"]) + int(cuts.stats["sever_variant"]) + int(cuts.stats["sever_gone"])
	crowd.frame(clock, alpha)
	var t3 := Time.get_ticks_usec()
	_detail_timer -= delta
	if _detail_timer <= 0.0:
		_detail_timer = LOD_EVERY
		_update_detail()
	var t4 := Time.get_ticks_usec()
	_update_models(dt)
	var t5 := Time.get_ticks_usec()
	if prof != null:
		var rules := fb.compute_usec - rules0
		prof.add(FrameProfiler.RULES, rules)
		prof.add(FrameProfiler.EVENTS, t1 - t0 - rules)
		prof.add(FrameProfiler.CUTS, t2 - t1)
		prof.add(FrameProfiler.CUT_PLAN, cuts.last_frame[CutQueue.PLAN_PART])
		prof.add(FrameProfiler.CUT_LIVE, cuts.last_frame[CutQueue.CUT_PART])
		prof.add(FrameProfiler.CUT_VARIANT, cuts.last_frame[CutQueue.VARIANT_PART])
		prof.add(FrameProfiler.PHYSICS, t2b - t2)
		prof.add(FrameProfiler.ANIM, (t3 - t2b) + (t5 - t4))
		prof.add(FrameProfiler.MODELS, t4 - t3)
		prof.set_count(FrameProfiler.C_LOD0, detail.size())
		prof.set_count(FrameProfiler.C_DEBRIS, slicer.chunks.size())
		prof.set_count(FrameProfiler.C_JOBS, cuts.jobs.size())
		prof.set_count(FrameProfiler.C_BUDGET, cuts.budget_usec)
		prof.count(FrameProfiler.C_CUT, int(cuts.stats["cut"]) - cut0)
		prof.count(FrameProfiler.C_VARIANT, int(cuts.stats["variant"]) - variant0)
	_update_auto(delta)
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.1
		_update_hud()


func _advance(dt: float) -> void:
	clock += dt
	if fb.stepping:
		# Spread the next step's work over the frames until it is needed: at
		# least BUDGET_USEC, more when frames are slow or the melee is heavy.
		var share := dt / FieldBattle.STEP
		var budget := maxi(int(BUDGET_USEC * clampf(speed, 1.0, 4.0)), int(_step_cost * 1.3 * share))
		fb.continue_step(mini(budget, 30000))
	while clock >= t_b and not fb.over:
		fb.finish_step()
		_step_cost = fb.compute_usec - _usec_mark
		_usec_mark = fb.compute_usec
		from_pos = to_pos
		from_yaw = to_yaw
		to_pos = fb.pos.duplicate()
		to_yaw = fb.yaw.duplicate()
		seg_speed = fb.speed.duplicate()
		t_a = t_b
		t_b = fb.time
		crowd.push_step(from_pos, to_pos, from_yaw, to_yaw, seg_speed)
		pending.append_array(fb.events)
		fb.events.clear()
		if not fb.over:
			fb.begin_step()
	if fb.over and clock >= t_b:
		# The last step is shown: everyone stands still from now on.
		if not finished:
			from_pos = to_pos
			from_yaw = to_yaw
			seg_speed.fill(0.0)
			crowd.push_step(from_pos, to_pos, from_yaw, to_yaw, seg_speed)
			finished = true
	alpha = 1.0 if finished else clampf((clock - t_a) / maxf(t_b - t_a, 0.001), 0.0, 1.0)
	_start_events()
	_land_events()
	if finished and not end_shown and pending.is_empty() and impacts.is_empty() and clock > t_b + 1.5:
		end_shown = true
		_show_result()


## Where soldier i is being shown right now.
func shown_pos(i: int) -> Vector2:
	return from_pos[i].lerp(to_pos[i], alpha)


func shown_yaw(i: int) -> float:
	return lerp_angle(from_yaw[i], to_yaw[i], alpha)


# ============================================================ events

func _start_events() -> void:
	while not pending.is_empty() and float(pending[0][0]) <= clock:
		var item: Array = pending.pop_front()
		var t: float = item[0]
		var ev: CombatEvent = item[1]
		if ev.kind == CombatEvent.Kind.ATTACK:
			_begin_attack(ev, t)
			impacts.append([t + IMPACT, ev])
		elif ev.kind == CombatEvent.Kind.STATUS:
			impacts.append([t + IMPACT, ev])


func _land_events() -> void:
	while not impacts.is_empty() and float(impacts[0][0]) <= clock:
		var item: Array = impacts.pop_front()
		var t: float = item[0]
		var ev: CombatEvent = item[1]
		if ev.detailed:
			var line := Narrator.line(ev, true)
			if line != "":
				_log(line)
		if ev.kind == CombatEvent.Kind.ATTACK:
			_land_attack(ev, t)
		else:
			_land_status(ev, t)


func _begin_attack(ev: CombatEvent, t: float) -> void:
	var ai: int = fb.index_of.get(ev.attacker, -1)
	var di: int = fb.index_of.get(ev.defender, -1)
	if ai < 0 or di < 0:
		return
	crowd.swing(ai, t)
	var att: FighterModel = detail.get(ai)
	if att != null and not att.is_lying():
		var weapon := att.weapon_id if _holds_weapon(att) else ""
		if ev.weapon_text.contains("left"):
			att.arm = "l"
		elif ev.weapon_text.contains("right"):
			att.arm = "r"
		att.attack(Poses.attack_style(weapon, str(ev.attack.get("type", "edge"))), t + IMPACT)
	var def: FighterModel = detail.get(di)
	if def != null and not def.is_lying() and clock - crowd.swing_time(di) > 0.6:
		match ev.outcome:
			"block":
				def.defend("block" if def.has_shield() else "parry", t + IMPACT)
			"parry":
				def.defend("parry", t + IMPACT)
			"dodge":
				def.defend("dodge_l" if di % 2 == 0 else "dodge_r", t + IMPACT)
			"miss":
				def.defend("lean_back", t + IMPACT)


func _land_attack(ev: CombatEvent, t: float) -> void:
	var ai: int = fb.index_of.get(ev.attacker, -1)
	var di: int = fb.index_of.get(ev.defender, -1)
	if di < 0:
		return
	var def: FighterModel = detail.get(di)
	var dpos := shown_pos(di)
	var apos := shown_pos(ai) if ai >= 0 else dpos + Vector2(0, 1)
	var dir := Vector3(dpos.x - apos.x, 0, dpos.y - apos.y)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	if ev.outcome == "block" or ev.outcome == "parry":
		if def != null:
			effects.sparks(def.shield_position() if (ev.outcome == "block" and def.has_shield()) else def.weapon_position(), -dir)
			if ev.outcome == "block":
				def.flinch("body", 0.35)
		return
	if ev.outcome != "hit":
		return
	var bleeding := ev.artery or ev.severed != "" or ev.organ_result in ["pierce", "cut", "destroy"] \
			or ev.quick_result in ["serious", "maimed", "killed"]
	for layer in ev.layers:
		if layer.get("result", "") in ["cut", "through", "nick"]:
			bleeding = true
	if bleeding:
		crowd.add_blood(Vector3(dpos.x, 0, dpos.y) + dir * 0.3, 0.55 + (0.35 if ev.severed != "" else 0.0))
	if ev.severed != "" or ev.killed:
		hotspot = Vector3(dpos.x, 0, dpos.y)
	if def != null:
		_hit_model(ev, def, dir)
	if ev.severed != ev.part and InjuryRecord.wound_kind(ev) != "":
		crowd.add_wound(di, 1 << CrowdMesh.part_bit(ev.part))
	if ev.severed != "":
		var bits := 0
		var gone := [ev.severed]
		gone.append_array(BodyData.descendants(ev.severed))
		for pid in gone:
			bits |= 1 << CrowdMesh.part_bit(pid)
		crowd.hide_parts(di, bits)
		if def == null:
			var p := crowd.part_point(di, ev.severed, dpos, shown_yaw(di))
			p += dir * randf_range(0.4, 1.0) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
			crowd.add_debris(ev.severed, di, p)


## The detailed fighter takes the blow: sparks, blood, a flinch, a cut.
func _hit_model(ev: CombatEvent, def: FighterModel, dir: Vector3) -> void:
	var pos := def.part_position(ev.part) if ev.part != "" else def.part_position("upper_body")
	var metal := false
	for st in ev.armor_steps:
		if st.get("metal", false) and st.get("result", "") != "gap":
			metal = true
	var bleeding := ev.artery or ev.severed != "" or ev.organ_result in ["pierce", "cut", "destroy"]
	for layer in ev.layers:
		if layer.get("result", "") in ["cut", "through", "nick"]:
			bleeding = true
	if metal:
		effects.sparks(pos, -dir + Vector3.UP * 0.3)
	if bleeding:
		var amount := 0.7 + (0.6 if ev.artery else 0.0) + (0.6 if ev.severed != "" else 0.0)
		effects.blood_burst(pos, dir + Vector3.UP * 0.35, amount)
	def.flinch(_area(ev.part), 1.0 if bleeding else 0.6)
	_flash[def] = 0.12
	# What the blow leaves for good comes from the soldier's injury record.
	var rec := ev.defender.injuries
	for mk in rec.marks:
		if int(mk["event"]) == ev.id:
			def.add_mark(mk)
	if ev.lost != "":
		def.lose_small(ev.lost, slicer)
	if ev.severed != "":
		severs_detail += 1
		cuts.sever(def, ev.severed, rec, ev.id)
		if prof != null:
			prof.count(FrameProfiler.C_SEVERS, 1)
	def.set_hurt(BodyFunctions.combat_caps(ev.defender.body))


func _area(part_id: String) -> String:
	if part_id in ["head", "neck"]:
		return "head"
	if part_id.contains("arm") or part_id.contains("hand"):
		return "left_arm" if part_id.begins_with("left") else "right_arm"
	if part_id.contains("leg") or part_id.contains("foot"):
		return "leg"
	return "body"


func _land_status(ev: CombatEvent, t: float) -> void:
	var di: int = fb.index_of.get(ev.defender, -1)
	if di < 0:
		return
	var m: FighterModel = detail.get(di)
	var lying := "down_back" if di % 2 == 0 else "down_front"
	var p := shown_pos(di)
	match ev.status:
		"falls":
			crowd.sit(di, t)
			if m != null and not m.is_lying():
				m.set_stance("prone")
		"paralysed", "unconscious_pain", "unconscious_blood", "knocked_out", "dies":
			crowd.fall(di, t, 1.0 if di % 2 == 0 else -1.0)
			if m != null:
				m.set_stance(lying)
			if ev.status == "dies":
				crowd.add_blood(Vector3(p.x, 0, p.y), 1.25)
		"wakes":
			crowd.stand(di)
			var s: Soldier = fb.soldiers[di]
			if m != null:
				m.set_stance("prone" if s.prone else Poses.guard_for(m.weapon_id if _holds_weapon(m) else "", m.two_handed_weapon))
		"drops_weapon":
			crowd.hide_parts(di, 1 << CrowdMesh.WEAPON_BIT)
			if m != null:
				m.drop("weapon", slicer)
				if not m.is_lying() and m.stance != "prone":
					m.set_stance("guard_fists")
		"drops_shield":
			crowd.hide_parts(di, 1 << CrowdMesh.SHIELD_BIT)
			if m != null:
				m.drop("shield", slicer)
		"weapon_breaks":
			crowd.hide_parts(di, 1 << CrowdMesh.WEAPON_BIT)
			if m != null:
				var role: String = ev.gear_notes[0]["role"] if not ev.gear_notes.is_empty() else "edge"
				cuts.break_gear(m, "weapon", role, 0.35 + 0.1 * float(ev.tick % 4), ev.defender.injuries, ev.id)
				if not m.is_lying() and m.stance != "prone":
					m.set_stance("guard_fists")
		"shield_breaks":
			crowd.hide_parts(di, 1 << CrowdMesh.SHIELD_BIT)
			if m != null:
				var role: String = ev.gear_notes[0]["role"] if not ev.gear_notes.is_empty() else "board"
				if role == "board":
					cuts.break_gear(m, "shield", role, 0.5, ev.defender.injuries, ev.id)
				else:
					m.drop("shield", slicer)
		"armour_falls":
			if m != null:
				m.drop_armour(ev.detail, slicer)


func _holds_weapon(m: FighterModel) -> bool:
	for p in m.pieces:
		if p.tag == "weapon":
			return true
	return false


# ============================================================ detail near the camera

## Works out each soldier's level of detail from how tall he stands on the
## screen (LodRules), makes FighterModels for the new LOD0 soldiers (a few at
## a time, so no frame stutters) and moves the rest between the crowd's levels.
func _update_detail() -> void:
	var n := fb.count
	if levels.size() != n:
		levels.resize(n)
		levels.fill(2)
	var origin := cam.global_position
	var fwd := -cam.global_basis.z
	var right := cam.global_basis.x
	var up := cam.global_basis.y
	var tan_v := tan(deg_to_rad(cam.fov) * 0.5)
	var vsize := Vector2(view.size) if view.size.y > 0 else Vector2(16, 9)
	var tan_h := tan_v * vsize.x / maxf(vsize.y, 1.0)
	var k := LodRules.STANDING_HEIGHT * LodRules.SCREEN_HEIGHT / (2.0 * tan_v)
	var new_levels := PackedByteArray()
	new_levels.resize(n)
	var close: Array = []
	for i in n:
		var p := to_pos[i]
		var c := Vector3(p.x, 0.9, p.y) - origin
		var depth := c.dot(fwd)
		var px: float = 10000.0 if depth <= 0.05 else k * float(crowd.looks[i]["height"]) / depth
		var lv := LodRules.level_for(px, levels[i])
		if lv <= 1:
			# Off the screen, or the battle is over: no full models.
			var seen := depth > 0.0 and absf(c.dot(right)) < tan_h * depth + 1.5 and absf(c.dot(up)) < tan_v * depth + 2.0
			if not seen:
				lv = 2
			elif lv == 0 and finished:
				lv = 1
		if lv <= 1:
			close.append([i, lv, px, i == following])
		new_levels[i] = lv
	var got := LodRules.assign(close)
	var want0: Array = []
	for i in got:
		new_levels[i] = got[i]
		if got[i] == 0:
			want0.append(i)
	for i in detail.keys():
		if new_levels[i] != 0:
			_demote(i)
	var at1 := 0
	for i in got:
		if got[i] == 1:
			at1 += 1
	var added := 0
	for i in want0:
		if detail.has(i):
			continue
		if added < PROMOTE_EACH:
			_promote(i)
			added += 1
		elif at1 < LodRules.MAX_LOD1:
			new_levels[i] = 1          # waits a moment at LOD1
			at1 += 1
		else:
			new_levels[i] = 2
	levels = new_levels
	lod_counts = [0, 0, 0, 0]
	var in_crowd := new_levels.duplicate()
	for i in n:
		lod_counts[new_levels[i]] += 1
	for i in detail:
		in_crowd[i] = 0
	crowd.set_levels(in_crowd)


func _promote(i: int) -> void:
	var s: Soldier = fb.soldiers[i]
	var m := FighterModel.new()
	world.add_child(m)
	m.build(s, 0)
	# Everything that has already happened to him, from his injury record
	# (blows still on their way are acted out live when they land).
	var later := _not_landed(s)
	m.apply_record(s.injuries, later)
	var keep := {}
	for id in s.injuries.small:
		if later.has(int(s.injuries.small[id]["event"])):
			keep[id] = true
	m.remove_lost_small(s.body, keep)
	var bits: int = crowd.lost[i]
	for p in m.pieces.duplicate():
		var gone := false
		if p.tag == "weapon":
			gone = (bits >> CrowdMesh.WEAPON_BIT) & 1 == 1
		elif p.tag == "shield":
			gone = (bits >> CrowdMesh.SHIELD_BIT) & 1 == 1
		if gone:
			p.unlink_all()
			m.remove_piece(p)
			p.queue_free()
	m.after_settle()
	m.set_hurt(BodyFunctions.combat_caps(s.body))
	if crowd.is_lying(i, clock):
		m.set_stance("down_back" if i % 2 == 0 else "down_front")
		m._snap_to_pose()
	elif crowd.is_sitting(i, clock):
		m.set_stance("prone")
		m._snap_to_pose()
	elif not _holds_weapon(m):
		m.set_stance("guard_fists")
		m._snap_to_pose()
	var p2 := shown_pos(i)
	m.position = Vector3(p2.x, 0, p2.y)
	m.rotation.y = shown_yaw(i)
	slicer.add_holder(m)
	detail[i] = m
	crowd.set_detail(i, true)
	fb.set_focus(i, true)


## Ids of the events about soldier s whose blow has not landed in the
## picture yet (the simulation runs a step ahead).
func _not_landed(s: Soldier) -> Dictionary:
	var out := {}
	for list in [pending, impacts]:
		for item in list:
			var ev: CombatEvent = item[1]
			if ev.defender == s:
				out[ev.id] = true
	for item in fb.events:
		var ev: CombatEvent = item[1] if item is Array else item
		if ev.defender == s:
			out[ev.id] = true
	return out


func _demote(i: int) -> void:
	var m: FighterModel = detail.get(i)
	if m != null:
		slicer.holders.erase(m)
		_flash.erase(m)
		m.queue_free()
	detail.erase(i)
	if crowd != null:
		crowd.set_detail(i, false)
	if fb != null:
		fb.set_focus(i, false)


func _update_models(dt: float) -> void:
	for i in detail:
		var m: FighterModel = detail[i]
		if not m.is_lying() and m.stance != "prone":
			var p := shown_pos(i)
			m.position = Vector3(p.x, 0, p.y)
			m.rotation.y = shown_yaw(i)
			m.walk_speed = seg_speed[i] if not finished else 0.0
		else:
			m.walk_speed = 0.0
		m.update(clock, dt)
		var fl: float = _flash.get(m, 0.0)
		if fl > 0.0:
			_flash[m] = fl - dt
		m.body_material.set_shader_parameter("flash", clampf(fl / 0.12, 0.0, 1.0) * 0.55)


# ============================================================ camera helpers

func _update_auto(delta: float) -> void:
	if not _auto:
		return
	_auto_timer -= delta
	if _auto_timer <= 0.0:
		_auto_timer = 7.0
		var goal = hotspot
		if goal == null:
			goal = _busiest_point()
		if goal != null:
			cam.auto_goal = goal
		cam.distance = 13.0
		cam.pitch = -22.0
	cam.yaw += 5.0 * delta


## Where the fighting is thickest right now: the middle of the busiest 6 m square.
func _busiest_point():
	var cells := {}
	for i in fb.count:
		if fb.target[i] >= 0 and fb.soldiers[i].is_active():
			var p := to_pos[i]
			var key := Vector2i(floori(p.x / 6.0), floori(p.y / 6.0))
			var e = cells.get(key)
			if e == null:
				cells[key] = [1, p]
			else:
				e[0] += 1
				e[1] += p
	var best = null
	var best_n := 0
	for key in cells:
		var e: Array = cells[key]
		if e[0] > best_n:
			best_n = e[0]
			best = e[1] / e[0]
	if best == null:
		return null
	return Vector3(best.x, 0, best.y)


func _on_camera_moved() -> void:
	following = -1
	_auto = false
	_update_auto_button()


func toggle_auto() -> void:
	_auto = not _auto
	following = -1
	cam.follow = Callable()
	cam.auto_goal = null
	_auto_timer = 0.0
	_update_auto_button()


func _follow_at(screen_pos: Vector2) -> void:
	var gp = cam.ground_point(view.to_view(screen_pos))
	if gp == null:
		return
	var g := Vector2(gp.x, gp.z)
	var best := -1
	var best_d := 1.6 * 1.6
	for i in fb.count:
		var d := shown_pos(i).distance_squared_to(g)
		if d < best_d:
			best_d = d
			best = i
	following = best
	_auto = false
	_update_auto_button()
	if best >= 0:
		cam.auto_goal = null
		cam.follow = func():
			var p := shown_pos(following) if following >= 0 else Vector2.ZERO
			return Vector3(p.x, 0, p.y)
		if cam.distance > 16.0:
			cam.distance = 9.0
	else:
		cam.follow = Callable()


# ============================================================ profiling (stage 4)

## A cutting queue with the limits tuned on this PC (if the profiler saved some).
func _new_cut_queue() -> CutQueue:
	var q := CutQueue.new(slicer)
	var lim := FrameProfiler.saved_limits()
	q.rebuilds_per_frame = lim[0]
	q.budget_usec = lim[1]
	return q


## The 1500 v 1500 profile run (ProfileRun): about two and a half minutes,
## then the report.
## (Tests pass a smaller size and quick = true for shorter parts.)
func start_profile(size_index := ProfileRun.SIZE_INDEX, quick := false) -> void:
	choices = [[size_index, 0], [size_index, 1]]
	seed_value = ProfileRun.SEED
	if seed_box != null:
		seed_box.value = seed_value
	setup_panel.visible = false
	banner.visible = false
	profile_panel.visible = false
	start_battle()
	following = -1
	profile = ProfileRun.new(self)
	if quick:
		profile.quick()
	profile.start()
	prof = profile.prof


func _stop_profile() -> void:
	if last_profile != null and is_instance_valid(last_profile.prof):
		last_profile.prof.queue_free()
	last_profile = null
	if profile == null:
		return
	profile.stop()
	if is_instance_valid(profile.prof):
		profile.prof.queue_free()
	profile = null
	prof = null


func _show_profile() -> void:
	var run := profile
	run.stop()
	last_profile = run
	profile = null
	prof = null
	var paths: Array = run.saved_paths
	profile_label.text = run.report_text
	var where := ProjectSettings.globalize_path("user://profile")
	profile_use.text = "Use %d solids, %.2f ms on this PC" % [run.suggestion[0], run.suggestion[1] / 1000.0]
	profile_use.set_meta("limits", run.suggestion)
	profile_panel.get_meta("where").text = "Saved in %s\n(%s and %s)" % [where, str(paths[0]).get_file(), str(paths[1]).get_file()]
	profile_panel.visible = true


func _build_profile_panel() -> void:
	profile_panel = _panel()
	profile_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	profile_panel.offset_left = 30
	profile_panel.offset_top = 30
	profile_panel.offset_right = -30
	profile_panel.offset_bottom = -30
	profile_panel.visible = false
	add_child(profile_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	profile_panel.add_child(col)
	_label(col, "Profile of the 1500 v 1500 battle", GOLD, 18)
	profile_label = RichTextLabel.new()
	profile_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile_label.selection_enabled = true
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "monospace"])
	profile_label.add_theme_font_override("normal_font", mono)
	profile_label.add_theme_font_size_override("normal_font_size", 12)
	profile_label.add_theme_color_override("default_color", TEXT)
	col.add_child(profile_label)
	var where := Label.new()
	where.add_theme_color_override("font_color", DIM)
	where.add_theme_font_size_override("font_size", 12)
	col.add_child(where)
	profile_panel.set_meta("where", where)
	var row := HBoxContainer.new()
	col.add_child(row)
	profile_use = _button(row, "Use the suggested limits on this PC", func() -> void:
		var lim: Array = profile_use.get_meta("limits", [])
		if lim.size() >= 2:
			FrameProfiler.save_limits(lim[0], lim[1])
			cuts.rebuilds_per_frame = lim[0]
			cuts.budget_usec = lim[1]
			profile_use.text = "Saved: %d solids, %.2f ms" % [lim[0], lim[1] / 1000.0])
	_button(row, "Back to the spec's limits (2, 2 ms)", func() -> void:
		FrameProfiler.forget_limits()
		cuts.rebuilds_per_frame = CutQueue.REBUILDS_PER_FRAME
		cuts.budget_usec = CutQueue.BUDGET_USEC)
	_button(row, "Open the report folder", func() -> void:
		OS.shell_open(ProjectSettings.globalize_path("user://profile")))
	_button(row, "Close", func() -> void: profile_panel.visible = false)


# ============================================================ UI

func _build_ui() -> void:
	# Head count and clock along the top.
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-300, 10)
	top.custom_minimum_size = Vector2(600, 0)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 28)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	red_label = _label(top, "", RED, 20)
	clock_label = _label(top, "", GOLD, 20)
	blue_label = _label(top, "", BLUE, 20)
	info_label = Label.new()
	info_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	info_label.position = Vector2(-300, 40)
	info_label.custom_minimum_size = Vector2(600, 0)
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.add_theme_color_override("font_color", TEXT)
	info_label.add_theme_font_size_override("font_size", 13)
	info_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	info_label.add_theme_constant_override("shadow_offset_x", 1)
	info_label.add_theme_constant_override("shadow_offset_y", 1)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info_label)

	# The fight log of the soldiers near the camera.
	var logp := _panel()
	logp.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	logp.position = Vector2(10, -190)
	logp.custom_minimum_size = Vector2(560, 180)
	logp.size = Vector2(560, 180)
	add_child(logp)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 13)
	log_label.add_theme_color_override("default_color", TEXT)
	logp.add_child(log_label)

	# Who the camera follows.
	var fp := _panel()
	fp.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fp.position = Vector2(10, 10)
	fp.custom_minimum_size = Vector2(330, 0)
	add_child(fp)
	follow_label = RichTextLabel.new()
	follow_label.bbcode_enabled = true
	follow_label.fit_content = true
	follow_label.custom_minimum_size = Vector2(320, 0)
	follow_label.add_theme_font_size_override("normal_font_size", 13)
	follow_label.add_theme_color_override("default_color", TEXT)
	fp.add_child(follow_label)

	# Controls.
	var ctl := _panel()
	controls_panel = ctl
	ctl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ctl.position = Vector2(-440, -132)
	ctl.custom_minimum_size = Vector2(430, 0)
	add_child(ctl)
	var col := VBoxContainer.new()
	ctl.add_child(col)
	var row1 := HBoxContainer.new()
	col.add_child(row1)
	pause_button = _button(row1, "Pause", toggle_pause)
	for v in [0.5, 1.0, 2.0, 4.0]:
		var b := _button(row1, "x" + ("½" if v == 0.5 else str(int(v))), func() -> void:
			speed = v
			_update_speed_buttons())
		b.set_meta("speed", v)
		speed_buttons.append(b)
	_button(row1, "Pixels", func() -> void: view.cycle_pixels())
	var row2 := HBoxContainer.new()
	col.add_child(row2)
	auto_button = _button(row2, "Auto camera", toggle_auto)
	new_button = _button(row2, "New battle...", func() -> void: setup_panel.visible = not setup_panel.visible)
	replay_button = _button(row2, "Replay", start_battle)
	_button(row2, "Menu", _to_menu)
	var help := Label.new()
	help_label = help
	help.text = "WASD move  Q/E turn  right-drag look  wheel zoom  click a soldier to follow"
	help.add_theme_color_override("font_color", DIM)
	help.add_theme_font_size_override("font_size", 11)
	col.add_child(help)

	_build_setup()
	_build_banner()
	_build_profile_panel()


func _build_setup() -> void:
	setup_panel = _panel()
	setup_panel.set_anchors_preset(Control.PRESET_CENTER)
	setup_panel.position = Vector2(-230, -170)
	setup_panel.custom_minimum_size = Vector2(460, 0)
	setup_panel.visible = false
	add_child(setup_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	setup_panel.add_child(col)
	_label(col, "New battle", GOLD, 20)
	for side in 2:
		var row := HBoxContainer.new()
		col.add_child(row)
		var name_l := _label(row, Soldier.SIDE_NAMES[side], RED if side == 0 else BLUE, 15)
		name_l.custom_minimum_size = Vector2(48, 0)
		var so := OptionButton.new()
		so.focus_mode = Control.FOCUS_NONE
		for n in SIZES:
			so.add_item("%d soldiers" % n)
		so.select(choices[side][0])
		row.add_child(so)
		size_opts.append(so)
		var mo := OptionButton.new()
		mo.focus_mode = Control.FOCUS_NONE
		for m in MIXES:
			mo.add_item(_mix_label(m))
		mo.select(choices[side][1])
		row.add_child(mo)
		mix_opts.append(mo)
	var srow := HBoxContainer.new()
	col.add_child(srow)
	_label(srow, "Seed", DIM, 14)
	seed_box = SpinBox.new()
	seed_box.min_value = 0
	seed_box.max_value = 99999
	seed_box.value = seed_value
	srow.add_child(seed_box)
	_button(srow, "Random seed", func() -> void: seed_box.value = randi() % 100000)
	var note := Label.new()
	note.text = "The same seed and armies always give the same battle (if the camera\nwatches the same places). 300 a side runs on any PC; 1000 a side is a\nbig battle and needs a faster one."
	note.add_theme_color_override("font_color", DIM)
	note.add_theme_font_size_override("font_size", 12)
	col.add_child(note)
	var brow := HBoxContainer.new()
	col.add_child(brow)
	_button(brow, "Start battle", func() -> void:
		for side in 2:
			choices[side] = [size_opts[side].selected, mix_opts[side].selected]
		seed_value = int(seed_box.value)
		setup_panel.visible = false
		start_battle())
	_button(brow, "Close", func() -> void: setup_panel.visible = false)
	var pnote := Label.new()
	pnote.text = "Profile: a 1500 v 1500 battle on a fixed script (about 2.5 minutes)\nthat measures where each frame's time goes, then shows a report."
	pnote.add_theme_color_override("font_color", DIM)
	pnote.add_theme_font_size_override("font_size", 12)
	col.add_child(pnote)
	var prow := HBoxContainer.new()
	col.add_child(prow)
	_button(prow, "Profile 1500 v 1500", start_profile)


## "levy" -> "only levies", "spearman" -> "only spearmen", mixed armies as they are.
static func _mix_label(mix: String) -> String:
	if mix.begins_with("mixed"):
		return mix
	if mix.ends_with("man"):
		return "only " + mix.trim_suffix("man") + "men"
	if mix.ends_with("y"):
		return "only " + mix.trim_suffix("y") + "ies"
	return "only " + mix + "s"


func _build_banner() -> void:
	banner = _panel()
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-310, 70)
	banner.custom_minimum_size = Vector2(620, 0)
	banner.visible = false
	add_child(banner)
	var col := VBoxContainer.new()
	banner.add_child(col)
	banner_label = RichTextLabel.new()
	banner_label.bbcode_enabled = true
	banner_label.fit_content = true
	banner_label.custom_minimum_size = Vector2(600, 0)
	banner_label.add_theme_color_override("default_color", TEXT)
	col.add_child(banner_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	_button(row, "Watch again", start_battle)
	_button(row, "Next battle", func() -> void:
		seed_value = randi() % 100000
		seed_box.value = seed_value
		start_battle())
	_button(row, "Close", func() -> void: banner.visible = false)


func _update_hud() -> void:
	var c := fb.census()
	red_label.text = "%s %d" % [side_names[0], c[0][0]]
	blue_label.text = "%s %d" % [side_names[1], c[1][0]]
	var shown := minf(clock, fb.time)
	clock_label.text = "%d:%02d%s%s" % [int(shown) / 60, int(shown) % 60,
			"  x%s" % ("½" if speed == 0.5 else str(int(speed))), "  PAUSED" if paused else ""]
	info_label.text = "down: %d / %d    dead: %d / %d    limbs lost: %d    LOD0/1/2/3: %d / %d / %d / %d" % [
			c[0][1], c[1][1], c[0][2], c[1][2], fb.resolver.stats["severed"],
			lod_counts[0], lod_counts[1], lod_counts[2], lod_counts[3]]
	if profile != null:
		info_label.text += "\n" + profile.status_text()
	if following >= 0:
		var s: Soldier = fb.soldiers[following]
		var col := "#e0644a" if s.side == 0 else "#6f93e0"
		follow_label.text = "[color=%s]%s[/color], %s %s, %d kills\n[color=#8a8072]%s[/color]\n%s\n[color=#8a8072]Click the ground or press Esc to stop following.[/color]" % [
				col, s.name, s.side_name(), s.unit_name, s.kills, s.gear_text(), s.state_text()]
		follow_label.get_parent().visible = true
	else:
		follow_label.get_parent().visible = false


func _show_result() -> void:
	var c := fb.census()
	var text := "[center]"
	match fb.result:
		0:
			text += "[color=#e0644a][b]Red wins[/b][/color]"
		1:
			text += "[color=#6f93e0][b]Blue wins[/b][/color]"
		_:
			text += "[b]Nobody wins[/b]"
	text += " after %d:%02d.\n" % [int(fb.time) / 60, int(fb.time) % 60]
	for side in 2:
		text += "%s: %d standing, %d down, %d dead.\n" % [Soldier.SIDE_NAMES[side], c[side][0], c[side][1], c[side][2]]
	text += "[color=#8a8072]%d limbs cut off, %d heads. " % [fb.resolver.stats["severed"], fb.resolver.stats["decapitations"]]
	var best: Array = fb.soldiers.duplicate()
	best.sort_custom(func(a, b): return a.kills > b.kills)
	var names: Array[String] = []
	for k in mini(3, best.size()):
		var s: Soldier = best[k]
		if s.kills > 0:
			names.append("%s (%s %s, %d %s)" % [s.name, s.side_name(), s.unit_name, s.kills, "kill" if s.kills == 1 else "kills"])
	if not names.is_empty():
		text += "Most kills: " + ", ".join(names) + "."
	text += "[/color][/center]"
	banner_label.text = text
	banner.visible = true


func _log(line: String) -> void:
	log_label.append_text(line + "\n")
	_log_lines += 1
	if _log_lines > 120:
		# Keep the log short so it stays quick.
		var keep := log_label.get_parsed_text().split("\n")
		log_label.clear()
		_log_lines = 0
		for k in range(maxi(0, keep.size() - 40), keep.size()):
			if keep[k] != "":
				log_label.add_text(keep[k] + "\n")
				_log_lines += 1


func _update_speed_buttons() -> void:
	for b in speed_buttons:
		b.modulate = GOLD if is_equal_approx(float(b.get_meta("speed")), speed) else Color.WHITE


func _update_auto_button() -> void:
	if auto_button != null:
		auto_button.modulate = GOLD if _auto else Color.WHITE


func _label(parent: Control, text: String, colour: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.055, 0.045, 0.84)
	sb.border_color = Color(0.3, 0.22, 0.14, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func toggle_pause() -> void:
	paused = not paused
	pause_button.text = "Play" if paused else "Pause"


func _to_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _gui_input(event: InputEvent) -> void:
	if profile != null:
		return                       # the profile run moves the camera itself
	if cam.handle_input(event):
		accept_event()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_follow_at(mb.position)
			accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if profile != null:
		if k.keycode == KEY_ESCAPE:
			_stop_profile()          # stop the profile run (the battle goes on)
		return
	match k.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_R:
			start_battle()
		KEY_N:
			seed_value = randi() % 100000
			seed_box.value = seed_value
			start_battle()
		KEY_C:
			toggle_auto()
		KEY_P:
			view.cycle_pixels()
		KEY_ESCAPE:
			if following >= 0:
				following = -1
				cam.follow = Callable()
			else:
				_to_menu()
