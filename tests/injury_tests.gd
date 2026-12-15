extends SceneTree
## Checks for the target 3D character model, stage 2 (injuries and the
## cutting rules, Dominika's spec section 5):
##   - the injury record the combat rules write (marks, cut planes, small
##     parts, gear), with no dice of its own;
##   - the four trials of the spec: a deep wound without separation, a finger
##     lost at its joint, a forearm cut through inside its solid, a shield
##     board breaking with the hand left whole;
##   - the cutting rules (12 px, 64 triangles, 2 pieces, 2 rebuilds a frame,
##     a wait of 2 frames, slivers) and the ready-made variants;
##   - the debris rules (32 moving bodies, 3 shapes each, shared drawing);
##   - LOD0 -> LOD3 -> LOD0 keeps the loss, the cross-section, the gear state
##     and the limp, and nothing falls a second time;
##   - wounds on the crowd at LOD1.
##   godot --headless --path . --script res://tests/injury_tests.gd

var failures := 0
var checks := 0
var world: SliceWorld
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	await process_frame
	var t0 := Time.get_ticks_msec()
	world = SliceWorld.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 0.2, 200)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0, -0.1, 0)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	_look_from(2.2)
	FighterModel.warm_up()
	_test_record()
	_test_trial_wound()
	_test_trial_finger()
	await _test_trial_forearm()
	await _test_trial_shield()
	await _test_rules()
	await _test_queue_limits()
	await _test_rebuild()
	await _test_debris()
	_test_crowd()
	await _test_fight()
	print("Injury tests took %d ms, %d checks" % [Time.get_ticks_msec() - t0, checks])
	if checks < 60:
		failures += 1
		print("  FAIL  only %d checks ran (a script error stopped the rest)" % checks)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------ helpers

func _look_from(dist: float) -> void:
	cam.position = Vector3(0, 1.2, dist)
	cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)


func _soldier(weapon: String, shield: String, armor: Array, name := "Test", id := 1) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := UnitFactory.make("swordsman", 0, rng)
	s.name = name
	s.id = id
	s.weapon = {} if weapon == "" else {"id": weapon, "material": "iron"}
	s.shield = {} if shield == "" else {"id": shield}
	var list: Array = []
	for a in armor:
		list.append({"id": a, "material": "iron"})
	list.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.armor = list
	return s


func _model(s: Soldier, lod := 0) -> FighterModel:
	var m := FighterModel.new()
	root.add_child(m)
	m.build(s, lod)
	world.add_holder(m)
	return m


func _drop_model(m: FighterModel) -> void:
	world.holders.erase(m)
	m.free()


func _hit(def: Soldier, att: Soldier, part: String, tick: int, layers: Array, type := "edge") -> CombatEvent:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.ATTACK
	ev.tick = tick
	ev.attacker = att
	ev.defender = def
	ev.outcome = "hit"
	ev.part = part
	ev.detailed = true
	ev.body_type = type
	ev.attack = {"type": type}
	ev.layers = layers
	return ev


func _status(def: Soldier, status: String, tick: int, notes := [], detail := "") -> CombatEvent:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.STATUS
	ev.tick = tick
	ev.defender = def
	ev.status = status
	ev.gear_notes = notes
	ev.detail = detail
	return ev


const DEEP := [{"tissue": "skin", "label": "skin", "result": "through"},
		{"tissue": "fat", "label": "fat", "result": "through"},
		{"tissue": "muscle", "label": "muscle", "result": "cut"}]


func _count(m: FighterModel, test: Callable) -> int:
	var n := 0
	for p in m.pieces:
		if test.call(p):
			n += 1
	return n


func _has_tag(m: FighterModel, tag: String) -> bool:
	return _count(m, func(p: SlicePiece) -> bool: return p.tag == tag) > 0


## Cut-face corners of a part's pieces on the model (joint space), sorted.
func _cap_points(m: FighterModel, part: String) -> Array:
	var out: Array = []
	for p in m.pieces:
		if p.part_id == part and p.tag == "body" and p.sub_id == "":
			for f in p.data.faces:
				if f.cap:
					for q in f.p:
						out.append(q)
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.x < b.x or (a.x == b.x and (a.y < b.y or (a.y == b.y and a.z < b.z))))
	return out


