class_name CrowdRenderer
extends Node3D
## Draws a whole battle's soldiers cheaply (everyone not drawn in detail).
##
## A handful of MultiMeshes share one body mesh per guard pose plus one mesh per
## weapon and shield type, so 2000 soldiers take a few dozen draw calls. There
## is a set of these for each level of detail (LOD1, LOD2, LOD3, see LodRules);
## set_levels() moves soldiers between them. Soldiers at LOD0 are drawn by
## their own FighterModel instead, so they are in none of them. Each
## soldier's looks live in look_tex; where he is and what he does lives in
## pose_tex (see army/crowd.gdshader). The scene calls push_step() four times a
## second with the new positions, the event helpers (swing, fall...) when
## something happens, and frame() every frame.

const SHADER := preload("res://army/crowd.gdshader")
const BLOOD := preload("res://art/textures/blood_splat.png")
const PER_ROW := 64                  # soldiers per row of pose_tex (4 texels each)
const DEBRIS_CAP := 260              # severed limbs kept per kind of part
const BLOOD_CAP := 2400              # blood pools kept on the ground
const NOT_YET := -100.0              # "has not happened" for start times

var count := 0
var looks: Array = []                # FighterLook per soldier
var level := PackedByteArray()       # per soldier: 1, 2 or 3 = drawn here at that LOD; 0 = not here
var armour_of: Array = []            # per soldier: ids of his armour that has solids (shown at LOD1)
var family := PackedByteArray()
var lost := PackedInt32Array()       # hidden-part bits per soldier
var wounds := PackedInt32Array()     # wounded-part bits per soldier (tinted at LOD1)
var pose := PackedFloat32Array()
var pose_img: Image
var pose_tex: ImageTexture
var look_tex: ImageTexture
var materials: Array[ShaderMaterial] = []
var layers: Array[MultiMeshInstance3D] = []
var _layer_index := {}               # "lod|family|kind|id" -> index in layers
var _rebuilds := 0                   # how often the layers were refilled (for the tests)
var _rows := 1
var _dirty := false
var _debris := {}                    # part id -> [MultiMesh, next index]
var _debris_mat: ShaderMaterial
var _blood: MultiMesh
var _blood_next := 0
var _rng := RandomNumberGenerator.new()


func setup(fb: FieldBattle) -> void:
	_rng.seed = 4242
	count = fb.count
	_rows = maxi(1, int(ceil(float(count) / PER_ROW)))
	family.resize(count)
	lost.resize(count)
	wounds.resize(count)
	wounds.fill(0)
	pose.resize(_rows * PER_ROW * 4 * 4)
	var look_data := PackedFloat32Array()
	for i in count:
		var s: Soldier = fb.soldiers[i]
		var lk := FighterLook.make(s)
		looks.append(lk)
		var solid: Array[String] = []
		for piece in s.armor:
			if ArmourModels.has_geometry(piece["id"]):
				solid.append(piece["id"])
		# Under greaves high boots are only boots (the same boot solid; the
		# greave hides the shaft), as close up.
		if "greaves" in solid and "high_boots" in solid:
			solid[solid.find("high_boots")] = "boots"
		# A skirt under a longer robe is inside it, as close up.
		for id in ArmourModels.covered_cloth(solid):
			solid.erase(id)
		armour_of.append(solid)
		family[i] = CrowdMesh.family_of(lk["weapon"])
		look_data.append_array(CrowdMesh.look_row(lk))
		var b := _base(i)
		pose[b + 0] = fb.pos[i].x
		pose[b + 1] = fb.pos[i].y
		pose[b + 2] = fb.pos[i].x
		pose[b + 3] = fb.pos[i].y
		pose[b + 4] = fb.yaw[i]
		pose[b + 5] = fb.yaw[i]
		pose[b + 6] = lk["bulk"]
		pose[b + 7] = lk["height"]
		pose[b + 8] = 0.0
		pose[b + 9] = NOT_YET
		pose[b + 10] = NOT_YET
		pose[b + 11] = 1.0
		pose[b + 12] = 0.0
		pose[b + 13] = NOT_YET
		pose[b + 14] = 0.0
		pose[b + 15] = _rng.randf() * TAU
	var look_img := Image.create_from_data(CrowdMesh.LOOK_WIDTH, count, false, Image.FORMAT_RGBAF,
			look_data.to_byte_array())
	look_tex = ImageTexture.create_from_image(look_img)
	pose_img = Image.create_from_data(PER_ROW * 4, _rows, false, Image.FORMAT_RGBAF, pose.to_byte_array())
	pose_tex = ImageTexture.create_from_image(pose_img)
	level.resize(count)
	level.fill(2)
	_build_layers()
	_fill_layers()
	_build_debris()
	_build_blood()


