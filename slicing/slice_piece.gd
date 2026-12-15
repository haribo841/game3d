class_name SlicePiece
extends MeshInstance3D
## One convex chunk of a sliceable model, drawn as a mesh. Pieces are tied
## together with SliceLinks; SliceWorld cuts them.

var data: ConvexPiece
var part_id := ""                 # body part ("left_upper_arm"); "" for gear and props
var sub_id := ""                  # a smaller part of it that can come off alone ("right_finger_index",
                                  # "left_eye", "nose"); "" for the part's main piece
var gear_id := ""                 # armour pieces: which armour ("helm")
var tag := "body"                 # body, armor, weapon, shield, prop
var anchor := false               # feet: what a standing body stands on
var anchor_point := Vector3.ZERO  # the sole; after a cut only the half holding it stays an anchor
var links: Array[SliceLink] = []
var holder: Node = null           # the FighterModel or Chunk this piece belongs to
var shape: CollisionShape3D = null   # its collision shape while inside a Chunk
var last_pos := Vector3.ZERO      # world position last physics frame (to guess its speed)


func set_data(d: ConvexPiece) -> void:
	data = d
	mesh = d.build_mesh()


func bleeds() -> bool:
	return data != null and data.kind == "flesh"


## A new, empty piece with the same settings (for the other half of a cut).
func make_twin() -> SlicePiece:
	var t := SlicePiece.new()
	t.name = name + "_cut"
	t.part_id = part_id
	t.sub_id = sub_id
	t.gear_id = gear_id
	t.tag = tag
	t.anchor_point = anchor_point
	t.holder = holder
	t.material_override = material_override
	t.cast_shadow = cast_shadow
	return t


## Unties this piece from everything (before it is deleted).
func unlink_all() -> void:
	for l in links.duplicate():
		l.cut()
	links.clear()
