extends SceneTree
## Screenshots for stage 3 of the target model (textures 1024 x 512). Needs a
## display, e.g. xvfb-run:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##       --resolution 1280x720 --script res://tests/shot_textures.gd -- <folder>
## Writes tex_closeup.png (three loadouts close up), tex_faces.png (heads),
## tex_mips.png (the knight at LOD0-LOD3 at their distances, then the same
## with each mip level in its own colour), tex_cuts.png (the cut faces of the
## small atlas) and tex_battle.png (a battle from the usual camera).

var out := "/tmp/shots_tex"
var stage: Node3D
var cam: Camera3D

const LOADOUTS := [
	["light spearman", "spear", "", ["leather_cap", "boots", "gambeson"]],
	["swordsman", "sword", "round_shield", ["helm", "leather_bracers", "boots", "mail_shirt", "gambeson"]],
	["knight", "sword", "round_shield", ["great_helm", "breastplate", "vambraces", "gauntlets", "greaves", "boots", "mail_shirt", "gambeson"]],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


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


func _stage(ortho := true) -> void:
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
	sun.rotation_degrees = Vector3(-35, 25, 0)
	cam = Camera3D.new()
	if ortho:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(cam)
	cam.current = true


func _fighter(s: Soldier, lod: int, at: Vector3, yaw := 200.0) -> FighterModel:
	var f := FighterModel.new()
	stage.add_child(f)
	f.build(s, lod)
	f.position = at
	f.rotation_degrees.y = yaw
	for k in 30:
		f.update(k * 0.05, 0.05)
	return f


func _label(text: String, at: Vector3, size := 0.0042) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.font_size = 40
	l.outline_size = 8
	l.modulate = Color(0.95, 0.88, 0.7)
	l.position = at
	l.no_depth_test = true
	stage.add_child(l)


func _show_mips(node: Node, on: bool) -> void:
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for m in [mi.material_override, mi.get_surface_override_material(0) if mi.mesh != null else null]:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("show_mips", on)


func _run() -> void:
	await process_frame
	await _closeup()
	await _faces()
	await _mips()
	await _cuts()
	await _battle()
	print("SHOTS DONE")
	quit()


## The three loadouts close up, chest and head.
func _closeup() -> void:
	_stage()
	for r in 3:
		var lo: Array = LOADOUTS[r]
		var s := _soldier(lo[1], lo[2], lo[3], "Close", 21 + r)
		_fighter(s, 0, Vector3(-0.78 + r * 0.78, 0, 0), 205.0)
		_label(lo[0], Vector3(-0.78 + r * 0.78, 1.9, 0.5), 0.0011)
	cam.size = 1.05
	cam.position = Vector3(0, 1.38, 10)
	await frames(4)
	await shot("tex_closeup")


## Heads: no helmet, leather cap, mail coif, helm, great helm.
func _faces() -> void:
	_stage()
	var heads := [[], ["leather_cap"], ["mail_coif"], ["helm"], ["great_helm"]]
	for i in heads.size():
		var s := _soldier("", "", heads[i], "Face%d" % i, 30 + i)
		_fighter(s, 0, Vector3(-0.6 + i * 0.3, 0, 0), 196.0)
	cam.size = 0.74
	cam.position = Vector3(0, 1.66, 10)
	await frames(4)
	await shot("tex_faces")


## The knight at LOD0..LOD3, each as far away as the LOD rules put him (seen
## through a 720p camera), then the same with the mip levels coloured.
func _mips() -> void:
	_stage(false)
	cam.fov = 40.0
	cam.position = Vector3(0, 1.0, 0)
	var lo: Array = LOADOUTS[2]
	# Standing height on a 720p screen is about 1780 / distance pixels:
	# 556 px (LOD0), 119 (LOD1), 45 (LOD2), 20 (LOD3).
	var dists := [3.2, 15.0, 40.0, 90.0]
	var xs := [-0.62, -0.2, 0.2, 0.55]          # share of the half screen width
	var made: Array = []
	for lod in 4:
		var s := _soldier(lo[1], lo[2], lo[3], "Far", 40 + lod)
		var d: float = dists[lod]
		var x: float = xs[lod] * 0.647 * d
		var f := _fighter(s, lod, Vector3(x, 0, -d), 200.0)
		made.append(f)
		_label("LOD%d" % lod, Vector3(x, 2.2 if lod > 0 else 2.0, -d), 0.0016 * d / 3.2 * (1.0 if lod == 0 else 1.6))
	await frames(4)
	await shot("tex_mips_plain")
	for f in made:
		_show_mips(f, true)
	await frames(3)
	await shot("tex_mips")


## Cut faces from the small atlas: body (64 x 64) and the rest (32 x 32).
func _cuts() -> void:
	_stage()
	var mat := FighterModel._material(AtlasLayout.CONCEPT_TINTS)
	var list := [["limb", "forearm_skin", "cap_limb"], ["torso", "tunic_side", "cap_torso"],
			["head", "face_plain", "cap_head"], ["wood", "wood_handle", "cap_wood"],
			["metal", "metal_plain", "cap_metal"], ["leather", "boot", "cap_leather"],
			["cloth", "tunic_side", "cap_cloth"], ["straw", "straw", "cap_straw"]]
	for i in list.size():
		var e: Array = list[i]
		var p := ShapeKit.finish(ShapeKit.limb(Vector2(0.15, 0.08), Vector2(0.15, 0.08), 0.0, 0.3, {"all": e[1]}),
				e[2], "flesh")
		var halves := p.slice(Vector3(0, 0, 1), 0.0)
		var half: ConvexPiece = halves[1]
		var mi := MeshInstance3D.new()
		mi.mesh = half.build_mesh()
		mi.material_override = mat
		stage.add_child(mi)
		mi.position = Vector3(-1.2 + (i % 4) * 0.8, 0.5 - (i / 4) * 0.62, 0)
		mi.rotation_degrees = Vector3(0, 12, 0)
		_label(e[0], mi.position + Vector3(0, 0.36, 0.3), 0.0014)
	cam.size = 1.45
	cam.position = Vector3(0, 0.38, 10)
	await frames(4)
	await shot("tex_cuts")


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
	for k in 120:
		scene._process(1.0 / 30.0)
	var goal = scene._busiest_point()
	scene.cam.target = goal
	scene.cam.distance = 7.0
	scene.cam.pitch = -14.0
	scene.cam.yaw = 30.0
	for k in 90:
		scene._process(1.0 / 30.0)
		if k % 3 == 0:
			await process_frame
	await frames(3)
	await shot("tex_battle")
