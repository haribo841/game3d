class_name ShapeKit
extends RefCounted
## Builds the convex pieces that every model is made of: boxes that may
## taper, prisms and pyramids, textured with tiles from the atlas
## (art/textures/fighter_albedo.png, positions in data/atlas_layout.gd).
## Cut faces ("cap_..." tiles) come from the small atlas instead
## (art/textures/wounds.png, data/wound_layout.gd).
##
## Directions used everywhere: +Y is up, models face -Z (forward), +X is
## the model's right hand side.


## UV rectangle (0..1) of an atlas tile, pulled in by half a pixel so the
## blocky texture filter never picks up the neighbouring tile.
static func tile_uv(tile_name: String) -> Rect2:
	# "@7" is a placeholder for "slot 7": the crowd shader picks the real tile
	# per soldier (see army/crowd_mesh.gd). Its UVs run from 8 to 9 in u.
	if tile_name.begins_with("@"):
		return Rect2(float(tile_name.substr(1)) + 1.02, 0.02, 0.96, 0.96)
	# Cut faces live on the small atlas; their u runs from -2 to -1 so the
	# shaders know to read that one (fighter/atlas.gdshaderinc).
	if WoundLayout.CAPS.has(tile_name):
		var c: Rect2i = WoundLayout.CAPS[tile_name]
		var cs := Vector2(WoundLayout.SIZE)
		var r := Rect2((Vector2(c.position) + Vector2(0.5, 0.5)) / cs, (Vector2(c.size) - Vector2.ONE) / cs)
		r.position.x -= 2.0
		return r
	if not AtlasLayout.TILES.has(tile_name):
		push_error("ShapeKit: no tile called '%s'" % tile_name)
		return Rect2(0, 0, 0.001, 0.001)
	var r: Rect2i = AtlasLayout.TILES[tile_name]
	var size := Vector2(AtlasLayout.SIZE)
	return Rect2((Vector2(r.position) + Vector2(0.5, 0.5)) / size, (Vector2(r.size) - Vector2.ONE) / size)


## A box whose bottom and top may differ in size (a "tapered box").
## bottom, top: Rect2(x0, z0, width, depth) at heights y0 and y1 (y1 > y0).
## tiles: face -> tile name, or [tile name, true] to mirror it left-right.
##        faces: "front" (-Z), "back" (+Z), "left" (-X), "right" (+X), "top", "bottom".
##        A missing face uses tiles["all"].
static func hexa(bottom: Rect2, top: Rect2, y0: float, y1: float, tiles: Dictionary) -> ConvexPiece:
	var bx0 := bottom.position.x
	var bx1 := bottom.end.x
	var bz0 := bottom.position.y
	var bz1 := bottom.end.y
	var tx0 := top.position.x
	var tx1 := top.end.x
	var tz0 := top.position.y
	var tz1 := top.end.y
	var b_lf := Vector3(bx0, y0, bz0)
	var b_rf := Vector3(bx1, y0, bz0)
	var b_rb := Vector3(bx1, y0, bz1)
	var b_lb := Vector3(bx0, y0, bz1)
	var t_lf := Vector3(tx0, y1, tz0)
	var t_rf := Vector3(tx1, y1, tz0)
	var t_rb := Vector3(tx1, y1, tz1)
	var t_lb := Vector3(tx0, y1, tz1)
	var piece := ConvexPiece.new()
	# Each face: bottom-left, bottom-right, top-right, top-left as seen from outside.
	_quad(piece, [b_rf, b_lf, t_lf, t_rf], _tile_of(tiles, "front"))
	_quad(piece, [b_lb, b_rb, t_rb, t_lb], _tile_of(tiles, "back"))
	_quad(piece, [b_rb, b_rf, t_rf, t_rb], _tile_of(tiles, "right"))
	_quad(piece, [b_lf, b_lb, t_lb, t_lf], _tile_of(tiles, "left"))
	_quad(piece, [t_lb, t_rb, t_rf, t_lf], _tile_of(tiles, "top"))
	_quad(piece, [b_rb, b_lb, b_lf, b_rf], _tile_of(tiles, "bottom"))
	return piece


## A box centred on the Y axis: half sizes (x, z) at the bottom and top.
static func limb(bottom_half: Vector2, top_half: Vector2, y0: float, y1: float, tiles: Dictionary) -> ConvexPiece:
	return hexa(Rect2(-bottom_half.x, -bottom_half.y, bottom_half.x * 2, bottom_half.y * 2),
			Rect2(-top_half.x, -top_half.y, top_half.x * 2, top_half.y * 2), y0, y1, tiles)


