class_name ConvexPiece
extends RefCounted
## One solid, convex chunk of a low-poly model: a list of flat faces.
##
## "Convex" means it has no dents (a box, a wedge, a barrel). Cutting a convex
## shape with a flat plane always leaves two convex halves, so the slicer can
## stay simple and exact: every cut face is a single flat polygon, and the
## halves can be cut again and again.
##
## Faces are stored counter-clockwise when seen from outside. Godot draws
## clockwise triangles as the front side, so build_mesh() flips the order.

const EPS := 1e-5        # points closer than this to the cut plane count as lying on it
const MIN_CUT := 4e-4    # no slivers thinner than this (0.4 mm): such a cut is skipped
const AREA_EPS := 1e-10  # faces smaller than this (in square metres) are dropped

enum CapMode { RADIAL, PLANAR }


class Face:
	var p := PackedVector3Array()     # corners, counter-clockwise seen from outside
	var uv := PackedVector2Array()    # texture position of each corner
	var n := Vector3.UP               # outward normal
	var has_center := false           # cut faces are drawn as a fan around a centre point,
	var cp := Vector3.ZERO            # so a bone can sit in the middle of the wound
	var cuv := Vector2.ZERO
	var cap := false                  # made by a cut

	func duplicate_face() -> Face:
		var f := Face.new()
		f.p = p.duplicate()
		f.uv = uv.duplicate()
		f.n = n
		f.has_center = has_center
		f.cp = cp
		f.cuv = cuv
		f.cap = cap
		return f


var faces: Array[Face] = []
var cap_tile := Rect2(0, 0, 1, 1)   # atlas UV rectangle painted on new cut faces
var cap_mode := CapMode.RADIAL
var axis_origin := Vector3.ZERO     # the bone line: radial cut faces put their centre on it
var axis_dir := Vector3.DOWN
var kind := "flesh"                 # flesh, metal, wood, straw: decides blood and sparks


# =============================================================== building

## Adds a face. Corners must be counter-clockwise seen from outside.
func add_face(points: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var f := Face.new()
	f.p = points
	f.uv = uvs
	f.n = _newell(points).normalized()
	faces.append(f)


func transformed(xf: Transform3D) -> ConvexPiece:
	var out := _empty_copy()
	var nb := xf.basis.inverse().transposed()
	for f in faces:
		var g := f.duplicate_face()
		for i in g.p.size():
			g.p[i] = xf * g.p[i]
		g.n = (nb * g.n).normalized()
		g.cp = xf * g.cp
		out.faces.append(g)
	out.axis_origin = xf * axis_origin
	out.axis_dir = (xf.basis * axis_dir).normalized()
	return out


# =============================================================== slicing

## Cuts with the plane dot(n, p) = d, where n has length 1.
## Returns [front, back]: front is the part where dot(n, p) > d.
## One of them is null when the plane misses the piece.
func slice(n: Vector3, d: float) -> Array:
	var lo := INF
	var hi := -INF
	for f in faces:
		for q in f.p:
			var s := n.dot(q) - d
			lo = minf(lo, s)
			hi = maxf(hi, s)
	if hi <= MIN_CUT:
		return [null, self]
	if lo >= -MIN_CUT:
		return [self, null]

	var front := _empty_copy()
	var back := _empty_copy()
	var cap_edges: Array = []       # edges of the back half's cut face, [from, to]
	var plane_points: Array[Vector3] = []

	for f in faces:
		var count := f.p.size()
		var ds := PackedFloat64Array()
		ds.resize(count)
		for i in count:
			var s := n.dot(f.p[i]) - d
			ds[i] = 0.0 if absf(s) < EPS else s
		var fp := PackedVector3Array()
		var fuv := PackedVector2Array()
		var fon: Array[bool] = []
		var bp := PackedVector3Array()
		var buv := PackedVector2Array()
		var bon: Array[bool] = []
		for i in count:
			var j := (i + 1) % count
			var di := ds[i]
			var dj := ds[j]
			if di >= 0.0:
				fp.append(f.p[i])
				fuv.append(f.uv[i])
				fon.append(di == 0.0)
			if di <= 0.0:
				bp.append(f.p[i])
				buv.append(f.uv[i])
				bon.append(di == 0.0)
			if (di > 0.0 and dj < 0.0) or (di < 0.0 and dj > 0.0):
				var x := _cross_point(f.p[i], f.uv[i], di, f.p[j], f.uv[j], dj)
				fp.append(x[0])
				fuv.append(x[1])
				fon.append(true)
				bp.append(x[0])
				buv.append(x[1])
				bon.append(true)
		var dc := n.dot(f.cp) - d
		var ff = _clipped_face(f, fp, fuv, fon, f.has_center and dc > EPS)
		if ff != null:
			front.faces.append(ff[0])
		var bf = _clipped_face(f, bp, buv, bon, f.has_center and dc < -EPS)
		if bf != null:
			back.faces.append(bf[0])
			var pts: PackedVector3Array = bf[0].p
			var on: Array[bool] = bf[1]
			for i in pts.size():
				var j := (i + 1) % pts.size()
				if on[i] and on[j]:
					cap_edges.append([pts[j], pts[i]])   # the cut face runs the other way
				if on[i]:
					plane_points.append(pts[i])

	var loop := _chain(cap_edges)
	if loop.size() < 3:
		loop = _hull(plane_points, n)
	if loop.size() < 3 or _newell(loop).length() * 0.5 < AREA_EPS:
		# Nothing sensible to cap (a grazing cut): keep the piece whole.
		return [self, null] if hi > -lo else [null, self]
	back.faces.append(_cap_face(loop, n))
	var rev := loop.duplicate()
	rev.reverse()
	front.faces.append(_cap_face(rev, -n))
	return [front, back]


## Where the edge a-b crosses the plane. Always measured from the point in
## front, so the two faces that share this edge get exactly the same point.
static func _cross_point(pa: Vector3, ua: Vector2, da: float, pb: Vector3, ub: Vector2, db: float) -> Array:
	if da < 0.0:
		return _cross_point(pb, ub, db, pa, ua, da)
	var t := da / (da - db)
	return [pa + (pb - pa) * t, ua + (ub - ua) * t]


## Cleans up a clipped polygon. Returns [Face, on_plane_flags] or null.
func _clipped_face(src: Face, pts: PackedVector3Array, uvs: PackedVector2Array,
		on: Array[bool], keep_center: bool) -> Variant:
	if pts.size() < 3:
		return null
	var cp := PackedVector3Array()
	var cuv := PackedVector2Array()
	var con: Array[bool] = []
	for i in pts.size():
		if cp.size() > 0 and cp[cp.size() - 1] == pts[i]:
			continue
		cp.append(pts[i])
		cuv.append(uvs[i])
		con.append(on[i])
	while cp.size() > 1 and cp[0] == cp[cp.size() - 1]:
		cp.remove_at(cp.size() - 1)
		cuv.remove_at(cuv.size() - 1)
		con.pop_back()
	if cp.size() < 3 or _newell(cp).length() * 0.5 < AREA_EPS:
		return null
	var f := Face.new()
	f.p = cp
	f.uv = cuv
	f.n = src.n
	f.cap = src.cap
	if keep_center:
		f.has_center = true
		f.cp = src.cp
		f.cuv = src.cuv
	return [f, con]


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 1e6), roundi(p.y * 1e6), roundi(p.z * 1e6))


