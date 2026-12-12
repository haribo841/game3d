class_name CrowdRenderer
extends Node3D
## Draws a whole battle's soldiers cheaply (everyone not drawn in detail).
##
## A handful of MultiMeshes share one body mesh per guard pose plus one mesh per
## weapon and shield type, so 2000 soldiers take about twenty draw calls. Each
## soldier's looks live in look_tex; where he is and what he does lives in
## pose_tex (see army/crowd.gdshader). The scene calls push_step() four times a
## second with the new positions, the event helpers (swing, fall...) when
## something happens, and frame() every frame.

const SHADER := preload("res://army/crowd.gdshader")
const ALBEDO := preload("res://art/textures/fighter_albedo.png")
const MASK := preload("res://art/textures/fighter_mask.png")
const BLOOD := preload("res://art/textures/blood_splat.png")
const PER_ROW := 64                  # soldiers per row of pose_tex (4 texels each)
const DEBRIS_CAP := 260              # severed limbs kept per kind of part
const BLOOD_CAP := 2400              # blood pools kept on the ground
const NOT_YET := -100.0              # "has not happened" for start times

var count := 0
var looks: Array = []                # FighterLook per soldier
var family := PackedByteArray()
var lost := PackedInt32Array()       # hidden-part bits per soldier
var pose := PackedFloat32Array()
var pose_img: Image
var pose_tex: ImageTexture
var look_tex: ImageTexture
var materials: Array[ShaderMaterial] = []
var layers: Array[MultiMeshInstance3D] = []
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
	pose.resize(_rows * PER_ROW * 4 * 4)
	var look_data := PackedFloat32Array()
	for i in count:
		var s: Soldier = fb.soldiers[i]
		var lk := FighterLook.make(s)
		looks.append(lk)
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
	_build_layers()
	_build_debris()
	_build_blood()


func _base(i: int) -> int:
	return ((i / PER_ROW) * PER_ROW * 4 + (i % PER_ROW) * 4) * 4


func _material(f: int, weapon: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", ALBEDO)
	m.set_shader_parameter("mask_tex", MASK)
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
	materials.append(m)
	return m


func _build_layers() -> void:
	for f in CrowdMesh.FAMILIES.size():
		var meshes := CrowdMesh.family(f)
		var bodies: Array = []
		var by_weapon := {}
		var by_shield := {}
		for i in count:
			if family[i] != f:
				continue
			bodies.append(i)
			var lk: Dictionary = looks[i]
			if lk["weapon"] != "":
				if not by_weapon.has(lk["weapon"]):
					by_weapon[lk["weapon"]] = []
				by_weapon[lk["weapon"]].append(i)
			if lk["shield"] != "":
				if not by_shield.has(lk["shield"]):
					by_shield[lk["shield"]] = []
				by_shield[lk["shield"]].append(i)
		if bodies.is_empty():
			continue
		var body_mat := _material(f, false)
		var gear_mat := _material(f, true)
		_layer(meshes["body"], bodies, body_mat)
		for wid in by_weapon:
			_layer(meshes["weapons"][wid], by_weapon[wid], gear_mat)
		for sid in by_shield:
			if meshes["shields"].has(sid):
				_layer(meshes["shields"][sid], by_shield[sid], body_mat)


func _layer(mesh: ArrayMesh, members: Array, mat: ShaderMaterial) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = members.size()
	for k in members.size():
		var r: int = members[k]
		mm.set_instance_transform(k, Transform3D.IDENTITY)
		mm.set_instance_custom_data(k, Color(float(r / 256), float(r % 256), 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	# The shader moves the soldiers, so Godot can't know where they are: never cull.
	mmi.custom_aabb = AABB(Vector3(-500, -20, -500), Vector3(1000, 60, 1000))
	add_child(mmi)
	layers.append(mmi)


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
func set_detail(i: int, on: bool) -> void:
	pose[_base(i) + 14] = 1.0 if on else 0.0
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
