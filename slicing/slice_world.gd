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
	for p: SlicePiece in comp:
		from.remove_piece(p)
		p.reparent(chunk, true)
		chunk.add_piece(p)
	chunk.update_mass()
	var away := 1.0 if plane.distance_to(center) >= 0.0 else -1.0
	chunk.linear_velocity = vel + plane.normal * away * push + Vector3.UP * push * 0.25
	chunk.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.5 + push * 2.0)
	chunks.append(chunk)
	add_holder(chunk)
	_limit_chunks()
	return chunk


func _split(piece: SlicePiece, front: ConvexPiece, back: ConvexPiece, n_local: Vector3, d_local: float) -> SlicePiece:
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