## Joins the cut edges into one closed loop. Returns an empty array if they
## do not join up cleanly (the caller then falls back to a convex hull).
static func _chain(edges: Array) -> PackedVector3Array:
	var loop := PackedVector3Array()
	if edges.size() < 3:
		return loop
	var next := {}
	for e in edges:
		var k := _key(e[0])
		if next.has(k):
			return PackedVector3Array()
		next[k] = e
	var start := _key(edges[0][0])
	var cur: Array = edges[0]
	for i in edges.size():
		loop.append(cur[0])
		var k := _key(cur[1])
		if k == start:
			return loop if loop.size() == edges.size() else PackedVector3Array()
		if not next.has(k):
			return PackedVector3Array()
		cur = next[k]
	return PackedVector3Array()


## Convex hull of points lying in the plane, counter-clockwise around n.
static func _hull(points: Array[Vector3], n: Vector3) -> PackedVector3Array:
	var e1 := _any_perpendicular(n)
	var e2 := n.cross(e1)
	var uniq := {}
	for p in points:
		uniq[_key(p)] = p
	var pts: Array = uniq.values()
	if pts.size() < 3:
		return PackedVector3Array()
	pts.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var au := a.dot(e1)
		var bu := b.dot(e1)
		if absf(au - bu) > 1e-9:
			return au < bu
		return a.dot(e2) < b.dot(e2))
	var lower: Array = []
	for p in pts:
		while lower.size() >= 2 and _turn(lower[-2], lower[-1], p, e1, e2) <= 1e-12:
			lower.pop_back()
		lower.append(p)
	var upper: Array = []
	for i in range(pts.size() - 1, -1, -1):
		var p: Vector3 = pts[i]
		while upper.size() >= 2 and _turn(upper[-2], upper[-1], p, e1, e2) <= 1e-12:
			upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	var out := PackedVector3Array()
	for p in lower + upper:
		out.append(p)
	return out


static func _turn(a: Vector3, b: Vector3, c: Vector3, e1: Vector3, e2: Vector3) -> float:
	var abx := (b - a).dot(e1)
	var aby := (b - a).dot(e2)
	var acx := (c - a).dot(e1)
	var acy := (c - a).dot(e2)
	return abx * acy - aby * acx


static func _any_perpendicular(n: Vector3) -> Vector3:
	var ref := Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.UP
	return (ref - n * ref.dot(n)).normalized()