func _same_points(a: Array, b: Array, eps := 2e-4) -> bool:
	if a.size() != b.size() or a.is_empty():
		return false
	for q in a:
		var found := false
		for r in b:
			if (q as Vector3).distance_to(r) < eps:
				found = true
				break
		if not found:
			return false
	return true


func _chunk_with(test: Callable) -> Chunk:
	for c in world.chunks:
		if not is_instance_valid(c):
			continue
		for p in c.pieces:
			if test.call(p):
				return c
	return null


func _clear_world() -> void:
	world.clear_chunks()
	for h in world.holders.duplicate():
		if h is FighterModel and is_instance_valid(h):
			world.holders.erase(h)
			h.free()


# ------------------------------------------------------------ the record

func _test_record() -> void:
	print("The injury record (written by the rules, no dice)")
	var def := _soldier("sword", "", [], "Rec", 21)
	var att := _soldier("sword", "", [], "Att", 22)
	var ev := _hit(def, att, "right_upper_leg", 14, DEEP)
	def.injuries.note_attack(ev, att, def)
	var marks := def.injuries.marks_on("right_upper_leg")
	check(marks.size() == 1 and marks[0]["kind"] == "gash", "a deep cut leaves a gash mark on the thigh %s" % [marks])
	check(def.injuries.parts.is_empty(), "nothing came off")
	var again := InjuryRecord.new()
	var ev2 := _hit(def, att, "right_upper_leg", 14, DEEP)
	again.note_attack(ev2, att, def)
	check(again.marks[0]["t"] == marks[0]["t"] and again.marks[0]["around"] == marks[0]["around"],
			"the same blow puts the mark in the same spot (worked out from tick and ids)")
	check(ev2.id != ev.id, "every event has its own id (%d, %d)" % [ev.id, ev2.id])
	var cut := _hit(def, att, "left_lower_arm", 20, DEEP)
	cut.severed = "left_lower_arm"
	cut.cut = {"angle_deg": 15.0, "position": 0.45}
	def.injuries.note_attack(cut, att, def)
	var e: Dictionary = def.injuries.parts.get("left_lower_arm", {})
	check(e.get("state", "") == "cut" and e.has("turn") and cut.cut.has("turn_deg"),
			"a severed forearm is recorded with its plane (angle, position, turn)")
	check(def.injuries.marks_on("left_lower_arm").is_empty(), "a severed part gets no wound mark")
	var pl := InjuryRecord.plane_of(Vector3.ZERO, Vector3(0, -0.25, 0), e)
	var p_on := Vector3(0, -0.25 * 0.45, 0)
	check(absf(pl.distance_to(p_on)) < 1e-5, "the plane goes through the point the dice chose")
	check(absf(rad_to_deg(pl.normal.angle_to(Vector3.DOWN)) - 15.0) < 0.01 \
			or absf(rad_to_deg(pl.normal.angle_to(Vector3.UP)) - 15.0) < 0.01, "...tilted by the angle the dice chose")
	var lost := _hit(def, att, "right_hand", 22, DEEP)
	lost.lost = "right_finger_index"
	def.injuries.note_attack(lost, att, def)
	check(def.injuries.small.has("right_finger_index"), "a lost finger is recorded")
	def.injuries.note_status(_status(def, "shield_breaks", 24, [{"role": "board"}]))
	def.injuries.note_status(_status(def, "armour_falls", 25, [], "helm"))
	check(def.injuries.gear.get("shield", {}).get("state", "") == "broken"
			and def.injuries.gear.get("helm", {}).get("state", "") == "fell", "gear: shield broken, helm fallen off")
	var scratch := _soldier("sword", "", ["breastplate"], "Plate", 23)
	var dev := _hit(scratch, att, "upper_body", 30, [])
	dev.armor_steps = [{"name": "iron breastplate", "metal": true, "result": "deflected"}]
	scratch.injuries.note_attack(dev, att, scratch)
	check(scratch.injuries.marks_on("upper_body", "breastplate").size() == 1, "a blow the breastplate turned scratches it")
	var many := InjuryRecord.new()
	for k in 30:
		many.note_attack(_hit(def, att, "upper_body", 40 + k, DEEP), att, def)
	check(many.marks.size() == InjuryRecord.MAX_MARKS, "at most %d marks are kept" % InjuryRecord.MAX_MARKS)