## A straight prism: the convex outline `poly` (points (x, z)) is pushed up
## from y0 to y1. scale_top shrinks the outline at the top (1, 1 = straight).
static func prism(poly: PackedVector2Array, y0: float, y1: float, scale_top: Vector2,
		side_tile: String, top_tile: String, bottom_tile: String) -> ConvexPiece:
	var pts := _ccw_from_above(poly)
	var piece := ConvexPiece.new()
	var count := pts.size()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in pts:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var top3 := PackedVector3Array()
	var bot3 := PackedVector3Array()
	for q in pts:
		top3.append(Vector3(q.x * scale_top.x, y1, q.y * scale_top.y))
		bot3.append(Vector3(q.x, y0, q.y))
	var side := tile_uv(side_tile)
	for i in count:
		var j := (i + 1) % count
		_quad(piece, [bot3[i], bot3[j], top3[j], top3[i]], [side, false])
	# Top: seen from above with the front (-Z) at the top of the picture.
	var tr := tile_uv(top_tile)
	var tuv := PackedVector2Array()
	for q in pts:
		tuv.append(tr.position + Vector2((q.x - lo.x) / maxf(hi.x - lo.x, 1e-6),
				(q.y - lo.y) / maxf(hi.y - lo.y, 1e-6)) * tr.size)
	piece.add_face(top3, tuv)
	# Bottom: the same outline, reversed so it faces down.
	var br := tile_uv(bottom_tile)
	var b_pts := PackedVector3Array()
	var buv := PackedVector2Array()
	for i in range(count - 1, -1, -1):
		var q := pts[i]
		b_pts.append(bot3[i])
		buv.append(br.position + Vector2((hi.x - q.x) / maxf(hi.x - lo.x, 1e-6),
				(q.y - lo.y) / maxf(hi.y - lo.y, 1e-6)) * br.size)
	piece.add_face(b_pts, buv)
	return piece


## A pyramid: the convex outline at y0, all sides meeting at a point at y1.
static func pyramid(poly: PackedVector2Array, y0: float, apex: Vector3, side_tile: String,
		bottom_tile: String) -> ConvexPiece:
	var pts := _ccw_from_above(poly)
	var piece := ConvexPiece.new()
	var count := pts.size()
	var side := tile_uv(side_tile)
	for i in count:
		var j := (i + 1) % count
		var a := Vector3(pts[i].x, y0, pts[i].y)
		var b := Vector3(pts[j].x, y0, pts[j].y)
		var uv := PackedVector2Array([
			Vector2(side.position.x, side.end.y), Vector2(side.end.x, side.end.y),
			Vector2(side.position.x + side.size.x * 0.5, side.position.y)])
		piece.add_face(PackedVector3Array([a, b, apex]), uv)
	var br := tile_uv(bottom_tile)
	var b_pts := PackedVector3Array()
	var buv := PackedVector2Array()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in pts:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	for i in range(count - 1, -1, -1):
		var q := pts[i]
		b_pts.append(Vector3(q.x, y0, q.y))
		buv.append(br.position + Vector2((hi.x - q.x) / maxf(hi.x - lo.x, 1e-6),
				(q.y - lo.y) / maxf(hi.y - lo.y, 1e-6)) * br.size)
	piece.add_face(b_pts, buv)
	return piece


