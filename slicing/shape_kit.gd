class_name ShapeKit
extends RefCounted
## Builds the convex pieces that every model is made of: boxes that may
## taper, prisms and pyramids, textured with tiles from the atlas
## (art/textures/fighter_albedo.png, positions in data/atlas_layout.gd).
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