# ------------------------------------------------------------ trial 1

func _test_trial_wound() -> void:
	print("Trial 1: a deep wound without separation")
	var s := _soldier("sword", "", ["leather_bracers"], "Wound", 31)
	var att := _soldier("sword", "", [], "Att", 32)
	var m := _model(s)
	var count := m.pieces.size()
	var ev := _hit(s, att, "right_upper_leg", 9, DEEP)
	s.injuries.note_attack(ev, att, s)
	var mk := m.add_mark(s.injuries.marks[0])
	check(mk != null and m.mark_count() == 1, "the wound shows as a mark on the thigh")
	check(mk != null and (mk.get_parent() as SlicePiece).part_id == "right_upper_leg",
			"the mark sits on the thigh's own solid (it moves with it)")
	check(m.pieces.size() == count, "nothing came off (%d pieces)" % m.pieces.size())
	# The mark lies on the surface, facing out.
	if mk != null:
		var piece := mk.get_parent() as SlicePiece
		var outside := false
		for f in piece.data.faces:
			if absf(f.n.dot(mk.position - f.p[0]) - FighterModel.MARK_LIFT) < 1e-4:
				outside = true
		check(outside, "the mark floats %.1f mm over a face of the solid" % (FighterModel.MARK_LIFT * 1000))
	# The leg works worse: he spares it.
	s.body.injure("right_thigh", "muscle", 0.1, "cut", -1)
	s.body.injure("right_thigh", "bone", 0.3, "fracture", -1)
	var caps := BodyFunctions.combat_caps(s.body)
	m.set_hurt(caps)
	var healthy := _model(_soldier("sword", "", ["leather_bracers"], "Wound", 31))
	for k in 30:
		m.update(k * 0.05, 0.05)
		healthy.update(k * 0.05, 0.05)
	var knee: Quaternion = m.joints["knee_r"].quaternion
	var knee0: Quaternion = healthy.joints["knee_r"].quaternion
	check(float(m.hurt["leg_r"]) > 0.3 and knee.angle_to(knee0) > deg_to_rad(5.0),
			"a hurt thigh (support %.2f) makes him limp: knee bent %.0f degrees more" % [
			float(caps["support:right"]), rad_to_deg(knee.angle_to(knee0))])
	m.set_hurt(BodyFunctions.combat_caps(_soldier("sword", "", [], "Fine", 33).body))
	check(float(m.hurt["leg_r"]) == 0.0 and float(m.hurt["arm_r"]) == 0.0, "a whole body: no limp, no hanging arm")
	m.set_hurt({"arm_move:left": 0.1})
	check(float(m.hurt["arm_l"]) == 1.0, "an arm that can't move hangs")
	_drop_model(m)
	_drop_model(healthy)


# ------------------------------------------------------------ trial 2

