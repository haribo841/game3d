class_name GearParts
extends RefCounted
## What every weapon, shield and armour piece is built from, and how blows
## wear it down.
##
## Each item is a list of parts. A part:
##   role    what it does:
##             edge   blade, axe head, spear head: does the cutting or piercing.
##                    Has its own sharpness. At 0 % the weapon breaks.
##             head   the head of a mace or a club: blunt, no edge. At 0 % it breaks.
##             haft   grip, hilt or shaft, and how the head is fixed on it.
##                    At 0 % the weapon can't be used (the head is kept for repair).
##             cover  what armour protects with: mail, plate, padding, leather.
##                    Kept per body area it covers: a torn sleeve leaves the arm
##                    bare, the rest of the shirt still works.
##             strap  straps and laces that hold a piece on. At 0 % the piece
##                    falls off, all of it.
##             board  the body of a shield. Its condition scales blocking. At 0 %
##                    the shield is broken.
##             rim    a metal rim round a shield (you can leave it off). It takes
##                    part of the board's wear while it holds.
##             grip   a shield's grip and straps. At 0 % the shield is dropped.
##   mat     "item" = what the item is made of (the metal you pick; leather or
##           cloth for soft armour; wood for a club), "rim" = the rim metal, or a
##           fixed material ("wood", "leather")
##   hp      base durability points, before material and quality
##   kg      weight in kg when made of steel (or of its fixed material).
##           Weight counts for how quickly a weapon recovers and how much an
##           armour piece hinders dodging. It does not add force to blows:
##           a heavier head already hits harder through the material's
##           "blunt" number, and should not get that twice.
##   words   what the log says at [damaged, badly damaged, broken]
##   label   how the log names the part ("" = the item itself)

const BLADE_WORDS := ["is chipped", "is badly chipped", "snaps"]
const AXE_WORDS := ["is chipped", "is cracked", "breaks"]
const HEAD_WORDS := ["is dented", "is cracked", "breaks"]
const HAFT_WORDS := ["is cracked", "is badly cracked", "breaks"]
const PLATE_WORDS := ["is dented", "is badly dented", "splits open"]
const MAIL_WORDS := ["loses rings", "is badly torn", "is torn open"]
const CLOTH_WORDS := ["is slashed", "is in tatters", "is cut open"]
const LEATHER_WORDS := ["is scored", "is badly cut", "is cut open"]
const STRAP_WORDS := ["fray", "are nearly torn", "snap"]
const BOARD_WORDS := ["is splintered", "is badly split", "splits apart"]
const RIM_WORDS := ["is bent", "is badly bent", "comes off"]
const GRIP_WORDS := ["works loose", "is nearly torn off", "tears off"]
const CLASP_WORDS := ["is bent", "is nearly torn off", "tears off"]