## A regular polygon outline (for barrels, round shields, shafts).
static func ngon(sides: int, radius_x: float, radius_z: float, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		var a := turn + TAU * i / sides
		out.append(Vector2(cos(a) * radius_x, sin(a) * radius_z))
	return out


## Sets what a cut through this piece looks like and how it behaves.
static func finish(piece: ConvexPiece, cap_tile: String, kind: String, radial := true,
		axis_origin := Vector3.ZERO, axis_dir := Vector3.DOWN) -> ConvexPiece:
	piece.cap_tile = tile_uv(cap_tile)
	piece.kind = kind
	piece.cap_mode = ConvexPiece.CapMode.RADIAL if radial else ConvexPiece.CapMode.PLANAR
	piece.axis_origin = axis_origin
	piece.axis_dir = axis_dir.normalized()
	return piece


# ----------------------------------------------------------------- helpers

static func _tile_of(tiles: Dictionary, face: String) -> Array:
	var t = tiles.get(face, tiles.get("all", ""))
	var tile_name := ""
	var flip := false
	if t is Array:
		tile_name = t[0]
		flip = t[1]
	else:
		tile_name = t
	return [tile_uv(tile_name), flip]


static func _quad(piece: ConvexPiece, corners: Array, tile: Array) -> void:
	var r: Rect2 = tile[0]
	var u0 := r.position.x
	var u1 := r.end.x
	if tile[1]:
		var tmp := u0
		u0 = u1
		u1 = tmp
	var pts := PackedVector3Array([corners[0], corners[1], corners[2], corners[3]])
	var uvs := PackedVector2Array([Vector2(u0, r.end.y), Vector2(u1, r.end.y),
			Vector2(u1, r.position.y), Vector2(u0, r.position.y)])
	# Drop a corner where two meet (a box that tapers to an edge).
	var clean := PackedVector3Array()
	var clean_uv := PackedVector2Array()
	for i in 4:
		var q := pts[i]
		if clean.size() > 0 and clean[clean.size() - 1].distance_to(q) < 1e-7:
			continue
		if i == 3 and clean[0].distance_to(q) < 1e-7:
			continue
		clean.append(q)
		clean_uv.append(uvs[i])
	if clean.size() >= 3:
		piece.add_face(clean, clean_uv)


## Points (x, z) ordered so the top face winds counter-clockwise seen from above.
static func _ccw_from_above(poly: PackedVector2Array) -> PackedVector2Array:
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	var out := poly.duplicate()
	# In (x, z) a negative signed area is counter-clockwise around +Y.
	if area > 0.0:
		out.reverse()
	return out


# ----------------------------------------------------------------- hulls

## The convex hull of a set of points, as a piece with flat faces.
## Triangles drawn = 2 x corners - 4 (any closed convex shape), so a shape's
## triangle budget fixes how many corners it may have: 8 corners = 12
## triangles (a box), 14 corners = 24 triangles.
##
## Textures are put on like on a box: each face takes the tile of the side it
## faces most (front, back, left, right, top, bottom), stretched over `ref`, a
## box in the piece's space (the piece's own size if `ref` is empty). `ref`
## may also be a dictionary side -> box, with "all" for the rest, so a small
## piece (an eye, a nose) can show its own patch of a bigger part's tile.
## `bias` makes a side win more often, e.g. {"front": 1.5} for a face.
static func hull(points: PackedVector3Array, tiles: Dictionary, ref = null, bias := {}, key := "") -> ConvexPiece:
	var loops := hull_loops(points, key)
	var piece := ConvexPiece.new()
	if loops.is_empty():
		push_error("ShapeKit.hull: flat or too few points")
		return piece
	var own := AABB(points[0], Vector3.ZERO)
	for q in points:
		own = own.expand(q)
	# Which side each face shows is kept with the faces for that key, so the
	# same face shows the same tile on every soldier, whatever his build.
	var sides: PackedStringArray = _sides_cache.get(key, PackedStringArray()) if key != "" else PackedStringArray()
	var new_sides := sides.size() != loops.size()
	if new_sides:
		sides.resize(loops.size())
	var per_side := {}            # side -> [box, tile]
	for k in loops.size():
		var loop: PackedInt32Array = loops[k]
		var poly := PackedVector3Array()
		poly.resize(loop.size())
		for j in loop.size():
			poly[j] = points[loop[j]]
		var n := ConvexPiece._newell(poly).normalized()
		if new_sides:
			sides[k] = facing(n, bias)
		var side := sides[k]
		var bt: Array = per_side.get(side, [])
		if bt.is_empty():
			var box: AABB = own
			if ref is AABB and (ref as AABB).size != Vector3.ZERO:
				box = ref
			elif ref is Dictionary:
				box = ref[side] if ref.has(side) else ref.get("all", own)
			bt = [box, _tile_of(tiles, side)]
			per_side[side] = bt
		var f := ConvexPiece.Face.new()
		f.p = poly
		f.uv = _box_uvs(poly, side, bt[0], bt[1])
		f.n = n
		piece.faces.append(f)
	if new_sides and key != "":
		_sides_cache[key] = sides
	return piece


static var _sides_cache := {}
static var _loops_cache := {}

## The faces of the hull as loops of point indices. With a key, the faces
## found last time for that key are used again if they still fit these points
## (same shape, other proportions), which is much quicker than a new hull.
static func hull_loops(points: PackedVector3Array, key := "") -> Array:
	if key != "":
		var old = _loops_cache.get(key)
		if old != null and old[0] == points.size() and _loops_fit(points, old[1]):
			return old[1]
	var loops := _hull_index_loops(points)
	if key != "" and not loops.is_empty():
		_loops_cache[key] = [points.size(), loops]
		_sides_cache.erase(key)
	return loops


## True when every loop is flat and no point lies in front of any face
## (so the loops are still the convex hull of these points).
static func _loops_fit(points: PackedVector3Array, loops: Array) -> bool:
	var used := {}
	for loop: PackedInt32Array in loops:
		var poly := PackedVector3Array()
		for i in loop:
			poly.append(points[i])
			used[i] = true
		var nn := ConvexPiece._newell(poly)
		if nn.length() < 1e-9:
			return false
		var n := nn.normalized()
		var d := n.dot(poly[0])
		for q in poly:
			if absf(n.dot(q) - d) > 2e-5:
				return false
		for q in points:
			if n.dot(q) - d > 1e-5:
				return false
	return used.size() == points.size()


## Which side of a box a face with normal n faces most.
static func facing(n: Vector3, bias := {}) -> String:
	var best := ""
	var best_v := -INF
	for side in ["front", "back", "right", "left", "top", "bottom"]:
		var v := 0.0
		match side:
			"front": v = -n.z
			"back": v = n.z
			"right": v = n.x
			"left": v = -n.x
			"top": v = n.y
			"bottom": v = -n.y
		v *= float(bias.get(side, 1.0))
		if v > best_v + 1e-6:
			best_v = v
			best = side
	return best


## Texture positions for a face, as if it were that side of the box `box`
## (the same way round as hexa() puts tiles on).
static func _box_uvs(poly: PackedVector3Array, side: String, box: AABB, tile: Array) -> PackedVector2Array:
	var r: Rect2 = tile[0]
	var lo := box.position
	var hi := box.end
	var size := Vector3(maxf(box.size.x, 1e-6), maxf(box.size.y, 1e-6), maxf(box.size.z, 1e-6))
	# u = (pu - from_u) * su, v = (pv - from_v) * sv on two axes of the box.
	var au := 0
	var av := 1
	var fu := 0.0
	var fv := hi.y
	var su := 1.0
	var sv := -1.0 / size.y
	match side:
		"front":
			au = 0; fu = hi.x; su = -1.0 / size.x
		"back":
			au = 0; fu = lo.x; su = 1.0 / size.x
		"right":
			au = 2; fu = hi.z; su = -1.0 / size.z
		"left":
			au = 2; fu = lo.z; su = 1.0 / size.z
		"top":
			au = 0; fu = lo.x; su = 1.0 / size.x
			av = 2; fv = lo.z; sv = 1.0 / size.z
		"bottom":
			au = 0; fu = hi.x; su = -1.0 / size.x
			av = 2; fv = lo.z; sv = 1.0 / size.z
	var flip: bool = tile[1]
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in poly.size():
		var q := poly[i]
		var u := clampf((q[au] - fu) * su, 0.0, 1.0)
		var v := clampf((q[av] - fv) * sv, 0.0, 1.0)
		if flip:
			u = 1.0 - u
		out[i] = r.position + Vector2(u * r.size.x, v * r.size.y)
	return out


## Points on an ellipse around the Y axis at height y: n corners, half widths
## rx (sideways) and rz (front to back), centre c. turn = 0 puts a corner
## straight in front (-Z); PI / n puts a flat side there.
static func ring(n: int, y: float, rx: float, rz: float, turn := 0.0, c := Vector2.ZERO) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var a := turn + TAU * i / n
		out.append(Vector3(c.x + rx * sin(a), y, c.y - rz * cos(a)))
	return out


## Corners of a box (8 corners, 12 triangles), bottom and top as Rect2(x, z, w, d).
static func box_points(bottom: Rect2, top: Rect2, y0: float, y1: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(bottom.position.x, y0, bottom.position.y), Vector3(bottom.end.x, y0, bottom.position.y),
		Vector3(bottom.end.x, y0, bottom.end.y), Vector3(bottom.position.x, y0, bottom.end.y),
		Vector3(top.position.x, y1, top.position.y), Vector3(top.end.x, y1, top.position.y),
		Vector3(top.end.x, y1, top.end.y), Vector3(top.position.x, y1, top.end.y)])