func _test_trial_finger() -> void:
	print("Trial 2: a finger lost at its joint")
	var s := _soldier("sword", "", [], "Finger", 41)
	var att := _soldier("sword", "", [], "Att", 42)
	var m := _model(s)
	var before := m.mark_count()
	var ev := _hit(s, att, "right_hand", 12, DEEP)
	ev.lost = "right_finger_index"
	s.injuries.note_attack(ev, att, s)
	var grip0 := float(BodyFunctions.combat_caps(s.body)["grip_power:right"])
	s.body.lose_part("right_finger_index", -1, "tissue", "cut off")
	var grip1 := float(BodyFunctions.combat_caps(s.body)["grip_power:right"])
	check(m.lose_small("right_finger_index", null), "the finger's own solid comes off")
	var left := _count(m, func(p: SlicePiece) -> bool: return p.sub_id == "right_finger_index")
	check(left == 0, "no index finger left on the right hand")
	var stump: MeshInstance3D = null
	for p in m.pieces:
		if p.part_id == "right_hand" and p.sub_id == "":
			for c in p.get_children():
				if c.has_meta("mark") and c.get_meta("mark") == "stump":
					stump = c
	check(stump != null and m.mark_count() == before + 1, "the hand shows a ready-made stump where it was")
	check(grip1 < grip0, "his grip is weaker (%.2f -> %.2f)" % [grip0, grip1])
	check(not m.lose_small("right_finger_index", null), "it comes off only once")
	var eye := m.lose_small("left_eye", null)
	var socket := false
	for p in m.pieces:
		for c in p.get_children():
			if c.has_meta("mark") and c.get_meta("mark") == "socket":
				socket = true
	check(eye and socket, "a lost eye leaves an empty socket")
	_drop_model(m)


# ------------------------------------------------------------ trial 3

func _test_trial_forearm() -> void:
	print("Trial 3: a forearm cut through inside its solid (LOD0)")
	_clear_world()
	_look_from(2.2)
	var s := _soldier("sword", "", ["vambraces", "gauntlets"], "Forearm", 51)
	var att := _soldier("sword", "", [], "Att", 52)
	var m := _model(s)
	var ev := _hit(s, att, "right_lower_arm", 18, DEEP)
	ev.severed = "right_lower_arm"
	ev.cut = {"angle_deg": 18.0, "position": 0.5}
	s.injuries.note_attack(ev, att, s)
	var plan := m.plan_cut("right_lower_arm", s.injuries.parts["right_lower_arm"])
	check(not plan.has("why") and (plan["pieces"] as Array).size() == 2,
			"the plan cuts two solids: the forearm and the vambrace on it")
	var q := CutQueue.new(world)
	q.cam = cam
	check(q.check(m, plan) == "", "all the rules allow a live cut (%s)" % q.check(m, plan))
	q.sever(m, "right_lower_arm", s.injuries, ev.id)
	q.process()
	await physics_frame
	check(int(q.stats["sever_cut"]) == 1, "it was cut live (%s)" % [q.stats])
	check(not m.has_part("right_hand"), "the hand is no longer on the body")
	check(not _has_tag(m, "weapon"), "...and neither is the sword it held")
	check(m.has_part("right_lower_arm"), "the near half of the forearm stays, tied to the upper arm")
	var far := _chunk_with(func(p: SlicePiece) -> bool: return p.part_id == "right_hand")
	var with_gear := far != null and far.pieces.any(func(p: SlicePiece) -> bool: return p.tag == "weapon") \
			and far.pieces.any(func(p: SlicePiece) -> bool: return p.gear_id == "gauntlets")
	check(with_gear, "the falling half takes the hand, its gauntlet and the sword along")
	var vam_on := _count(m, func(p: SlicePiece) -> bool: return p.gear_id == "vambraces" and p.part_id == "right_lower_arm")
	check(vam_on == 1 and far != null and far.pieces.any(func(p: SlicePiece) -> bool: return p.gear_id == "vambraces"),
			"the vambrace was cut too: one half stays, one falls")
	var pl := m.part_plane("right_lower_arm", s.injuries.parts["right_lower_arm"])
	var caps := _cap_points(m, "right_lower_arm")
	var on_plane := not caps.is_empty()
	for p in caps:
		if absf(pl.distance_to(p)) > 2e-4:
			on_plane = false
	check(on_plane, "the stump's cut face lies on the recorded plane (%d corners)" % caps.size())
	check(s.injuries.shown.has(ev.id), "the record knows this event was acted out")
	var chunks := world.chunks.size()
	q.sever(m, "right_lower_arm", s.injuries, ev.id)
	q.process()
	check(q.jobs.is_empty() and world.chunks.size() == chunks, "the same event never cuts twice")
	m.set_meta("caps_live", caps)
	_drop_model(m)


# ------------------------------------------------------------ trial 4

