class_name ArmorData
extends RefCounted
## Armour and shields.
##
## When a covered body part is hit, the outermost piece is tested first.
##   metal          true = made of a metal chosen per soldier (iron, steel...).
##                  The numbers below are for steel; weaker metals give less
##                  (see "armor" in MaterialData).
##   material       what non-metal pieces are made of
##   layer          0 = worn underneath, 1 = middle, 2 = on top
##   cut, pierce    how much cutting / piercing force the piece stops
##   blunt_absorb   share of blunt force it soaks up (0.3 = 30 %)
##   covers         body part -> chance (0 to 1) that the piece is in the way.
##                  Less than 1.0 means there are gaps a skilled fighter can find.
##   dodge_penalty  heavy pieces make dodging harder
const ARMOR := {
	"gambeson": {
		"name": "padded gambeson", "metal": false, "material": "cloth", "layer": 0,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.35, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.9, "upper_arm": 0.85, "upper_leg": 0.3},
	},
	"leather_jerkin": {
		"name": "leather jerkin", "metal": false, "material": "leather", "layer": 1,
		"cut": 8.0, "pierce": 6.0, "blunt_absorb": 0.15, "dodge_penalty": 0.01,
		"covers": {"upper_body": 0.95, "lower_body": 0.85, "upper_arm": 0.5},
	},
	"mail_shirt": {
		"name": "mail shirt", "metal": true, "layer": 1,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.03,
		"covers": {"upper_body": 1.0, "lower_body": 0.9, "upper_arm": 0.8},
	},
	"breastplate": {
		"name": "breastplate", "metal": true, "layer": 2,
		"cut": 45.0, "pierce": 36.0, "blunt_absorb": 0.3, "dodge_penalty": 0.04,
		"covers": {"upper_body": 0.95, "lower_body": 0.5},
	},
	"leather_cap": {
		"name": "leather cap", "metal": false, "material": "leather", "layer": 1,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"head": 0.6},
	},
	"helm": {
		"name": "helm", "metal": true, "layer": 2,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.3, "dodge_penalty": 0.01,
		"covers": {"head": 0.8},
	},
	"great_helm": {
		"name": "great helm", "metal": true, "layer": 2,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.3, "dodge_penalty": 0.03,
		"covers": {"head": 0.97, "neck": 0.4},
	},
	"mail_coif": {
		"name": "mail coif", "metal": true, "layer": 1,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.0,
		"covers": {"head": 0.6, "neck": 0.9},
	},
	"leather_bracers": {
		"name": "leather bracers", "metal": false, "material": "leather", "layer": 1,
		"cut": 8.0, "pierce": 6.0, "blunt_absorb": 0.15, "dodge_penalty": 0.0,
		"covers": {"lower_arm": 0.8},
	},
	"vambraces": {
		"name": "vambraces", "metal": true, "layer": 2,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.25, "dodge_penalty": 0.01,
		"covers": {"lower_arm": 0.9},
	},
	"gauntlets": {
		"name": "gauntlets", "metal": true, "layer": 2,
		"cut": 35.0, "pierce": 28.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"hand": 0.9},
	},
	"mail_leggings": {
		"name": "mail leggings", "metal": true, "layer": 1,
		"cut": 26.0, "pierce": 14.0, "blunt_absorb": 0.1, "dodge_penalty": 0.02,
		"covers": {"upper_leg": 0.9, "lower_leg": 0.6},
	},
	"greaves": {
		"name": "greaves", "metal": true, "layer": 2,
		"cut": 40.0, "pierce": 32.0, "blunt_absorb": 0.25, "dodge_penalty": 0.01,
		"covers": {"lower_leg": 0.9},
	},
	"boots": {
		"name": "leather boots", "metal": false, "material": "leather", "layer": 1,
		"cut": 6.0, "pierce": 5.0, "blunt_absorb": 0.2, "dodge_penalty": 0.0,
		"covers": {"foot": 0.95, "lower_leg": 0.3},
	},
}


## Shields let a soldier block. "block" adds to the chance to block.
const SHIELDS := {
	"buckler":      {"name": "buckler",      "block": 0.0},
	"round_shield": {"name": "round shield", "block": 0.06},
	"kite_shield":  {"name": "kite shield",  "block": 0.10},
}