## The faces of the convex hull of `points`, each a flat polygon (a loop of
## point indices, counter-clockwise seen from outside). Corners that would make
## a dent (or lie inside) are left out. Empty if the points are flat.
static func _hull_index_loops(points: PackedVector3Array) -> Array:
	var tris := _hull_tris(points)
	if tris.is_empty():
		return []
	# Faces that lie in one plane become one polygon.
	var count := tris.size()
	var plane: Array[Plane] = []
	for t: Vector3i in tris:
		plane.append(Plane(points[t.x], points[t.y], points[t.z]))
	var group := PackedInt32Array()
	group.resize(count)
	for i in count:
		group[i] = i
	var edge_owner := {}
	for i in count:
		var t: Vector3i = tris[i]
		for e in [[t.x, t.y], [t.y, t.z], [t.z, t.x]]:
			edge_owner[Vector2i(e[0], e[1])] = i
	for i in count:
		var t: Vector3i = tris[i]
		for e in [[t.x, t.y], [t.y, t.z], [t.z, t.x]]:
			var j: int = edge_owner.get(Vector2i(e[1], e[0]), -1)
			if j < 0 or j == i:
				continue
			var tj: Vector3i = tris[j]
			var far := 0.0
			for k in [tj.x, tj.y, tj.z]:
				far = maxf(far, absf(plane[i].distance_to(points[k])))
			if far < 2e-5 and plane[i].normal.dot(plane[j].normal) > 0.9999:
				_union(group, i, j)
	var members := {}
	for i in count:
		var g := _find(group, i)
		if not members.has(g):
			members[g] = []
		members[g].append(i)
	var out: Array = []
	for g in members:
		var edges := {}
		for i: int in members[g]:
			var t: Vector3i = tris[i]
			for e in [[t.x, t.y], [t.y, t.z], [t.z, t.x]]:
				edges[Vector2i(e[0], e[1])] = true
		var next := {}
		for e: Vector2i in edges:
			if not edges.has(Vector2i(e.y, e.x)):
				next[e.x] = e.y
		if next.size() < 3:
			continue
		var start: int = next.keys()[0]
		var poly := PackedInt32Array()
		var cur := start
		for guard in next.size() + 1:
			poly.append(cur)
			cur = next[cur]
			if cur == start:
				break
		out.append(poly)
	return out