## The new face where the cut went through: textured so its centre sits on
## the bone line (radial) or simply stretched over the tile (planar).
func _cap_face(loop: PackedVector3Array, normal: Vector3) -> Face:
	var f := Face.new()
	f.p = loop
	f.n = normal
	f.cap = true
	var c := Vector3.ZERO
	for q in loop:
		c += q
	c /= loop.size()
	if cap_mode == CapMode.RADIAL:
		var denom := normal.dot(axis_dir)
		if absf(denom) > 0.15:
			var t := normal.dot(loop[0] - axis_origin) / denom
			var on_axis := axis_origin + axis_dir * t
			if _inside(loop, normal, on_axis):
				c = on_axis
	var e1 := axis_dir - normal * axis_dir.dot(normal)
	if e1.length() < 0.2:
		e1 = Vector3.RIGHT - normal * normal.x
		if e1.length() < 0.2:
			e1 = Vector3.FORWARD - normal * normal.dot(Vector3.FORWARD)
	e1 = e1.normalized()
	var e2 := normal.cross(e1)
	var s_pos := 1e-6
	var s_neg := 1e-6
	var t_pos := 1e-6
	var t_neg := 1e-6
	for q in loop:
		var s := (q - c).dot(e1)
		var t := (q - c).dot(e2)
		s_pos = maxf(s_pos, s)
		s_neg = maxf(s_neg, -s)
		t_pos = maxf(t_pos, t)
		t_neg = maxf(t_neg, -t)
	var uvs := PackedVector2Array()
	for q in loop:
		var s := (q - c).dot(e1)
		var t := (q - c).dot(e2)
		var u := 0.5 + 0.5 * (s / s_pos if s >= 0.0 else s / s_neg)
		var v := 0.5 + 0.5 * (t / t_pos if t >= 0.0 else t / t_neg)
		uvs.append(cap_tile.position + Vector2(u, v) * cap_tile.size)
	f.uv = uvs
	f.has_center = true
	f.cp = c
	f.cuv = cap_tile.position + cap_tile.size * 0.5
	return f


static func _inside(loop: PackedVector3Array, normal: Vector3, p: Vector3) -> bool:
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		if (b - a).cross(p - a).dot(normal) <= 1e-9:
			return false
	return true


func _empty_copy() -> ConvexPiece:
	var c := ConvexPiece.new()
	c.cap_tile = cap_tile
	c.cap_mode = cap_mode
	c.axis_origin = axis_origin
	c.axis_dir = axis_dir
	c.kind = kind
	return c


# =============================================================== measuring

static func _newell(points: PackedVector3Array) -> Vector3:
	var nrm := Vector3.ZERO
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		nrm.x += (a.y - b.y) * (a.z + b.z)
		nrm.y += (a.z - b.z) * (a.x + b.x)
		nrm.z += (a.x - b.x) * (a.y + b.y)
	return nrm


## Volume in cubic metres (positive when the faces point outwards).
func volume() -> float:
	var v := 0.0
	for f in faces:
		for i in range(1, f.p.size() - 1):
			v += f.p[0].dot(f.p[i].cross(f.p[i + 1]))
	return v / 6.0


## Every corner once (for collision shapes).
func points() -> PackedVector3Array:
	var uniq := {}
	for f in faces:
		for q in f.p:
			uniq[_key(q)] = q
	var out := PackedVector3Array()
	for q in uniq.values():
		out.append(q)
	return out


func center() -> Vector3:
	var pts := points()
	if pts.is_empty():
		return Vector3.ZERO
	var c := Vector3.ZERO
	for q in pts:
		c += q
	return c / pts.size()


func aabb() -> AABB:
	var pts := points()
	if pts.is_empty():
		return AABB()
	var box := AABB(pts[0], Vector3.ZERO)
	for q in pts:
		box = box.expand(q)
	return box


## The cut faces (wounds) of this piece: [[centre, normal, area], ...]
func cap_faces() -> Array:
	var out: Array = []
	for f in faces:
		if f.cap:
			out.append([f.cp, f.n, _newell(f.p).length() * 0.5])
	return out


## True when every edge is shared by exactly two faces running opposite ways
## (no holes). Used by the tests.
func is_watertight() -> bool:
	var edges := {}
	for f in faces:
		for i in f.p.size():
			var a := str(_key(f.p[i]))
			var b := str(_key(f.p[(i + 1) % f.p.size()]))
			var k := a + ">" + b
			edges[k] = edges.get(k, 0) + 1
	for k: String in edges:
		if edges[k] != 1:
			return false
		var ab := k.split(">")
		if edges.get(ab[1] + ">" + ab[0], 0) != 1:
			return false
	return true


# =============================================================== drawing

func build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for f in faces:
		var m := f.p.size()
		if f.has_center:
			for i in m:
				var j := (i + 1) % m
				_tri(verts, norms, uvs, f.n, f.cp, f.cuv, f.p[j], f.uv[j], f.p[i], f.uv[i])
		else:
			for i in range(1, m - 1):
				_tri(verts, norms, uvs, f.n, f.p[0], f.uv[0], f.p[i + 1], f.uv[i + 1], f.p[i], f.uv[i])
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _tri(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array,
		n: Vector3, a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2) -> void:
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(n)
	norms.append(n)
	norms.append(n)
	uvs.append(ua)
	uvs.append(ub)
	uvs.append(uc)
