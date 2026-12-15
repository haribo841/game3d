class_name MaterialData
extends RefCounted
## What weapons and armour are made of.
##   edge        multiplies cutting and piercing force (a harder, sharper edge)
##   blunt       multiplies blunt force (a denser head hits harder). This is the
##               only place a heavier metal adds to a blow.
##   armor       multiplies how much protection metal armour gives
##   durability  multiplies the durability points of parts made of it
##               (see data/gear_parts.gd and data/gear_quality.gd)
##   mass        weight of a part made of it, compared with the same part in steel
##               (wood, leather and cloth parts have their own weights)
##   hardness    how much an edge that meets it suffers (steel 1.0, flesh 0.05)
##
## How well a piece was made (its quality, Q0..Q5) belongs to each piece, not
## to the material: see data/gear_quality.gd.
const MATERIALS := {
	"steel":   {"name": "steel",   "edge": 1.00, "blunt": 1.00, "armor": 1.00, "durability": 1.35, "mass": 1.00, "hardness": 1.00},
	"iron":    {"name": "iron",    "edge": 0.85, "blunt": 1.00, "armor": 0.80, "durability": 1.00, "mass": 1.00, "hardness": 0.80},
	"bronze":  {"name": "bronze",  "edge": 0.80, "blunt": 1.05, "armor": 0.75, "durability": 0.90, "mass": 1.05, "hardness": 0.75},
	"copper":  {"name": "copper",  "edge": 0.65, "blunt": 1.05, "armor": 0.60, "durability": 0.70, "mass": 1.14, "hardness": 0.60},
	"wood":    {"name": "wooden",  "edge": 0.25, "blunt": 0.70, "armor": 0.40, "durability": 1.00, "mass": 1.00, "hardness": 0.20},
	"leather": {"name": "leather", "edge": 0.00, "blunt": 0.00, "armor": 1.00, "durability": 1.00, "mass": 1.00, "hardness": 0.15},
	"cloth":   {"name": "cloth",   "edge": 0.00, "blunt": 0.00, "armor": 1.00, "durability": 1.00, "mass": 1.00, "hardness": 0.08},
}
