class_name WoundLayout
extends RefCounted
## Where each field sits on art/textures/wounds.png, the small atlas (written by
## tools/make_textures.py, the marks drawn by tools/make_wounds.py).

const SIZE := Vector2i(256, 256)

## Marks: wounds on the body, damage on gear. See-through round the mark.
const TILES := {
	"graze": Rect2i(0, 112, 32, 32),
	"cut": Rect2i(32, 112, 32, 32),
	"gash": Rect2i(64, 112, 32, 32),
	"stab": Rect2i(96, 112, 32, 32),
	"bruise": Rect2i(128, 112, 32, 32),
	"stump": Rect2i(160, 112, 32, 32),
	"dent": Rect2i(192, 112, 32, 32),
	"hole": Rect2i(224, 112, 32, 32),
	"scratch": Rect2i(0, 144, 32, 32),
	"rings": Rect2i(32, 144, 32, 32),
	"slash": Rect2i(64, 144, 32, 32),
	"score": Rect2i(96, 144, 32, 32),
	"crack": Rect2i(128, 144, 32, 32),
	"socket": Rect2i(160, 144, 32, 32),
	"blood": Rect2i(192, 144, 32, 32),
	"bone": Rect2i(224, 144, 32, 32),
}

## Cut-through faces (cross-sections), with a 4-pixel repeated edge round each.
## Their alpha says which colour group tints them: 255 - group index * 8.
const CAPS := {
	"cap_cloth": Rect2i(220, 4, 32, 32),
	"cap_head": Rect2i(4, 4, 64, 64),
	"cap_leather": Rect2i(4, 76, 32, 32),
	"cap_limb": Rect2i(76, 4, 64, 64),
	"cap_metal": Rect2i(44, 76, 32, 32),
	"cap_straw": Rect2i(84, 76, 32, 32),
	"cap_torso": Rect2i(148, 4, 64, 64),
	"cap_wood": Rect2i(124, 76, 32, 32),
}
