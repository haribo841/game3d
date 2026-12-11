class_name Effects
extends Node3D
## Blood sprays, bleeding stumps, sparks and blood pools on the floor.

const SPLAT := preload("res://art/textures/blood_splat.png")
const MAX_POOLS := 160

var floor_y := 0.0
var _drop_mesh: BoxMesh
var _spark_mesh: BoxMesh
var _pool_mat: StandardMaterial3D
var _pools: Array[MeshInstance3D] = []
var _pool_count := 0
var _clock := 0.0
var _expiring: Array = []       # [node, time to remove it]
var _later: Array = []          # [time, position, size] of pools still to appear


func _ready() -> void:
	_drop_mesh = BoxMesh.new()
	_drop_mesh.size = Vector3(0.03, 0.03, 0.03)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.vertex_color_use_as_albedo = true
	_drop_mesh.material = dm
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.02, 0.02, 0.02)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	_spark_mesh.material = sm
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.albedo_texture = SPLAT
	_pool_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_pool_mat.alpha_scissor_threshold = 0.5
	_pool_mat.roughness = 0.35
	_pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


## A burst of blood droplets flying out along dir.
func blood_burst(pos: Vector3, dir: Vector3, amount := 1.0) -> void:
	var p := _particles(_drop_mesh, int(18 * amount) + 6, 0.9)
	p.position = pos
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.spread = 32.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.4 * clampf(amount, 0.6, 1.6)
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.color = Color(0.55, 0.02, 0.02)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.7, 0.04, 0.03))
	ramp.set_color(1, Color(0.35, 0.0, 0.0))
	p.color_ramp = ramp
	p.emitting = true
	# Pools appear where the blood lands.
	var land := Vector3(pos.x, floor_y, pos.z) + Vector3(dir.x, 0, dir.z).limit_length(1.0) * 0.5
	var n := 1 + int(amount)
	for i in n:
		var at := land + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
		_later.append([_clock + 0.35 + 0.15 * i, at, randf_range(0.25, 0.5) * clampf(amount, 0.5, 1.5)])


## Blood pumping out of a cut for a few seconds, moving with the stump.
func stump_bleed(target: Node3D, local_pos: Vector3, local_dir: Vector3, seconds := 2.5) -> void:
	if not is_instance_valid(target):
		return
	var p := Bleeder.new()
	p.effects = self
	p.seconds = seconds
	p.mesh = _drop_mesh
	p.amount = 40
	p.lifetime = 0.7
	p.local_coords = false
	p.position = local_pos
	p.direction = local_dir.normalized()
	p.spread = 14.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.color = Color(0.5, 0.02, 0.02)
	target.add_child(p)
	p.emitting = true


## Sparks when steel meets steel.
func sparks(pos: Vector3, dir: Vector3) -> void:
	var p := _particles(_spark_mesh, 16, 0.35)
	p.position = pos
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -6, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.6))
	ramp.set_color(1, Color(1.0, 0.45, 0.1))
	p.color_ramp = ramp
	p.emitting = true
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.4)
	flash.light_energy = 2.0
	flash.omni_range = 2.5
	flash.position = pos
	add_child(flash)
	_expire(flash, 0.08)


## A flat pool of blood on the floor.
func blood_pool(pos: Vector3, size := 0.4) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.orientation = PlaneMesh.FACE_Y
	mi.mesh = qm
	mi.material_override = _pool_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_pool_count += 1
	mi.position = Vector3(pos.x, floor_y + 0.004 + 0.0004 * (_pool_count % 20), pos.z)
	mi.rotation.y = randf() * TAU
	_pools.append(mi)
	while _pools.size() > MAX_POOLS:
		var old: MeshInstance3D = _pools.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_pools.clear()
	_expiring.clear()
	_later.clear()


func _expire(node: Node, seconds: float) -> void:
	_expiring.append([node, _clock + seconds])


func _process(delta: float) -> void:
	_clock += delta
	var keep: Array = []
	for e in _expiring:
		if not is_instance_valid(e[0]):
			continue
		if _clock >= e[1]:
			(e[0] as Node).queue_free()
		else:
			keep.append(e)
	_expiring = keep
	var wait: Array = []
	for l in _later:
		if _clock >= l[0]:
			blood_pool(l[1], l[2])
		else:
			wait.append(l)
	_later = wait


func _particles(mesh: Mesh, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	add_child(p)
	_expire(p, life + 0.6)
	return p


## Blood for a fresh cut: a spray from both cut faces, and a stump that keeps
## bleeding if one half is still on a body.
func on_cut(piece: SlicePiece, twin: SlicePiece, _plane: Plane) -> void:
	if not piece.bleeds():
		sparks(piece.to_global(piece.data.center()), Vector3.UP)
		return
	for half in [piece, twin]:
		var caps: Array = (half as SlicePiece).data.cap_faces()
		if caps.is_empty():
			continue
		var cap: Array = caps[caps.size() - 1]
		var at: Vector3 = (half as SlicePiece).to_global(cap[0])
		var dir: Vector3 = ((half as SlicePiece).global_basis * cap[1]).normalized()
		blood_burst(at, dir + Vector3.UP * 0.3, 1.2)
		var seconds := 2.8 if half.holder is FighterModel else 1.2
		stump_bleed(half, cap[0], cap[1], seconds)


## Blood running from a stump: stops after `seconds`, drips on the floor, and
## disappears together with the piece it is attached to.
class Bleeder extends CPUParticles3D:
	var effects: Effects
	var seconds := 2.5
	var _t := 0.0
	var _next_drip := 0.4

	func _process(delta: float) -> void:
		_t += delta
		if _t > seconds and emitting:
			emitting = false
		if _t > seconds + 1.0:
			queue_free()
			return
		if _t >= _next_drip and _t < seconds and is_instance_valid(effects):
			_next_drip += 0.5
			var g := global_position
			effects.blood_pool(Vector3(g.x, effects.floor_y, g.z)
					+ Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15)), randf_range(0.12, 0.28))