func _test_trial_shield() -> void:
	print("Trial 4: a shield board breaks, the hand stays whole")
	_clear_world()
	var s := _soldier("sword", "round_shield", [], "Shield", 61)
	var m := _model(s)
	var hand_pieces := _count(m, func(p: SlicePiece) -> bool: return p.part_id == "left_hand")
	var ev := _status(s, "shield_breaks", 30, [{"role": "board"}])
	s.injuries.note_status(ev)
	var q := CutQueue.new(world)
	q.cam = cam
	q.break_gear(m, "shield", "board", 0.5, s.injuries, ev.id)
	q.process()
	await physics_frame
	check(int(q.stats["gear_cut"]) == 1, "the board was cut through live (%s)" % [q.stats["why"]])
	check(not _has_tag(m, "shield"), "what is left of the shield falls from the arm")
	var halves := 0
	for c in world.chunks:
		for p in c.pieces:
			if p.tag == "shield" and p.data.kind == "wood" and p.data.cap_faces().size() > 0:
				halves += 1
	check(halves >= 2, "two board halves with cut faces lie on the ground (%d)" % halves)
	check(m.has_part("left_hand") and _count(m, func(p: SlicePiece) -> bool: return p.part_id == "left_hand") == hand_pieces,
			"the left hand is whole (%d pieces)" % hand_pieces)
	check(m.has_part("left_lower_arm"), "...and so is the forearm")
	_drop_model(m)


# ------------------------------------------------------------ the rules

func _test_rules() -> void:
	print("The cutting rules and the ready-made variants")
	_clear_world()
	var att := _soldier("sword", "", [], "Att", 72)
	# Too small on the screen: the forearm comes off at the elbow instead.
	_look_from(300.0)
	var s := _soldier("sword", "", ["vambraces"], "Far", 71)
	var m := _model(s)
	var ev := _hit(s, att, "right_lower_arm", 18, DEEP)
	ev.severed = "right_lower_arm"
	ev.cut = {"angle_deg": 10.0, "position": 0.5}
	s.injuries.note_attack(ev, att, s)
	var q := CutQueue.new(world)
	q.cam = cam
	var px := q.screen_px(m._attached("right_lower_arm"))
	var marks := m.mark_count()
	q.sever(m, "right_lower_arm", s.injuries, ev.id)
	q.process()
	await physics_frame
	check(px < CutQueue.MIN_PX and int(q.stats["sever_variant"]) == 1 and q.stats["why"].has("too small on screen"),
			"a forearm %.1f px tall is not cut live" % px)
	check(not m.has_part("right_lower_arm") and m.has_part("right_upper_arm"), "it comes off whole, at the elbow")
	check(m.mark_count() >= marks + 1, "the upper arm shows a ready-made stump")
	check(s.injuries.parts["right_lower_arm"]["state"] == "joint",
			"the record now says 'at the joint', so a model made later shows the same")
	var c := _chunk_with(func(p: SlicePiece) -> bool: return p.part_id == "right_lower_arm")
	check(c != null and c.pieces.any(func(p: SlicePiece) -> bool: return p.part_id == "right_hand"),
			"the whole forearm and hand fall together")
	_drop_model(m)
	_look_from(2.2)
	# The other checks, on made-up plans.
	var m2 := _model(_soldier("sword", "", [], "Rules", 73))
	var plan := m2.plan_cut("right_upper_arm", {"angle_deg": 0.0, "position": 0.5})
	check(q.check(m2, plan) == "", "a plain upper arm cut is allowed")
	var big := SlicePiece.new()
	big.set_data(ShapeKit.prism(ShapeKit.ngon(40, 0.05, 0.05), 0.0, 0.3, Vector2.ONE, "cap_limb", "cap_limb", "cap_limb"))
	root.add_child(big)
	var p3: Dictionary = plan.duplicate()
	p3["pieces"] = [big]
	check(FighterModel._tris(big) > 64 and q.check(m2, p3) == "too many triangles",
			"a solid of %d triangles is not cut live" % FighterModel._tris(big))
	var p4: Dictionary = plan.duplicate()
	p4["pieces"] = [plan["pieces"][0], plan["pieces"][0], plan["pieces"][0]]
	check(q.check(m2, p4) == "too many pieces", "at most two solids per event")
	var p5: Dictionary = plan.duplicate()
	p5["share"] = 0.02
	check(q.check(m2, p5) == "too small", "a sliver is not cut off")
	var sliver := m2.plan_cut("right_upper_arm", {"angle_deg": 0.0, "position": 0.0})
	check(float(sliver["share"]) < float(plan["share"]), "a cut near the end leaves a thinner piece (%.2f < %.2f)" % [
			float(sliver["share"]), float(plan["share"])])
	check(m2.plan_cut("right_upper_arm", {"angle_deg": 0.0, "position": 0.5}).get("why", "") == "",
			"a plane through the middle goes through the solid")
	big.free()
	var m1 := _model(_soldier("sword", "", [], "Mid", 74), 1)
	var plan1 := m1.plan_cut("right_upper_arm", {"angle_deg": 0.0, "position": 0.5})
	check(q.check(m1, plan1) == "not LOD0", "only close-up (LOD0) models are cut live")
	_drop_model(m1)
	# Gear: an axe head tears off its haft (a link lets go, no cut).
	var axe := _model(_soldier("battle_axe", "", [], "Axe", 75))
	check(axe.plan_gear_cut("weapon", "head", 0.5).get("why", "") == "link", "an axe head comes off by its link")
	var q2 := CutQueue.new(world)
	q2.cam = cam
	q2.break_gear(axe, "weapon", "head", 0.5, null, 991)
	q2.process()
	await physics_frame
	check(not _has_tag(axe, "weapon") and int(q2.stats["gear_variant"]) == 1, "...and the axe falls from the hand")
	_drop_model(axe)
	_drop_model(m2)