static func _find(group: PackedInt32Array, i: int) -> int:
	while group[i] != i:
		group[i] = group[group[i]]
		i = group[i]
	return i


static func _union(group: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(group, a)
	var rb := _find(group, b)
	if ra != rb:
		group[maxi(ra, rb)] = mini(ra, rb)


## Triangles of the convex hull (indices into points), counter-clockwise seen
## from outside. Simple incremental hull: fine for the few dozen corners a
## low-poly piece has.
static func _hull_tris(pts: PackedVector3Array) -> Array:
	var n := pts.size()
	if n < 4:
		return []
	const EPS := 1e-6
	# A first tetrahedron from points far apart.
	var i0 := 0
	var i1 := -1
	var best := -1.0
	for i in n:
		var d := pts[i].distance_squared_to(pts[i0])
		if d > best:
			best = d
			i1 = i
	var i2 := -1
	best = -1.0
	var dir := (pts[i1] - pts[i0]).normalized()
	for i in n:
		var v := pts[i] - pts[i0]
		var d := (v - dir * v.dot(dir)).length_squared()
		if d > best:
			best = d
			i2 = i
	var i3 := -1
	best = -1.0
	var nrm := (pts[i1] - pts[i0]).cross(pts[i2] - pts[i0]).normalized()
	for i in n:
		var d := absf((pts[i] - pts[i0]).dot(nrm))
		if d > best:
			best = d
			i3 = i
	if best < EPS:
		return []
	var tris: Array = []
	var inside := (pts[i0] + pts[i1] + pts[i2] + pts[i3]) * 0.25
	for t in [Vector3i(i0, i1, i2), Vector3i(i0, i2, i3), Vector3i(i0, i3, i1), Vector3i(i1, i3, i2)]:
		tris.append(_outward(pts, t, inside))
	for p in n:
		if p == i0 or p == i1 or p == i2 or p == i3:
			continue
		var seen: Array[int] = []
		for k in tris.size():
			var t: Vector3i = tris[k]
			var fn := (pts[t.y] - pts[t.x]).cross(pts[t.z] - pts[t.x])
			var l := fn.length()
			if l < 1e-12:
				continue
			if (fn / l).dot(pts[p] - pts[t.x]) > EPS:
				seen.append(k)
		if seen.is_empty():
			continue
		var edges := {}
		for k in seen:
			var t: Vector3i = tris[k]
			edges[Vector2i(t.x, t.y)] = true
			edges[Vector2i(t.y, t.z)] = true
			edges[Vector2i(t.z, t.x)] = true
		var keep: Array = []
		for k in tris.size():
			if not seen.has(k):
				keep.append(tris[k])
		for e: Vector2i in edges:
			if not edges.has(Vector2i(e.y, e.x)):
				keep.append(Vector3i(e.x, e.y, p))
		tris = keep
	return tris


static func _outward(pts: PackedVector3Array, t: Vector3i, inside: Vector3) -> Vector3i:
	var fn := (pts[t.y] - pts[t.x]).cross(pts[t.z] - pts[t.x])
	if fn.dot(pts[t.x] - inside) < 0.0:
		return Vector3i(t.x, t.z, t.y)
	return t
