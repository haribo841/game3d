extends SceneTree
## Screenshots of the target character model at its levels of detail (needs a
## display, e.g. xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##       --resolution 1280x720 --script res://tests/shot_lods.gd -- <folder>
## Writes lod_sheet.png (3 loadouts x LOD0-LOD3), lod_knight.png and
## lod_knight_wire.png (the knight big, and his triangles), lod_heads.png,
## lod_hands.png (with triangles) and battle_lod.png.

var out := "/tmp/shots_lod"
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


func shot(name: String, vp: Viewport = null) -> void:
	await RenderingServer.frame_post_draw
	var img := (vp if vp != null else root).get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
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


## A name whose look has this hair style.
func _named(s: Soldier, style: String) -> void:
	for k in 300:
		s.name = "Face%d" % k
		if FighterLook.make(s).get("hair_style", "") == style:
			return


func _stage() -> void:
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
	stage.add_child(l)


## Draws the edges of every triangle over the solids under `node`.
func _wire(node: Node) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.35)
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_meta("wire", false):
			continue
		var faces := mi.mesh.get_faces()
		if faces.is_empty():
			continue
		var c := Vector3.ZERO
		for v in faces:
			c += v
		c /= faces.size()
		var lines := PackedVector3Array()
		for t in faces.size() / 3:
			var a := faces[t * 3]
			var b := faces[t * 3 + 1]
			var d := faces[t * 3 + 2]
			var nrm := (b - a).cross(d - a).normalized()
			if nrm.dot((a + b + d) / 3.0 - c) < 0.0:
				nrm = -nrm
			var off := nrm * 0.002
			lines.append_array([a + off, b + off, b + off, d + off, d + off, a + off])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = lines
		var lm := ArrayMesh.new()
		lm.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
		var w := MeshInstance3D.new()
		w.mesh = lm
		w.material_override = mat
		w.set_meta("wire", true)
		mi.add_child(w)


func _run() -> void:
	await process_frame
	await _sheet()
	await _big("knight", 2)
	await _big("swordsman", 1)
	await _heads()
	await _hands()
	await _battle()
	print("SHOTS DONE")
	quit()


## 3 loadouts (rows) x LOD0..LOD3 (columns), with the triangle counts.
func _sheet() -> void:
	_stage()
	var row_y := [4.6, 2.3, 0.0]
	for r in 3:
		var lo: Array = LOADOUTS[r]
		_label(lo[0], Vector3(-4.4, row_y[r] + 1.0, 0), 0.0032)
		for lod in 4:
			var s := _soldier(lo[1], lo[2], lo[3], "Sheet", 21 + r)
			var f := _fighter(s, lod, Vector3(-2.2 + lod * 2.45, row_y[r], 0))
			_label("LOD%d  %d" % [lod, f.triangles()], Vector3(-2.2 + lod * 2.45, row_y[r] + 2.02, 0), 0.0034)
	cam.size = 7.1
	cam.position = Vector3(0.6, 3.2, 10)
	cam.rotation = Vector3.ZERO
	await frames(4)
	await shot("lod_sheet")


## One loadout big: LOD0..LOD3 side by side, then the same with its triangles.
func _big(name: String, r: int) -> void:
	_stage()
	var lo: Array = LOADOUTS[r]
	for lod in 4:
		var s := _soldier(lo[1], lo[2], lo[3], "Big", 21 + r)
		var f := _fighter(s, lod, Vector3(-1.4 + lod * 0.93, 0, 0), 210.0)
		_label("LOD%d  %d" % [lod, f.triangles()], Vector3(-1.4 + lod * 0.93, 2.0, 0), 0.0012)
	cam.size = 2.2
	cam.position = Vector3(0, 0.98, 10)
	cam.rotation = Vector3.ZERO
	await frames(4)
	await shot("lod_" + name)
	_wire(stage)
	await frames(3)
	await shot("lod_%s_wire" % name)


## Heads close up: three hair styles, the three helmets, and LOD1 / LOD2,
## in two rows (two pictures put one above the other).
func _heads() -> void:
	var rows := [
		[["short hair", "", [], 0], ["long hair", "long", [], 0], ["beard", "beard", [], 0], ["LOD1 (40 tris)", "", [], 1]],
		[["leather cap", "", ["leather_cap"], 0], ["helm", "beard", ["helm"], 0], ["great helm", "", ["great_helm"], 0], ["LOD2 (12 tris)", "", [], 2]],
	]
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for r in 2:
		_stage()
		for i in 4:
			var e: Array = rows[r][i]
			var s := _soldier("", "", e[2], "Head", 40 + r * 4 + i)
			_named(s, e[1])
			var f := _fighter(s, e[3], Vector3(-0.84 + i * 0.56, 0, 0), 215.0)
			f.set_stance("idle")
			for k in 30:
				f.update(1.5 + k * 0.05, 0.05)
			_label(e[0], Vector3(-0.84 + i * 0.56, 1.33, 0.4), 0.0009)
		cam.size = 1.26
		cam.position = Vector3(0.0, 1.6, 10)
		cam.rotation = Vector3.ZERO
		await frames(4)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(0, 180, 1280, 360), Vector2i(0, r * 360))
	sheet.save_png(out + "/lod_heads.png")
	print("saved lod_heads")


## The right hand close up: whole, without the index finger, in a gauntlet;
## above as it is drawn, below its triangles.
func _hands() -> void:
	var list := [["hand: palm, thumb, 4 fingers", []], ["index finger lost", []], ["gauntlet", ["gauntlets"]]]
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for wire in 2:
		for i in list.size():
			_stage()
			var s := _soldier("", "", list[i][1], "Hand", 60 + i)
			var f := _fighter(s, 0, Vector3.ZERO, 180.0)
			f.set_stance("idle")
			for k in 30:
				f.update(1.5 + k * 0.05, 0.05)
			if i == 1:
				f.lose_small("right_finger_index", null)
			await frames(1)
			var c: Vector3 = f.part_position("right_hand")
			cam.size = 0.5
			cam.position = c + Vector3(-0.8, 0.2, 0.75)
			cam.look_at(c)
			cam.position += cam.global_basis.y * 0.04
			if wire == 1:
				_wire(f)
			else:
				var l := Label3D.new()
				l.text = list[i][0]
				l.pixel_size = 0.0003
				l.font_size = 40
				l.outline_size = 8
				l.modulate = Color(0.95, 0.88, 0.7)
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.no_depth_test = true
				l.position = c + cam.global_basis.y * 0.12
				stage.add_child(l)
			await frames(4)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(427, 120, 426, 360), Vector2i(i * 427, wire * 360))
	sheet.save_png(out + "/lod_hands.png")
	print("saved lod_hands")


## The battle, close to the fighting: full models in front, simpler ones behind.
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
	print("battle LOD counts ", scene.lod_counts)
	await shot("battle_lod")
