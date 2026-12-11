extends SceneTree
## Headless tests for the mesh slicer.
## Run: godot --headless --path . --script res://tests/slicer_tests.gd

var failures := 0
var checks := 0
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 99
	_test_box_basics()
	_test_single_cuts()
	_test_degenerate_cuts()
	_test_repeated_cuts()
	_test_other_shapes()
	_test_cap_texture()
	_test_mesh_winding()
	print("slicer tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)


func box(w := 0.3, h := 0.5, d := 0.2) -> ConvexPiece:
	var p := ShapeKit.limb(Vector2(w / 2, d / 2), Vector2(w / 2, d / 2), -h, 0.0, {"all": "skin"})
	return ShapeKit.finish(p, "cap_limb", "flesh")


func tapered() -> ConvexPiece:
	var p := ShapeKit.limb(Vector2(0.05, 0.06), Vector2(0.08, 0.07), -0.45, 0.04, {"all": "leg_trousers"})
	return ShapeKit.finish(p, "cap_limb", "flesh")


func random_plane_through(piece: ConvexPiece) -> Array:
	var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	var box_aabb := piece.aabb()
	var p := box_aabb.position + Vector3(rng.randf(), rng.randf(), rng.randf()) * box_aabb.size
	return [n, n.dot(p)]


func is_convex(piece: ConvexPiece) -> bool:
	var pts := piece.points()
	for f in piece.faces:
		var d := f.n.dot(f.p[0])
		for q in pts:
			if f.n.dot(q) - d > 1e-4:
				return false
	return true


func _test_box_basics() -> void:
	var b := box()
	check(absf(b.volume() - 0.3 * 0.5 * 0.2) < 1e-6, "box volume %f" % b.volume())
	check(b.is_watertight(), "box is watertight")
	check(is_convex(b), "box is convex")
	check(b.points().size() == 8, "box has 8 corners")
	var t := tapered()
	check(t.volume() > 0.0, "tapered box volume is positive")
	check(t.is_watertight(), "tapered box is watertight")


func _test_single_cuts() -> void:
	for i in 300:
		var b := tapered() if i % 2 == 0 else box()
		var v := b.volume()
		var pl := random_plane_through(b)
		var halves := b.slice(pl[0], pl[1])
		if halves[0] == null or halves[1] == null:
			continue
		var f: ConvexPiece = halves[0]
		var k: ConvexPiece = halves[1]
		check(absf(f.volume() + k.volume() - v) < 1e-6, "cut %d keeps the volume (%f vs %f)" % [i, f.volume() + k.volume(), v])
		check(f.volume() > 0.0 and k.volume() > 0.0, "cut %d: both halves have volume" % i)
		check(f.is_watertight() and k.is_watertight(), "cut %d: halves are watertight" % i)
		check(is_convex(f) and is_convex(k), "cut %d: halves are convex" % i)
		var n: Vector3 = pl[0]
		var d: float = pl[1]
		for q in f.points():
			if n.dot(q) - d < -1e-4:
				check(false, "cut %d: front half has a point behind the plane" % i)
				break
		for q in k.points():
			if n.dot(q) - d > 1e-4:
				check(false, "cut %d: back half has a point in front of the plane" % i)
				break
		check(f.cap_faces().size() == 1 and k.cap_faces().size() == 1, "cut %d: one wound face each" % i)


func _test_degenerate_cuts() -> void:
	var b := box(0.2, 0.2, 0.2)   # cube from y=-0.2 to 0, x and z from -0.1 to 0.1
	var v := b.volume()
	# Plane far away: nothing happens.
	var r := b.slice(Vector3.UP, 5.0)
	check(r[0] == null and r[1] == b, "plane above misses")
	r = b.slice(Vector3.UP, -5.0)
	check(r[0] == b and r[1] == null, "plane below misses")
	# Plane on a face: nothing happens.
	r = b.slice(Vector3.UP, 0.0)
	check(r[0] == null and r[1] == b, "plane on the top face does not cut")
	# Diagonal plane through four corners (x = z).
	var n := Vector3(1, 0, -1).normalized()
	r = b.slice(n, 0.0)
	check(r[0] != null and r[1] != null, "diagonal cut through corners works")
	if r[0] != null and r[1] != null:
		check(absf(r[0].volume() - v / 2) < 1e-6 and absf(r[1].volume() - v / 2) < 1e-6, "diagonal halves are equal")
		check(r[0].is_watertight() and r[1].is_watertight(), "diagonal halves are watertight")
	# Plane through one edge and the opposite edge (a wedge cut).
	n = Vector3(0, 1, 1).normalized()
	r = b.slice(n, n.dot(Vector3(0, -0.1, 0)))
	check(r[0] != null and r[1] != null, "edge-to-edge cut works")
	if r[0] != null and r[1] != null:
		check(absf(r[0].volume() + r[1].volume() - v) < 1e-6, "edge-to-edge cut keeps the volume")
		check(r[0].is_watertight() and r[1].is_watertight(), "edge-to-edge halves are watertight")
	# A cut only 0.1 mm from a face is skipped (no slivers).
	r = b.slice(Vector3.UP, -0.0001)
	check(r[1] == b and r[0] == null, "sliver cut is skipped")
	# Plane through a single corner only: no cut.
	n = Vector3(1, 1, 1).normalized()
	r = b.slice(n, n.dot(Vector3(0.1, 0, 0.1)))
	check(r[0] == null and r[1] == b, "plane touching one corner does not cut")


func _test_repeated_cuts() -> void:
	var pieces: Array = [tapered()]
	var total := (pieces[0] as ConvexPiece).volume()
	var made := 0
	for i in 250:
		var idx := rng.randi_range(0, pieces.size() - 1)
		var p: ConvexPiece = pieces[idx]
		var pl := random_plane_through(p)
		var halves := p.slice(pl[0], pl[1])
		if halves[0] == null or halves[1] == null:
			continue
		pieces[idx] = halves[0]
		pieces.append(halves[1])
		made += 1
	var sum := 0.0
	var tight := true
	var convex := true
	for p: ConvexPiece in pieces:
		sum += p.volume()
		tight = tight and p.is_watertight()
		convex = convex and is_convex(p)
	check(made > 150, "repeated cuts happened (%d)" % made)
	check(absf(sum - total) < total * 1e-4, "volume kept after %d cuts (%f vs %f)" % [made, sum, total])
	check(tight, "all pieces still watertight after repeated cuts")
	check(convex, "all pieces still convex after repeated cuts")


func _test_other_shapes() -> void:
	var oct := ShapeKit.ngon(8, 0.3, 0.3)
	var area := 0.5 * 8 * 0.3 * 0.3 * sin(TAU / 8)
	var pr := ShapeKit.prism(oct, 0.0, 0.05, Vector2.ONE, "shield_rim", "shield_round", "shield_back")
	check(absf(pr.volume() - area * 0.05) < 1e-6, "octagon prism volume")
	check(pr.is_watertight(), "prism is watertight")
	var py := ShapeKit.pyramid(ShapeKit.ngon(4, 0.02, 0.01), 0.0, Vector3(0, 0.2, 0), "blade", "metal_plain")
	check(py.volume() > 0.0, "pyramid volume is positive")
	check(py.is_watertight(), "pyramid is watertight")
	var tilted := pr.transformed(Transform3D(Basis(Vector3(1, 2, 3).normalized(), 0.7), Vector3(1, 2, 3)))
	check(absf(tilted.volume() - pr.volume()) < 1e-6, "moving a piece keeps its volume")
	var halves := tilted.slice(Vector3.UP, tilted.center().y)
	check(halves[0] != null and halves[1] != null, "tilted prism can be cut")
	if halves[0] != null:
		check(absf(halves[0].volume() + halves[1].volume() - pr.volume()) < 1e-6, "tilted prism cut keeps volume")


func _test_cap_texture() -> void:
	var b := tapered()
	var r := b.slice(Vector3(0.2, 1, 0.1).normalized(), -0.2)
	var tile := ShapeKit.tile_uv("cap_limb")
	var grown := tile.grow(1e-5)
	var ok := true
	for half: ConvexPiece in r:
		for f in half.faces:
			if f.cap:
				for uv in f.uv:
					ok = ok and grown.has_point(uv)
				ok = ok and f.has_center
				ok = ok and f.cuv.distance_to(tile.get_center()) < 1e-5
	check(ok, "wound faces use the wound tile with the bone in the middle")


func _test_mesh_winding() -> void:
	var b := tapered()
	var r := b.slice(Vector3(0.3, 1, -0.2).normalized(), -0.15)
	for half: ConvexPiece in r:
		var mesh := half.build_mesh()
		check(mesh.get_surface_count() == 1, "mesh has one surface")
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ok := verts.size() % 3 == 0 and verts.size() > 0
		for i in range(0, verts.size(), 3):
			var c := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i])
			# Godot draws clockwise triangles as front faces.
			if c.length() > 1e-12 and c.dot(norms[i]) >= 0.0:
				ok = false
		check(ok, "mesh triangles wind clockwise around their normals")
