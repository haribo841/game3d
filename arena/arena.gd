class_name Arena
extends Node3D
## The fighting pit: Quake-style stone floor, brick walls, iron trim and
## flickering torches, built from boxes in code.
##
## Sizes are in metres. The pit floor is at y = 0 and the pit is 16 x 16.

const FLOOR := preload("res://art/textures/arena_floor.png")
const WALL := preload("res://art/textures/arena_wall.png")
const TRIM := preload("res://art/textures/arena_trim.png")
const PILLAR := preload("res://art/textures/arena_pillar.png")
const WOOD := preload("res://art/textures/arena_wood.png")

const HALF := 8.0            # half the width of the pit
const WALL_H := 2.4          # height of the pit wall
const TERRACE_Y := 2.65      # floor of the ring of seats around the pit

var torches: Array[Torch] = []
var environment: Environment


func _ready() -> void:
	_build()


func _build() -> void:
	_make_environment()
	var floor_m := _mat(FLOOR, 0.5)
	var wall_m := _mat(WALL, 0.5)
	var trim_m := _mat(TRIM, 0.5)
	var pillar_m := _mat(PILLAR, 0.5)
	var wood_m := _mat(WOOD, 0.5)
	# Pit floor (and a bit under the walls).
	_box(Vector3(0, -0.5, 0), Vector3(2 * HALF + 2, 1, 2 * HALF + 2), floor_m, true)
	# Pit walls with an iron band on top.
	for s in [-1.0, 1.0]:
		_box(Vector3(0, WALL_H / 2, s * (HALF + 0.5)), Vector3(2 * HALF + 2, WALL_H, 1), wall_m, true)
		_box(Vector3(s * (HALF + 0.5), WALL_H / 2, 0), Vector3(1, WALL_H, 2 * HALF), wall_m, true)
		_box(Vector3(0, WALL_H + 0.12, s * (HALF + 0.45)), Vector3(2 * HALF + 2.2, 0.26, 1.3), trim_m, true)
		_box(Vector3(s * (HALF + 0.45), WALL_H + 0.12, 0), Vector3(1.3, 0.26, 2 * HALF + 2.2), trim_m, true)
	# Terrace around the pit and the tall outer walls.
	for s in [-1.0, 1.0]:
		_box(Vector3(0, TERRACE_Y - 0.5, s * 10.5), Vector3(26, 1, 4), floor_m, false)
		_box(Vector3(s * 10.5, TERRACE_Y - 0.5, 0), Vector3(4, 1, 17), floor_m, false)
		_box(Vector3(0, TERRACE_Y + 2.6, s * 13), Vector3(27, 5.2, 1), wall_m, false)
		_box(Vector3(s * 13, TERRACE_Y + 2.6, 0), Vector3(1, 5.2, 25), wall_m, false)
	# Pillars on the terrace.
	for i in range(-2, 3):
		for s in [-1.0, 1.0]:
			_box(Vector3(i * 5.0, TERRACE_Y + 2.2, s * 12.2), Vector3(1.0, 4.4, 0.8), pillar_m, false)
			_box(Vector3(s * 12.2, TERRACE_Y + 2.2, i * 5.0), Vector3(0.8, 4.4, 1.0), pillar_m, false)
	# Corner pillars in the pit, each with a torch.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(sx * (HALF - 0.45), 1.7, sz * (HALF - 0.45))
			_box(c, Vector3(0.9, 3.4, 0.9), pillar_m, true)
			var torch := Torch.new()
			add_child(torch)
			torch.position = Vector3(sx * (HALF - 1.0), 2.2, sz * (HALF - 1.0))
			torch.rotation.y = atan2(-sx, -sz)
			torches.append(torch)
	# A big wooden gate in the north wall and one in the south wall.
	for s in [-1.0, 1.0]:
		_box(Vector3(0, 1.25, s * (HALF + 0.02)), Vector3(3.0, 2.5, 0.12), wood_m, false)
		_box(Vector3(0, 2.55, s * (HALF + 0.02)), Vector3(3.4, 0.18, 0.18), trim_m, false)
	# Team banners on the outer walls.
	for side in 2:
		var colour: Color = FighterLook.TEAM_CLOTH[side]
		var x := -6.0 if side == 0 else 6.0
		for z in [-1.0, 1.0]:
			var banner := _box(Vector3(x, TERRACE_Y + 2.7, z * 12.45), Vector3(1.4, 3.2, 0.06), _flat(colour), false)
			banner.name = "Banner"
	# Moonlight from above, so the far side of the pit is not pitch black.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.66, 0.86)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 30.0
	add_child(moon)
	moon.rotation_degrees = Vector3(-62, 35, 0)


func _make_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.03, 0.03)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.52, 0.42, 0.34)
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.09, 0.07, 0.06)
	environment.fog_density = 0.02
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)


## A textured material that repeats every 1 / scale metres in world space.
static func _mat(tex: Texture2D, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.roughness = 1.0
	m.metallic_specular = 0.0
	return m


static func _flat(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 1.0
	m.metallic_specular = 0.0
	return m


func _box(center: Vector3, size: Vector3, mat: Material, collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		body.position = center
		add_child(body)
	return mi