func _base(i: int) -> int:
	return ((i / PER_ROW) * PER_ROW * 4 + (i % PER_ROW) * 4) * 4


## level: the level of detail it draws (1..3); it reads the atlas's smaller
## copy for that level (AtlasTextures.apply).
func _material(f: int, weapon: bool, level := 1) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	AtlasTextures.apply(m, level)
	m.set_shader_parameter("look_tex", look_tex)
	m.set_shader_parameter("pose_tex", pose_tex)
	m.set_shader_parameter("atlas_size", Vector2(AtlasLayout.SIZE))
	m.set_shader_parameter("is_weapon", weapon)
	if f >= 0:
		var pv: Dictionary = CrowdMesh.family(f)["pivots"]
		m.set_shader_parameter("thrust", f == 2)
		m.set_shader_parameter("pivot_arm_r", pv["arm_r"])
		m.set_shader_parameter("pivot_arm_l", pv["arm_l"])
		m.set_shader_parameter("arm_axis", pv["arm_axis"])
		m.set_shader_parameter("pivot_leg_r", pv["leg_r"])
		m.set_shader_parameter("pivot_leg_l", pv["leg_l"])
		m.set_shader_parameter("pivot_cloak", CrowdMesh.family(f, 1)["pivots"]["cloak"])
	materials.append(m)
	return m


func _build_layers() -> void:
	# What each family of soldiers carries.
	var fams := {}
	for i in count:
		var f := int(family[i])
		if not fams.has(f):
			fams[f] = {"weapon": {}, "shield": {}, "armour": {}, "n": 0}
		var e: Dictionary = fams[f]
		e["n"] += 1
		var lk: Dictionary = looks[i]
		for kind in ["weapon", "shield"]:
			if lk[kind] != "":
				e[kind][lk[kind]] = e[kind].get(lk[kind], 0) + 1
		for aid in armour_of[i]:
			e["armour"][aid] = e["armour"].get(aid, 0) + 1
	for f in fams:
		var e: Dictionary = fams[f]
		for lod in [1, 2, 3]:
			var body_mat := _material(f, false, lod)
			var gear_mat := _material(f, true, lod)
			# At LOD1 a wounded body part shows blood (see add_wound).
			var wound_mat := body_mat
			if lod == 1:
				wound_mat = _material(f, false, lod)
				wound_mat.set_shader_parameter("wound_marks", true)
			var meshes := CrowdMesh.family(f, lod)
			_layer(meshes["body"], e["n"], wound_mat if lod == 1 else body_mat, "%d|%d|body|" % [lod, f])
			for wid in e["weapon"]:
				_layer(meshes["weapons"][wid], e["weapon"][wid], gear_mat, "%d|%d|weapon|%s" % [lod, f, wid])
			for sid in e["shield"]:
				if meshes["shields"].has(sid):
					_layer(meshes["shields"][sid], e["shield"][sid], body_mat, "%d|%d|shield|%s" % [lod, f, sid])
			if lod == 1:
				for aid in e["armour"]:
					_layer(meshes["armour"][aid], e["armour"][aid], body_mat, "%d|%d|armour|%s" % [lod, f, aid])


