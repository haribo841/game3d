extends SceneTree
## Screenshots of stage 2 of the target character model: injuries and the
## cutting rules (needs a display, e.g. xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##       --resolution 1280x720 --script res://tests/shot_injuries.gd -- <folder>
## Writes injury_trials.png (the four trials of the spec in one picture) and
## each trial big (injury_1_wound.png ... injury_4_shield.png), injury_armour.png,
## injury_pose.png, injury_rebuild.png, injury_battle.png, injury_crowd.png
## and wounds_atlas.png.

var out := "/tmp/shots_injuries"
var stage: Node3D
var cam: Camera3D
var world: SliceWorld


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func physics(n: int) -> void:
	for i in n:
		await physics_frame


func grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func shot(name: String) -> Image:
	var img := await grab()
	img.save_png(out + "/" + name + ".png")
	print("saved ", name)
	return img


func _soldier(weapon: String, shield: String, armor: Array, name := "Shot", id := 1) -> Soldier:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s := UnitFactory.make("swordsman", id % 2, rng)
	s.name = name
	s.id = id
	s.weapon = {} if weapon == "" else {"id": weapon, "material": "steel"}
	s.shield = {} if shield == "" else {"id": shield}
	var list: Array = []
	for a in armor:
		list.append({"id": a, "material": "steel" if ArmorData.ARMOR[a]["metal"] else "leather"})
	list.sort_custom(func(a, b): return ArmorData.ARMOR[a["id"]]["layer"] > ArmorData.ARMOR[b["id"]]["layer"])
	s.armor = list
	return s


const DEEP := [{"tissue": "skin", "label": "skin", "result": "through"},
		{"tissue": "fat", "label": "fat", "result": "through"},
		{"tissue": "muscle", "label": "muscle", "result": "cut"}]
const SHALLOW := [{"tissue": "skin", "label": "skin", "result": "cut"}]
const BRUISE := [{"tissue": "skin", "label": "skin", "result": "bruise"}]


func _hit(def: Soldier, part: String, tick: int, layers: Array, type := "edge") -> CombatEvent:
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.ATTACK
	ev.tick = tick
	ev.defender = def
	ev.outcome = "hit"
	ev.part = part
	ev.detailed = true
	ev.body_type = type
	ev.attack = {"type": type}
	ev.layers = layers
	return ev


func _stage(ground := true) -> void:
	if stage != null:
		stage.free()
	stage = Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.13, 0.12, 0.11)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.56, 0.5)
	env.environment.ambient_light_energy = 0.75
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-40, 25, 0)
	world = SliceWorld.new()
	stage.add_child(world)
	if ground:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(40, 0.2, 40)
		cs.shape = box
		body.add_child(cs)
		body.position = Vector3(0, -0.1, 0)
		stage.add_child(body)
		var floor_mesh := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 40)
		floor_mesh.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.29, 0.24)
		mat.roughness = 1.0
		floor_mesh.material_override = mat
		stage.add_child(floor_mesh)
	cam = Camera3D.new()
	cam.fov = 38.0
	stage.add_child(cam)
	cam.current = true


func _fighter(s: Soldier, at: Vector3, yaw := 200.0, lod := 0) -> FighterModel:
	var f := FighterModel.new()
	stage.add_child(f)
	f.build(s, lod)
	f.position = at
	f.rotation_degrees.y = yaw
	world.add_holder(f)
	for k in 30:
		f.update(k * 0.05, 0.05)
	return f


func _settle(f: FighterModel, t0: float, n := 30) -> void:
	for k in n:
		f.update(t0 + k * 0.05, 0.05)


func _label(text: String, at: Vector3, size := 0.0012) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.font_size = 40
	l.outline_size = 8
	l.modulate = Color(0.95, 0.88, 0.7)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = at
	stage.add_child(l)


func _look(from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)


func _run() -> void:
	await process_frame
	var trials: Array[Image] = []
	trials.append(await _trial_wound())
	trials.append(await _trial_finger())
	trials.append(await _trial_forearm())
	trials.append(await _trial_shield())
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for k in 4:
		var img := trials[k]
		img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
	sheet.save_png(out + "/injury_trials.png")
	print("saved injury_trials")
	await _armour()
	await _pose()
	await _rebuild()
	await _atlas()
	await _battle()
	print("SHOTS DONE")
	quit()