const WEAPONS := {
	"dagger": {"parts": {
		"blade": {"role": "edge", "mat": "item", "hp": 70, "kg": 0.3, "words": BLADE_WORDS, "label": "blade"},
		"grip": {"role": "haft", "mat": "wood", "hp": 50, "kg": 0.1, "words": HAFT_WORDS, "label": "grip"}}},
	"sword": {"parts": {
		"blade": {"role": "edge", "mat": "item", "hp": 100, "kg": 1.0, "words": BLADE_WORDS, "label": "blade"},
		"hilt": {"role": "haft", "mat": "wood", "hp": 70, "kg": 0.2, "words": HAFT_WORDS, "label": "hilt"}}},
	"longsword": {"parts": {
		"blade": {"role": "edge", "mat": "item", "hp": 110, "kg": 1.3, "words": BLADE_WORDS, "label": "blade"},
		"hilt": {"role": "haft", "mat": "wood", "hp": 80, "kg": 0.3, "words": HAFT_WORDS, "label": "hilt"}}},
	"battle_axe": {"parts": {
		"head": {"role": "edge", "mat": "item", "hp": 100, "kg": 0.9, "words": AXE_WORDS, "label": "head"},
		"haft": {"role": "haft", "mat": "wood", "hp": 70, "kg": 0.6, "words": HAFT_WORDS, "label": "haft"}}},
	"great_axe": {"parts": {
		"head": {"role": "edge", "mat": "item", "hp": 120, "kg": 1.8, "words": AXE_WORDS, "label": "head"},
		"haft": {"role": "haft", "mat": "wood", "hp": 90, "kg": 1.2, "words": HAFT_WORDS, "label": "haft"}}},
	"hatchet": {"parts": {
		"head": {"role": "edge", "mat": "item", "hp": 80, "kg": 0.5, "words": AXE_WORDS, "label": "head"},
		"haft": {"role": "haft", "mat": "wood", "hp": 50, "kg": 0.3, "words": HAFT_WORDS, "label": "haft"}}},
	"mace": {"parts": {
		"head": {"role": "head", "mat": "item", "hp": 140, "kg": 1.2, "words": HEAD_WORDS, "label": "head"},
		"haft": {"role": "haft", "mat": "wood", "hp": 80, "kg": 0.6, "words": HAFT_WORDS, "label": "haft"}}},
	"club": {"parts": {
		"club": {"role": "head", "mat": "item", "hp": 80, "kg": 1.2, "words": HAFT_WORDS, "label": ""}}},
	"war_hammer": {"parts": {
		"head": {"role": "edge", "mat": "item", "hp": 130, "kg": 1.0, "words": HEAD_WORDS, "label": "head"},
		"haft": {"role": "haft", "mat": "wood", "hp": 80, "kg": 0.6, "words": HAFT_WORDS, "label": "haft"}}},
	"spear": {"parts": {
		"head": {"role": "edge", "mat": "item", "hp": 70, "kg": 0.4, "words": AXE_WORDS, "label": "head"},
		"shaft": {"role": "haft", "mat": "wood", "hp": 80, "kg": 1.6, "words": HAFT_WORDS, "label": "shaft"}}},
	"pitchfork": {"parts": {
		"tines": {"role": "edge", "mat": "item", "hp": 50, "kg": 0.5, "words": ["are bent", "are badly bent", "snap"], "label": "tines"},
		"shaft": {"role": "haft", "mat": "wood", "hp": 70, "kg": 1.5, "words": HAFT_WORDS, "label": "shaft"}}},
}