## One MultiMesh with room for `room` soldiers (filled by _fill_layers).
func _layer(mesh: ArrayMesh, room: int, mat: ShaderMaterial, key: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = room
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	# The shader moves the soldiers, so Godot can't know where they are: never cull.
	mmi.custom_aabb = AABB(Vector3(-500, -20, -500), Vector3(1000, 60, 1000))
	add_child(mmi)
	_layer_index[key] = layers.size()
	layers.append(mmi)


## Puts every soldier into the layers of his level (and takes him out of the others).
func _fill_layers() -> void:
	_rebuilds += 1
	var rows: Array = []
	for k in layers.size():
		rows.append([])
	for i in count:
		var lv := int(level[i])
		if lv == 0:
			continue
		var f := int(family[i])
		var lk: Dictionary = looks[i]
		_put(rows, "%d|%d|body|" % [lv, f], i)
		if lk["weapon"] != "":
			_put(rows, "%d|%d|weapon|%s" % [lv, f, lk["weapon"]], i)
		if lk["shield"] != "":
			_put(rows, "%d|%d|shield|%s" % [lv, f, lk["shield"]], i)
		if lv == 1:
			for aid in armour_of[i]:
				_put(rows, "%d|%d|armour|%s" % [lv, f, aid], i)
	for k in layers.size():
		var mm := layers[k].multimesh
		var members: Array = rows[k]
		var buf := PackedFloat32Array()
		buf.resize(mm.instance_count * 16)
		for m in members.size():
			var r: int = members[m]
			var b := m * 16
			buf[b] = 1.0
			buf[b + 5] = 1.0
			buf[b + 10] = 1.0
			buf[b + 12] = float(r / 256)
			buf[b + 13] = float(r % 256)
		mm.buffer = buf
		mm.visible_instance_count = members.size()


func _put(rows: Array, key: String, i: int) -> void:
	var k: int = _layer_index.get(key, -1)
	if k >= 0:
		rows[k].append(i)


## New levels of detail for everyone (see LodRules): 0 = not drawn here
## (a FighterModel draws him), 1..3 = which crowd meshes. Refills the layers
## only if something changed.
func set_levels(levels: PackedByteArray) -> void:
	if levels == level:
		return
	level = levels.duplicate()
	_fill_layers()


## How many soldiers are drawn at each level now: [LOD0 (not here), LOD1, LOD2, LOD3].
func level_counts() -> Array:
	var out := [0, 0, 0, 0]
	for i in count:
		out[level[i]] += 1
	return out


## Triangles the crowd draws now (bodies, gear and armour; not lying limbs).
func triangles() -> int:
	var n := 0
	for mmi in layers:
		var mm := mmi.multimesh
		if mm.mesh.get_surface_count() > 0:
			n += mm.visible_instance_count * mm.mesh.get_faces().size() / 3
	return n


func _build_debris() -> void:
	_debris_mat = _material(0, false)
	_debris_mat.set_shader_parameter("use_pose", false)
	var meshes: Dictionary = CrowdMesh.family(0)["debris"]
	for pid in meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[pid]
		mm.instance_count = DEBRIS_CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _debris_mat
		add_child(mmi)
		_debris[pid] = [mm, 0]


func _build_blood() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = BLOOD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 1.0
	quad.material = mat
	_blood = MultiMesh.new()
	_blood.transform_format = MultiMesh.TRANSFORM_3D
	_blood.use_colors = true
	_blood.mesh = quad
	_blood.instance_count = BLOOD_CAP
	_blood.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _blood
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ============================================================ updates

## New positions after a simulation step: the shader blends from -> to.
func push_step(from_pos: PackedVector2Array, to_pos: PackedVector2Array,
		from_yaw: PackedFloat32Array, to_yaw: PackedFloat32Array, speeds: PackedFloat32Array) -> void:
	for i in count:
		var b := _base(i)
		var a := from_pos[i]
		var c := to_pos[i]
		pose[b] = a.x
		pose[b + 1] = a.y
		pose[b + 2] = c.x
		pose[b + 3] = c.y
		pose[b + 4] = from_yaw[i]
		pose[b + 5] = to_yaw[i]
		pose[b + 8] = speeds[i]
	_dirty = true


## The weapon arm starts a blow (it lands 0.3 s later).
func swing(i: int, t: float) -> void:
	pose[_base(i) + 9] = t
	_dirty = true


## Falls over at time t: backwards (dir 1) or on the face (dir -1).
func fall(i: int, t: float, dir: float) -> void:
	var b := _base(i)
	if pose[b + 10] >= 0.0:
		return
	pose[b + 10] = t
	pose[b + 11] = dir
	_dirty = true


## Gets back up (woke up).
func stand(i: int) -> void:
	pose[_base(i) + 10] = NOT_YET
	_dirty = true


## Sits down on the ground (legs gone or broken).
func sit(i: int, t: float) -> void:
	var b := _base(i)
	if pose[b + 13] < 0.0:
		pose[b + 13] = t
		_dirty = true


## Hides body parts (and the weapon or shield) for good.
func hide_parts(i: int, bits: int) -> void:
	lost[i] |= bits
	pose[_base(i) + 12] = float(lost[i])
	_dirty = true


## A detailed FighterModel draws this soldier instead (or no longer does).
## (Texel 3's z holds this flag plus twice his wounded-part bits.)
func set_detail(i: int, on: bool) -> void:
	pose[_base(i) + 14] = float((1 if on else 0) + 2 * wounds[i])
	_dirty = true


## A body part got a wound that shows (InjuryRecord.wound_kind): at LOD1 it
## is drawn bloody from now on. bits: 1 << CrowdMesh.part_bit(part).
func add_wound(i: int, bits: int) -> void:
	wounds[i] |= bits
	var b := _base(i)
	pose[b + 14] = float((int(pose[b + 14]) & 1) + 2 * wounds[i])
	_dirty = true


## When this soldier's last blow started (NOT_YET if never).
func swing_time(i: int) -> float:
	return pose[_base(i) + 9]


func is_lying(i: int, clock: float) -> bool:
	var t := pose[_base(i) + 10]
	return t >= 0.0 and t <= clock


func is_sitting(i: int, clock: float) -> bool:
	var t := pose[_base(i) + 13]
	return t >= 0.0 and t <= clock


## A severed limb drops near the soldier and stays there.
func add_debris(part_id: String, i: int, where: Vector3) -> void:
	if not _debris.has(part_id):
		return
	var entry: Array = _debris[part_id]
	var mm: MultiMesh = entry[0]
	var k: int = entry[1]
	var lk: Dictionary = looks[i]
	var basis := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5 * (1.0 if _rng.randf() < 0.5 else -1.0))
	basis = basis.scaled(Vector3(lk["bulk"], lk["height"], lk["bulk"]))
	mm.set_instance_transform(k, Transform3D(basis, Vector3(where.x, 0.06, where.z)))
	mm.set_instance_custom_data(k, Color(float(i / 256), float(i % 256), 0.0, 0.0))
	entry[1] = (k + 1) % DEBRIS_CAP
	mm.visible_instance_count = maxi(mm.visible_instance_count, k + 1)