## Trial 1: deep wounds that don't take anything off: marks, and a limp.
func _trial_wound() -> Image:
	_stage()
	var s := _soldier("sword", "", ["leather_bracers", "boots"], "Wounded", 31)
	s.injuries.note_attack(_hit(s, "right_upper_leg", 5, DEEP), null, s)
	s.injuries.note_attack(_hit(s, "upper_body", 7, DEEP, "pierce"), null, s)
	s.injuries.note_attack(_hit(s, "left_upper_arm", 9, SHALLOW), null, s)
	s.injuries.note_attack(_hit(s, "lower_body", 11, BRUISE, "blunt"), null, s)
	s.injuries.note_attack(_hit(s, "head", 13, SHALLOW), null, s)
	s.injuries.note_attack(_hit(s, "left_lower_leg", 15, DEEP), null, s)
	s.body.injure("right_thigh", "muscle", 0.1, "cut", -1)
	s.body.injure("right_thigh", "bone", 0.3, "fracture", -1)
	var f := _fighter(s, Vector3.ZERO, 195.0)
	f.apply_record(s.injuries)
	f.set_hurt(BodyFunctions.combat_caps(s.body))
	_settle(f, 2.0)
	_label("1. deep wounds, nothing cut off:\nmarks on the parts, and he\nspares the hurt right thigh", Vector3(0.75, 1.75, 0), 0.0008)
	_look(Vector3(0.3, 1.2, 2.7), Vector3(0.12, 1.0, 0))
	await frames(4)
	return await shot("injury_1_wound")


## Trial 2: an index finger lost at its joint: a ready-made stump.
func _trial_finger() -> Image:
	_stage()
	var s := _soldier("", "", [], "Finger", 41)
	var f := _fighter(s, Vector3.ZERO, 180.0)
	f.set_stance("idle")
	_settle(f, 1.5)
	var ev := _hit(s, "right_hand", 3, DEEP)
	ev.lost = "right_finger_index"
	s.injuries.note_attack(ev, null, s)
	f.lose_small("right_finger_index", world)
	f.add_mark(s.injuries.marks[0])
	await physics(40)
	var c: Vector3 = f.part_position("right_hand")
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.42
	cam.position = c + Vector3(-0.8, 0.2, 0.75)
	cam.look_at(c)
	cam.position += cam.global_basis.y * 0.03
	_label("2. index finger lost at its joint:\na ready-made stump on the hand", c + cam.global_basis.y * 0.14, 0.00028)
	await frames(4)
	return await shot("injury_2_finger")


## Trial 3: a forearm cut through inside its solid, live: the hand, the
## gauntlet and the sword fall with it, the vambrace is cut too.
func _trial_forearm() -> Image:
	_stage()
	var s := _soldier("sword", "", ["vambraces", "gauntlets", "breastplate"], "Forearm", 51)
	var f := _fighter(s, Vector3.ZERO, 200.0)
	var ev := _hit(s, "right_lower_arm", 18, DEEP)
	ev.severed = "right_lower_arm"
	ev.cut = {"angle_deg": 22.0, "position": 0.55}
	s.injuries.note_attack(ev, null, s)
	var q := CutQueue.new(world)
	q.cam = cam
	_look(Vector3(0.9, 1.45, 3.4), Vector3(0.25, 0.8, 0.3))
	q.sever(f, "right_lower_arm", s.injuries, ev.id)
	q.process()
	await physics(90)
	_settle(f, 2.0)
	var live := int(q.stats["sever_cut"]) == 1
	_label("3. forearm cut inside its solid (%s):\nhand, gauntlet and sword fall with it" % ("cut live" if live else "variant"),
			Vector3(1.05, 1.55, 0))
	await frames(4)
	return await shot("injury_3_forearm")


