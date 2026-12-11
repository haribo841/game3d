class_name SliceLink
extends RefCounted
## Ties two pieces together at one point (a joint, a grip, a shield strap).
## After a cut, each link goes to whichever half its point ended up in, so
## anything no longer tied to the body falls off.

var a: SlicePiece
var b: SlicePiece
var pa := Vector3.ZERO    # the shared point, in a's own space
var pb := Vector3.ZERO    # the same point, in b's own space


static func join(piece_a: SlicePiece, point_a: Vector3, piece_b: SlicePiece, point_b: Vector3) -> SliceLink:
	var l := SliceLink.new()
	l.a = piece_a
	l.b = piece_b
	l.pa = point_a
	l.pb = point_b
	piece_a.links.append(l)
	piece_b.links.append(l)
	return l


func other(p: SlicePiece) -> SlicePiece:
	return b if p == a else a


func point_on(p: SlicePiece) -> Vector3:
	return pa if p == a else pb


func replace(old: SlicePiece, new_piece: SlicePiece) -> void:
	if a == old:
		a = new_piece
	elif b == old:
		b = new_piece


## Removes this link from both pieces.
func cut() -> void:
	if is_instance_valid(a):
		a.links.erase(self)
	if is_instance_valid(b):
		b.links.erase(self)
