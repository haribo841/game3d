class_name SliceWorld
extends Node3D
## Cuts sliceable models with flat planes at any angle.
##
## A model is a "holder" (a FighterModel or a Chunk) with a list of pieces.
## After a cut, the pieces are grouped by their links; every group that is
## no longer tied to the main part falls off as a new Chunk with physics.

signal cut_made(piece: SlicePiece, twin: SlicePiece, plane: Plane)

var holders: Array[Node] = []
var chunks: Array[Chunk] = []
var max_chunks := 140            # the oldest chunks disappear past this
var chunk_parent: Node3D = self  # where new chunks are added
var detached := 0                # how many groups have fallen off so far

# Dominika's debris rules (stage 2), used in big battles. 0 / false = off.
var max_active := 0              # physics debris bodies kept moving (battle: 32); the oldest go to shared drawing
var max_shapes := 0              # collision shapes per debris body (battle: 3, for its biggest pieces)
var bake_asleep := false         # debris that has come to rest goes to shared drawing (bake_chunk)
var bake_cap_tris := 150000      # the oldest shared batches go past this many triangles
var baked_chunks := 0            # how many debris bodies went to shared drawing

const BAKED_SHADER := preload("res://slicing/baked.gdshader")
const BATCH_TRIS := 3000         # triangles per shared batch
const TINT_ROWS := 512           # fighters' colour sets kept for shared debris
const TINTS := ["skin", "hair", "cloth", "cloth2", "leather", "metal", "wood"]

var _batches: Array = []         # {"node", "kind", "v", "n", "uv", "uv2", "tris"}
var _open := {}                  # kind ("body", "marks") -> the batch being filled
var _baked_tris := 0
var _tint_img: Image
var _tint_tex: ImageTexture
var _tint_rows := {}             # ShaderMaterial -> row in _tint_img
var _row_owner: Array = []       # row -> ShaderMaterial
var _next_row := 0
var _baked_mat: ShaderMaterial


func add_holder(h: Node) -> void:
	if not holders.has(h):
		holders.append(h)


func all_pieces() -> Array[SlicePiece]:
	var out: Array[SlicePiece] = []
	for h in holders:
		if is_instance_valid(h):
			out.append_array(h.pieces)
	return out


## Cuts every piece the plane goes through (or only the pieces in `only`).
## push: how hard the halves are pushed apart, in metres per second.
## Returns how many pieces were cut.
func cut(plane: Plane, only: Array = [], push := 1.0) -> int:
	var list: Array = only if not only.is_empty() else all_pieces()
	var touched := {}
	var made := 0
	for piece: SlicePiece in list:
		if not is_instance_valid(piece) or piece.data == null or not piece.is_inside_tree():
			continue
		var xf := piece.global_transform
		var n_local := xf.basis.transposed() * plane.normal
		var len := n_local.length()
		if len < 1e-9:
			continue
		var d_local := (plane.d - plane.normal.dot(xf.origin)) / len
		n_local /= len
		var halves := piece.data.slice(n_local, d_local)
		if halves[0] == null or halves[1] == null:
			continue
		var twin := _split(piece, halves[0], halves[1], n_local, d_local)
		touched[piece.holder] = true
		made += 1
		cut_made.emit(piece, twin, plane)
	for h in touched.keys():
		if is_instance_valid(h):
			settle(h, plane, push)
	return made


## Re-groups a holder's pieces and drops whatever is no longer attached.
func settle(holder: Node, plane := Plane(Vector3.UP, 0.0), push := 0.0) -> void:
	var comps := components(holder.pieces)
	var main: int = holder.main_component(comps)
	for i in comps.size():
		if i != main:
			detach(holder, comps[i], plane, push)
	if holder is Chunk:
		var ch := holder as Chunk
		if ch.pieces.is_empty():
			chunks.erase(ch)
			ch.queue_free()
		else:
			ch.update_mass()
	elif holder.has_method("after_settle"):
		holder.after_settle()


## Groups pieces that are tied together (directly or through others).
static func components(pieces: Array) -> Array:
	var seen := {}
	var out: Array = []
	for p: SlicePiece in pieces:
		if seen.has(p):
			continue
		var comp: Array[SlicePiece] = []
		var stack: Array[SlicePiece] = [p]
		seen[p] = true
		while not stack.is_empty():
			var q: SlicePiece = stack.pop_back()
			comp.append(q)
			for l in q.links:
				var o := l.other(q)
				if is_instance_valid(o) and o.holder == q.holder and not seen.has(o):
					seen[o] = true
					stack.append(o)
		out.append(comp)
	return out