## Trial 4: the shield's board breaks; the hand holding it stays whole.
func _trial_shield() -> Image:
	_stage()
	var s := _soldier("sword", "round_shield", ["helm"], "Shield", 61)
	var f := _fighter(s, Vector3.ZERO, 160.0)
	var ev := CombatEvent.new()
	ev.kind = CombatEvent.Kind.STATUS
	ev.tick = 30
	ev.defender = s
	ev.status = "shield_breaks"
	ev.gear_notes = [{"role": "board"}]
	s.injuries.note_status(ev)
	var q := CutQueue.new(world)
	q.cam = cam
	_look(Vector3(-1.0, 1.45, 3.4), Vector3(-0.25, 0.8, 0.3))
	q.break_gear(f, "shield", "board", 0.5, s.injuries, ev.id)
	q.process()
	await physics(90)
	_settle(f, 2.0)
	_label("4. shield board broken (%s):\nthe hand holding it is whole" % ("cut live" if int(q.stats["gear_cut"]) == 1 else "variant"),
			Vector3(-1.15, 1.55, 0))
	await frames(4)
	return await shot("injury_4_shield")


## Armour: dents, a hole and a crack where blows landed; a helm that fell off.
func _armour() -> void:
	_stage()
	var s := _soldier("sword", "", ["helm", "breastplate", "vambraces", "greaves", "mail_shirt"], "Plate", 71)
	var tick := 3
	for e in [["upper_body", "breastplate", 1], ["upper_body", "breastplate", 3], ["head", "helm", 2],
			["lower_body", "breastplate", 2], ["left_lower_arm", "vambraces", 1], ["right_lower_leg", "greaves", 2]]:
		var ev := _hit(s, e[0], tick, [])
		s.injuries.note_gear_wear({"kind": "armour", "role": "cover", "id": e[1], "key": e[0], "step": e[2]}, ev, s.id, tick)
		tick += 3
	var ev2 := _hit(s, "upper_body", 40, [])
	ev2.armor_steps = [{"name": "steel breastplate", "metal": true, "result": "deflected"}]
	s.injuries.note_attack(ev2, null, s)
	var f := _fighter(s, Vector3(0.45, 0, 0), 200.0)
	f.apply_record(s.injuries)
	_settle(f, 2.0)
	_label("dents, a hole, a crack, a scratch", Vector3(0.45, 2.05, 0))
	var s2 := _soldier("sword", "", ["helm", "breastplate", "mail_shirt"], "Plate", 72)
	var ev3 := CombatEvent.new()
	ev3.kind = CombatEvent.Kind.STATUS
	ev3.status = "armour_falls"
	ev3.detail = "helm"
	ev3.tick = 9
	s2.injuries.note_status(ev3)
	var f2 := _fighter(s2, Vector3(-0.55, 0, 0.1), 200.0)
	f2.drop_armour("helm", world)
	await physics(90)
	_settle(f2, 2.0)
	_label("its helm fell off", Vector3(-0.55, 2.05, 0.1))
	_look(Vector3(0.0, 1.45, 2.7), Vector3(-0.05, 1.05, 0))
	await frames(4)
	await shot("injury_armour")


## What a hurt limb does to the pose: healthy, limping, an arm that hangs.
func _pose() -> void:
	_stage()
	var labels := ["unhurt", "right leg hurt: limps", "left arm useless: hangs", "right forearm cut off"]
	for k in 4:
		var s := _soldier("sword", "round_shield" if k == 2 else "", ["boots"], "Pose", 81)
		var f := _fighter(s, Vector3(-1.5 + k * 1.0, 0, 0), 200.0)
		match k:
			1:
				f.set_hurt({"support:right": 0.3, "stride:right": 0.4})
			2:
				f.set_hurt({"arm_move:left": 0.1})
				f.drop("shield", world)
			3:
				s.injuries.parts["right_lower_arm"] = {"state": "cut", "angle": 15.0, "position": 0.4, "turn": 40.0,
						"event": 1, "tick": 1}
				f.apply_record(s.injuries)
				f.set_stance("guard_fists")
		_settle(f, 2.0, 40)
		_label(labels[k], Vector3(-1.5 + k * 1.0, 2.05, 0))
	await physics(60)
	_look(Vector3(0.0, 1.3, 4.6), Vector3(0.0, 0.95, 0))
	await frames(4)
	await shot("injury_pose")


