class_name ArmorData
extends RefCounted
## Armour, clothes and shields.
##
## When a covered body part is hit, the outermost piece is tested first.
##   metal          true = made of a metal chosen per soldier (iron, steel...).
##                  The numbers below are for steel; weaker metals give less
##                  (see "armor" in MaterialData).
##   material       what non-metal pieces are made of
##   layer          how far out it is worn (higher = further out), like the
##                  layers of Dwarf Fortress: 0 underwear (shirt, braies,
##                  socks), 1 trousers and hood, 2 tunic, gloves, turban,
##                  3 vest and coat, 4 padding (gambeson, leggings, chausses),
##                  5 armour (jerkin, mail, cap, bracers), 6 footwear,
##                  7 plates and helmets, 8 cover (cloak, cape: over
##                  everything). Skirts are 2.5: over the tunic, under a coat.
##   cut, pierce    how much cutting / piercing force the piece stops
##   blunt_absorb   share of blunt force it soaks up (0.3 = 30 %)
##   covers         body part -> chance (0 to 1) that the piece is in the way.
##                  Less than 1.0 means there are gaps a skilled fighter can find.
##   dodge_penalty  heavy pieces make dodging harder
## Ordinary clothes stop very little (a swordsman's cut is about 25 force),
## but they are worn under everything and every bit counts. How each piece
## looks on a soldier: FighterLook.LOOKS.
const ARMOR := {
	"gambeson": {
		"name": "padded gambeson", "metal": false, "material": "cloth", "layer": 4,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.35, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.9, "upper_arm": 0.85, "upper_leg": 0.3},
	},
	"leather_jerkin": {
		"name": "leather jerkin", "metal": false, "material": "leather", "layer": 5,
		"cut": 8.0, "pierce": 6.0, "blunt_absorb": 0.15, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.85, "upper_arm": 0.5},
	},
	"mail_shirt": {
		"name": "mail shirt", "metal": true, "layer": 5,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.03,
		"covers": {"upper_body": 1.0, "lower_body": 0.9, "upper_arm": 0.8},
	},
	"breastplate": {
		"name": "breastplate", "metal": true, "layer": 7,
		"cut": 45.0, "pierce": 36.0, "blunt_absorb": 0.3, "dodge_penalty": 0.04,
		"covers": {"upper_body": 0.95, "lower_body": 0.5},
	},
	"leather_cap": {
		"name": "leather cap", "metal": false, "material": "leather", "layer": 5,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"head": 0.6},
	},
	"helm": {
		"name": "helm", "metal": true, "layer": 7,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.3, "dodge_penalty": 0.01,
		"covers": {"head": 0.8},
	},
	"great_helm": {
		"name": "great helm", "metal": true, "layer": 7,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.3, "dodge_penalty": 0.03,
		"covers": {"head": 0.97, "neck": 0.4},
	},
	"mail_coif": {
		"name": "mail coif", "metal": true, "layer": 5,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.0,
		"covers": {"head": 0.6, "neck": 0.9},
	},
	"leather_bracers": {
		"name": "leather bracers", "metal": false, "material": "leather", "layer": 5,
		"cut": 8.0, "pierce": 6.0, "blunt_absorb": 0.15, "dodge_penalty": 0.0,
		"covers": {"lower_arm": 0.8},
	},
	"vambraces": {
		"name": "vambraces", "metal": true, "layer": 7,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.25, "dodge_penalty": 0.01,
		"covers": {"lower_arm": 0.9},
	},
	"gauntlets": {
		"name": "gauntlets", "metal": true, "layer": 7,
		"cut": 35.0, "pierce": 28.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"hand": 0.9},
	},
	"mail_leggings": {
		"name": "mail leggings", "metal": true, "layer": 5,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.02,
		"covers": {"upper_leg": 0.9, "lower_leg": 0.6},
	},
	"greaves": {
		"name": "greaves", "metal": true, "layer": 7,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.25, "dodge_penalty": 0.01,
		"covers": {"lower_leg": 0.9},
	},
	"boots": {
		"name": "leather boots", "metal": false, "material": "leather", "layer": 6,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"foot": 0.95, "lower_leg": 0.3},
	},

	# ---- clothes (Dwarf Fortress's bodywear, legwear, footwear, handwear, headwear)
	"shirt": {
		"name": "linen shirt", "metal": false, "material": "cloth", "layer": 0,
		"cut": 1.0, "pierce": 0.5, "blunt_absorb": 0.02, "dodge_penalty": 0.0,
		"covers": {"upper_body": 0.95, "upper_arm": 0.9, "lower_body": 0.4, "lower_arm": 0.4},
	},
	"tunic": {
		"name": "tunic", "metal": false, "material": "cloth", "layer": 2,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.03, "dodge_penalty": 0.0,
		"covers": {"upper_body": 0.95, "lower_body": 0.9, "upper_arm": 0.8, "upper_leg": 0.3},
	},
	"vest": {
		"name": "leather vest", "metal": false, "material": "leather", "layer": 3,
		"cut": 4.0, "pierce": 3.0, "blunt_absorb": 0.08, "dodge_penalty": 0.0,
		"covers": {"upper_body": 0.9, "lower_body": 0.4},
	},
	"coat": {
		"name": "wool coat", "metal": false, "material": "cloth", "layer": 3,
		"cut": 3.0, "pierce": 2.0, "blunt_absorb": 0.12, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.9, "upper_arm": 0.9, "lower_arm": 0.8, "upper_leg": 0.45},
	},
	"loincloth": {
		"name": "loincloth", "metal": false, "material": "cloth", "layer": 0,
		"cut": 0.5, "pierce": 0.3, "blunt_absorb": 0.01, "dodge_penalty": 0.0,
		"covers": {"lower_body": 0.6},
	},
	"braies": {
		"name": "linen braies", "metal": false, "material": "cloth", "layer": 0,
		"cut": 0.5, "pierce": 0.3, "blunt_absorb": 0.01, "dodge_penalty": 0.0,
		"covers": {"lower_body": 0.9, "upper_leg": 0.8},
	},
	"trousers": {
		"name": "trousers", "metal": false, "material": "cloth", "layer": 1,
		"cut": 1.0, "pierce": 0.5, "blunt_absorb": 0.02, "dodge_penalty": 0.0,
		"covers": {"lower_body": 0.9, "upper_leg": 0.95, "lower_leg": 0.9},
	},
	"leggings": {
		"name": "leather leggings", "metal": false, "material": "leather", "layer": 4,
		"cut": 7.0, "pierce": 5.0, "blunt_absorb": 0.12, "dodge_penalty": 0.01,
		"covers": {"upper_leg": 0.9, "lower_leg": 0.8},
	},
	"socks": {
		"name": "wool socks", "metal": false, "material": "cloth", "layer": 0,
		"cut": 0.3, "pierce": 0.2, "blunt_absorb": 0.02, "dodge_penalty": 0.0,
		"covers": {"foot": 0.95, "lower_leg": 0.3},
	},
	"sandals": {
		"name": "sandals", "metal": false, "material": "leather", "layer": 6,
		"cut": 1.0, "pierce": 1.0, "blunt_absorb": 0.04, "dodge_penalty": 0.0,
		"covers": {"foot": 0.5},
	},
	"shoes": {
		"name": "leather shoes", "metal": false, "material": "leather", "layer": 6,
		"cut": 4.0, "pierce": 3.0, "blunt_absorb": 0.1, "dodge_penalty": 0.0,
		"covers": {"foot": 0.9},
	},
	"high_boots": {
		"name": "high boots", "metal": false, "material": "leather", "layer": 6,
		"cut": 7.0, "pierce": 6.0, "blunt_absorb": 0.2, "dodge_penalty": 0.005,
		"covers": {"foot": 0.95, "lower_leg": 0.85},
	},
	"chausses": {
		"name": "mail chausses", "metal": true, "layer": 4,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.01,
		"covers": {"foot": 0.9, "lower_leg": 0.7},
	},
	"gloves": {
		"name": "leather gloves", "metal": false, "material": "leather", "layer": 2,
		"cut": 4.0, "pierce": 3.0, "blunt_absorb": 0.1, "dodge_penalty": 0.0,
		"covers": {"hand": 0.85},
	},
	"mittens": {
		"name": "wool mittens", "metal": false, "material": "cloth", "layer": 2,
		"cut": 2.0, "pierce": 1.5, "blunt_absorb": 0.12, "dodge_penalty": 0.0,
		"covers": {"hand": 0.95},
	},
	"hood": {
		"name": "hood", "metal": false, "material": "cloth", "layer": 1,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.05, "dodge_penalty": 0.0,
		"covers": {"head": 0.6, "neck": 0.7},
	},
	"turban": {
		"name": "turban", "metal": false, "material": "cloth", "layer": 2,
		"cut": 3.0, "pierce": 2.0, "blunt_absorb": 0.15, "dodge_penalty": 0.0,
		"covers": {"head": 0.65},
	},

	# ---- loose, hanging cloth (the clothing chart's cloaks, capes, robes,
	# dresses, togas and skirts). Close up they are solids of their own that
	# swing with the body (ArmourModels, FighterModel._update_cloth).
	"cloak": {
		"name": "wool cloak", "metal": false, "material": "cloth", "layer": 8,
		"cut": 2.5, "pierce": 2.0, "blunt_absorb": 0.1, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.6, "lower_body": 0.55, "upper_arm": 0.5, "lower_arm": 0.3, "upper_leg": 0.35},
	},
	"cape": {
		"name": "cape", "metal": false, "material": "cloth", "layer": 8,
		"cut": 2.0, "pierce": 1.5, "blunt_absorb": 0.08, "dodge_penalty": 0.0,
		"covers": {"upper_body": 0.5, "upper_arm": 0.3},
	},
	"robe": {
		"name": "wool robe", "metal": false, "material": "cloth", "layer": 3,
		"cut": 2.5, "pierce": 2.0, "blunt_absorb": 0.1, "dodge_penalty": 0.015,
		"covers": {"upper_body": 0.95, "lower_body": 0.95, "upper_arm": 0.9, "lower_arm": 0.85,
				"upper_leg": 0.9, "lower_leg": 0.75},
	},
	"dress": {
		"name": "dress", "metal": false, "material": "cloth", "layer": 2,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.04, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.95, "upper_arm": 0.8, "upper_leg": 0.9, "lower_leg": 0.75},
	},
	"toga": {
		"name": "toga", "metal": false, "material": "cloth", "layer": 3,
		"cut": 2.0, "pierce": 1.5, "blunt_absorb": 0.08, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.9, "lower_body": 0.95, "upper_arm": 0.6, "upper_leg": 0.8},
	},
	"short_skirt": {
		"name": "short skirt", "metal": false, "material": "cloth", "layer": 2.5,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.03, "dodge_penalty": 0.0,
		"covers": {"lower_body": 0.95, "upper_leg": 0.5},
	},
	"skirt": {
		"name": "skirt", "metal": false, "material": "cloth", "layer": 2.5,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.03, "dodge_penalty": 0.0,
		"covers": {"lower_body": 0.95, "upper_leg": 0.9, "lower_leg": 0.2},
	},
	"long_skirt": {
		"name": "long skirt", "metal": false, "material": "cloth", "layer": 2.5,
		"cut": 1.5, "pierce": 1.0, "blunt_absorb": 0.03, "dodge_penalty": 0.005,
		"covers": {"lower_body": 0.95, "upper_leg": 0.9, "lower_leg": 0.8},
	},
}


## Shields let a soldier block. "block" adds to the chance to block.
const SHIELDS := {
	"buckler":      {"name": "buckler",      "block": 0.0},
	"round_shield": {"name": "round shield", "block": 0.06},
	"kite_shield":  {"name": "kite shield",  "block": 0.10},
}