## Moves a group of pieces into a new physics chunk.
func detach(from: Node, comp: Array, plane := Plane(Vector3.UP, 0.0), push := 0.0) -> Chunk:
	var center := Vector3.ZERO
	var total := 0.0
	for p: SlicePiece in comp:
		var v := maxf(p.data.volume(), 1e-9)
		center += p.to_global(p.data.center()) * v
		total += v
	center /= total
	var vel: Vector3 = from.velocity_at(center) if from.has_method("velocity_at") else Vector3.ZERO
	var chunk := Chunk.new()
	chunk.name = "Chunk"
	chunk_parent.add_child(chunk)
	chunk.global_position = center
	# With max_shapes only the biggest pieces get a collision shape.
	var shaped := {}
	if max_shapes > 0:
		var order := comp.duplicate()
		order.sort_custom(func(a: SlicePiece, b: SlicePiece) -> bool: return a.data.volume() > b.data.volume())
		for k in mini(max_shapes, order.size()):
			shaped[order[k]] = true
	for p: SlicePiece in comp:
		from.remove_piece(p)
		p.reparent(chunk, true)
		chunk.add_piece(p, max_shapes <= 0 or shaped.has(p))
	chunk.update_mass()
	var away := 1.0 if plane.distance_to(center) >= 0.0 else -1.0
	chunk.linear_velocity = vel + plane.normal * away * push + Vector3.UP * push * 0.25
	chunk.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.5 + push * 2.0)
	chunks.append(chunk)
	add_holder(chunk)
	detached += 1
	_limit_chunks()
	return chunk


func _split(piece: SlicePiece, front: ConvexPiece, back: ConvexPiece, n_local: Vector3, d_local: float) -> SlicePiece:
	return split(piece, front, back, n_local, d_local)


## Splits a piece in two along a plane in its own space: it keeps the front
## half, a new twin next to it gets the back half. Links, the anchor and
## marks (wound marks laid on it, see FighterModel.add_mark) go to the half
## they are in; a mark the cut goes through is thrown away.
static func split(piece: SlicePiece, front: ConvexPiece, back: ConvexPiece, n_local: Vector3, d_local: float) -> SlicePiece:
	piece.set_data(front)
	var twin := piece.make_twin()
	twin.set_data(back)
	piece.get_parent().add_child(twin)
	twin.transform = piece.transform
	twin.last_pos = piece.last_pos
	if piece.anchor:
		if n_local.dot(piece.anchor_point) - d_local < 0.0:
			piece.anchor = false
			twin.anchor = true
	var keep: Array[SliceLink] = []
	for l in piece.links:
		if n_local.dot(l.point_on(piece)) - d_local < 0.0:
			l.replace(piece, twin)
			twin.links.append(l)
		else:
			keep.append(l)
	piece.links = keep
	for c in piece.get_children():
		if c is MeshInstance3D and c.has_meta("mark"):
			var mi := c as MeshInstance3D
			var d := n_local.dot(mi.position) - d_local
			if absf(d) < mi.get_aabb().size.length() * 0.3:
				piece.remove_child(mi)
				mi.free()
			elif d < 0.0:
				mi.reparent(twin, false)
	piece.holder.add_piece(twin)
	if piece.holder is Chunk:
		(piece.holder as Chunk).refresh_piece(piece)
	return twin


func _limit_chunks() -> void:
	chunks = chunks.filter(func(c: Chunk) -> bool: return is_instance_valid(c))
	while chunks.size() > max_chunks:
		var old: Chunk = chunks.pop_front()
		remove_chunk(old)


func remove_chunk(c: Chunk) -> void:
	if not is_instance_valid(c):
		return
	for p in c.pieces:
		p.unlink_all()
	holders.erase(c)
	chunks.erase(c)
	c.queue_free()


## Removes every chunk (for a reset).
func clear_chunks() -> void:
	for c in chunks.duplicate():
		remove_chunk(c)
	chunks.clear()
	clear_baked()


# ============================================================ debris rules

func _physics_process(_dt: float) -> void:
	if max_active <= 0 and not bake_asleep:
		return
	limit_active()
	if bake_asleep:
		var now := Time.get_ticks_msec()
		for c in chunks.duplicate():
			if not is_instance_valid(c):
				continue
			var age: int = now - (c as Chunk).born_msec
			if age > 600 and (c.sleeping or (age > 6000 and c.linear_velocity.length() < 0.05)):
				bake_chunk(c)


## Keeps at most max_active debris bodies moving: the oldest go to shared
## drawing where they are (or, if they can't, stop moving).
func limit_active() -> void:
	if max_active <= 0:
		return
	chunks = chunks.filter(func(c: Chunk) -> bool: return is_instance_valid(c))
	var guard := chunks.size()
	while chunks.size() > max_active and guard > 0:
		guard -= 1
		var old: Chunk = chunks[0]
		if not bake_chunk(old):
			chunks.pop_front()
			holders.erase(old)
			old.freeze = true