## The same loss shown live, then made again from the record (LOD0 and LOD1).
func _rebuild() -> void:
	_stage()
	var s := _soldier("sword", "round_shield", ["vambraces", "gauntlets"], "Again", 91)
	var ev := _hit(s, "right_lower_arm", 18, DEEP)
	ev.severed = "right_lower_arm"
	ev.cut = {"angle_deg": 30.0, "position": 0.5}
	s.injuries.note_attack(ev, null, s)
	s.injuries.note_attack(_hit(s, "right_upper_leg", 19, DEEP), null, s)
	var lost := _hit(s, "left_hand", 20, DEEP)
	lost.lost = "left_finger_index"
	s.injuries.note_attack(lost, null, s)
	var a := _fighter(s, Vector3(-1.0, 0, 0), 230.0)
	_look(Vector3(0.0, 1.35, 3.6), Vector3(0.0, 0.95, 0))
	var q := CutQueue.new(world)
	q.cam = cam
	q.sever(a, "right_lower_arm", s.injuries, ev.id)
	q.process()
	for mk in s.injuries.marks:
		a.add_mark(mk)
	a.lose_small("left_finger_index", world)
	var b := _fighter(s, Vector3(0.0, 0, 0), 230.0)
	b.apply_record(s.injuries)
	var c := _fighter(s, Vector3(1.0, 0, 0), 230.0, 1)
	c.apply_record(s.injuries)
	for f in [a, b, c]:
		_settle(f, 2.0)
	await physics(60)
	_label("LOD0, cut live", Vector3(-1.0, 2.05, 0))
	_label("LOD0 made again\nfrom the record", Vector3(0.0, 2.05, 0))
	_label("LOD1 from the record", Vector3(1.0, 2.05, 0))
	await frames(4)
	await shot("injury_rebuild")


## The wound atlas, 4 times bigger, with the names.
func _atlas() -> void:
	var img: Image = (load("res://art/textures/wounds.png") as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	var big := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	big.fill(Color(0.2, 0.19, 0.17))
	var up := img.duplicate() as Image
	up.resize(1024, 1024, Image.INTERPOLATE_NEAREST)
	big.blend_rect(up, Rect2i(0, 0, 1024, 1024), Vector2i.ZERO)
	big.save_png(out + "/wounds_atlas.png")
	print("saved wounds_atlas")


## The battle: marks on the soldiers drawn in full, blood on the wounded
## parts of the crowd at LOD1, debris lying around.
func _battle() -> void:
	if stage != null:
		stage.free()
		stage = null
	var scene = load("res://scenes/battle.tscn").instantiate()
	scene.seed_value = 4242
	scene.choices = [[3, 0], [3, 1]]
	root.add_child(scene)
	await frames(2)
	scene.set_process(false)
	var guard := 0
	while scene._busiest_point() == null and guard < 3000:
		for k in 15:
			scene._process(1.0 / 30.0)
		guard += 1
	for k in 600:
		scene._process(1.0 / 30.0)
		if k % 20 == 0:
			var goal = scene._busiest_point()
			if goal != null:
				scene.cam.target = goal
			scene.cam.distance = 6.5
			scene.cam.pitch = -18.0
			await process_frame
	scene.cam.yaw = 30.0
	for k in 60:
		scene._process(1.0 / 30.0)
		if k % 3 == 0:
			await process_frame
	await frames(3)
	var marks := 0
	for i in scene.detail:
		marks += (scene.detail[i] as FighterModel).mark_count()
	print("battle: LOD counts %s, %d marks on the close-up soldiers, cuts %s" % [scene.lod_counts, marks, scene.cuts.stats])
	await shot("injury_battle")
	scene.cam.distance = 16.0
	scene.cam.pitch = -24.0
	for k in 30:
		scene._process(1.0 / 60.0)
		if k % 3 == 0:
			await process_frame
	await frames(3)
	await shot("injury_crowd")