const ARMOUR := {
	"gambeson": {"parts": {
		"padding": {"role": "cover", "mat": "item", "hp": 60, "kg": 2.5, "words": CLOTH_WORDS, "label": ""}}},
	"leather_jerkin": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 70, "kg": 3.0, "words": LEATHER_WORDS, "label": ""}}},
	"mail_shirt": {"parts": {
		"rings": {"role": "cover", "mat": "item", "hp": 100, "kg": 9.0, "words": MAIL_WORDS, "label": ""}}},
	"breastplate": {"parts": {
		"plate": {"role": "cover", "mat": "item", "hp": 100, "kg": 6.5, "words": PLATE_WORDS, "label": ""},
		"straps": {"role": "strap", "mat": "leather", "hp": 40, "kg": 0.3, "words": STRAP_WORDS, "label": "straps"}}},
	"leather_cap": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 50, "kg": 0.5, "words": LEATHER_WORDS, "label": ""}}},
	"helm": {"parts": {
		"shell": {"role": "cover", "mat": "item", "hp": 100, "kg": 2.0, "words": PLATE_WORDS, "label": ""},
		"strap": {"role": "strap", "mat": "leather", "hp": 35, "kg": 0.1, "words": ["frays", "is nearly torn", "snaps"], "label": "chin strap"}}},
	"great_helm": {"parts": {
		"shell": {"role": "cover", "mat": "item", "hp": 110, "kg": 3.0, "words": PLATE_WORDS, "label": ""},
		"strap": {"role": "strap", "mat": "leather", "hp": 40, "kg": 0.1, "words": ["frays", "is nearly torn", "snaps"], "label": "chin strap"}}},
	"mail_coif": {"parts": {
		"rings": {"role": "cover", "mat": "item", "hp": 80, "kg": 2.0, "words": MAIL_WORDS, "label": ""}}},
	"leather_bracers": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 50, "kg": 0.6, "words": LEATHER_WORDS, "label": ""},
		"laces": {"role": "strap", "mat": "leather", "hp": 30, "kg": 0.05, "words": STRAP_WORDS, "label": "laces"}}},
	"vambraces": {"parts": {
		"plate": {"role": "cover", "mat": "item", "hp": 80, "kg": 1.5, "words": PLATE_WORDS, "label": ""},
		"straps": {"role": "strap", "mat": "leather", "hp": 35, "kg": 0.1, "words": STRAP_WORDS, "label": "straps"}}},
	"gauntlets": {"parts": {
		"plate": {"role": "cover", "mat": "item", "hp": 60, "kg": 1.2, "words": PLATE_WORDS, "label": ""},
		"straps": {"role": "strap", "mat": "leather", "hp": 30, "kg": 0.1, "words": STRAP_WORDS, "label": "straps"}}},
	"mail_leggings": {"parts": {
		"rings": {"role": "cover", "mat": "item", "hp": 90, "kg": 5.0, "words": MAIL_WORDS, "label": ""}}},
	"greaves": {"parts": {
		"plate": {"role": "cover", "mat": "item", "hp": 80, "kg": 2.0, "words": PLATE_WORDS, "label": ""},
		"straps": {"role": "strap", "mat": "leather", "hp": 35, "kg": 0.1, "words": STRAP_WORDS, "label": "straps"}}},
	"boots": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 60, "kg": 1.5, "words": LEATHER_WORDS, "label": ""}}},
	# Clothes: little to wear out, but a torn sleeve stops nothing.
	"shirt": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 25, "kg": 0.3, "words": CLOTH_WORDS, "label": ""}}},
	"tunic": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 30, "kg": 0.6, "words": CLOTH_WORDS, "label": ""}}},
	"vest": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 45, "kg": 1.0, "words": LEATHER_WORDS, "label": ""}}},
	"coat": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 45, "kg": 2.0, "words": CLOTH_WORDS, "label": ""}}},
	"loincloth": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 15, "kg": 0.1, "words": CLOTH_WORDS, "label": ""}}},
	"braies": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 20, "kg": 0.2, "words": CLOTH_WORDS, "label": ""}}},
	"trousers": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 30, "kg": 0.6, "words": CLOTH_WORDS, "label": ""}}},
	"leggings": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 50, "kg": 1.5, "words": LEATHER_WORDS, "label": ""}}},
	"socks": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 15, "kg": 0.1, "words": CLOTH_WORDS, "label": ""}}},
	"sandals": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 25, "kg": 0.4, "words": LEATHER_WORDS, "label": ""},
		"laces": {"role": "strap", "mat": "leather", "hp": 20, "kg": 0.05, "words": STRAP_WORDS, "label": "straps"}}},
	"shoes": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 40, "kg": 0.8, "words": LEATHER_WORDS, "label": ""}}},
	"high_boots": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 70, "kg": 2.0, "words": LEATHER_WORDS, "label": ""}}},
	"chausses": {"parts": {
		"rings": {"role": "cover", "mat": "item", "hp": 80, "kg": 4.0, "words": MAIL_WORDS, "label": ""}}},
	"gloves": {"parts": {
		"leather": {"role": "cover", "mat": "item", "hp": 35, "kg": 0.2, "words": LEATHER_WORDS, "label": ""}}},
	"mittens": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 25, "kg": 0.2, "words": CLOTH_WORDS, "label": ""}}},
	"hood": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 30, "kg": 0.4, "words": CLOTH_WORDS, "label": ""}}},
	"turban": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 40, "kg": 0.5, "words": CLOTH_WORDS, "label": ""}}},
	# Hanging cloth. A cloak or cape is held by a clasp: when it tears off,
	# the whole thing falls.
	"cloak": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 50, "kg": 2.4, "words": CLOTH_WORDS, "label": ""},
		"clasp": {"role": "strap", "mat": "leather", "hp": 30, "kg": 0.05, "words": CLASP_WORDS, "label": "clasp"}}},
	"cape": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 35, "kg": 0.9, "words": CLOTH_WORDS, "label": ""},
		"clasp": {"role": "strap", "mat": "leather", "hp": 25, "kg": 0.05, "words": CLASP_WORDS, "label": "clasp"}}},
	"robe": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 50, "kg": 2.5, "words": CLOTH_WORDS, "label": ""}}},
	"dress": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 35, "kg": 1.2, "words": CLOTH_WORDS, "label": ""}}},
	"toga": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 45, "kg": 3.0, "words": CLOTH_WORDS, "label": ""}}},
	"short_skirt": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 25, "kg": 0.4, "words": CLOTH_WORDS, "label": ""}}},
	"skirt": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 30, "kg": 0.6, "words": CLOTH_WORDS, "label": ""}}},
	"long_skirt": {"parts": {
		"cloth": {"role": "cover", "mat": "item", "hp": 35, "kg": 0.9, "words": CLOTH_WORDS, "label": ""}}},
}

