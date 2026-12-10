class_name MaterialData
extends RefCounted
## What weapons and armour are made of.
##   edge     multiplies cutting and piercing force (a harder, sharper edge)
##   blunt    multiplies blunt force (a denser head hits harder)
##   armor    multiplies how much protection metal armour gives
##   quality  multiplies the weapon's power in the off-screen quick tables
const MATERIALS := {
	"steel":   {"name": "steel",   "edge": 1.00, "blunt": 1.00, "armor": 1.00, "quality": 1.15},
	"iron":    {"name": "iron",    "edge": 0.85, "blunt": 1.00, "armor": 0.80, "quality": 1.00},
	"bronze":  {"name": "bronze",  "edge": 0.80, "blunt": 1.05, "armor": 0.75, "quality": 0.95},
	"copper":  {"name": "copper",  "edge": 0.65, "blunt": 1.05, "armor": 0.60, "quality": 0.85},
	"wood":    {"name": "wooden",  "edge": 0.25, "blunt": 0.70, "armor": 0.40, "quality": 0.70},
	"leather": {"name": "leather", "edge": 0.00, "blunt": 0.00, "armor": 1.00, "quality": 1.00},
	"cloth":   {"name": "cloth",   "edge": 0.00, "blunt": 0.00, "armor": 1.00, "quality": 1.00},
}
