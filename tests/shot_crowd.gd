extends SceneTree
## Crowd soldiers (front row) next to the detailed FighterModel of the same
## soldier (back row), to check that both look alike. Needs a display (xvfb).
## godot --path . --rendering-driver opengl3 --script res://tests/shot_crowd.gd -- out.png [yaw] [swing_t] [row]


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/crowd.png"
	var yaw := deg_to_rad(float(args[1])) if args.size() > 1 else 0.0
	var swing_t := float(args[2]) if args.size() > 2 else -1.0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.15, 0.14, 0.13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.65, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-35, 30, 0)
	UnitFactory._next_id = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var types := ["levy", "spearman", "swordsman", "axeman", "maceman", "knight", "berserker", "cutthroat"]
	var red: Array[Soldier] = []
	for t in types:
		red.append(UnitFactory.make(t, 0, rng))
	var blue: Array[Soldier] = []
	for t in types:
		blue.append(UnitFactory.make(t, 1, rng))
	var fb := FieldBattle.new(red, blue, 1)
	var crowd := CrowdRenderer.new()
	root.add_child(crowd)
	crowd.setup(fb)
	var n := fb.count
	var pos := PackedVector2Array()
	var yaws := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	for i in n:
		# Pairs: crowd soldier on the left, his detailed model on the right.
		var col := i % 8
		var row := i / 8
		pos.append(Vector2((col - 3.5) * 1.9 - 0.42, row * 3.0))
		yaws.append(yaw)
		speeds.append(0.0)
		if swing_t >= 0.0:
			crowd.swing(i, 10.0 - swing_t)
	crowd.push_step(pos, pos, yaws, yaws, speeds)
	crowd.frame(10.0, 0.0)
	# Detailed fighters of the same soldiers, one metre behind.
	for i in n:
		var m := FighterModel.new()
		root.add_child(m)
		m.build(fb.soldiers[i])
		m.position = Vector3(pos[i].x + 0.84, 0, pos[i].y)
		m.rotation.y = yaw
	var cam := Camera3D.new()
	cam.fov = 42
	root.add_child(cam)
	var cam_row := float(args[3]) if args.size() > 3 else 0.0
	cam.position = Vector3(0, 1.6, 9.0 + cam_row * 3.0)
	cam.look_at(Vector3(0, 0.95, cam_row * 3.0))
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