func _test_queue_limits() -> void:
	print("At most 2 solids rebuilt a frame; a job left waiting over 2 frames uses the variant")
	_clear_world()
	_look_from(3.0)
	var att := _soldier("sword", "", [], "Att", 82)
	var q := CutQueue.new(world)
	q.cam = cam
	var models: Array = []
	for k in 5:
		var s := _soldier("sword", "", ["vambraces"], "Queue%d" % k, 90 + k)
		var m := _model(s)
		m.position = Vector3((k - 2) * 0.9, 0, 0)
		var ev := _hit(s, att, "left_lower_arm", 18 + k, DEEP)
		ev.severed = "left_lower_arm"
		ev.cut = {"angle_deg": 5.0, "position": 0.5}
		s.injuries.note_attack(ev, att, s)
		q.sever(m, "left_lower_arm", s.injuries, ev.id)
		models.append(m)
	var per_frame: Array = []
	for f in 4:
		var n0 := (q.stats["usec"] as Array).size()
		var cut0 := int(q.stats["sever_cut"])
		q.process()
		per_frame.append(int(q.stats["sever_cut"]) - cut0)
		await process_frame
	check(per_frame.max() == 1, "one forearm (2 solids: arm + vambrace) a frame %s" % [per_frame])
	check(int(q.stats["sever_cut"]) == 3 and int(q.stats["sever_variant"]) == 2 and q.stats["why"].get("no room", 0) == 2,
			"3 cut live, 2 waited too long and came off at the elbow (%s)" % [q.stats["why"]])
	var all_off := true
	for m in models:
		if (m as FighterModel).has_part("left_hand"):
			all_off = false
	check(all_off, "every one of the 5 lost the hand either way")
	check(int(q.stats["worst_frame_usec"]) < 20000, "the worst frame spent %.2f ms cutting" % (int(q.stats["worst_frame_usec"]) / 1000.0))
	for m in models:
		_drop_model(m)


# ------------------------------------------------------------ LOD0 -> LOD3 -> LOD0

