class_name GearQuality
extends RefCounted
## How well a piece of gear was made, and what wear does to it.
##
## Every weapon, shield and armour piece is graded by four things:
##   construction  its parts (blade and hilt, plate and straps...): data/gear_parts.gd
##   material      what the metal parts are made of: data/material_data.gd
##   quality       how well it was made, Q0 (ordinary) to Q5 (masterwork): LEVELS below
##   condition     how worn each part is right now (0 to 100 %): CONDITION below
##
## A part's durability (its "points") = the part's base points x the
## material's durability x the quality's durability. Blows take points away;
## the share left is the part's condition.
##
## LEVELS, one per quality:
##   name        what the game calls it
##   skill       the smith's skill (0..10) that makes this quality
##   durability  multiplies the points of every part
##   bonus       the "functional bonus", in parts of 1 (0.03 = 3 percentage points):
##                 weapon: the chance to miss falls by this much
##                 armour: the chance it is in the way rises by this much, where
##                         it covers at all (95 % can reach 100 %, an uncovered
##                         spot stays uncovered)
##                 shield: the chance to block rises by this much
##   work        how long it takes to make, x (for the workshop, later)
##   value_mult, value_add   trade value = floor(value_mult x base value) + value_add
##                           (the Dwarf Fortress formula; for the economy, later)
const LEVELS := [
	{"name": "ordinary",    "skill": [0, 1], "durability": 1.00, "bonus": 0.00, "work": 1.00, "value_mult": 1.0,   "value_add": 0},
	{"name": "solid",       "skill": [2, 3], "durability": 1.05, "bonus": 0.01, "work": 1.10, "value_mult": 1.1,   "value_add": 3},
	{"name": "fine",        "skill": [4, 5], "durability": 1.10, "bonus": 0.02, "work": 1.20, "value_mult": 1.2,   "value_add": 6},
	{"name": "superior",    "skill": [6, 7], "durability": 1.18, "bonus": 0.03, "work": 1.35, "value_mult": 1.333, "value_add": 10},
	{"name": "exceptional", "skill": [8, 9], "durability": 1.25, "bonus": 0.04, "work": 1.55, "value_mult": 1.5,   "value_add": 15},
	{"name": "masterwork",  "skill": [10, 10], "durability": 1.35, "bonus": 0.05, "work": 1.80, "value_mult": 2.0, "value_add": 30},
]
const MAX := 5

## What a part's condition does. [lowest condition, share of the part's
## protection (armour) or blocking (shield, a parrying weapon) that still
## works, word]. At 0 % the part is gone: armour no longer covers that spot,
## a strap lets the piece fall off, a blade or haft breaks the weapon, a
## shield board or grip ends blocking.
const CONDITION := [
	[0.7, 1.00, "sound"],          # 70-100 %: full use; wear only shows on the surface
	[0.3, 0.85, "damaged"],        # 30-70 %: dents, chips, tears
	[0.0, 0.60, "badly damaged"],  # above 0 and below 30 %
]
const BROKEN := 3                  # the step number of a part at 0 %

## Sharpness of an edge or point: 1 = freshly sharpened, 0 = blunt. It is
## kept apart from the blade's durability: sharpening brings back the edge,
## a new blade brings back the strength.
##   cutting and piercing force x (SHARP_MIN + (1 - SHARP_MIN) x sharpness)
const SHARP_MIN := 0.6
const SHARP_WORDS := [[0.7, "sharp"], [0.3, "dull"], [0.0, "blunt"]]


static func level(q: int) -> Dictionary:
	return LEVELS[clampi(q, 0, MAX)]


static func name_of(q: int) -> String:
	return level(q)["name"]


## "Q3 superior"
static func label(q: int) -> String:
	return "Q%d %s" % [clampi(q, 0, MAX), name_of(q)]


## 0 sound, 1 damaged, 2 badly damaged, 3 broken.
static func step_of(cond: float) -> int:
	if cond <= 0.0:
		return BROKEN
	for i in CONDITION.size():
		if cond >= float(CONDITION[i][0]):
			return i
	return CONDITION.size() - 1


## Share of protection or blocking left at this condition.
static func factor(cond: float) -> float:
	var st := step_of(cond)
	return 0.0 if st == BROKEN else float(CONDITION[st][1])


static func step_word(st: int) -> String:
	return "broken" if st == BROKEN else str(CONDITION[st][2])


static func sharp_word(sharp: float) -> String:
	for w in SHARP_WORDS:
		if sharp >= float(w[0]):
			return w[1]
	return "blunt"


## How well an edge cuts at this sharpness (x the material's edge).
static func sharp_factor(sharp: float) -> float:
	return SHARP_MIN + (1.0 - SHARP_MIN) * clampf(sharp, 0.0, 1.0)
