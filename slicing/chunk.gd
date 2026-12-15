class_name Chunk
extends RigidBody3D
## Pieces that were cut off and now fall and tumble with physics.

const DENSITY := 1000.0          # kg per cubic metre, about the same as a body

var pieces: Array[SlicePiece] = []
var born_msec := 0


func _init() -> void:
	collision_layer = 2
	collision_mask = 1 | 2
	born_msec = Time.get_ticks_msec()
	linear_damp = 0.05
	angular_damp = 0.4
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.9
	physics_material_override.bounce = 0.1


func add_piece(p: SlicePiece, with_shape := true) -> void:
	pieces.append(p)
	p.holder = self
	if not with_shape:
		return
	var cs := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = p.data.points()
	cs.shape = convex
	add_child(cs)
	cs.transform = p.transform
	p.shape = cs


func remove_piece(p: SlicePiece) -> void:
	pieces.erase(p)
	if p.shape != null:
		p.shape.queue_free()
		p.shape = null


## Call after a piece's shape changed (it was cut).
func refresh_piece(p: SlicePiece) -> void:
	if p.shape != null:
		var convex := ConvexPolygonShape3D.new()
		convex.points = p.data.points()
		p.shape.shape = convex
		p.shape.transform = p.transform


func update_mass() -> void:
	var v := 0.0
	var smallest := INF
	for p in pieces:
		var pv := maxf(p.data.volume(), 0.0)
		v += pv
		smallest = minf(smallest, pv)
	mass = clampf(v * DENSITY, 0.05, 300.0)
	continuous_cd = v < 0.0004


func velocity_at(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - global_position)


## The biggest group of pieces stays in this body when it is cut apart.
func main_component(comps: Array) -> int:
	var best := 0
	var best_v := -1.0
	for i in comps.size():
		var v := 0.0
		for p: SlicePiece in comps[i]:
			v += p.data.volume()
		if v > best_v:
			best_v = v
			best = i
	return best


## Keeps collision shapes for only the n biggest pieces (Dominika's debris
## rule: at most three simple shapes per body). The rest are still drawn.
func limit_shapes(n: int) -> void:
	if pieces.size() <= n:
		return
	var order := pieces.duplicate()
	order.sort_custom(func(a: SlicePiece, b: SlicePiece) -> bool: return a.data.volume() > b.data.volume())
	for i in range(n, order.size()):
		var p: SlicePiece = order[i]
		if p.shape != null:
			p.shape.queue_free()
			p.shape = null


## How many collision shapes this body has.
func shape_count() -> int:
	var n := 0
	for p in pieces:
		if p.shape != null:
			n += 1
	return n