## A blood pool on the ground.
func add_blood(where: Vector3, size: float) -> void:
	var k := _blood_next
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, 1.0, size * _rng.randf_range(0.7, 1.2)))
	_blood.set_instance_transform(k, Transform3D(basis, Vector3(where.x, 0.012 + 0.0005 * (k % 16), where.z)))
	var shade := _rng.randf_range(0.55, 0.85)
	_blood.set_instance_color(k, Color(shade, shade * 0.9, shade * 0.9))
	_blood_next = (k + 1) % BLOOD_CAP
	_blood.visible_instance_count = maxi(_blood.visible_instance_count, k + 1)


## Every frame: send the new data (if any) and the time being shown.
func frame(clock: float, alpha: float) -> void:
	if _dirty:
		pose_img.set_data(PER_ROW * 4, _rows, false, Image.FORMAT_RGBAF, pose.to_byte_array())
		pose_tex.update(pose_img)
		_dirty = false
	for m in materials:
		m.set_shader_parameter("clock", clock)
		m.set_shader_parameter("alpha", alpha)


## Where a soldier's body part roughly is right now (standing pose), for effects.
func part_point(i: int, part_id: String, pos2: Vector2, yaw: float) -> Vector3:
	var h: float = looks[i]["height"]
	var y := 1.0
	if part_id in ["head", "neck"]:
		y = 1.62
	elif part_id.contains("arm") or part_id.contains("hand"):
		y = 1.2
	elif part_id.contains("upper_leg"):
		y = 0.7
	elif part_id.contains("lower_leg") or part_id.contains("foot"):
		y = 0.3
	var side := 0.0
	if part_id.begins_with("left"):
		side = -0.22
	elif part_id.begins_with("right"):
		side = 0.22
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	return Vector3(pos2.x, y * h, pos2.y) + right * side