## Moves a debris body into the shared drawing: copies of its pieces (and
## their marks), where they lie, are added to a few big meshes shared by all
## debris, and the physics body goes away. Returns false if some piece has
## a material the shared drawing does not know (it stays as it was).
func bake_chunk(c: Chunk) -> bool:
	if not is_instance_valid(c) or c.is_queued_for_deletion():
		return false
	var rows := {}
	for p in c.pieces:
		var row := _row_of(p.material_override)
		if row < 0:
			return false
		rows[p] = row
	for p in c.pieces:
		if p.mesh != null and p.mesh.get_surface_count() > 0:
			_append("body", p.mesh, p.global_transform, rows[p])
		for m in p.get_children():
			if m is MeshInstance3D and m.has_meta("mark"):
				_append("marks", (m as MeshInstance3D).mesh, (m as MeshInstance3D).global_transform, 0)
	for p in c.pieces:
		p.unlink_all()
	holders.erase(c)
	chunks.erase(c)
	c.queue_free()
	baked_chunks += 1
	_flush()
	return true


## Triangles in the shared debris drawing now.
func baked_triangles() -> int:
	return _baked_tris


func _row_of(mat: Material) -> int:
	if not mat is ShaderMaterial or (mat as ShaderMaterial).shader != FighterModel.SHADER:
		return -1
	if _tint_rows.has(mat):
		return _tint_rows[mat]
	if _tint_img == null:
		_tint_img = Image.create(8, TINT_ROWS, false, Image.FORMAT_RGBA8)
		_row_owner.resize(TINT_ROWS)
	var row := _next_row
	_next_row = (_next_row + 1) % TINT_ROWS
	if _row_owner[row] != null:
		_tint_rows.erase(_row_owner[row])
	_row_owner[row] = mat
	_tint_rows[mat] = row
	for k in TINTS.size():
		var v = (mat as ShaderMaterial).get_shader_parameter("tint_" + TINTS[k])
		var col := Color(1, 1, 1)
		if v is Color:
			col = v
		elif v is Vector3:
			col = Color(v.x, v.y, v.z)
		_tint_img.set_pixel(k, row, col)
	if _tint_tex == null:
		_tint_tex = ImageTexture.create_from_image(_tint_img)
	else:
		_tint_tex.update(_tint_img)
	return row


func _append(kind: String, mesh: Mesh, xf: Transform3D, row: int) -> void:
	var arrs := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV]
	var b: Dictionary = _open.get(kind, {})
	if b.is_empty() or int(b["tris"]) + verts.size() / 3 > BATCH_TRIS:
		b = {"node": null, "kind": kind, "v": PackedVector3Array(), "n": PackedVector3Array(),
				"uv": PackedVector2Array(), "uv2": PackedVector2Array(), "tris": 0, "dirty": true}
		_open[kind] = b
		_batches.append(b)
	var nb := xf.basis.inverse().transposed()
	var r2 := Vector2(float(row), 0.0)
	# Packed arrays are values: take them out, add to them, put them back.
	var bv: PackedVector3Array = b["v"]
	var bn: PackedVector3Array = b["n"]
	var buv: PackedVector2Array = b["uv"]
	var buv2: PackedVector2Array = b["uv2"]
	b["v"] = PackedVector3Array()
	b["n"] = PackedVector3Array()
	b["uv"] = PackedVector2Array()
	b["uv2"] = PackedVector2Array()
	for i in verts.size():
		bv.append(xf * verts[i])
		bn.append((nb * norms[i]).normalized())
		buv.append(uvs[i])
		buv2.append(r2)
	b["v"] = bv
	b["n"] = bn
	b["uv"] = buv
	b["uv2"] = buv2
	b["tris"] = int(b["tris"]) + verts.size() / 3
	b["dirty"] = true
	_baked_tris += verts.size() / 3


## Rebuilds the batches that changed, and drops the oldest past the cap.
func _flush() -> void:
	while _baked_tris > bake_cap_tris and _batches.size() > 1:
		var old: Dictionary = _batches.pop_front()
		_baked_tris -= int(old["tris"])
		if old["node"] != null:
			(old["node"] as Node).queue_free()
		if _open.get(old["kind"]) == old:
			_open.erase(old["kind"])
	for b in _batches:
		if not b["dirty"]:
			continue
		b["dirty"] = false
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b["v"]
		arr[Mesh.ARRAY_NORMAL] = b["n"]
		arr[Mesh.ARRAY_TEX_UV] = b["uv"]
		arr[Mesh.ARRAY_TEX_UV2] = b["uv2"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if b["node"] == null:
			var mi := MeshInstance3D.new()
			mi.name = "SharedDebris"
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _shared_material() if b["kind"] == "body" else FighterModel.mark_material()
			chunk_parent.add_child(mi)
			b["node"] = mi
		(b["node"] as MeshInstance3D).mesh = mesh


func _shared_material() -> ShaderMaterial:
	if _baked_mat == null:
		_baked_mat = ShaderMaterial.new()
		_baked_mat.shader = BAKED_SHADER
		AtlasTextures.apply(_baked_mat)
	_baked_mat.set_shader_parameter("tint_tex", _tint_tex)
	return _baked_mat


## Removes the shared debris drawing (for a reset).
func clear_baked() -> void:
	for b in _batches:
		if b["node"] != null:
			(b["node"] as Node).queue_free()
	_batches.clear()
	_open.clear()
	_baked_tris = 0
