class_name Battlefield
extends Node3D
## The open field for army battles: grass with trampled earth, a ring of far
## hills, trees and rocks around the edges, team banners behind each army,
## an overcast late-afternoon light. All low-poly with pixel textures.

const GRASS := preload("res://art/textures/field_grass.png")
const DIRT := preload("res://art/textures/field_dirt.png")
const BLEND := preload("res://art/textures/field_blend.png")
const ROCK := preload("res://art/textures/field_rock.png")
const BARK := preload("res://art/textures/field_bark.png")
const LEAVES := preload("res://art/textures/field_leaves.png")
const HILLS := preload("res://art/textures/field_hills.png")
const WOOD := preload("res://art/textures/arena_wood.png")
const GROUND_SHADER := preload("res://army/ground.gdshader")
const SIZE := 520.0

var environment: Environment
var sun: DirectionalLight3D
var _rng := RandomNumberGenerator.new()


## half_width / half_depth: how far the armies stand from the middle.
func build(half_width: float, half_depth: float, seed_value: int) -> void:
	_rng.seed = seed_value
	_ground(half_depth)
	_light()
	_hills()
	var keep_x := half_width + 14.0
	var keep_z := half_depth + 16.0
	_trees(keep_x, keep_z)
	_rocks(keep_x, keep_z)
	_banners(half_width, half_depth)


func _ground(half_depth: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter("grass_tex", GRASS)
	mat.set_shader_parameter("dirt_tex", DIRT)
	mat.set_shader_parameter("blend_tex", BLEND)
	mat.set_shader_parameter("battle_half_depth", half_depth)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE, 1.0, SIZE)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	add_child(body)


func _light() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.43, 0.42, 0.40)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.58, 0.56, 0.52)
	environment.ambient_light_energy = 0.75
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.43, 0.42, 0.40)
	environment.fog_density = 0.0065
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)


## A ring of low hills far away, so the world does not end at a line.
func _hills() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var r0 := SIZE * 0.42
	var r1 := SIZE * 0.5
	var heights: Array[float] = []
	for i in n:
		heights.append(_rng.randf_range(10.0, 34.0))
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var h0: float = heights[i]
		var h1: float = heights[(i + 1) % n]
		var in0 := Vector3(cos(a0) * r0, -1.0, sin(a0) * r0)
		var in1 := Vector3(cos(a1) * r0, -1.0, sin(a1) * r0)
		var top0 := Vector3(cos(a0) * r1, h0, sin(a0) * r1)
		var top1 := Vector3(cos(a1) * r1, h1, sin(a1) * r1)
		var u0 := float(i) * 4.0
		var u1 := float(i + 1) * 4.0
		# Facing the middle of the field.
		st.set_uv(Vector2(u0, 0))
		st.add_vertex(top0)
		st.set_uv(Vector2(u1, 0))
		st.add_vertex(top1)
		st.set_uv(Vector2(u1, 3))
		st.add_vertex(in1)
		st.set_uv(Vector2(u0, 0))
		st.add_vertex(top0)
		st.set_uv(Vector2(u1, 3))
		st.add_vertex(in1)
		st.set_uv(Vector2(u0, 3))
		st.add_vertex(in0)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = HILLS
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _trees(keep_x: float, keep_z: float) -> void:
	var bark := Arena._mat(BARK, 0.5)
	var leaves := Arena._mat(LEAVES, 0.35)
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 2000:
		tries += 1
		var p := Vector3(_rng.randf_range(-SIZE * 0.38, SIZE * 0.38), 0, _rng.randf_range(-SIZE * 0.38, SIZE * 0.38))
		if absf(p.x) < keep_x and absf(p.z) < keep_z:
			continue
		placed += 1
		var tree := Node3D.new()
		tree.position = p
		tree.rotation.y = _rng.randf() * TAU
		var s := _rng.randf_range(0.8, 1.4)
		tree.scale = Vector3(s, s * _rng.randf_range(0.9, 1.2), s)
		add_child(tree)
		var trunk := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.16
		cyl.bottom_radius = 0.26
		cyl.height = 3.2
		cyl.radial_segments = 6
		cyl.rings = 1
		trunk.mesh = cyl
		trunk.material_override = bark
		trunk.position = Vector3(0, 1.6, 0)
		tree.add_child(trunk)
		# Two or three stacked blocky cones of leaves.
		var layers := _rng.randi_range(2, 3)
		for k in layers:
			var crown := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 2.0 - k * 0.5
			cone.height = 2.4
			cone.radial_segments = 6
			cone.rings = 1
			crown.mesh = cone
			crown.material_override = leaves
			crown.position = Vector3(0, 2.9 + k * 1.2, 0)
			crown.rotation.y = k * 0.5
			tree.add_child(crown)


func _rocks(keep_x: float, keep_z: float) -> void:
	var rock := Arena._mat(ROCK, 0.6)
	var placed := 0
	var tries := 0
	while placed < 60 and tries < 2000:
		tries += 1
		var p := Vector3(_rng.randf_range(-SIZE * 0.4, SIZE * 0.4), 0, _rng.randf_range(-SIZE * 0.4, SIZE * 0.4))
		if absf(p.x) < keep_x - 6.0 and absf(p.z) < keep_z - 4.0:
			continue
		placed += 1
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var r := _rng.randf_range(0.4, 1.6)
		sphere.radius = r
		sphere.height = r * _rng.randf_range(0.9, 1.5)
		sphere.radial_segments = 6
		sphere.rings = 3
		mi.mesh = sphere
		mi.material_override = rock
		mi.position = p + Vector3(0, r * 0.25, 0)
		mi.rotation = Vector3(_rng.randf() * 0.4, _rng.randf() * TAU, _rng.randf() * 0.4)
		mi.scale = Vector3(1.0, _rng.randf_range(0.6, 1.0), _rng.randf_range(0.8, 1.3))
		add_child(mi)


## A row of tall team banners behind each army.
func _banners(half_width: float, half_depth: float) -> void:
	var wood := Arena._mat(WOOD, 1.0)
	for side in 2:
		var z := (half_depth + 9.0) * (1.0 if side == 0 else -1.0)
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = FighterLook.TEAM_CLOTH[side]
		cloth.roughness = 1.0
		cloth.metallic_specular = 0.0
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		var n := maxi(2, int(half_width / 18.0))
		for k in n:
			var x := lerpf(-half_width * 0.8, half_width * 0.8, float(k) / maxf(1.0, n - 1.0))
			var pole := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.12, 5.0, 0.12)
			pole.mesh = box
			pole.material_override = wood
			pole.position = Vector3(x, 2.5, z)
			add_child(pole)
			var flag := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(1.1, 1.8)
			flag.mesh = q
			flag.material_override = cloth
			flag.position = Vector3(x + 0.6, 3.9, z)
			add_child(flag)