func _test_rebuild() -> void:
	print("LOD0 -> LOD3 -> LOD0 keeps what happened, and nothing falls twice")
	_clear_world()
	_look_from(2.2)
	var s := _soldier("sword", "round_shield", ["vambraces", "gauntlets"], "Forearm", 51)
	var att := _soldier("sword", "", [], "Att", 52)
	var ev := _hit(s, att, "right_lower_arm", 18, DEEP)
	ev.severed = "right_lower_arm"
	ev.cut = {"angle_deg": 18.0, "position": 0.5}
	s.injuries.note_attack(ev, att, s)
	var fin := _hit(s, att, "left_hand", 19, DEEP)
	fin.lost = "left_finger_ring"
	s.injuries.note_attack(fin, att, s)
	s.injuries.note_attack(_hit(s, att, "left_upper_leg", 20, DEEP), att, s)
	s.injuries.note_status(_status(s, "drops_shield", 21))
	s.body.lose_part("right_forearm", -1)
	s.body.lose_part("left_finger_ring", -1, "tissue")
	s.body.injure("left_thigh", "muscle", 0.1, "cut", -1)
	s.body.injure("left_thigh", "bone", 0.3, "fracture", -1)
	# Live: the forearm is cut while he is close.
	var live := _model(s)
	var q := CutQueue.new(world)
	q.cam = cam
	q.sever(live, "right_lower_arm", s.injuries, ev.id)
	q.process()
	await physics_frame
	var live_caps := _cap_points(live, "right_lower_arm")
	_drop_model(live)
	var detached := world.detached
	var chunks := world.chunks.size()
	# Far away (LOD3), then close again (a new LOD0 model from the record).
	var far := _model(s, 3)
	far.apply_record(s.injuries)
	check(far.lod == 3, "a LOD3 model can be made from the same record")
	_drop_model(far)
	var near := _model(s)
	near.apply_record(s.injuries)
	near.set_hurt(BodyFunctions.combat_caps(s.body))
	await physics_frame
	check(world.detached == detached and world.chunks.size() == chunks, "zooming in again drops nothing (no second debris)")
	check(not near.has_part("right_hand") and near.has_part("right_lower_arm"), "the forearm is still cut, the near half there")
	check(not _has_tag(near, "weapon"), "the sword went with the hand and is not back")
	check(_same_points(_cap_points(near, "right_lower_arm"), live_caps),
			"the stump shows the same cross-section as the live cut (%d corners)" % live_caps.size())
	check(_count(near, func(p: SlicePiece) -> bool: return p.sub_id == "left_finger_ring") == 0, "the ring finger is still gone")
	check(not _has_tag(near, "shield"), "the dropped shield is not back on his arm")
	check(near.mark_count() >= 2, "the thigh wound and the finger stump are back (%d marks)" % near.mark_count())
	check(float(near.hurt["leg_l"]) > 0.3, "he still limps on the hurt left leg (%.2f)" % float(near.hurt["leg_l"]))
	var again := _model(s)
	again.apply_record(s.injuries)
	check(again.pieces.size() == near.pieces.size() and again.mark_count() == near.mark_count(),
			"every rebuild is the same (%d pieces, %d marks)" % [again.pieces.size(), again.mark_count()])
	# A blow still on its way is left for the scene to act out live.
	var later := _model(s)
	later.apply_record(s.injuries, {ev.id: true})
	check(later.has_part("right_hand"), "an event not shown yet is skipped (it will be cut live when it lands)")
	_drop_model(near)
	_drop_model(again)
	_drop_model(later)


# ------------------------------------------------------------ debris

