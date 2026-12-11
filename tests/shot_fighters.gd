extends SceneTree
## Renders the eight unit types side by side (needs a real display, e.g. xvfb).
## godot --path . --rendering-driver opengl3 --script res://tests/shot_fighters.gd -- <out.png> [pose] [yaw]

func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/fighters.png"
	var pose := args[1] if args.size() > 1 else ""
	var yaw := float(args[2]) if args.size() > 2 else 0.0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.11, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.55, 0.5)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-40, 30, 0)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.28, 0.25)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var types := UnitTypes.TYPES.keys()
	for i in types.size():
		var s := UnitFactory.make(types[i], i % 2, rng)
		var f := FighterModel.new()
		root.add_child(f)
		f.build(s)
		f.position = Vector3((i - 3.5) * 0.95, 0, 0)
		f.rotation_degrees.y = 180 + yaw
		if pose != "":
			f.set_stance(pose)
		f.update(0.0, 0.0)
		for k in 30:
			f.update(k * 0.05, 0.05)
		print(types[i], ": ", s.gear_text())
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.position = Vector3(0, 1.3, 8.5)
	cam.look_at(Vector3(0, 0.9, 0))
	_go(out)


func _go(out: String) -> void:
	for i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	quit()