const SHIELDS := {
	"buckler": {"parts": {
		"board": {"role": "board", "mat": "wood", "hp": 80, "kg": 1.0, "words": BOARD_WORDS, "label": ""},
		"rim": {"role": "rim", "mat": "rim", "hp": 50, "kg": 0.4, "words": RIM_WORDS, "label": "rim"},
		"grip": {"role": "grip", "mat": "leather", "hp": 40, "kg": 0.1, "words": GRIP_WORDS, "label": "grip"}}},
	"round_shield": {"parts": {
		"board": {"role": "board", "mat": "wood", "hp": 120, "kg": 4.0, "words": BOARD_WORDS, "label": ""},
		"rim": {"role": "rim", "mat": "rim", "hp": 60, "kg": 0.8, "words": RIM_WORDS, "label": "rim"},
		"grip": {"role": "grip", "mat": "leather", "hp": 50, "kg": 0.2, "words": GRIP_WORDS, "label": "grip"}}},
	"kite_shield": {"parts": {
		"board": {"role": "board", "mat": "wood", "hp": 140, "kg": 5.0, "words": BOARD_WORDS, "label": ""},
		"rim": {"role": "rim", "mat": "rim", "hp": 70, "kg": 1.0, "words": RIM_WORDS, "label": "rim"},
		"grip": {"role": "grip", "mat": "leather", "hp": 55, "kg": 0.3, "words": GRIP_WORDS, "label": "grip"}}},
}

## How blows wear gear down. "Force" is the force of the blow in the combat
## rules (a swordsman's cut is about 25, a knight's about 40).
const WEAR := {
	# Armour: points per unit of force the piece soaks up (all of a stopped
	# cut, the share it stops of one that goes through, the share of a blunt
	# blow it softens).
	"armour": {"edge": 0.25, "pierce": 0.35, "blunt": 0.6},
	"through": 1.5,          # a blow that goes through tears the piece this much more
	"strap_chance": 0.15,    # share of blows on a strapped piece that also strain its straps
	# Weapons: an edge or head loses points per unit of force x the hardness
	# of what it hit; the haft loses points per unit of force of every blow
	# that meets something solid (armour, a shield, another weapon).
	"edge_on_hard": 0.05,
	"haft": 0.03,
	# Sharpness lost per 25 force x hardness, divided by the edge's
	# durability multiplier (material x quality): steel and good work stay
	# sharp longer.
	"sharp": 0.02,
	# Blade on blade when a blow is parried, for both weapons.
	"parry": 0.06,
	# Shields: board points per unit of force of a blocked blow...
	"board": {"edge": 0.25, "pierce": 0.3, "blunt": 0.2},
	"rim_share": 0.5,        # ...of which a rim takes this share while it holds
	"grip": 0.04,            # grip points per unit of force blocked
}
## Hardness of what an edge meets, besides metal (metals use "hardness" in MaterialData).
const FLESH_HARDNESS := 0.05
const BONE_HARDNESS := 0.3


## The construction of one item: kind is "weapon", "armour" or "shield".
static func of(kind: String, id: String) -> Dictionary:
	match kind:
		"weapon":
			return WEAPONS.get(id, {})
		"armour":
			return ARMOUR.get(id, {})
		"shield":
			return SHIELDS.get(id, {})
	return {}


## The id of the part with this role ("" if the item has none).
static func part_with(kind: String, id: String, role: String) -> String:
	var parts: Dictionary = of(kind, id).get("parts", {})
	for p in parts:
		if parts[p]["role"] == role:
			return p
	return ""