func _test_debris() -> void:
	print("Debris: 32 moving bodies, 3 collision shapes each, then shared drawing")
	_clear_world()
	world.max_active = 32
	world.max_shapes = 3
	world.bake_asleep = true
	var att := _soldier("sword", "", [], "Att", 99)
	var models: Array = []
	for k in 40:
		var s := _soldier("sword", "", ["vambraces", "gauntlets"], "Debris%d" % k, 200 + k)
		var m := _model(s)
		m.position = Vector3((k % 8) * 1.2 - 4.0, 0, -float(k / 8) * 1.2)
		await process_frame
		var ev := _hit(s, att, "right_lower_arm", 18, DEEP)
		ev.severed = "right_lower_arm"
		ev.cut = {"angle_deg": 12.0, "position": 0.5}
		s.injuries.note_attack(ev, att, s)
		m.sever("right_lower_arm", s.injuries.parts["right_lower_arm"], Vector3.FORWARD, world)
		models.append(m)
	var shapes_ok := true
	for c in world.chunks:
		if is_instance_valid(c) and c.shape_count() > 3:
			shapes_ok = false
	check(shapes_ok, "no debris body has more than 3 collision shapes")
	world.limit_active()
	await process_frame
	var active := 0
	for c in world.chunks:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			active += 1
	check(active <= 32 and world.baked_chunks >= 8, "%d moving, %d went to shared drawing" % [active, world.baked_chunks])
	check(world.baked_triangles() > 0, "the shared drawing has %d triangles" % world.baked_triangles())
	var nodes := 0
	for n in world.get_children():
		if n.name.begins_with("SharedDebris"):
			nodes += 1
	check(nodes >= 1 and nodes <= 4, "...in %d shared meshes (draw calls)" % nodes)
	# Let them come to rest: everything resting goes to shared drawing.
	for k in 400:
		await physics_frame
		if world.chunks.is_empty():
			break
	check(world.chunks.size() < active, "resting debris goes to shared drawing (%d still moving)" % world.chunks.size())
	for m in models:
		_drop_model(m)
	world.max_active = 0
	world.max_shapes = 0
	world.bake_asleep = false
	world.clear_chunks()


# ------------------------------------------------------------ the crowd

func _test_crowd() -> void:
	print("The crowd: a wounded part shows blood at LOD1")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var red: Array[Soldier] = UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 6, 0, rng)
	var blue: Array[Soldier] = UnitFactory.make_army(UnitTypes.ARMY_MIXES[0], 6, 1, rng)
	var fb := FieldBattle.new(red, blue, 11)
	var crowd := CrowdRenderer.new()
	root.add_child(crowd)
	crowd.setup(fb)
	var bit := 1 << CrowdMesh.part_bit("right_upper_leg")
	crowd.add_wound(2, bit)
	var b := crowd._base(2)
	check(int(crowd.pose[b + 14]) == 2 * bit, "his wound bits go to the crowd's pose data")
	crowd.set_detail(2, true)
	check(int(crowd.pose[b + 14]) == 1 + 2 * bit, "drawn in detail: the flag is added, the wound kept")
	crowd.set_detail(2, false)
	check(int(crowd.pose[b + 14]) == 2 * bit, "back in the crowd: still wounded")
	var lod1 := false
	for mmi in crowd.layers:
		var mat := mmi.material_override as ShaderMaterial
		if mat.get_shader_parameter("wound_marks") == true:
			lod1 = true
	check(lod1, "LOD1 bodies use a material that shows wounds")
	crowd.free()


# ------------------------------------------------------------ a real fight

func _test_fight() -> void:
	print("A real fight writes the record the same way every time")
	var a := _fight(12)
	var b := _fight(12)
	check(a == b and a.length() > 20, "the same seed gives the same record")
	if a != b:
		print("    ", a, "\n    ", b)
	await process_frame


func _fight(seed_value: int) -> String:
	UnitFactory._next_id = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 17
	var red := UnitFactory.make("axeman", 0, rng)
	var blue := UnitFactory.make("swordsman", 1, rng)
	var army_a: Array[Soldier] = [red]
	var army_b: Array[Soldier] = [blue]
	var battle := Battle.new(army_a, army_b, seed_value)
	battle.focus_mode = "all"
	while battle.step():
		pass
	var out := ""
	for s in [red, blue]:
		var r: InjuryRecord = s.injuries
		var marks: Array = []
		for mk in r.marks:
			marks.append([mk["area"], mk["kind"], snappedf(mk["t"], 0.001), snappedf(mk["around"], 0.01), mk["tick"]])
		var parts: Array = []
		for k in r.parts:
			parts.append([k, r.parts[k]["state"], snappedf(r.parts[k]["turn"], 0.01), r.parts[k]["tick"]])
		out += str(marks) + str(parts) + str(r.small.keys()) + str(r.gear.keys())
	battle.release()
	return out
