extends SceneTree
## Renders a sheet of poses seen from the side (needs a display, e.g. xvfb).
## godot --path . --rendering-driver opengl3 --script res://tests/shot_poses.gd -- <out.png> [yaw]

const ROWS := [["swordsman", "sword", "round_shield"], ["berserker", "great_axe", ""],
		["spearman", "spear", "round_shield"], ["maceman", "mace", "kite_shield"]]
const COLS := ["guard", "windup", "hit", "follow", "block", "parry", "dodge_l"]


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/poses.png"
	var yaw := float(args[1]) if args.size() > 1 else 90.0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.15, 0.14, 0.13)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.65, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-35, 60, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for r in ROWS.size():
		for c in COLS.size():
			var s := UnitFactory.make(ROWS[r][0], 0, rng)
			s.weapon = {"id": ROWS[r][1], "material": "steel"}
			s.shield = {"id": ROWS[r][2]} if ROWS[r][2] != "" else {}
			var f := FighterModel.new()
			root.add_child(f)
			f.build(s)
			f.position = Vector3((c - 3) * 1.25, 0, 0) + Vector3(0, (1.5 - r) * 2.1, 0)
			f.rotation_degrees.y = yaw
			var style := Poses.attack_style(ROWS[r][1], "edge" if r != 2 else "pierce")
			if r == 3:
				style = "bash"
			var pose: Dictionary = Poses.STANCES[f.stance].duplicate()
			var moves: Array = Poses.ATTACKS[style]
			match COLS[c]:
				"windup":
					pose.merge(_maybe_two(f, moves[0]), true)
				"hit":
					pose.merge(_maybe_two(f, moves[1]), true)
				"follow":
					pose.merge(_maybe_two(f, moves[2]), true)
				"block", "parry", "dodge_l":
					pose.merge(Poses.DEFENCE[COLS[c]], true)
			var q := FighterModel._quats(pose)
			for j in f._cur:
				f._cur[j] = q.get(j, Quaternion.IDENTITY)
			f._cur_pos["hips_pos"] = pose.get("hips_pos", Vector3.ZERO)
			f._apply(0.0)
	var cam := Camera3D.new()
	cam.fov = 50
	root.add_child(cam)
	cam.position = Vector3(0, 1.0, 9.0)
	cam.look_at(Vector3(0, 1.0, 0))
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()


func _maybe_two(f: FighterModel, pose: Dictionary) -> Dictionary:
	return Poses.two_handed(pose) if f.two_handed_weapon else pose
